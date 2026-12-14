import 'package:flutter/material.dart';
import 'package:flutter_easyloading/flutter_easyloading.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/carImage.dart';
import 'package:iter/model/vehicle.dart';
import 'package:iter/screens/addVehicle.dart';
import 'package:iter/services/fipe.dart';

/// O formulário sem rede e sem Firestore: nada em `initState` toca em nenhum
/// dos dois, só as ações do usuário — e nenhum teste aqui as dispara.
Future<void> _pump(WidgetTester tester, {Vehicle? vehicle}) async {
  tester.view.physicalSize = const Size(1200, 3200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      home: AddVehicle(uid: 'u1', vehicle: vehicle),
    ),
  );
  await tester.pump();
}

/// O texto de um `Text` ou `Text.rich`: o custo da cabeça é um `Text.rich`,
/// com o "/km" menor ao lado do número.
String _text(WidgetTester tester, String key) {
  final text = tester.widget<Text>(find.byKey(Key(key)));
  return text.data ?? text.textSpan!.toPlainText();
}

/// Dentro da cabeça azul.
Finder _inHead(Finder finder) =>
    find.descendant(of: find.byKey(const Key('form-head')), matching: finder);

void main() {
  testWidgets('abre com os números da planilha: R\$ 0,8193/km', (tester) async {
    await _pump(tester);

    // O critério de aceite da spec inteira: cadastrar um carro sem tocar em
    // nada tem de reproduzir o custo que ele calcula hoje no Excel.
    expect(_text(tester, 'vehicle-total-rate'), 'R\$ 0,8193/km');
  });

  testWidgets('mostra a taxa do combustível separada', (tester) async {
    await _pump(tester);

    expect(_text(tester, 'vehicle-fuel-rate'), 'R\$ 0,7000 /km');
  });

  testWidgets('título muda entre cadastrar e editar', (tester) async {
    await _pump(tester);
    expect(find.text('Novo veículo'), findsOneWidget);
  });

  testWidgets('mudar o consumo recalcula o total na hora', (tester) async {
    await _pump(tester);

    // 20 km/l corta a gasolina pela metade: 0,35 + 0,1193 = 0,4693.
    await tester.enterText(find.byKey(const Key('vehicle-consumption')), '20');
    await tester.pump();

    expect(_text(tester, 'vehicle-total-rate'), 'R\$ 0,4693/km');
  });

  testWidgets('consumo vazio vira — em vez de mostrar só as peças', (
    tester,
  ) async {
    await _pump(tester);

    await tester.enterText(find.byKey(const Key('vehicle-consumption')), '');
    await tester.pump();

    // Mostrar R$ 0,1193 aqui diria que o carro custa um sétimo do que custa.
    expect(_text(tester, 'vehicle-total-rate'), '—');
  });

  testWidgets('trocar para moto refaz as peças com 2 rodas', (tester) async {
    await _pump(tester);

    await tester.tap(find.text('Moto'));
    await tester.pumpAndSettle();

    // Peças de moto: 0,02 + 0,02 + 0,0133 + 0,008 + 0,03 = 0,0913 (+0,70).
    expect(_text(tester, 'vehicle-total-rate'), 'R\$ 0,7913/km');
  });

  testWidgets('peça sem dado é denunciada em vez de sumir da conta', (
    tester,
  ) async {
    await _pump(tester);

    await tester.enterText(find.byKey(const Key('part-life-0')), '');
    await tester.pump();

    expect(_text(tester, 'vehicle-missing-parts'), contains('Óleo'));
    // E o total cai só o que a peça valia, sem fingir que ela entrou.
    expect(_text(tester, 'vehicle-total-rate'), 'R\$ 0,7993/km');
  });

  testWidgets('editar um veículo preenche os campos gravados', (tester) async {
    await _pump(
      tester,
      vehicle: Vehicle(
        id: 'v1',
        type: VehicleType.carro,
        brandCode: '21',
        brandName: 'Fiat',
        modelCode: '1',
        modelName: 'Fiorino Endurance 1.3',
        nickname: 'Fiorino do trabalho',
        fuel: FuelType.flex,
        fuelPrice: 8.0,
        consumption: 12.0,
        parts: Vehicle.defaultParts(VehicleType.carro),
        createdAt: '2026-01-01T00:00:00.000',
      ),
    );

    expect(find.text('Editar veículo'), findsOneWidget);
    expect(find.text('Fiorino Endurance 1.3'), findsOneWidget);
    // `find.text` acharia dois: o valor e o `hintText`, que é o mesmo texto.
    expect(
      tester
          .widget<TextFormField>(find.byKey(const Key('vehicle-nickname')))
          .controller!
          .text,
      'Fiorino do trabalho',
    );
    // 8,00 / 12 = 0,6667 + 0,1193 = 0,786
    expect(_text(tester, 'vehicle-total-rate'), 'R\$ 0,7860/km');
  });

  testWidgets('modelo e ano só abrem depois da marca', (tester) async {
    await _pump(tester);

    // Sem marca escolhida, a FIPE não tem o que listar — e oferecer o toque
    // levaria a uma folha vazia.
    expect(
      tester.widget<InkWell>(find.byKey(const Key('vehicle-model'))).onTap,
      isNull,
    );
    expect(
      tester.widget<InkWell>(find.byKey(const Key('vehicle-year'))).onTap,
      isNull,
    );
    expect(
      tester.widget<InkWell>(find.byKey(const Key('vehicle-brand'))).onTap,
      isNotNull,
    );
  });

  // docs/specs/redesenho-cadastro-veiculo.md: o carro e quanto ele custa por
  // km, no topo.
  group('a cabeça azul', () {
    testWidgets('custo por km e rota de 50 km ficam na cabeça', (tester) async {
      await _pump(tester);

      expect(
        _inHead(find.byKey(const Key('vehicle-total-rate'))),
        findsOneWidget,
      );
      // 0,819333… × 50 = 40,97: a conta que ele faz de cabeça antes de aceitar.
      expect(_text(tester, 'vehicle-route-50'), 'R\$ 40,97');
      expect(
        _inHead(find.byKey(const Key('vehicle-route-50'))),
        findsOneWidget,
      );
    });

    testWidgets('sem consumo, a rota de 50 km também vira —', (tester) async {
      await _pump(tester);

      await tester.enterText(find.byKey(const Key('vehicle-consumption')), '');
      await tester.pump();

      expect(_text(tester, 'vehicle-route-50'), '—');
    });

    testWidgets('a peça fora da conta é avisada dentro da cabeça', (
      tester,
    ) async {
      await _pump(tester);
      expect(find.byKey(const Key('vehicle-missing-parts')), findsNothing);

      await tester.enterText(find.byKey(const Key('part-life-0')), '');
      await tester.pump();

      expect(
        _inHead(find.byKey(const Key('vehicle-missing-parts'))),
        findsOneWidget,
      );
    });

    testWidgets('Carro e Moto ficam na cabeça', (tester) async {
      await _pump(tester);

      expect(
        _inHead(find.byKey(const Key('vehicle-type-carro'))),
        findsOneWidget,
      );
      expect(
        _inHead(find.byKey(const Key('vehicle-type-moto'))),
        findsOneWidget,
      );
    });

    testWidgets('sem modelo, pede a marca e o modelo', (tester) async {
      await _pump(tester);

      expect(_inHead(find.text('Escolha a marca e o modelo')), findsOneWidget);
      expect(find.byKey(const Key('vehicle-head-name')), findsNothing);
    });

    testWidgets('com modelo, o nome e a linha da FIPE', (tester) async {
      await _pump(tester, vehicle: _sandero().copyWith(nickname: 'Stepway'));

      expect(_text(tester, 'vehicle-head-name'), 'Stepway');
      expect(
        _inHead(find.text('Renault SANDERO STEPWAY Zen Flex 1.6 16V 5p')),
        findsOneWidget,
      );
      expect(find.text('Escolha a marca e o modelo'), findsNothing);
    });

    testWidgets('a pergunta pendente troca a pílula da foto pelas duas '
        'respostas', (tester) async {
      await _pumpForImage(
        tester,
        vehicle: _sandero(),
        hasImage: true,
        saver: _Gravacao().call,
      );
      expect(_inHead(find.byKey(const Key('vehicle-photo'))), findsOneWidget);

      await _pickModel(tester, _stepway.name);

      expect(_inHead(find.text('É esse o seu carro?')), findsOneWidget);
      expect(
        _inHead(find.byKey(const Key('vehicle-image-confirm'))),
        findsOneWidget,
      );
      expect(
        _inHead(find.byKey(const Key('vehicle-image-photo'))),
        findsOneWidget,
      );
      // Duas "Usar minha foto" na mesma cabeça seriam a mesma ação duas vezes.
      expect(find.byKey(const Key('vehicle-photo')), findsNothing);

      await tester.tap(find.byKey(const Key('vehicle-image-confirm')));
      await tester.pumpAndSettle();

      expect(find.text('É esse o seu carro?'), findsNothing);
      expect(find.byKey(const Key('vehicle-photo')), findsOneWidget);
    });
  });

  // A imagem que sumia: o render aparecia no cadastro e não na miniatura.
  group('a imagem do render', () {
    testWidgets(
      'trocar o modelo apaga o render confirmado do modelo anterior',
      (tester) async {
        // Trocar o Sandero velho pelo Stepway novo no mesmo cadastro deixava a
        // miniatura no carro velho: o render confirmado descreve outro modelo.
        final saved = _Gravacao();
        await _pumpForImage(
          tester,
          vehicle: _sandero(imageUrl: _sanderoUrl),
          hasImage: false,
          saver: saved.call,
        );

        await _pickModel(tester, _stepway.name);
        await _tapSave(tester);

        expect(saved.chamadas, 1);
        expect(saved.vehicle!.modelName, _stepway.name);
        expect(saved.vehicle!.imageUrl, isNull);
      },
    );

    testWidgets('trocar o modelo mantém a foto do dono', (tester) async {
      final saved = _Gravacao();
      await _pumpForImage(
        tester,
        vehicle: _sandero(photoBase64: _photo),
        hasImage: true,
        saver: saved.call,
      );

      await _pickModel(tester, _stepway.name);
      await _tapSave(tester);

      expect(saved.vehicle!.photoBase64, _photo);
      expect(saved.vehicle!.imageUrl, isNull);
    });

    testWidgets('salvar com a sugestão sem resposta pergunta, e "Sim" grava', (
      tester,
    ) async {
      // O caso do Stepway: o render aparecia no topo, ele salvava sem tocar em
      // "Sim", e a imagem era descartada calada.
      final saved = _Gravacao();
      await _pumpForImage(
        tester,
        vehicle: _sandero(),
        hasImage: true,
        saver: saved.call,
      );

      await _pickModel(tester, _stepway.name);
      await tester.tap(find.byKey(const Key('vehicle-save')));
      await tester.pumpAndSettle();

      expect(saved.chamadas, 0);
      await tester.tap(find.byKey(const Key('vehicle-image-save-confirm')));
      await _settleToast(tester);

      expect(saved.chamadas, 1);
      expect(saved.vehicle!.imageUrl, _stepwayUrl);
    });

    testWidgets('na pergunta ao salvar, "Salvar sem imagem" salva sem ela', (
      tester,
    ) async {
      final saved = _Gravacao();
      await _pumpForImage(
        tester,
        vehicle: _sandero(),
        hasImage: true,
        saver: saved.call,
      );

      await _pickModel(tester, _stepway.name);
      await tester.tap(find.byKey(const Key('vehicle-save')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('vehicle-image-save-skip')));
      await _settleToast(tester);

      expect(saved.chamadas, 1);
      expect(saved.vehicle!.imageUrl, isNull);
    });

    testWidgets('fechar a pergunta ao salvar não salva', (tester) async {
      final saved = _Gravacao();
      await _pumpForImage(
        tester,
        vehicle: _sandero(),
        hasImage: true,
        saver: saved.call,
      );

      await _pickModel(tester, _stepway.name);
      await tester.tap(find.byKey(const Key('vehicle-save')));
      await tester.pumpAndSettle();
      // Tocar fora do diálogo.
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      expect(saved.chamadas, 0);
      expect(find.byKey(const Key('vehicle-save')), findsOneWidget);
    });

    testWidgets('"Sim" no topo grava sem perguntar de novo', (tester) async {
      final saved = _Gravacao();
      await _pumpForImage(
        tester,
        vehicle: _sandero(),
        hasImage: true,
        saver: saved.call,
      );

      await _pickModel(tester, _stepway.name);
      await tester.tap(find.byKey(const Key('vehicle-image-confirm')));
      await tester.pumpAndSettle();
      await _tapSave(tester);

      expect(find.byKey(const Key('vehicle-image-save-confirm')), findsNothing);
      expect(saved.chamadas, 1);
      expect(saved.vehicle!.imageUrl, _stepwayUrl);
    });
  });
}

