import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_easyloading/flutter_easyloading.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/expenseRules.dart';
import 'package:iter/model/maintenance.dart';
import 'package:iter/model/vehicle.dart';
import 'package:iter/screens/addMaintenance.dart';
import 'package:iter/widget/formParts.dart';

import '../support/fakeUsageSink.dart';

Vehicle _fit({List<MaintenancePart>? parts}) {
  return Vehicle(
    id: 'v1',
    type: VehicleType.carro,
    brandCode: '25',
    brandName: 'Honda',
    modelCode: '1',
    modelName: 'Fit EXL 1.5',
    nickname: 'Fit',
    fuel: FuelType.flex,
    fuelPrice: 7,
    consumption: 10,
    parts: parts ?? Vehicle.defaultParts(VehicleType.carro),
    createdAt: '2026-01-01T00:00:00.000',
  );
}

/// Um elétrico novo: sem o Óleo (`Vehicle.defaultParts`).
Vehicle _dolphin() {
  return Vehicle(
    id: 'v2',
    type: VehicleType.carro,
    brandCode: '238',
    brandName: 'BYD',
    modelCode: '2',
    modelName: 'Dolphin Mini GL',
    nickname: 'Dolphin',
    fuel: FuelType.eletrico,
    fuelPrice: 1,
    consumption: 7,
    parts: Vehicle.defaultParts(VehicleType.carro, fuel: FuelType.eletrico),
    createdAt: '2026-01-01T00:00:00.000',
  );
}

DateTime _today() {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
}

String _ddMMyyyy(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/'
    '${d.month.toString().padLeft(2, '0')}/${d.year}';

Finder _inDetails(Finder finder) => find.descendant(
  of: find.byKey(const Key('maintenance-details')),
  matching: finder,
);

/// Gira a roleta da Data até [day] e a fecha tocando fora dela.
Future<void> _pickDay(WidgetTester tester, DateTime day) async {
  await tester.tap(find.byKey(const Key('maintenance-date')));
  await tester.pumpAndSettle();
  tester
      .widget<CupertinoDatePicker>(find.byType(CupertinoDatePicker))
      .onDateTimeChanged(day);
  await tester.tapAt(const Offset(10, 10));
  await tester.pumpAndSettle();
}

bool _invoice(WidgetTester tester) => tester
    .widget<Switch>(
      find.descendant(
        of: find.byKey(const Key('maintenance-invoice')),
        matching: find.byType(Switch),
      ),
    )
    .value;

Finder _inHead(Finder finder) =>
    find.descendant(of: find.byKey(const Key('form-head')), matching: finder);

String? _note(WidgetTester tester) {
  final finder = find.byKey(const Key('maintenance-offer-note'));
  if (finder.evaluate().isEmpty) return null;
  return tester.widget<Text>(finder).data;
}

/// Salva, e recusa a oferta de preço quando ela aparece: a oferta tem os
/// testes dela, e aqui o que interessa é o que foi gravado.
Future<void> _save(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const Key('maintenance-save')));
  await tester.tap(find.byKey(const Key('maintenance-save')));
  await tester.pumpAndSettle();
  if (find.text('Agora não').evaluate().isNotEmpty) {
    await tester.tap(find.text('Agora não'));
    await tester.pumpAndSettle();
  }
  await tester.pump(const Duration(seconds: 10));
}

Future<void> _chooseItem(WidgetTester tester, MaintenanceItem item) async {
  await tester.tap(find.byKey(const Key('maintenance-item')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key('maintenance-item-${item.name}')));
  await tester.pumpAndSettle();
}

