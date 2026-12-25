import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/collectionRead.dart';
import 'package:iter/Utils/meiReport.dart';
import 'package:iter/model/maintenance.dart';
import 'package:iter/model/newRouteModal.dart';
import 'package:iter/model/supply.dart';
import 'package:iter/screens/meiReportScreen.dart';
import 'package:iter/widget/formParts.dart';

import '../support/fakeUsageSink.dart';

NewRouteModal _route({
  String id = 'r1',
  Company company = Company.mercadolivre,
  StatusRoute status = StatusRoute.pago,
  double value = 1000,
  DateTime? startAt,
}) => NewRouteModal(
  id: id,
  company: company,
  dateRoute: '10/08/2026',
  weekday: 1,
  status: status,
  value: value,
  startAt: startAt ?? DateTime(2026, 8, 10, 8),
  createdAt: '2026-08-10T09:00:00.000',
);

Supply _supply({
  String id = 's1',
  double value = 200,
  bool hasInvoice = false,
  String date = '2026-08-11T10:00:00.000',
}) => Supply(
  id: id,
  value: value,
  liters: 30,
  fuel: SupplyFuel.gasolina,
  hasInvoice: hasInvoice,
  date: date,
  createdAt: date,
);

CollectionRead<T> _read<T>(
  List<T> items, {
  int ignored = 0,
  bool fromCache = false,
}) => (items: items, ignored: ignored, fromCache: fromCache);

/// Lido em fevereiro de 2027: abre em 2026, ano fechado.
Future<void> _pump(
  WidgetTester tester, {
  List<NewRouteModal> routes = const [],
  List<Supply> supplies = const [],
  List<Maintenance> maintenances = const [],
  int ignored = 0,
  bool fromCache = false,
  DateTime? today,
  Future<CollectionRead<NewRouteModal>?> Function(String uid)? routesLoader,
  Future<CollectionRead<Supply>?> Function(String uid)? suppliesLoader,
  Future<void> Function(BuildContext, MeiReport)? expensesOpener,
  Future<void> Function(Uint8List, String, {required Rect? origin})? pdfSharer,
}) async {
  tester.view.physicalSize = const Size(400, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      home: MeiReportScreen(
        uid: 'u1',
        driverName: 'Ana',
        clock: () => today ?? DateTime(2027, 2, 10),
        routesLoader:
            routesLoader ??
            (_) async => _read(routes, ignored: ignored, fromCache: fromCache),
        suppliesLoader:
            suppliesLoader ??
            (_) async => _read(supplies, fromCache: fromCache),
        maintenancesLoader: (_) async =>
            _read(maintenances, fromCache: fromCache),
        expensesOpener: expensesOpener,
        pdfSharer: pdfSharer,
      ),
    ),
  );
}