const _stepway = FipeItem(code: '9001', name: 'STEPWAY Zen Flex 1.6 16V Mec.');

final _sanderoUrl = carImageUrl(
  type: VehicleType.carro,
  brandName: 'Renault',
  modelName: 'SANDERO STEPWAY Zen Flex 1.6 16V 5p',
)!;

final _stepwayUrl = carImageUrl(
  type: VehicleType.carro,
  brandName: 'Renault',
  modelName: _stepway.name,
)!;

/// Uma foto qualquer em base64: só o texto importa, ninguém a desenha.
const _photo = 'iVBORw0KGgo=';

Vehicle _sandero({String? imageUrl, String? photoBase64}) => Vehicle(
  id: 'v1',
  type: VehicleType.carro,
  brandCode: '48',
  brandName: 'Renault',
  modelCode: '1',
  modelName: 'SANDERO STEPWAY Zen Flex 1.6 16V 5p',
  fuel: FuelType.flex,
  fuelPrice: 6.0,
  consumption: 11.0,
  imageUrl: imageUrl,
  photoBase64: photoBase64,
  parts: Vehicle.defaultParts(VehicleType.carro),
  createdAt: '2026-01-01T00:00:00.000',
);

/// Captura o que o formulário manda gravar, sem tocar no Firestore.
class _Gravacao {
  Vehicle? vehicle;
  int chamadas = 0;

