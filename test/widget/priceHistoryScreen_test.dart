import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/priceHistory.dart';
import 'package:iter/model/priceReport.dart';
import 'package:iter/model/supply.dart';
import 'package:iter/screens/priceHistoryScreen.dart';
import 'package:iter/widget/priceHistoryChart.dart';

final _now = DateTime(2026, 12, 14, 10);

const _posto = FuelStation(
  id: 'way-1',
  name: 'Posto Aldeota',
  brand: 'Shell',
  suburb: 'Aldeota',
  lat: -3.74,
  lng: -38.50,
);

PriceReport _report(
  double price,
  DateTime at, {
  SupplyFuel fuel = SupplyFuel.gasolina,
}) => PriceReport(price: price, fuel: fuel, at: at);

var _ids = 0;

Supply _supply(
  double? price,
  DateTime date, {
  SupplyFuel fuel = SupplyFuel.gasolina,
}) => Supply(
  id: 's${_ids++}',
  value: price == null ? 200 : price * 40,
  liters: price == null ? null : 40,
  fuel: fuel,
  station: _posto,
  date: date.toIso8601String(),
  createdAt: date.toIso8601String(),
);

HistoryRead<T> _server<T>(List<T> items) => (items: items, fromCache: false);

final _relatos = [
  _report(6.19, DateTime(2026, 11, 1)),
  _report(6.29, DateTime(2026, 12, 1)),
  _report(4.49, DateTime(2026, 11, 1), fuel: SupplyFuel.etanol),
  _report(4.59, DateTime(2026, 12, 1), fuel: SupplyFuel.etanol),
];

final _seus = [
  _supply(6.25, DateTime(2026, 11, 20)),
  _supply(4.55, DateTime(2026, 11, 25), fuel: SupplyFuel.etanol),
];

class _Chamadas {
  var vehicle = 0;
}