String _text(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data!;

bool _pdfEnabled(WidgetTester tester) =>
    tester
        .widget<FormPrimaryButton>(find.byKey(const Key('mei-pdf')))
        .onPressed !=
    null;

/// O valor em reais de uma linha do cartão.
Finder _money(String key, String value) =>
    find.descendant(of: find.byKey(Key(key)), matching: find.text(value));

void main() {
  testWidgets('a DASN leva o faturamento bruto, com os gastos à parte', (
    tester,
  ) async {
    await _pump(
      tester,
      routes: [
        _route(id: 'a', value: 41900),
        _route(id: 'b', value: 18320, company: Company.amazon),
        _route(id: 'c', value: 8200, status: StatusRoute.concluido),
      ],
      supplies: [
        _supply(id: 'a', value: 8200, hasInvoice: true),
        _supply(id: 'b', value: 1640),
      ],
    );
    await tester.pumpAndSettle();

    expect(_text(tester, 'mei-year'), '2026');
    expect(_text(tester, 'mei-revenue'), 'R\$ 68.420,00');
    expect(_text(tester, 'mei-limit-percent'), '84% do teto');
    expect(
      _text(tester, 'mei-limit'),
      'Faltam R\$\u00A012.580,00 para o teto de R\$\u00A081.000,00.',
    );
    expect(_money('mei-company-amazon', 'R\$ 18.320,00'), findsOneWidget);
    expect(_money('mei-company-shopee', 'R\$ 0,00'), findsOneWidget);
    expect(_money('mei-unpaid', 'R\$ 8.200,00'), findsOneWidget);
    expect(_money('mei-fuel', 'R\$ 9.840,00'), findsOneWidget);
    expect(_money('mei-with-invoice', 'R\$ 8.200,00'), findsOneWidget);
    expect(_money('mei-without-invoice', 'R\$ 1.640,00'), findsOneWidget);
    expect(_money('mei-difference', 'R\$ 60.220,00'), findsOneWidget);
  });

  testWidgets('carregando não mostra número nenhum', (tester) async {
    final pending = Completer<CollectionRead<NewRouteModal>?>();
    await _pump(tester, routesLoader: (_) => pending.future);
    await tester.pump();

    expect(find.byKey(const Key('mei-loading')), findsOneWidget);
    expect(find.textContaining('R\$'), findsNothing);

    pending.complete(_read([_route()]));
    await tester.pumpAndSettle();
    expect(_text(tester, 'mei-revenue'), 'R\$ 1.000,00');
  });

  testWidgets('uma leitura que falha não mostra a metade, e dá para repetir', (
    tester,
  ) async {
    var calls = 0;
    await _pump(
      tester,
      routes: [_route()],
      suppliesLoader: (_) async => calls++ == 0 ? null : _read([_supply()]),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('mei-failed')), findsOneWidget);
    expect(find.textContaining('R\$'), findsNothing);

    await tester.tap(find.byKey(const Key('mei-retry')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('mei-failed')), findsNothing);
    expect(_text(tester, 'mei-revenue'), 'R\$ 1.000,00');
  });

  testWidgets('sem conexão mostra o que há e diz que pode faltar', (
    tester,
  ) async {
    await _pump(tester, routes: [_route()], fromCache: true);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('mei-offline')), findsOneWidget);
    expect(_text(tester, 'mei-revenue'), 'R\$ 1.000,00');
    expect(_pdfEnabled(tester), isFalse);
  });

  testWidgets('cache vazio é falha, e não ano sem faturamento', (tester) async {
    await _pump(tester, fromCache: true);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('mei-failed')), findsOneWidget);
    expect(find.byKey(const Key('mei-empty')), findsNothing);
  });

  testWidgets('as setas vão do primeiro registro ao ano corrente', (
    tester,
  ) async {
    await _pump(
      tester,
      routes: [
        _route(id: 'a', value: 100, startAt: DateTime(2025, 11, 3, 8)),
        _route(id: 'b', value: 200),
      ],
    );
    await tester.pumpAndSettle();

    bool enabled(String key) =>
        tester.widget<IconButton>(find.byKey(Key(key))).onPressed != null;

    expect(_text(tester, 'mei-revenue'), 'R\$ 200,00');

    await tester.tap(find.byKey(const Key('mei-year-back')));
    await tester.pumpAndSettle();
    expect(_text(tester, 'mei-year'), '2025');
    expect(_text(tester, 'mei-revenue'), 'R\$ 100,00');
    expect(enabled('mei-year-back'), isFalse);

    await tester.tap(find.byKey(const Key('mei-year-forward')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('mei-year-forward')));
    await tester.pumpAndSettle();
    expect(_text(tester, 'mei-empty'), 'Nenhum registro em 2027.');
    expect(enabled('mei-year-forward'), isFalse);
  });

  testWidgets('os meses abrem no cartão, só até o mês corrente', (
    tester,
  ) async {
    await _pump(tester, routes: [_route()], today: DateTime(2026, 9, 15));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('mei-month-8')), findsNothing);
    await tester.tap(find.byKey(const Key('mei-months')));
    await tester.pumpAndSettle();

    expect(_money('mei-month-8', 'R\$ 1.000,00'), findsOneWidget);
    expect(find.byKey(const Key('mei-month-9')), findsOneWidget);
    expect(find.byKey(const Key('mei-month-10')), findsNothing);
  });

  testWidgets('o que pode faltar está escrito', (tester) async {
    await _pump(
      tester,
      routes: [
        _route(id: 'a', startAt: DateTime(2026, 7, 5, 8)),
        _route(id: 'b'),
      ],
      supplies: [_supply()],
      ignored: 2,
      today: DateTime(2026, 8, 15),
    );
    await tester.pumpAndSettle();

    expect(find.text('Parcial, até 15/08/2026.'), findsOneWidget);
    expect(find.text('Sem rota registrada: janeiro a junho.'), findsOneWidget);
    expect(find.text('Sem gasto registrado: julho.'), findsOneWidget);
    expect(
      find.text('2 registros não puderam ser lidos e ficaram de fora.'),
      findsOneWidget,
    );
    for (final remark in meiRemarks) {
      expect(find.text(remark), findsOneWidget);
    }
  });

  testWidgets('o registro ilegível é dito também no ano vazio', (tester) async {
    await _pump(tester, ignored: 1);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('mei-empty')), findsOneWidget);
    expect(
      find.text('1 registro não pôde ser lido e ficou de fora.'),
      findsOneWidget,
    );
  });

  testWidgets('passar do teto diz a consequência de cada faixa', (
    tester,
  ) async {
    await _pump(tester, routes: [_route(value: 90000)]);
    await tester.pumpAndSettle();
    expect(
      _text(tester, 'mei-limit'),
      allOf(
        contains('Passou R\$\u00A09.000,00'),
        contains('1º de janeiro de 2027'),
        contains('contador'),
      ),
    );

    await tester.pumpWidget(const SizedBox());
    await _pump(tester, routes: [_route(value: 100000)]);
    await tester.pumpAndSettle();
    expect(
      _text(tester, 'mei-limit'),
      allOf(contains('Mais de 20%'), contains('desde 1º de janeiro de 2026')),
    );
  });

  testWidgets('de 2027 em diante, diz que o teto depende do orçamento', (
    tester,
  ) async {
    await _pump(
      tester,
      routes: [
        _route(),
        _route(id: 'b', startAt: DateTime(2027, 1, 5, 8)),
      ],
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('orçamento da União'), findsNothing);

    await tester.tap(find.byKey(const Key('mei-year-forward')));
    await tester.pumpAndSettle();
    expect(find.text(meiLimitCaveat(2027)!), findsOneWidget);
  });

  testWidgets('os sem nota abrem a lista, e na volta o relatório lê de novo', (
    tester,
  ) async {
    var marked = false;
    MeiReport? opened;
    await _pump(
      tester,
      routes: [_route()],
      suppliesLoader: (_) async => _read([
        _supply(id: 'a', value: 200, hasInvoice: marked),
        _supply(id: 'b', value: 50, hasInvoice: true),
      ]),
      expensesOpener: (_, report) async {
        opened = report;
        marked = true;
      },
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('mei-without-invoice')));
    await tester.pumpAndSettle();

    expect(opened!.pendingSupplies.map((s) => s.id), ['a']);
    expect(_money('mei-with-invoice', 'R\$ 250,00'), findsOneWidget);
    expect(_money('mei-without-invoice', 'R\$ 0,00'), findsOneWidget);
    // Sem nada para marcar, a linha não promete outra tela.
    expect(
      find.descendant(
        of: find.byKey(const Key('mei-without-invoice')),
        matching: find.byType(InkWell),
      ),
      findsNothing,
    );
  });

  testWidgets('em produção, os sem nota abrem a lista Gastos do ano', (
    tester,
  ) async {
    await _pump(tester, routes: [_route()], supplies: [_supply()]);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('mei-without-invoice')));
    await tester.pumpAndSettle();

    expect(find.text('Gastos'), findsOneWidget);
    expect(find.text('Sem nota marcada em 2026'), findsOneWidget);
    expect(find.byKey(const Key('expense-row-0')), findsOneWidget);
  });

  testWidgets('apagar o único registro de um ano tira o ano da tela', (
    tester,
  ) async {
    var deleted = false;
    await _pump(
      tester,
      today: DateTime(2026, 8, 15),
      routes: [_route()],
      suppliesLoader: (_) async =>
          _read([if (!deleted) _supply(date: '2025-11-01T10:00:00.000')]),
      expensesOpener: (_, _) async => deleted = true,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('mei-year-back')));
    await tester.pumpAndSettle();
    expect(_text(tester, 'mei-year'), '2025');

    await tester.tap(find.byKey(const Key('mei-without-invoice')));
    await tester.pumpAndSettle();

    expect(_text(tester, 'mei-year'), '2026');
  });

  testWidgets('o PDF sai com o ano no nome e a âncora do iPad', (tester) async {
    final uso = await fakeTelemetry(tester);
    final shared = <(Uint8List, String, Rect?)>[];
    final sheet = Completer<void>();
    await _pump(
      tester,
      routes: [_route()],
      pdfSharer: (bytes, name, {required origin}) {
        shared.add((bytes, name, origin));
        return sheet.future;
      },
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('mei-pdf')));
    await tester.pumpAndSettle();

    final (bytes, name, origin) = shared.single;
    expect(latin1.decode(bytes.sublist(0, 5)), '%PDF-');
    expect(name, 'Relatorio-MEI-2026.pdf');
    expect(uso.events.single.$1, 'mei_pdf');
    expect(origin, isNotNull);
    // Com a folha aberta, outro toque não abre uma segunda.
    expect(_pdfEnabled(tester), isFalse);

    sheet.complete();
    await tester.pumpAndSettle();
    expect(_pdfEnabled(tester), isTrue);
  });

  testWidgets('o PDF que falha avisa e deixa tentar de novo', (tester) async {
    await _pump(
      tester,
      routes: [_route()],
      pdfSharer: (_, _, {required origin}) async => throw Exception('x'),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('mei-pdf')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(
      find.text(
        'Não foi possível gerar o PDF. Tente novamente.',
        findRichText: true,
      ),
      findsOneWidget,
    );
    expect(_pdfEnabled(tester), isTrue);
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
  });

  testWidgets('relendo depois da lista, o PDF espera', (tester) async {
    final second = Completer<CollectionRead<Supply>?>();
    var calls = 0;
    await _pump(
      tester,
      routes: [_route()],
      suppliesLoader: (_) =>
          calls++ == 0 ? Future.value(_read([_supply()])) : second.future,
      expensesOpener: (_, _) async {},
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('mei-without-invoice')));
    await tester.pump();

    expect(_pdfEnabled(tester), isFalse);

    second.complete(_read([_supply(hasInvoice: true)]));
    await tester.pumpAndSettle();
    expect(_pdfEnabled(tester), isTrue);
  });

  testWidgets('com a fonte a 2x nada estoura', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await _pump(tester, routes: [_route(value: 98000)], supplies: [_supply()]);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}