  Future<void> call(String uid, Vehicle saved) async {
    chamadas++;
    vehicle = saved;
  }
}

/// O formulário com a FIPE, a CDN e o Firestore trocados: a lista de modelos
/// tem só o Stepway, e a CDN responde [hasImage].
Future<void> _pumpForImage(
  WidgetTester tester, {
  required Vehicle vehicle,
  required bool? hasImage,
  required Future<void> Function(String uid, Vehicle vehicle) saver,
}) async {
  tester.view.physicalSize = const Size(1200, 3200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      home: AddVehicle(
        uid: 'u1',
        vehicle: vehicle,
        modelsLoader: (_, _) async => [_stepway],
        imageChecker: (_) async => hasImage,
        saver: saver,
      ),
      // O salvamento passa por `EasyLoading.show`, cujo overlay este builder
      // instala — como em `main.dart`.
      builder: EasyLoading.init(),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _pickModel(WidgetTester tester, String name) async {
  await tester.tap(find.byKey(const Key('vehicle-model')));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(ListTile, name));
  await tester.pumpAndSettle();
}

Future<void> _tapSave(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('vehicle-save')));
  await _settleToast(tester);
}

/// O toast de sucesso some sozinho; sem isto o timer dele fica pendente.
Future<void> _settleToast(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.pump(const Duration(seconds: 10));
}
