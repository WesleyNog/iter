import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_easyloading/flutter_easyloading.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/expenseRules.dart';
import 'package:iter/model/supply.dart';
import 'package:iter/model/vehicle.dart';
import 'package:iter/screens/addSupply.dart';
import 'package:iter/screens/stationsScreen.dart';
import 'package:iter/services/location.dart';
import 'package:iter/services/overpass.dart';

import '../support/fakeUsageSink.dart';

Vehicle _vehicle({
  String id = 'v1',
  FuelType fuel = FuelType.flex,
  double? fuelPrice = 7.0,
  String? nickname = 'Fit',
}) {
  return Vehicle(
    id: id,
    type: VehicleType.carro,
    brandCode: '25',
    brandName: 'Honda',
    modelCode: '1',
    modelName: 'Fit EXL 1.5',
    nickname: nickname,
    fuel: fuel,
    fuelPrice: fuelPrice,
    consumption: 10,
    createdAt: '2026-01-01T00:00:00.000',
  );
}

const _station = FuelStation(
  id: 'way-1',
  name: 'Posto Apiguana',
  lat: -3.73,
  lng: -38.52,
);

/// Monta a tela sem Firestore, sem GPS e sem rede.
Future<void> _pump(
  WidgetTester tester, {
  List<Vehicle>? vehicles,
  Vehicle? active,
  List<NearbyStation>? stations,
  LocationFailure? failure,
  Future<void> Function(String uid, Supply supply)? saver,
  Future<StationChoice?> Function(BuildContext, StationChoice?)? stationPicker,
  Supply? supply,
  Future<void> Function(String uid, Supply supply)? updater,
  Future<List<Supply>> Function()? suppliesLoader,
}) async {
  tester.view.physicalSize = const Size(1200, 3000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      home: AddSupply(
        uid: 'u1',
        vehiclesLoader: () async => (
          all: vehicles ?? const <Vehicle>[],
          active: active,
        ),
        stationsLoader: () async => (
          stations: stations,
          lat: stations == null ? null : -3.73,
          lng: stations == null ? null : -38.52,
          failure: failure,
          staleFrom: null,
        ),
        saver: saver,
        stationPicker: stationPicker,
        supply: supply,
        updater: updater,
        suppliesLoader: suppliesLoader,
      ),
      // O caminho de salvamento passa por `EasyLoading.show`, e o overlay dele
      // é instalado por este builder — como em `main.dart`.
      builder: EasyLoading.init(),
    ),
  );
  await tester.pumpAndSettle();
}

/// Captura o que o formulário manda gravar, sem tocar no Firestore.
class _Gravacao {
  Supply? supply;
  int chamadas = 0;

  Future<void> call(String uid, Supply saved) async {
    chamadas++;
    supply = saved;
  }
}

/// Preenche o valor e salva, esperando o aviso de sucesso sair da tela.
Future<void> _save(WidgetTester tester) async {
  await tester.enterText(find.byKey(const Key('supply-value')), '25000');
  await tester.tap(find.byKey(const Key('supply-save')));
  await tester.pumpAndSettle();
  // O toast de sucesso some sozinho; sem isto o timer dele fica pendente.
  await tester.pump(const Duration(seconds: 10));
}

DateTime _today() {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
}