Future<_Chamadas> _open(
  WidgetTester tester, {
  SupplyFuel? fuel,
  Future<HistoryRead<PriceReport>?> Function()? reports,
  Future<HistoryRead<Supply>?> Function()? supplies,
  SupplyFuel? vehicleFuel,
  bool settle = true,
}) async {
  tester.view.physicalSize = const Size(600, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final calls = _Chamadas();

  await tester.pumpWidget(
    MaterialApp(
      home: PriceHistoryScreen(
        uid: 'uid-teste',
        station: _posto,
        fuel: fuel,
        clock: () => _now,
        reportsLoader: (stationId, since) =>
            (reports ?? () async => _server(_relatos))(),
        suppliesLoader: (uid, stationId) =>
            (supplies ?? () async => _server(_seus))(),
        vehicleFuelLoader: (uid) async {
          calls.vehicle++;
          return vehicleFuel;
        },
      ),
    ),
  );
  if (settle) await tester.pumpAndSettle();
  return calls;
}

List<PriceHistoryChart> _charts(WidgetTester tester) => tester
    .widgetList<PriceHistoryChart>(find.byType(PriceHistoryChart))
    .toList();

PriceHistoryChart _todos(WidgetTester tester) => _charts(tester).first;
PriceHistoryChart _voce(WidgetTester tester) => _charts(tester).last;

Finder _fuelSegment(SupplyFuel fuel) =>
    find.byKey(Key('price-history-fuel-${fuel.name}'));

void main() {
  testWidgets('carregando: os dois gráficos sem frase, e sem seletor', (
    tester,
  ) async {
    final pendente = Completer<HistoryRead<PriceReport>?>();
    await _open(tester, reports: () => pendente.future, settle: false);
    await tester.pump();

    expect(_charts(tester), hasLength(2));
    expect(
      _charts(tester).map((c) => c.state),
      everyElement(PriceChartState.loading),
    );
    expect(_fuelSegment(SupplyFuel.gasolina), findsNothing);
    expect(find.textContaining('Ninguém'), findsNothing);

    pendente.complete(_server(_relatos));
    await tester.pumpAndSettle();
  });

  group('combustível', () {
    testWidgets('abre no do veículo, e trocar troca os dois gráficos', (
      tester,
    ) async {
      await _open(tester, vehicleFuel: SupplyFuel.etanol);

      expect(_todos(tester).points.map((p) => p.price), [4.49, 4.59]);
      expect(_voce(tester).points.map((p) => p.price), [closeTo(4.55, 1e-9)]);

      await tester.tap(_fuelSegment(SupplyFuel.gasolina));
      await tester.pumpAndSettle();

      expect(_todos(tester).points.map((p) => p.price), [6.19, 6.29]);
      expect(_voce(tester).points.map((p) => p.price), [closeTo(6.25, 1e-9)]);
    });

    testWidgets('o informado por quem abriu vem antes do veículo', (
      tester,
    ) async {
      final calls = await _open(
        tester,
        fuel: SupplyFuel.gasolina,
        vehicleFuel: SupplyFuel.etanol,
      );

      expect(_todos(tester).points.map((p) => p.price), [6.19, 6.29]);
      // Com o combustível informado, o veículo nem é lido.
      expect(calls.vehicle, 0);
    });

    // Flex chega como `null`: decide o último abastecimento no posto.
    testWidgets('flex: o do seu último abastecimento no posto', (tester) async {
      await _open(tester);

      expect(_todos(tester).points.map((p) => p.price), [4.49, 4.59]);
    });

    testWidgets('só os combustíveis com dado no seletor', (tester) async {
      await _open(tester);

      expect(_fuelSegment(SupplyFuel.gasolina), findsOneWidget);
      expect(_fuelSegment(SupplyFuel.etanol), findsOneWidget);
      expect(_fuelSegment(SupplyFuel.diesel), findsNothing);
    });

    testWidgets('com um combustível só, o nome no lugar do seletor', (
      tester,
    ) async {
      await _open(
        tester,
        reports: () async => _server([_report(6.29, DateTime(2026, 12, 1))]),
        supplies: () async => _server(<Supply>[]),
      );

      expect(_fuelSegment(SupplyFuel.gasolina), findsNothing);
      expect(find.byKey(const Key('price-history-fuel-only')), findsOneWidget);
      expect(find.text('Gasolina'), findsWidgets);
    });
  });

  // A decisão 3: com escalas diferentes, 10 centavos parecem um salto num
  // gráfico e uma reta no outro. Testa-se a causa — os limites do desenho.
  testWidgets('os dois gráficos usam a mesma escala', (tester) async {
    // O seu abastecimento é mais antigo e mais barato que todo relato: só uma
    // escala calculada com as duas séries cobre os dois gráficos.
    await _open(
      tester,
      fuel: SupplyFuel.gasolina,
      supplies: () async => _server([_supply(5.99, DateTime(2026, 10, 5))]),
    );

    expect(_todos(tester).scale, isNotNull);
    expect(_todos(tester).scale, _voce(tester).scale);

    final datas = tester
        .widgetList<LineChart>(find.byType(LineChart))
        .map((c) => c.data)
        .toList();
    expect(datas, hasLength(2));
    expect(datas[0].minX, datas[1].minX);
    expect(datas[0].maxX, datas[1].maxX);
    expect(datas[0].minY, datas[1].minY);
    expect(datas[0].maxY, datas[1].maxY);
  });

  group('estados', () {
    testWidgets('um gráfico que falhou não apaga o outro', (tester) async {
      await _open(tester, fuel: SupplyFuel.gasolina, reports: () async => null);

      expect(_todos(tester).state, PriceChartState.failed);
      expect(_voce(tester).state, PriceChartState.ready);
      expect(
        find.text('Não foi possível carregar os preços deste posto.'),
        findsOneWidget,
      );
    });

    // Offline, o cache vazio é "não sei", e não "ninguém relatou".
    testWidgets('cache vazio é falha, e não vazio', (tester) async {
      await _open(
        tester,
        fuel: SupplyFuel.gasolina,
        reports: () async => (items: <PriceReport>[], fromCache: true),
      );

      expect(_todos(tester).state, PriceChartState.failed);
      expect(find.textContaining('Ninguém relatou'), findsNothing);
    });

    testWidgets('cache com relatos desenha, avisando', (tester) async {
      await _open(
        tester,
        fuel: SupplyFuel.gasolina,
        reports: () async => (items: _relatos, fromCache: true),
      );

      expect(_todos(tester).state, PriceChartState.ready);
      expect(
        _todos(tester).notes,
        contains('Sem conexão: pode faltar registro recente.'),
      );
    });

    // Do cache vieram só relatos de etanol: sobre a gasolina, o cache não
    // sabe nada, e "ninguém relatou" seria afirmar demais.
    testWidgets('cache sem o combustível escolhido também é falha', (
      tester,
    ) async {
      await _open(
        tester,
        fuel: SupplyFuel.gasolina,
        reports: () async => (
          items: [
            _report(4.59, DateTime(2026, 12, 1), fuel: SupplyFuel.etanol),
          ],
          fromCache: true,
        ),
      );

      expect(_todos(tester).state, PriceChartState.failed);
    });

    testWidgets('vazio de verdade diz o combustível', (tester) async {
      await _open(
        tester,
        fuel: SupplyFuel.gasolina,
        supplies: () async => _server([
          _supply(4.55, DateTime(2026, 11, 25), fuel: SupplyFuel.etanol),
        ]),
      );

      expect(_voce(tester).state, PriceChartState.empty);
      expect(
        find.text('Você não abasteceu com gasolina aqui nos últimos 12 meses.'),
        findsOneWidget,
      );
    });

    testWidgets('posto sem nada: uma frase só, sem gráficos', (tester) async {
      await _open(
        tester,
        reports: () async => _server(<PriceReport>[]),
        supplies: () async => _server(<Supply>[]),
      );

      expect(find.byKey(const Key('price-history-none')), findsOneWidget);
      expect(find.byType(PriceHistoryChart), findsNothing);
    });

    // Sem resposta de uma das fontes, não dá para dizer que o posto não tem
    // preço nenhum.
    testWidgets('sem nada mas com uma falha: os gráficos, não a frase', (
      tester,
    ) async {
      await _open(
        tester,
        reports: () async => null,
        supplies: () async => _server(<Supply>[]),
      );

      expect(find.byKey(const Key('price-history-none')), findsNothing);
      expect(_todos(tester).state, PriceChartState.failed);
      expect(_voce(tester).state, PriceChartState.empty);
    });
  });

  group('o que ficou de fora', () {
    testWidgets('abastecimento sem litros', (tester) async {
      await _open(
        tester,
        fuel: SupplyFuel.gasolina,
        supplies: () async => _server([
          _supply(6.25, DateTime(2026, 11, 20)),
          _supply(null, DateTime(2026, 11, 22)),
        ]),
      );

      expect(
        _voce(tester).notes,
        contains('1 abastecimento sem litros ficou de fora'),
      );
    });

    testWidgets('preço fora da curva', (tester) async {
      await _open(
        tester,
        fuel: SupplyFuel.gasolina,
        supplies: () async => _server([
          _supply(6.25, DateTime(2026, 11, 20)),
          _supply(62.5, DateTime(2026, 11, 22)),
        ]),
      );

      expect(
        _voce(tester).notes,
        contains('1 preço fora da curva ficou de fora'),
      );
      expect(_voce(tester).points, hasLength(1));
    });
  });
}