/// [width] em pontos lógicos. 360 é a largura de Android barato — foi numa
/// tela assim que o formulário de rota estourou.
Future<void> _pump(
  WidgetTester tester, {
  List<Vehicle>? vehicles,
  Vehicle? active,
  double width = 411,
  Maintenance? maintenance,
  Future<void> Function(String uid, Maintenance maintenance)? saver,
}) async {
  tester.view.physicalSize = Size(width, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      home: AddMaintenance(
        uid: 'u1',
        vehiclesLoader: () async => (
          all: vehicles ?? const <Vehicle>[],
          active: active,
        ),
        maintenance: maintenance,
        saver: saver,
      ),
      // O caminho de salvamento passa por `EasyLoading.show`, e o overlay dele
      // é instalado por este builder — como em `main.dart`.
      builder: EasyLoading.init(),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('o formulário', () {
    testWidgets('tem os campos que o usuário pediu', (tester) async {
      await _pump(tester);

      expect(find.byKey(const Key('maintenance-item')), findsOneWidget);
      expect(find.byKey(const Key('maintenance-action')), findsOneWidget);
      expect(find.byKey(const Key('maintenance-value')), findsOneWidget);
      expect(find.byKey(const Key('maintenance-workshop')), findsOneWidget);
      expect(find.byKey(const Key('maintenance-description')), findsOneWidget);
      expect(find.byKey(const Key('maintenance-odometer')), findsOneWidget);
    });

    // Testes separados: `pumpWidget` duas vezes no mesmo teste reaproveita o
    // `State` — o `initState` não roda de novo, e o segundo carregador seria
    // ignorado em silêncio.
    testWidgets('sem veículo cadastrado, não mostra a linha do veículo', (
      tester,
    ) async {
      await _pump(tester);

      expect(find.byType(FormVehicleRow), findsNothing);
    });

    testWidgets('com um veículo, mostra qual, sem nada para trocar', (
      tester,
    ) async {
      final fit = _fit();
      await _pump(tester, vehicles: [fit], active: fit);

      expect(_inHead(find.text('Fit')), findsOneWidget);
      expect(find.byKey(const Key('maintenance-vehicle')), findsNothing);
    });

    testWidgets('com dois, "Trocar" escolhe o veículo da manutenção', (
      tester,
    ) async {
      final fit = _fit();
      Maintenance? saved;
      await _pump(
        tester,
        vehicles: [fit, _dolphin()],
        active: fit,
        saver: (_, item) async => saved = item,
      );

      await tester.tap(find.byKey(const Key('maintenance-vehicle')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('maintenance-vehicle-v2')));
      await tester.pumpAndSettle();
      expect(_inHead(find.text('Dolphin')), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('maintenance-value')),
        '24000',
      );
      await _save(tester);

      expect(saved!.vehicleId, 'v2');
    });

    testWidgets('valor vazio bloqueia o salvamento', (tester) async {
      await _pump(tester);

      await tester.tap(find.byKey(const Key('maintenance-save')));
      await tester.pump();

      expect(find.text('Informe o valor'), findsOneWidget);
    });

    testWidgets('oficina e descrição são opcionais', (tester) async {
      await _pump(tester);

      await tester.enterText(
        find.byKey(const Key('maintenance-value')),
        '240000',
      );
      await tester.tap(find.byKey(const Key('maintenance-save')));
      await tester.pump();

      expect(find.text('Informe o valor'), findsNothing);
    });
  });

  group('a cabeça azul', () {
    testWidgets('veículo, item, trilho e valor moram nela', (tester) async {
      final fit = _fit();
      await _pump(tester, vehicles: [fit], active: fit);

      expect(_inHead(find.byType(FormVehicleRow)), findsOneWidget);
      expect(
        _inHead(find.byKey(const Key('maintenance-item'))),
        findsOneWidget,
      );
      expect(
        _inHead(find.byKey(const Key('maintenance-action'))),
        findsOneWidget,
      );
      expect(
        _inHead(find.byKey(const Key('maintenance-value'))),
        findsOneWidget,
      );
    });

    // O que se escolhe antes de quanto custou: o valor de um Reparo e o de
    // uma Substituição não dizem a mesma coisa.
    testWidgets('na ordem: item, trilho, valor', (tester) async {
      await _pump(tester);

      final item = tester.getRect(find.byKey(const Key('maintenance-item')));
      final action = tester.getRect(
        find.byKey(const Key('maintenance-action')),
      );
      final value = tester.getRect(find.byKey(const Key('maintenance-value')));

      expect(action.top, greaterThanOrEqualTo(item.bottom));
      expect(value.top, greaterThanOrEqualTo(action.bottom));
    });

    // O vermelho do Material sobre o azul tem contraste perto de 1:1.
    testWidgets('o erro do valor sai no aviso da cabeça', (tester) async {
      await _pump(tester);

      await tester.tap(find.byKey(const Key('maintenance-save')));
      await tester.pump();

      expect(
        find.ancestor(
          of: find.text('Informe o valor'),
          matching: find.byType(FormHeadError),
        ),
        findsOneWidget,
      );
    });
  });

  group('o toggle Reparo | Substituição', () {
    testWidgets('mostra as duas opções', (tester) async {
      await _pump(tester);

      expect(find.text('Reparo'), findsOneWidget);
      expect(find.text('Substituição'), findsOneWidget);
    });

    testWidgets('começa em Substituição, que é o caso comum', (tester) async {
      Maintenance? saved;
      await _pump(tester, saver: (_, item) async => saved = item);

      await tester.enterText(
        find.byKey(const Key('maintenance-value')),
        '24000',
      );
      await _save(tester);

      expect(saved!.action, MaintenanceAction.substituicao);
    });

    testWidgets('dá para trocar para Reparo', (tester) async {
      Maintenance? saved;
      await _pump(tester, saver: (_, item) async => saved = item);

      await tester.tap(find.byKey(const Key('maintenance-action-reparo')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('maintenance-value')),
        '8000',
      );
      await _save(tester);

      expect(saved!.action, MaintenanceAction.reparo);
    });
  });

  group('cabe em tela estreita', () {
    // Estes três só provam que nada **estourou**. A primeira versão do
    // formulário passava neles e mesmo assim o rótulo "Substituição" quebrava
    // linha no iPhone — quebra não é overflow, não vira exceção e o teste fica
    // verde. Por isso existe o grupo seguinte.
    testWidgets('em 360 px nada estoura', (tester) async {
      await _pump(tester, width: 360);
      expect(tester.takeException(), isNull);
    });

    testWidgets('em 320 px — o menor Android em uso — também não', (
      tester,
    ) async {
      await _pump(tester, width: 320);
      expect(tester.takeException(), isNull);
    });

    testWidgets('com a linha do veículo montada também cabe', (tester) async {
      final fit = _fit();
      await _pump(tester, vehicles: [fit, _dolphin()], active: fit, width: 320);
      expect(tester.takeException(), isNull);
    });
  });

  group('o toggle recebe a linha inteira', () {
    // **O que estes testes NÃO conseguem provar:** que "Substituição" cabe sem
    // quebrar linha. A fonte padrão do `flutter_test` é quadrada — 14,25 px por
    // caractere em `fontSize: 14`, medido — enquanto uma fonte real gasta uns
    // 7. "Substituição" mede 171 px no teste e ~85 no aparelho. Testar "cabe?"
    // aqui reprovaria layouts que funcionam e me faria desenhar para uma fonte
    // que não existe.
    //
    // O que dá para provar é a **causa** do defeito: o toggle dividia a linha
    // com o campo Valor e ficava com pouco mais de um terço da largura. Agora
    // recebe a largura toda de dentro da cabeça azul. Se alguém voltar a
    // colocar algo ao lado dele, estes testes quebram.
    Future<void> ocupaTudo(WidgetTester tester, double width) async {
      await _pump(tester, width: width);

      const padding = 32.0; // 16 de cada lado, de dentro da cabeça
      final head = tester.getSize(find.byKey(const Key('form-head'))).width;
      final toggle = tester
          .getSize(find.byKey(const Key('maintenance-action')))
          .width;

      expect(toggle, closeTo(head - padding, 1));
    }

    testWidgets('em 411 px (o iPhone do usuário)', (tester) async {
      await ocupaTudo(tester, 411);
    });

    testWidgets('em 360 px', (tester) async {
      await ocupaTudo(tester, 360);
    });

    testWidgets('em 320 px — o menor Android em uso', (tester) async {
      await ocupaTudo(tester, 320);
    });
  });

  group('a lista de itens', () {
    testWidgets('começa em Pneu', (tester) async {
      await _pump(tester);

      expect(_inHead(find.text('Pneu')), findsOneWidget);
    });

    testWidgets('a folha tem os treze itens, com o atual marcado', (
      tester,
    ) async {
      await _pump(tester);

      await tester.tap(find.byKey(const Key('maintenance-item')));
      await tester.pumpAndSettle();

      expect(find.text('O que passou pela manutenção?'), findsOneWidget);
      for (final item in MaintenanceItem.values) {
        expect(
          find.byKey(Key('maintenance-item-${item.name}')),
          findsOneWidget,
          reason: item.label,
        );
      }
      expect(
        tester
            .widget<ListTile>(find.byKey(const Key('maintenance-item-pneu')))
            .selected,
        isTrue,
      );
    });

    testWidgets('escolher na folha troca o item, e é ele que se grava', (
      tester,
    ) async {
      Maintenance? saved;
      await _pump(tester, saver: (_, item) async => saved = item);

      await _chooseItem(tester, MaintenanceItem.funilaria);
      expect(_inHead(find.text('Funilaria')), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('maintenance-value')),
        '35000',
      );
      await _save(tester);

      expect(saved!.item, MaintenanceItem.funilaria);
    });

    testWidgets('a folha diz quais itens têm peça no cadastro do veículo', (
      tester,
    ) async {
      final fit = _fit();
      await _pump(tester, vehicles: [fit], active: fit);

      await tester.tap(find.byKey(const Key('maintenance-item')));
      await tester.pumpAndSettle();

      Finder line(String key, String text) =>
          find.descendant(of: find.byKey(Key(key)), matching: find.text(text));
      expect(
        line('maintenance-item-pneu', 'Peça "Pneu" do cadastro'),
        findsOneWidget,
      );
      expect(
        line('maintenance-item-oleoMotor', 'Peça "Óleo" do cadastro'),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance-item-funilaria')),
          matching: find.textContaining('do cadastro'),
        ),
        findsNothing,
      );
    });

    // A conta é com o veículo, e não só com o item.
    testWidgets('num elétrico sem Óleo, o "Óleo do motor" não promete peça', (
      tester,
    ) async {
      final dolphin = _dolphin();
      await _pump(tester, vehicles: [dolphin], active: dolphin);

      await tester.tap(find.byKey(const Key('maintenance-item')));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance-item-oleoMotor')),
          matching: find.textContaining('do cadastro'),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance-item-pneu')),
          matching: find.text('Peça "Pneu" do cadastro'),
        ),
        findsOneWidget,
      );
    });
  });

  group('o aviso do que a Substituição faz', () {
    testWidgets('Pneu num carro: pode atualizar o preço da peça', (
      tester,
    ) async {
      final fit = _fit();
      await _pump(tester, vehicles: [fit], active: fit);

      expect(
        _note(tester),
        'Substituição pode atualizar o preço da peça "Pneu" no cadastro do '
        'Fit.',
      );
      expect(
        _inHead(find.byKey(const Key('maintenance-offer-note'))),
        findsOneWidget,
      );
    });

    testWidgets('em Reparo, diz que o cadastro não muda', (tester) async {
      final fit = _fit();
      await _pump(tester, vehicles: [fit], active: fit);

      await tester.tap(find.byKey(const Key('maintenance-action-reparo')));
      await tester.pumpAndSettle();

      expect(_note(tester), 'Conserto não muda o preço da peça no cadastro.');
    });

    testWidgets('Funilaria não é peça do cadastro: sem aviso', (tester) async {
      final fit = _fit();
      await _pump(tester, vehicles: [fit], active: fit);

      await _chooseItem(tester, MaintenanceItem.funilaria);

      expect(_note(tester), isNull);
    });

    testWidgets('sem veículo, sem aviso', (tester) async {
      await _pump(tester);

      expect(_note(tester), isNull);
    });

    // A Bateria pega o nome da peça, entre aspas: "o preço do Bateria" não é
    // português.
    testWidgets('a peça vem com o nome do cadastro, entre aspas', (
      tester,
    ) async {
      final fit = _fit();
      await _pump(tester, vehicles: [fit], active: fit);

      await _chooseItem(tester, MaintenanceItem.pastilhaFreio);

      expect(_note(tester), contains('da peça "Freio"'));
    });

    testWidgets('trocar para um elétrico com "Óleo do motor" apaga o aviso', (
      tester,
    ) async {
      final fit = _fit();
      await _pump(tester, vehicles: [fit, _dolphin()], active: fit);

      await _chooseItem(tester, MaintenanceItem.oleoMotor);
      expect(_note(tester), contains('da peça "Óleo"'));

      await tester.tap(find.byKey(const Key('maintenance-vehicle')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('maintenance-vehicle-v2')));
      await tester.pumpAndSettle();

      expect(_note(tester), isNull);
    });
  });

  group('o cartão', () {
    testWidgets('Data, Oficina, Descrição e KM moram nele', (tester) async {
      await _pump(tester);

      for (final key in [
        'maintenance-date',
        'maintenance-workshop',
        'maintenance-description',
        'maintenance-odometer',
      ]) {
        expect(_inDetails(find.byKey(Key(key))), findsOneWidget, reason: key);
      }
    });

    // Nada no app lê o KM: não há lembrete, e o formulário não o promete.
    testWidgets('nenhum texto promete o lembrete da próxima troca', (
      tester,
    ) async {
      await _pump(tester);

      expect(find.textContaining('lembrete'), findsNothing);
    });

    testWidgets('o botão é o do abastecimento', (tester) async {
      await _pump(tester);

      expect(
        find.ancestor(
          of: find.text('REGISTRAR MANUTENÇÃO'),
          matching: find.byType(FormPrimaryButton),
        ),
        findsOneWidget,
      );
      expect(find.byType(FilledButton), findsNothing);
    });

    testWidgets('oficina, descrição e KM vão para o que se grava', (
      tester,
    ) async {
      Maintenance? saved;
      await _pump(tester, saver: (_, item) async => saved = item);

      await tester.enterText(
        find.byKey(const Key('maintenance-value')),
        '8000',
      );
      await tester.enterText(
        find.byKey(const Key('maintenance-workshop')),
        'Borracharia do Zé ',
      );
      await tester.enterText(
        find.byKey(const Key('maintenance-description')),
        'Furo no pneu dianteiro',
      );
      await tester.enterText(
        find.byKey(const Key('maintenance-odometer')),
        '128.800',
      );
      await _save(tester);

      expect(saved!.workshop, 'Borracharia do Zé');
      expect(saved!.description, 'Furo no pneu dianteiro');
      expect(saved!.odometer, 128800);
    });

    testWidgets('a descrição cresce até três linhas', (tester) async {
      await _pump(tester);

      final field = tester.widget<TextField>(
        find.descendant(
          of: find.byKey(const Key('maintenance-description')),
          matching: find.byType(TextField),
        ),
      );
      expect(field.minLines, 1);
      expect(field.maxLines, 3);
    });
  });

  group('a data — quem registra depois', () {
    testWidgets('começa em hoje', (tester) async {
      await _pump(tester);

      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance-date')),
          matching: find.text('${_ddMMyyyy(_today())} · hoje'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('o seletor não deixa escolher o futuro', (tester) async {
      await _pump(tester);

      await tester.tap(find.byKey(const Key('maintenance-date')));
      await tester.pumpAndSettle();

      final max = tester
          .widget<CupertinoDatePicker>(find.byType(CupertinoDatePicker))
          .maximumDate!;
      expect(DateTime(max.year, max.month, max.day), _today());
    });

    testWidgets('salva hoje, grava o instante do registro', (tester) async {
      final uso = await fakeTelemetry(tester);
      Maintenance? saved;
      await _pump(tester, saver: (_, item) async => saved = item);

      final antes = DateTime.now();
      await tester.enterText(
        find.byKey(const Key('maintenance-value')),
        '8000',
      );
      await _save(tester);

      final date = DateTime.parse(saved!.date);
      expect(
        date.isBefore(antes.subtract(const Duration(minutes: 1))),
        isFalse,
      );
      expect(uso.events.single.$1, 'manutencao_salva');
      expect(uso.events.single.$2, {'modo': 'criar', 'tipo': 'substituicao'});
    });

    // A troca de pneu da semana passada é da semana passada no cartão de
    // gastos — e, se foi no dia 30, do mês passado.
    testWidgets('escolhido outro dia, grava esse dia ao meio-dia', (
      tester,
    ) async {
      Maintenance? saved;
      await _pump(tester, saver: (_, item) async => saved = item);

      final semanaPassada = DateTime(
        _today().year,
        _today().month,
        _today().day - 7,
      );
      await _pickDay(tester, semanaPassada);

      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance-date')),
          matching: find.text(_ddMMyyyy(semanaPassada)),
        ),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const Key('maintenance-value')),
        '8000',
      );
      await _save(tester);

      expect(
        saved!.date,
        DateTime(
          semanaPassada.year,
          semanaPassada.month,
          semanaPassada.day,
          12,
        ).toIso8601String(),
      );
      // `createdAt` é quando foi registrado: a diferença entre os dois é o
      // que diz "registrado depois".
      expect(
        DateTime.parse(saved!.createdAt).isAfter(DateTime.parse(saved!.date)),
        isTrue,
      );
    });
  });

  // Ver docs/specs/relatorio-mei.md.
  group('a nota do gasto', () {
    testWidgets('mora no cartão, e nasce desligada', (tester) async {
      Maintenance? saved;
      await _pump(tester, saver: (_, item) async => saved = item);

      expect(_inDetails(find.text('Tenho a nota')), findsOneWidget);
      expect(_invoice(tester), isFalse);

      await tester.enterText(
        find.byKey(const Key('maintenance-value')),
        '24000',
      );
      await _save(tester);
      expect(saved!.hasInvoice, isFalse);
    });

    testWidgets('ligada, grava ligada', (tester) async {
      Maintenance? saved;
      await _pump(tester, saver: (_, item) async => saved = item);

      await tester.tap(find.text('Tenho a nota'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('maintenance-value')),
        '24000',
      );
      await _save(tester);

      expect(saved!.hasInvoice, isTrue);
    });

    testWidgets('a edição reabre marcada e mantém a marca', (tester) async {
      Maintenance? saved;
      await _pump(
        tester,
        maintenance: const Maintenance(
          id: 'man-2',
          value: 80,
          hasInvoice: true,
          date: '2026-08-06T09:15:00.000',
          createdAt: '2026-08-06T09:15:00.000',
        ),
        saver: (_, item) async => saved = item,
      );
      expect(_invoice(tester), isTrue);

      await _save(tester);
      expect(saved!.hasInvoice, isTrue);
    });
  });

  group('withPartPrice — o que a confirmação grava', () {
    test('troca só o preço da peça certa', () {
      final atualizado = withPartPrice(_fit(), MaintenanceItem.pneu, 600);
      final pneu = atualizado.parts.firstWhere((p) => p.name == 'Pneu');
      final oleo = atualizado.parts.firstWhere((p) => p.name == 'Óleo');

      expect(pneu.price, 600);
      expect(oleo.price, 200); // intocado
    });

    test('vida útil e quantidade não mudam', () {
      // A manutenção sabe quanto custou, não quanto vai durar.
      final pneu = withPartPrice(_fit(), MaintenanceItem.pneu, 600)
          .parts
          .firstWhere((p) => p.name == 'Pneu');

      expect(pneu.lifeKm, 50000);
      expect(pneu.quantity, 4);
    });

    test('sem peça correspondente devolve o mesmo veículo', () {
      final original = _fit();
      final resultado = withPartPrice(original, MaintenanceItem.funilaria, 600);

      expect(identical(resultado, original), isTrue);
    });

    test('preço zero ou negativo não grava nada', () {
      final original = _fit();

      expect(identical(withPartPrice(original, MaintenanceItem.pneu, 0), original), isTrue);
      expect(identical(withPartPrice(original, MaintenanceItem.pneu, -1), original), isTrue);
    });
  });

  group('editar', () {
    const gravada = Maintenance(
      id: 'man-1',
      vehicleId: 'v1',
      item: MaintenanceItem.pneu,
      action: MaintenanceAction.reparo,
      value: 80,
      workshop: 'Borracharia do Zé',
      odometer: 128800,
      date: '2026-08-06T09:15:00.000',
      createdAt: '2026-08-06T09:15:00.000',
    );

    String field(WidgetTester tester, String key) => tester
        .widget<TextFormField>(find.byKey(Key(key)))
        .controller!
        .text;

    testWidgets('reabre com os campos como estavam', (tester) async {
      await _pump(tester, maintenance: gravada);

      expect(find.text('Editar manutenção'), findsOneWidget);
      expect(find.text('SALVAR ALTERAÇÕES'), findsOneWidget);
      expect(field(tester, 'maintenance-value'), contains('80,00'));
      expect(field(tester, 'maintenance-workshop'), 'Borracharia do Zé');
      expect(field(tester, 'maintenance-odometer'), '128.800');
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance-date')),
          matching: find.text('06/08/2026'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('a roleta abre no dia da manutenção', (tester) async {
      await _pump(tester, maintenance: gravada);

      await tester.tap(find.byKey(const Key('maintenance-date')));
      await tester.pumpAndSettle();

      final initial = tester
          .widget<CupertinoDatePicker>(find.byType(CupertinoDatePicker))
          .initialDateTime;
      expect(
        DateTime(initial.year, initial.month, initial.day),
        DateTime(2026, 8, 6),
      );
    });

    testWidgets('salva com o mesmo id e a mesma data', (tester) async {
      // Sem mudar o dia, a data gravada fica, hora incluída: salvar com a de
      // agora moveria a troca de agosto para hoje, e com meio-dia trocaria
      // "às 09:15" por uma hora que ninguém escolheu.
      Maintenance? saved;
      await _pump(
        tester,
        maintenance: gravada,
        saver: (_, item) async => saved = item,
      );

      await tester.enterText(
        find.byKey(const Key('maintenance-value')),
        '9500',
      );
      await tester.ensureVisible(find.byKey(const Key('maintenance-save')));
      await tester.tap(find.byKey(const Key('maintenance-save')));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 10));

      expect(saved!.id, 'man-1');
      expect(saved!.value, 95);
      expect(saved!.date, '2026-08-06T09:15:00.000');
      expect(saved!.createdAt, '2026-08-06T09:15:00.000');
      expect(saved!.workshop, 'Borracharia do Zé');
    });

    testWidgets('mudando o dia, grava o dia novo ao meio-dia', (tester) async {
      Maintenance? saved;
      await _pump(
        tester,
        maintenance: gravada,
        saver: (_, item) async => saved = item,
      );

      await _pickDay(tester, DateTime(2026, 8, 4));
      await _save(tester);

      expect(saved!.id, 'man-1');
      expect(saved!.date, DateTime(2026, 8, 4, 12).toIso8601String());
      expect(saved!.createdAt, '2026-08-06T09:15:00.000');
    });
  });
}