String _ddMMyyyy(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

/// O preço como o motorista o lê: o número e a unidade, que na cabeça azul
/// são dois tamanhos de um mesmo `Text.rich`.
String _price(WidgetTester tester) => tester
    .widget<Text>(find.byKey(const Key('supply-price')))
    .textSpan!
    .toPlainText();

/// Se "Tenho a nota" está ligado; `null` quando a linha não está na tela.
bool? _invoice(WidgetTester tester) {
  final toggle = find.descendant(
    of: find.byKey(const Key('supply-invoice')),
    matching: find.byType(Switch),
  );
  return toggle.evaluate().isEmpty
      ? null
      : tester.widget<Switch>(toggle).value;
}

Finder _inHead(Finder finder) =>
    find.descendant(of: find.byKey(const Key('form-head')), matching: finder);

void main() {
  group('preço do litro — o número que ele confere com a bomba', () {
    testWidgets('reage a valor e litros ao digitar', (tester) async {
      await _pump(tester);

      await tester.enterText(find.byKey(const Key('supply-value')), '25000');
      await tester.enterText(find.byKey(const Key('supply-liters')), '39,75');
      await tester.pump();

      // R$ 250,00 ÷ 39,75 L
      expect(_price(tester), 'R\$ 6,2893/L');
    });

    testWidgets('sem litros mostra — e não zero', (tester) async {
      await _pump(tester);

      await tester.enterText(find.byKey(const Key('supply-value')), '25000');
      await tester.pump();

      expect(_price(tester), '—');
    });

    testWidgets('litros zero não vira divisão por zero', (tester) async {
      await _pump(tester);

      await tester.enterText(find.byKey(const Key('supply-value')), '25000');
      await tester.enterText(find.byKey(const Key('supply-liters')), '0');
      await tester.pump();

      expect(_price(tester), '—');
    });

    testWidgets('litros com ponto é lido como decimal', (tester) async {
      // O teclado do celular oferece ponto. "39.75 L" é 39,75 litros — tratar
      // como milhar daria 3975 L e um preço de seis centavos.
      await _pump(tester);

      await tester.enterText(find.byKey(const Key('supply-value')), '25000');
      await tester.enterText(find.byKey(const Key('supply-liters')), '39.75');
      await tester.pump();

      expect(_price(tester), 'R\$ 6,2893/L');
    });

    testWidgets('o campo do preço não é digitável', (tester) async {
      // É o ponto do requisito: quem calcula é o app, para ele conferir com o
      // painel. Campo digitável convidaria a corrigir o resultado em vez de
      // conferir a conta.
      await _pump(tester);

      expect(find.byKey(const Key('supply-price')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('supply-price')),
          matching: find.byType(EditableText),
        ),
        findsNothing,
      );
    });
  });

  group('data — quem registra no dia seguinte', () {
    testWidgets('começa em hoje', (tester) async {
      await _pump(tester);

      expect(
        find.descendant(
          of: find.byKey(const Key('supply-date')),
          matching: find.textContaining(_ddMMyyyy(_today())),
        ),
        findsOneWidget,
      );
    });

    testWidgets('o seletor não deixa escolher o futuro', (tester) async {
      await _pump(tester);

      await tester.tap(find.byKey(const Key('supply-date')));
      await tester.pumpAndSettle();

      final picker = tester.widget<CupertinoDatePicker>(
        find.byType(CupertinoDatePicker),
      );
      final max = picker.maximumDate!;
      expect(DateTime(max.year, max.month, max.day), _today());
    });

    testWidgets('salvo hoje, grava o instante do registro', (tester) async {
      final uso = await fakeTelemetry(tester);
      final gravacao = _Gravacao();
      await _pump(tester, saver: gravacao.call);

      final antes = DateTime.now();
      await _save(tester);
      expect(uso.events.single.$1, 'abastecimento_salvo');
      expect(uso.events.single.$2, {'modo': 'criar', 'tipo': 'combustivel'});

      final date = DateTime.parse(gravacao.supply!.date);
      expect(date.isBefore(antes.subtract(const Duration(minutes: 1))), isFalse);
      expect(gravacao.supply!.createdAt, isNotEmpty);
    });

    testWidgets('escolhido ontem, grava ontem ao meio-dia', (tester) async {
      final gravacao = _Gravacao();
      await _pump(tester, saver: gravacao.call);

      final ontem = _today().subtract(const Duration(days: 1));
      await tester.tap(find.byKey(const Key('supply-date')));
      await tester.pumpAndSettle();
      tester
          .widget<CupertinoDatePicker>(find.byType(CupertinoDatePicker))
          .onDateTimeChanged(ontem);
      // Fecha a roleta tocando fora dela.
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('supply-date')),
          matching: find.textContaining(_ddMMyyyy(ontem)),
        ),
        findsOneWidget,
      );

      await _save(tester);

      final saved = gravacao.supply!;
      expect(
        saved.date,
        DateTime(ontem.year, ontem.month, ontem.day, 12).toIso8601String(),
      );
      // `createdAt` é quando foi registrado — a diferença entre os dois é o
      // que diz "registrado depois".
      expect(DateTime.parse(saved.createdAt).isAfter(DateTime.parse(saved.date)), isTrue);
    });
  });

  group('validação', () {
    testWidgets('valor vazio bloqueia o salvamento', (tester) async {
      await _pump(tester);

      await tester.tap(find.byKey(const Key('supply-save')));
      await tester.pump();

      expect(find.text('Informe o valor'), findsOneWidget);
    });

    testWidgets('litros vazio não bloqueia — é opcional', (tester) async {
      await _pump(tester);

      await tester.enterText(find.byKey(const Key('supply-value')), '25000');
      await tester.tap(find.byKey(const Key('supply-save')));
      await tester.pump();

      expect(find.text('Informe o valor'), findsNothing);
    });
  });

  group('combustível', () {
    testWidgets('veículo flex mostra o seletor', (tester) async {
      final flex = _vehicle(fuel: FuelType.flex);
      await _pump(tester, vehicles: [flex], active: flex);

      expect(find.byKey(const Key('supply-fuel')), findsOneWidget);
    });

    testWidgets('veículo de combustível único não pergunta', (tester) async {
      // Perguntar aqui seria pedir para errar: o carro só aceita um líquido.
      final diesel = _vehicle(fuel: FuelType.diesel);
      await _pump(tester, vehicles: [diesel], active: diesel);

      expect(find.byKey(const Key('supply-fuel')), findsNothing);
    });

    testWidgets('sem veículo nenhum também não pergunta', (tester) async {
      await _pump(tester);

      expect(find.byKey(const Key('supply-fuel')), findsNothing);
      expect(find.byKey(const Key('supply-vehicle')), findsNothing);
    });
  });

  group('posto', () {
    testWidgets('é um campo, e nada vem escolhido', (tester) async {
      // Em casa, o mais próximo é justamente o errado, e seria salvo calado.
      await _pump(tester, stations: [(station: _station, meters: 325)]);

      expect(find.text('Escolher posto'), findsOneWidget);
      expect(find.text('Posto Apiguana'), findsNothing);
    });

    testWidgets('sem permissão, o formulário continua inteiro', (tester) async {
      // O gasto é de quem abasteceu: GPS negado não pode impedir de anotar.
      await _pump(tester, failure: LocationFailure.denied);

      expect(find.byKey(const Key('station-field')), findsOneWidget);
      expect(find.byKey(const Key('supply-value')), findsOneWidget);
      expect(find.byKey(const Key('supply-save')), findsOneWidget);
    });

    testWidgets('tocar abre "Postos da região" com a busca já feita', (
      tester,
    ) async {
      var buscas = 0;
      tester.view.physicalSize = const Size(1200, 3000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: AddSupply(
            uid: 'u1',
            vehiclesLoader: () async => (all: const <Vehicle>[], active: null),
            stationsLoader: () async {
              buscas++;
              return (
                stations: [(station: _station, meters: 325.0)],
                lat: -3.73,
                lng: -38.52,
                failure: null,
                staleFrom: null,
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('station-field')));
      await tester.pumpAndSettle();

      expect(find.byType(StationsScreen), findsOneWidget);
      expect(find.text('Posto Apiguana'), findsOneWidget);
      // A busca começou quando o formulário abriu; a tela não refez.
      expect(buscas, 1);
    });

    testWidgets('o escolhido aparece no campo, sem distância', (tester) async {
      await _pump(
        tester,
        stationPicker: (_, _) async =>
            const StationChoice.picked(_station, nearMe: true),
      );

      await tester.tap(find.byKey(const Key('station-field')));
      await tester.pumpAndSettle();

      expect(find.text('Posto Apiguana'), findsOneWidget);
      expect(find.byKey(const Key('station-distance')), findsNothing);
    });

    testWidgets('voltar sem escolher mantém o que estava', (tester) async {
      var vez = 0;
      await _pump(
        tester,
        stationPicker: (_, _) async => ++vez == 1
            ? const StationChoice.picked(_station, nearMe: true)
            : null,
      );

      await tester.tap(find.byKey(const Key('station-field')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('station-field')));
      await tester.pumpAndSettle();

      expect(find.text('Posto Apiguana'), findsOneWidget);
    });

    testWidgets('perto de mim grava o posto e onde o aparelho estava', (
      tester,
    ) async {
      final gravacao = _Gravacao();
      await _pump(
        tester,
        stations: [(station: _station, meters: 325)],
        saver: gravacao.call,
        stationPicker: (_, _) async =>
            const StationChoice.picked(_station, nearMe: true),
      );

      await tester.tap(find.byKey(const Key('station-field')));
      await tester.pumpAndSettle();
      await _save(tester);

      final saved = gravacao.supply!;
      expect(saved.station!.id, 'way-1');
      expect(saved.lat, -3.73);
      expect(saved.lng, -38.52);
    });

    testWidgets('de outra localização grava o id do OSM e lat/lng nulos', (
      tester,
    ) async {
      // Em casa, o GPS é o endereço de quem registra — não o lugar do
      // abastecimento.
      const maraponga = FuelStation(
        id: 'way-9',
        name: 'Posto Maraponga',
        brand: 'BR',
        suburb: 'Maraponga',
        lat: -3.79,
        lng: -38.56,
      );
      final gravacao = _Gravacao();
      await _pump(
        tester,
        stations: [(station: _station, meters: 325)],
        saver: gravacao.call,
        stationPicker: (_, _) async =>
            const StationChoice.picked(maraponga, nearMe: false),
      );

      await tester.tap(find.byKey(const Key('station-field')));
      await tester.pumpAndSettle();
      await _save(tester);

      final saved = gravacao.supply!;
      // Com o id da fonte, o relato de preço chega em `gastop`.
      expect(saved.station!.id, 'way-9');
      expect(saved.station!.suburb, 'Maraponga');
      expect(saved.lat, isNull);
      expect(saved.lng, isNull);
    });

    testWidgets('nome digitado grava sem id — fica fora de gastop', (
      tester,
    ) async {
      final gravacao = _Gravacao();
      await _pump(
        tester,
        saver: gravacao.call,
        stationPicker: (_, _) async =>
            const StationChoice.typed('Posto do Zé', nearMe: true),
      );

      await tester.tap(find.byKey(const Key('station-field')));
      await tester.pumpAndSettle();
      expect(find.text('Posto do Zé'), findsOneWidget);

      await _save(tester);

      final station = gravacao.supply!.station!;
      expect(station.id, isEmpty);
      expect(station.name, 'Posto do Zé');
    });

    testWidgets('sem escolher posto, salva sem posto', (tester) async {
      final gravacao = _Gravacao();
      await _pump(tester, saver: gravacao.call);

      await _save(tester);

      expect(gravacao.chamadas, 1);
      expect(gravacao.supply!.station, isNull);
    });
  });

  group('shouldOfferPriceUpdate — quando vale perguntar', () {
    Supply supply({
      double value = 250,
      double? liters = 39.75,
      SupplyFuel fuel = SupplyFuel.gasolina,
    }) => Supply(
      id: 's1',
      value: value,
      liters: liters,
      fuel: fuel,
      date: '2026-08-05T21:00:00.000',
      createdAt: '2026-08-05T21:00:00.000',
    );

    test('preço diferente do gravado, oferece', () {
      expect(shouldOfferPriceUpdate(_vehicle(fuelPrice: 7.0), supply()), isTrue);
    });

    test('veículo sem preço, oferece', () {
      expect(
        shouldOfferPriceUpdate(_vehicle(fuelPrice: null), supply()),
        isTrue,
      );
    });

    test('preço praticamente igual não incomoda', () {
      // O preço vem de uma divisão e quase nunca bate na terceira casa; sem a
      // folga, o app perguntaria a cada abastecimento.
      final v = _vehicle(fuelPrice: 6.2893);
      expect(shouldOfferPriceUpdate(v, supply()), isFalse);
    });

    test('sem litros não há preço para oferecer', () {
      expect(
        shouldOfferPriceUpdate(_vehicle(), supply(liters: null)),
        isFalse,
      );
    });

    test('sem veículo não oferece', () {
      expect(shouldOfferPriceUpdate(null, supply()), isFalse);
    });

    test('combustível diferente do que o carro usa não oferece', () {
      // Encher o tanque de diesel de um carro emprestado não pode
      // reprecificar a gasolina do carro dele.
      expect(
        shouldOfferPriceUpdate(
          _vehicle(fuel: FuelType.gasolina),
          supply(fuel: SupplyFuel.diesel),
        ),
        isFalse,
      );
    });

    test('flex oferece para gasolina e para etanol', () {
      // Só o motorista sabe qual dos dois o preço do cadastro representa — a
      // tela mostra qual foi o combustível para a escolha ser informada.
      final flex = _vehicle(fuel: FuelType.flex);

      expect(shouldOfferPriceUpdate(flex, supply()), isTrue);
      expect(
        shouldOfferPriceUpdate(flex, supply(fuel: SupplyFuel.etanol)),
        isTrue,
      );
    });
  });

  // Ver docs/specs/redesenho-abastecimento.md. Os testes provam onde cada
  // coisa está e o que ela é; se o texto cabe, quem julga são os quadros
  // renderizados e o aparelho (ver "Widget tests cannot tell you whether text
  // fits" no CLAUDE.md).
  group('a cabeça azul', () {
    testWidgets('valor, litros e preço moram nela', (tester) async {
      await _pump(tester);

      expect(_inHead(find.byKey(const Key('supply-value'))), findsOneWidget);
      expect(_inHead(find.byKey(const Key('supply-liters'))), findsOneWidget);
      expect(_inHead(find.byKey(const Key('supply-price'))), findsOneWidget);
    });

    testWidgets('sem valor, o aviso aparece nela, em branco, e não salva', (
      tester,
    ) async {
      final uso = await fakeTelemetry(tester);
      final gravacao = _Gravacao();
      await _pump(tester, saver: gravacao.call);

      await tester.tap(find.byKey(const Key('supply-save')));
      await tester.pump();

      final aviso = _inHead(find.text('Informe o valor'));
      expect(aviso, findsOneWidget);
      // O vermelho do Material sobre o azul tem contraste perto de 1:1.
      expect(tester.widget<Text>(aviso).style!.color, Colors.white);
      expect(gravacao.chamadas, 0);
      expect(uso.events, isEmpty);
    });

    // O campo dos litros tem só a largura do texto, para o "L" vir logo
    // depois do número; o toque não pode encolher junto.
    testWidgets('tocar no rótulo dos litros põe o foco no campo', (
      tester,
    ) async {
      await _pump(tester);

      await tester.tap(find.text('LITROS'));
      await tester.pump();

      final campo = tester.widget<EditableText>(
        find.descendant(
          of: find.byKey(const Key('supply-liters')),
          matching: find.byType(EditableText),
        ),
      );
      expect(campo.focusNode.hasFocus, isTrue);
    });

    // O campo tem a largura do texto, e a dica conta nessa largura mesmo
    // escondida: com ela, "32" ficava longe do "kWh".
    testWidgets('a dica dos litros some quando há número', (tester) async {
      await _pump(tester);

      String? hint() => tester
          .widget<TextField>(
            find.descendant(
              of: find.byKey(const Key('supply-liters')),
              matching: find.byType(TextField),
            ),
          )
          .decoration!
          .hintText;

      expect(hint(), 'opcional');
      await tester.enterText(find.byKey(const Key('supply-liters')), '32');
      await tester.pump();
      expect(hint(), isNull);
    });

    // A causa, e não o sintoma: com a fonte do sistema aumentada, o preço
    // encolhe numa linha em vez de quebrar "R$" de "6,2578". Se cabe, quem
    // julga é o aparelho.
    testWidgets('o preço encolhe em vez de quebrar', (tester) async {
      await _pump(tester);

      expect(
        find.ancestor(
          of: find.byKey(const Key('supply-price')),
          matching: find.byWidgetPredicate(
            (w) => w is FittedBox && w.fit == BoxFit.scaleDown,
          ),
        ),
        findsOneWidget,
      );
    });

    testWidgets('a linha do veículo diz o modelo e o combustível do cadastro', (
      tester,
    ) async {
      final fit = _vehicle();
      await _pump(tester, vehicles: [fit], active: fit);

      expect(_inHead(find.text('Fit')), findsOneWidget);
      expect(_inHead(find.text('Honda Fit EXL 1.5 · Flex')), findsOneWidget);
    });

    testWidgets('com um veículo só, não há o que trocar', (tester) async {
      final fit = _vehicle();
      await _pump(tester, vehicles: [fit], active: fit);

      expect(find.byKey(const Key('supply-vehicle')), findsNothing);
    });

    testWidgets(
      '"Trocar" abre a folha, e escolher troca veículo e combustível',
      (tester) async {
        final fit = _vehicle();
        final uno = _vehicle(id: 'v2', nickname: 'Uno', fuel: FuelType.diesel);
        final gravacao = _Gravacao();
        await _pump(
          tester,
          vehicles: [fit, uno],
          active: fit,
          saver: gravacao.call,
        );
        expect(find.byKey(const Key('supply-fuel')), findsOneWidget);

        await tester.tap(find.byKey(const Key('supply-vehicle')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('supply-vehicle-v2')));
        await tester.pumpAndSettle();

        expect(_inHead(find.text('Uno')), findsOneWidget);
        // Diesel decide sozinho, como o dropdown fazia.
        expect(find.byKey(const Key('supply-fuel')), findsNothing);

        await _save(tester);
        expect(gravacao.supply!.vehicleId, 'v2');
        expect(gravacao.supply!.fuel, SupplyFuel.diesel);
      },
    );

    testWidgets('fechar a folha sem escolher mantém o veículo', (tester) async {
      final fit = _vehicle();
      final uno = _vehicle(id: 'v2', nickname: 'Uno', fuel: FuelType.diesel);
      await _pump(tester, vehicles: [fit, uno], active: fit);

      await tester.tap(find.byKey(const Key('supply-vehicle')));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(_inHead(find.text('Fit')), findsOneWidget);
      expect(find.byKey(const Key('supply-fuel')), findsOneWidget);
    });

    testWidgets('o trilho do combustível grava o etanol', (tester) async {
      final fit = _vehicle();
      final gravacao = _Gravacao();
      await _pump(tester, vehicles: [fit], active: fit, saver: gravacao.call);

      await tester.tap(find.byKey(const ValueKey('supply-fuel-etanol')));
      await tester.pumpAndSettle();
      await _save(tester);

      expect(gravacao.supply!.fuel, SupplyFuel.etanol);
    });
  });

  group('o cartão de detalhes', () {
    testWidgets('data, posto e KM moram nele', (tester) async {
      await _pump(tester);

      Finder inDetails(Key key) => find.descendant(
        of: find.byKey(const Key('supply-details')),
        matching: find.byKey(key),
      );
      expect(inDetails(const Key('supply-date')), findsOneWidget);
      expect(inDetails(const Key('station-field')), findsOneWidget);
      expect(inDetails(const Key('supply-odometer')), findsOneWidget);
    });

    testWidgets('a data diz "hoje" ao lado do dia', (tester) async {
      await _pump(tester);

      expect(
        find.descendant(
          of: find.byKey(const Key('supply-date')),
          matching: find.text('${_ddMMyyyy(_today())} · hoje'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('o KM grava o que se digita na linha', (tester) async {
      final gravacao = _Gravacao();
      await _pump(tester, saver: gravacao.call);

      await tester.enterText(
        find.byKey(const Key('supply-odometer')),
        '128800',
      );
      await _save(tester);

      expect(gravacao.supply!.odometer, 128800);
    });
  });

  // Ver docs/specs/relatorio-mei.md.
  group('a nota do gasto', () {
    testWidgets('nasce desligada, e grava desligada', (tester) async {
      final gravacao = _Gravacao();
      await _pump(tester, saver: gravacao.call);

      expect(_invoice(tester), isFalse);
      await _save(tester);

      expect(gravacao.supply!.hasInvoice, isFalse);
    });

    testWidgets('tocar no texto da linha liga, e grava ligada', (tester) async {
      final gravacao = _Gravacao();
      await _pump(tester, saver: gravacao.call);

      await tester.tap(find.text('Tenho a nota'));
      await tester.pumpAndSettle();
      expect(_invoice(tester), isTrue);
      await _save(tester);

      expect(gravacao.supply!.hasInvoice, isTrue);
    });

    testWidgets('tocar no interruptor liga uma vez só', (tester) async {
      // A linha e o interruptor recebem o toque: os dois juntos ligariam e
      // desligariam no mesmo gesto.
      await _pump(tester);

      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('supply-invoice')),
          matching: find.byType(Switch),
        ),
      );
      await tester.pumpAndSettle();

      expect(_invoice(tester), isTrue);
    });
  });

  // Ver docs/specs/recarga-eletrica.md. O modo vem do combustível, e o
  // combustível do veículo.
  group('recarga', () {
    final dolphin = _vehicle(
      id: 'ev',
      nickname: 'Dolphin',
      fuel: FuelType.eletrico,
    );

    Future<void> tapSave(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('supply-save')));
      await tester.pumpAndSettle();
      // O toast de sucesso some sozinho; sem isto o timer dele fica pendente.
      await tester.pump(const Duration(seconds: 10));
    }

    Supply recarga({
      double value = 38.40,
      double? kwh = 32,
      FuelStation? station = const FuelStation(
        id: '',
        name: homeStationName,
        lat: -3.70,
        lng: -38.50,
      ),
    }) {
      final today = _today();
      return Supply(
        id: 'rec-1',
        vehicleId: 'ev',
        value: value,
        liters: kwh,
        fuel: SupplyFuel.eletrico,
        station: station,
        lat: -3.70,
        lng: -38.50,
        date: DateTime(
          today.year,
          today.month,
          today.day,
          21,
        ).toIso8601String(),
        createdAt: '2026-12-01T08:00:00.000',
      );
    }

    testWidgets('com veículo elétrico, a tela inteira é de recarga', (
      tester,
    ) async {
      await _pump(tester, vehicles: [dolphin], active: dolphin);

      expect(find.text('Recarga'), findsOneWidget);
      expect(_inHead(find.text('KWH')), findsOneWidget);
      expect(_inHead(find.text('PREÇO DO KWH')), findsOneWidget);
      expect(find.text('REGISTRAR RECARGA'), findsOneWidget);
      expect(find.byKey(const Key('supply-fuel')), findsNothing);

      await tester.enterText(find.byKey(const Key('supply-value')), '3840');
      await tester.enterText(find.byKey(const Key('supply-liters')), '32');
      await tester.pump();

      expect(_price(tester), 'R\$ 1,2000/kWh');
    });

    testWidgets('a gasolina não vê nada da recarga', (tester) async {
      final fit = _vehicle();
      await _pump(tester, vehicles: [fit], active: fit);

      expect(find.text('Abastecimento'), findsOneWidget);
      expect(find.byKey(const Key('supply-free')), findsNothing);
      expect(find.byKey(const Key('supply-local')), findsNothing);
      expect(_inHead(find.text('LITROS')), findsOneWidget);
    });

    // Uma recarga de R$ 0 sem kWh não registra nada que alguma conta use.
    testWidgets('grátis sem kWh não salva, e diz por quê', (tester) async {
      final gravacao = _Gravacao();
      await _pump(
        tester,
        vehicles: [dolphin],
        active: dolphin,
        saver: gravacao.call,
      );

      await tester.tap(find.byKey(const Key('supply-free')));
      await tester.pump();
      expect(find.byKey(const Key('supply-value')), findsNothing);
      expect(_inHead(find.text('Grátis')), findsOneWidget);

      await tester.tap(find.byKey(const Key('supply-save')));
      await tester.pump();

      expect(
        _inHead(find.text('Informe os kWh da recarga grátis')),
        findsOneWidget,
      );
      expect(find.text('Informe o valor'), findsNothing);
      expect(gravacao.chamadas, 0);

      // O aviso some quando deixa de valer, sem esperar o próximo salvar.
      await tester.enterText(find.byKey(const Key('supply-liters')), '15');
      await tester.pump();
      expect(find.text('Informe os kWh da recarga grátis'), findsNothing);
    });

    testWidgets('grátis com kWh grava R\$ 0, mesmo com valor digitado antes', (
      tester,
    ) async {
      final gravacao = _Gravacao();
      await _pump(
        tester,
        vehicles: [dolphin],
        active: dolphin,
        saver: gravacao.call,
      );

      await tester.enterText(find.byKey(const Key('supply-value')), '3840');
      await tester.tap(find.byKey(const Key('supply-free')));
      await tester.pump();
      await tester.enterText(find.byKey(const Key('supply-liters')), '15');
      await tapSave(tester);

      final saved = gravacao.supply!;
      expect(saved.value, 0);
      expect(saved.liters, 15);
      expect(saved.fuel, SupplyFuel.eletrico);
    });

    testWidgets('grátis não tem nota, e desligar o grátis traz a marca de volta', (
      tester,
    ) async {
      final gravacao = _Gravacao();
      await _pump(
        tester,
        vehicles: [dolphin],
        active: dolphin,
        saver: gravacao.call,
      );
      await tester.tap(find.text('Tenho a nota'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('supply-free')));
      await tester.pumpAndSettle();
      expect(_invoice(tester), isNull);

      await tester.tap(find.byKey(const Key('supply-free')));
      await tester.pumpAndSettle();
      expect(_invoice(tester), isTrue);

      await tester.tap(find.byKey(const Key('supply-free')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('supply-liters')), '15');
      await tapSave(tester);

      expect(gravacao.supply!.hasInvoice, isFalse);
    });

    testWidgets('nova vem "Em casa", grava "Em casa" sem id e não abre lista', (
      tester,
    ) async {
      var aberturas = 0;
      final gravacao = _Gravacao();
      await _pump(
        tester,
        vehicles: [dolphin],
        active: dolphin,
        saver: gravacao.call,
        stationPicker: (_, _) async {
          aberturas++;
          return null;
        },
      );

      expect(find.byKey(const Key('station-field')), findsNothing);

      await tester.enterText(find.byKey(const Key('supply-value')), '3840');
      await tapSave(tester);

      final station = gravacao.supply!.station!;
      expect(station.id, isEmpty);
      expect(station.name, homeStationName);
      expect(aberturas, 0);
    });

    testWidgets('"Fora de casa" mostra o carregador, e ele abre a lista', (
      tester,
    ) async {
      final gravacao = _Gravacao();
      await _pump(
        tester,
        vehicles: [dolphin],
        active: dolphin,
        saver: gravacao.call,
        stationPicker: (_, _) async =>
            const StationChoice.picked(_station, nearMe: true),
      );

      await tester.tap(find.byKey(const ValueKey('supply-local-fora')));
      await tester.pumpAndSettle();
      expect(find.text('Carregador'), findsOneWidget);
      expect(find.text('Escolher local'), findsOneWidget);

      await tester.tap(find.byKey(const Key('station-field')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('supply-value')), '7500');
      await tapSave(tester);

      expect(gravacao.supply!.station!.id, 'way-1');
    });

    testWidgets('editar uma recarga em casa reabre em casa', (tester) async {
      final edicao = _Gravacao();
      await _pump(
        tester,
        supply: recarga(),
        vehicles: [dolphin],
        active: dolphin,
        updater: edicao.call,
      );

      expect(find.text('Editar recarga'), findsOneWidget);
      expect(find.byKey(const Key('station-field')), findsNothing);

      await tapSave(tester);
      expect(edicao.supply!.station!.name, homeStationName);
      // Nada mudou no local: a posição gravada fica.
      expect(edicao.supply!.lat, -3.70);
    });

    testWidgets('editar uma recarga grátis reabre grátis', (tester) async {
      await _pump(
        tester,
        supply: recarga(value: 0, kwh: 15),
        vehicles: [dolphin],
        active: dolphin,
      );

      expect(find.byKey(const Key('supply-value-free')), findsOneWidget);
      expect(find.byKey(const Key('supply-value')), findsNothing);
    });

    testWidgets('editar uma recarga num posto reabre fora de casa, com ele', (
      tester,
    ) async {
      await _pump(
        tester,
        supply: recarga(station: _station),
        vehicles: [dolphin],
        active: dolphin,
      );

      expect(find.text('Carregador'), findsOneWidget);
      expect(find.text('Posto Apiguana'), findsOneWidget);
    });

    // Reabrir "Em casa" gravaria um lugar que ninguém escolheu.
    testWidgets('recarga sem local reabre fora de casa, e salva sem local', (
      tester,
    ) async {
      final edicao = _Gravacao();
      await _pump(
        tester,
        supply: recarga(station: null),
        vehicles: [dolphin],
        active: dolphin,
        updater: edicao.call,
      );

      expect(find.text('Escolher local'), findsOneWidget);

      await tapSave(tester);
      expect(edicao.supply!.station, isNull);
    });

    group('trocar do elétrico para um flex', () {
      final fit = _vehicle(id: 'v2');

      Future<void> switchToFit(WidgetTester tester) async {
        await tester.tap(find.byKey(const Key('supply-vehicle')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('supply-vehicle-v2')));
        await tester.pumpAndSettle();
      }

      // O flex não decide o combustível, e o `eletrico` ficava: recarga com o
      // seletor Gasolina/Etanol junto, até tocar no seletor.
      testWidgets('sai da recarga e grava gasolina', (tester) async {
        final gravacao = _Gravacao();
        await _pump(
          tester,
          vehicles: [dolphin, fit],
          active: dolphin,
          saver: gravacao.call,
        );
        expect(find.text('Recarga'), findsOneWidget);

        await switchToFit(tester);

        expect(find.text('Abastecimento'), findsOneWidget);
        expect(find.byKey(const Key('supply-free')), findsNothing);
        expect(find.byKey(const Key('supply-local')), findsNothing);
        expect(find.byKey(const Key('supply-fuel')), findsOneWidget);

        await tester.enterText(find.byKey(const Key('supply-value')), '25000');
        await tapSave(tester);
        expect(gravacao.supply!.vehicleId, 'v2');
        expect(gravacao.supply!.fuel, SupplyFuel.gasolina);
      });

      testWidgets('os kWh digitados não viram litros', (tester) async {
        final gravacao = _Gravacao();
        await _pump(
          tester,
          vehicles: [dolphin, fit],
          active: dolphin,
          saver: gravacao.call,
        );
        await tester.enterText(find.byKey(const Key('supply-value')), '3000');
        await tester.enterText(find.byKey(const Key('supply-liters')), '30');

        await switchToFit(tester);
        await tapSave(tester);

        // O valor é dinheiro e fica; a quantidade mudou de unidade e sai.
        expect(gravacao.supply!.value, 30);
        expect(gravacao.supply!.liters, isNull);
      });
    });

    group('a oferta ao veículo', () {
      // R$ 1,10 no cadastro: o kWh de casa.
      final cadastrado = _vehicle(
        id: 'ev',
        nickname: 'Dolphin',
        fuel: FuelType.eletrico,
        fuelPrice: 1.10,
      );

      Supply anterior(String id, int daysAgo, {double? odometer}) {
        final day = _today();
        return Supply(
          id: id,
          vehicleId: 'ev',
          value: 30,
          liters: 30,
          fuel: SupplyFuel.eletrico,
          odometer: odometer,
          date: DateTime(
            day.year,
            day.month,
            day.day - daysAgo,
            21,
          ).toIso8601String(),
          createdAt: day.toIso8601String(),
        );
      }

      Finder inDialog(Finder finder) =>
          find.descendant(of: find.byType(AlertDialog), matching: finder);

      Future<void> register(
        WidgetTester tester, {
        required String value,
        String? odometer,
      }) async {
        await tester.enterText(find.byKey(const Key('supply-value')), value);
        await tester.enterText(find.byKey(const Key('supply-liters')), '30');
        if (odometer != null) {
          await tester.enterText(
            find.byKey(const Key('supply-odometer')),
            odometer,
          );
        }
        await tester.tap(find.byKey(const Key('supply-save')));
        await tester.pumpAndSettle();
      }

      Future<void> dismiss(WidgetTester tester) async {
        await tester.tap(find.text('Agora não'));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 10));
      }

      // Em casa o kWh custa perto de R$ 1, no carregador rápido passa de
      // R$ 2: o preço da última recarga dobraria a provisão de quem carrega
      // quase sempre em casa.
      testWidgets('o preço é a média de 30 dias, e não o desta recarga', (
        tester,
      ) async {
        await _pump(
          tester,
          vehicles: [cadastrado],
          active: cadastrado,
          saver: _Gravacao().call,
          suppliesLoader: () async => [anterior('a', 10), anterior('b', 3)],
        );

        // R$ 75 por 30 kWh: R$ 2,50 o kWh, no carregador rápido.
        await register(tester, value: '7500');

        expect(inDialog(find.text('Preço do kWh')), findsOneWidget);
        // (30 + 30 + 75) ÷ 90 kWh
        expect(
          inDialog(find.text('R\$ 1,10/kWh  →  R\$ 1,5000/kWh')),
          findsOneWidget,
        );
        expect(
          inDialog(find.text('Média de 3 recargas nos últimos 30 dias.')),
          findsOneWidget,
        );
        expect(inDialog(find.textContaining('2,5000')), findsNothing);

        await dismiss(tester);
      });

      testWidgets('com menos de 3 recargas, o preço não é oferecido', (
        tester,
      ) async {
        await _pump(
          tester,
          vehicles: [cadastrado],
          active: cadastrado,
          saver: _Gravacao().call,
          suppliesLoader: () async => [anterior('a', 10)],
        );

        await register(tester, value: '7500');
        await tester.pump(const Duration(seconds: 10));

        expect(find.text('Atualizar o cadastro?'), findsNothing);
      });

      // Uma recarga esquecida em casa faz o carro parecer mais econômico sem o
      // app perceber: a contagem lembra de conferir.
      testWidgets('o km/kWh oferecido diz em quantas recargas se baseia', (
        tester,
      ) async {
        await _pump(
          tester,
          vehicles: [cadastrado],
          active: cadastrado,
          saver: _Gravacao().call,
          suppliesLoader: () async => [
            anterior('a', 10, odometer: 1000),
            anterior('b', 5, odometer: 1200),
          ],
        );

        await register(tester, value: '3300', odometer: '1400');

        expect(inDialog(find.text('Consumo (Elétrico)')), findsOneWidget);
        // 400 km ÷ 60 kWh: os kWh da primeira encheram a bateria de antes.
        expect(
          inDialog(find.text('10,00 km/kWh  →  6,67 km/kWh')),
          findsOneWidget,
        );
        expect(inDialog(find.text('Medido em 3 recargas.')), findsOneWidget);

        await dismiss(tester);
      });
    });
  });

  group('editar', () {
    // Um abastecimento de hoje às 14:32, com posto da lista e o GPS de então.
    Supply gravado() {
      final today = _today();
      return Supply(
        id: 'sup-1',
        vehicleId: 'v1',
        value: 250,
        liters: 39.75,
        fuel: SupplyFuel.etanol,
        odometer: 128800,
        station: _station,
        lat: -3.70,
        lng: -38.50,
        date: DateTime(
          today.year,
          today.month,
          today.day,
          14,
          32,
        ).toIso8601String(),
        createdAt: '2026-10-01T08:00:00.000',
      );
    }

    String field(WidgetTester tester, String key) => tester
        .widget<TextFormField>(find.byKey(Key(key)))
        .controller!
        .text;

    Future<void> saveEdit(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('supply-save')));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 10));
    }

    testWidgets('reabre com os campos como estavam', (tester) async {
      await _pump(tester, supply: gravado());

      expect(find.text('Editar abastecimento'), findsOneWidget);
      expect(find.text('SALVAR ALTERAÇÕES'), findsOneWidget);
      expect(field(tester, 'supply-value'), contains('250,00'));
      expect(field(tester, 'supply-liters'), '39,75');
      expect(field(tester, 'supply-odometer'), '128.800');
      expect(find.textContaining('Apiguana'), findsOneWidget);
    });

    testWidgets('salva com o mesmo id e NÃO relata preço ao posto', (
      tester,
    ) async {
      // O caminho do cadastro (`saver`) é o que relata em `gastop`. Na
      // edição ele não pode ser chamado: o relato original é imutável, e um
      // segundo contaria o mesmo abastecimento duas vezes na mediana.
      final cadastro = _Gravacao();
      final edicao = _Gravacao();
      await _pump(
        tester,
        supply: gravado(),
        saver: cadastro.call,
        updater: edicao.call,
      );

      await tester.enterText(find.byKey(const Key('supply-value')), '30000');
      await saveEdit(tester);

      expect(cadastro.chamadas, 0);
      expect(edicao.chamadas, 1);
      final saved = edicao.supply!;
      expect(saved.id, 'sup-1');
      expect(saved.value, 300);
      expect(saved.createdAt, '2026-10-01T08:00:00.000');
      // Mesmo dia: a data gravada fica, hora incluída.
      expect(saved.date, gravado().date);
      expect(saved.fuel, SupplyFuel.etanol);
    });

    testWidgets('a nota marcada reabre marcada, e a edição a mantém', (
      tester,
    ) async {
      final edicao = _Gravacao();
      await _pump(
        tester,
        supply: gravado().withInvoice(true),
        updater: edicao.call,
      );
      expect(_invoice(tester), isTrue);

      await tester.enterText(find.byKey(const Key('supply-value')), '30000');
      await saveEdit(tester);

      expect(edicao.supply!.hasInvoice, isTrue);
    });

    testWidgets('posto mantido mantém a posição gravada', (tester) async {
      // O GPS de agora é a casa de quem corrige, não a bomba.
      final edicao = _Gravacao();
      await _pump(
        tester,
        supply: gravado(),
        stations: const [],
        updater: edicao.call,
      );
      await saveEdit(tester);

      expect(edicao.supply!.station!.id, 'way-1');
      expect(edicao.supply!.lat, -3.70);
      expect(edicao.supply!.lng, -38.50);
    });

    testWidgets('posto trocado perde a posição gravada', (tester) async {
      const outro = FuelStation(
        id: 'way-2',
        name: 'Posto Ipiranga Aldeota',
        lat: -3.74,
        lng: -38.49,
      );
      final edicao = _Gravacao();
      await _pump(
        tester,
        supply: gravado(),
        updater: edicao.call,
        stationPicker: (_, _) async =>
            const StationChoice.picked(outro, nearMe: true),
      );

      await tester.ensureVisible(find.textContaining('Apiguana'));
      await tester.tap(find.textContaining('Apiguana'));
      await tester.pumpAndSettle();
      await saveEdit(tester);

      expect(edicao.supply!.station!.id, 'way-2');
      // O posto carrega as próprias coordenadas; a do aparelho não vale.
      expect(edicao.supply!.lat, isNull);
      expect(edicao.supply!.lng, isNull);
    });

    // O dropdown de antes deixava escolher um veículo quando o gravado tinha
    // sido excluído; a linha nova não pode tirar isso.
    testWidgets('veículo excluído: "Escolher" aparece mesmo com um só', (
      tester,
    ) async {
      final fit = _vehicle();
      final orfao = Supply.fromMap({
        ...gravado().toMap(),
        'vehicleId': 'apagado',
      });
      final edicao = _Gravacao();
      await _pump(
        tester,
        supply: orfao,
        vehicles: [fit],
        active: fit,
        updater: edicao.call,
      );

      expect(_inHead(find.text('Nenhum veículo')), findsOneWidget);
      await tester.tap(find.byKey(const Key('supply-vehicle')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('supply-vehicle-v1')));
      await tester.pumpAndSettle();
      await saveEdit(tester);

      expect(edicao.supply!.vehicleId, 'v1');
    });

    testWidgets('o veículo é o do abastecimento, não o ativo', (tester) async {
      final edicao = _Gravacao();
      await _pump(
        tester,
        supply: gravado(),
        vehicles: [_vehicle(id: 'v1'), _vehicle(id: 'v2', nickname: 'Uno')],
        active: _vehicle(id: 'v2', nickname: 'Uno'),
        updater: edicao.call,
      );
      await saveEdit(tester);

      expect(edicao.supply!.vehicleId, 'v1');
    });
  });
}
