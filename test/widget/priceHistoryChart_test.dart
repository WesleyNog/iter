import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/priceHistory.dart';
import 'package:iter/widget/priceHistoryChart.dart';

final List<PricePoint> _points = [
  (day: DateTime(2026, 10, 20), price: 5.89, count: 1),
  (day: DateTime(2026, 11, 2), price: 6.29, count: 3),
  (day: DateTime(2026, 12, 10), price: 6.09, count: 2),
];

final HistoryScale _scale = (
  first: DateTime(2026, 10, 20),
  last: DateTime(2026, 12, 14),
  minY: 5.80,
  maxY: 6.40,
);

Future<void> _pump(
  WidgetTester tester, {
  PriceChartState state = PriceChartState.ready,
  List<PricePoint>? points,
  HistoryScale? scale,
  List<String> notes = const [],
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: PriceHistoryChart(
            title: 'Todos os motoristas',
            state: state,
            points: points ?? _points,
            scale: scale ?? _scale,
            emptyMessage: 'Ninguém relatou o preço da gasolina aqui.',
            failedMessage: 'Não foi possível carregar os preços deste posto.',
            notes: notes,
            countLabel: (n) => '$n relatos',
          ),
        ),
      ),
    ),
  );
}

LineChartData _data(WidgetTester tester) =>
    tester.widget<LineChart>(find.byType(LineChart)).data;

void main() {
  // A escala vem de fora: é ela que os dois gráficos da tela compartilham.
  testWidgets('usa os limites recebidos, com X em dias desde o primeiro', (
    tester,
  ) async {
    await _pump(tester);

    final data = _data(tester);
    expect(data.minX, 0);
    expect(data.maxX, 55);
    expect(data.minY, 5.80);
    expect(data.maxY, 6.40);
    expect(data.lineBarsData.single.spots.map((s) => s.x), [0, 13, 51]);
    expect(data.lineBarsData.single.spots.map((s) => s.y), [5.89, 6.29, 6.09]);
  });

  // Entre dois relatos não houve preço nenhum: curva sugeriria valores que
  // ninguém pagou.
  testWidgets('a linha é reta entre os pontos', (tester) async {
    await _pump(tester);

    expect(_data(tester).lineBarsData.single.isCurved, isFalse);
  });

  testWidgets('os resumos: último, menor e maior', (tester) async {
    await _pump(tester);

    expect(find.text('Último'), findsOneWidget);
    expect(find.text('Menor'), findsOneWidget);
    expect(find.text('Maior'), findsOneWidget);
    expect(find.text('R\$ 6,09'), findsOneWidget);
    expect(find.text('R\$ 5,89'), findsOneWidget);
    expect(find.text('R\$ 6,29'), findsOneWidget);
  });

  // Um dia só não pode virar um eixo de largura zero.
  testWidgets('um dia só ainda tem eixo', (tester) async {
    final today = DateTime(2026, 12, 14);
    await _pump(
      tester,
      points: [(day: today, price: 6.00, count: 1)],
      scale: (first: today, last: today, minY: 5.90, maxY: 6.10),
    );

    final data = _data(tester);
    expect(data.maxX, greaterThan(data.minX));
    expect(tester.takeException(), isNull);
  });

  group('estados', () {
    testWidgets('carregando: o espaço do gráfico, sem frase', (tester) async {
      await _pump(tester, state: PriceChartState.loading);

      expect(find.byKey(const Key('price-chart-loading')), findsOneWidget);
      expect(find.byType(LineChart), findsNothing);
      expect(find.textContaining('Ninguém'), findsNothing);
      expect(find.textContaining('Não foi possível'), findsNothing);
    });

    testWidgets('falha e vazio são frases diferentes', (tester) async {
      await _pump(tester, state: PriceChartState.failed);
      expect(
        find.text('Não foi possível carregar os preços deste posto.'),
        findsOneWidget,
      );
      expect(find.byType(LineChart), findsNothing);

      await _pump(tester, state: PriceChartState.empty);
      expect(
        find.text('Ninguém relatou o preço da gasolina aqui.'),
        findsOneWidget,
      );
      expect(find.byType(LineChart), findsNothing);
    });

    testWidgets('sem os resumos fora do pronto', (tester) async {
      await _pump(tester, state: PriceChartState.empty);

      expect(find.text('Último'), findsNothing);
    });
  });

  testWidgets('as notas aparecem embaixo', (tester) async {
    await _pump(
      tester,
      notes: const [
        '2 abastecimentos sem litros ficaram de fora',
        'Sem conexão: pode faltar registro recente.',
      ],
    );

    expect(
      find.textContaining('2 abastecimentos sem litros ficaram de fora'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Sem conexão: pode faltar registro recente.'),
      findsOneWidget,
    );
  });
}
