import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/companySummary.dart';
import 'package:iter/Utils/meiReport.dart';
import 'package:iter/Utils/routeStats.dart';
import 'package:iter/model/maintenance.dart';
import 'package:iter/model/newRouteModal.dart';
import 'package:iter/model/supply.dart';

NewRouteModal _route({
  String id = 'r1',
  Company company = Company.mercadolivre,
  StatusRoute status = StatusRoute.pago,
  double value = 250,
  DateTime? startAt,
  RouteProvision? provision,
  NoRoutePayment? noRoutePayment,
}) {
  final start = startAt ?? DateTime(2026, 8, 10, 8);
  return NewRouteModal(
    id: id,
    company: company,
    dateRoute: '10/08/2026',
    weekday: start.weekday,
    status: status,
    value: value,
    kmInitial: 100,
    kmFinal: 150,
    startAt: start,
    provision: provision,
    noRoutePayment: noRoutePayment,
    createdAt: '2026-08-10T09:00:00.000',
  );
}

Supply _supply({
  String id = 's1',
  double value = 200,
  bool hasInvoice = false,
  SupplyFuel fuel = SupplyFuel.gasolina,
  String date = '2026-08-11T10:00:00.000',
}) => Supply(
  id: id,
  value: value,
  liters: 30,
  fuel: fuel,
  hasInvoice: hasInvoice,
  date: date,
  createdAt: date,
);

Maintenance _maintenance({
  String id = 'm1',
  double value = 120,
  bool hasInvoice = false,
  String date = '2026-08-12T10:00:00.000',
}) => Maintenance(
  id: id,
  value: value,
  hasInvoice: hasInvoice,
  date: date,
  createdAt: date,
);

const _provision = RouteProvision(
  vehicleId: 'v1',
  km: 50,
  fuel: 35,
  parts: {'Pneu': 5},
  totalParts: 5,
  calculatedAt: '2026-08-10T20:00:00.000',
);

/// Ano fechado por padrão: lido em fevereiro de 2027.
MeiReport _report({
  int year = 2026,
  List<NewRouteModal> routes = const [],
  List<Supply> supplies = const [],
  List<Maintenance> maintenances = const [],
  DateTime? today,
  int ignored = 0,
}) => meiReport(
  year: year,
  routes: routes,
  supplies: supplies,
  maintenances: maintenances,
  today: today ?? DateTime(2027, 2, 10),
  ignored: ignored,
);

/// Todos os números que a tela e o PDF mostram.
List<Object?> _numbers(MeiReport r) => [
  r.revenue,
  r.unpaid,
  r.fuel,
  r.maintenance,
  r.withInvoice,
  r.withoutInvoice,
  r.revenueMinusInvoiced,
  for (final company in Company.values) r.revenueOf(company),
  for (final month in r.months) ...[month.revenue, month.spent],
];

void main() {
  group('o faturamento', () {
    test('é da rota que aconteceu, e não da agendada', () {
      final report = _report(
        routes: [
          _route(id: 'a', status: StatusRoute.agendado, value: 1),
          _route(id: 'b', status: StatusRoute.andamento, value: 2),
          _route(id: 'c', status: StatusRoute.concluido, value: 100),
          _route(id: 'd', status: StatusRoute.pago, value: 200),
          _route(id: 'e', status: StatusRoute.semRota, value: 40),
        ],
      );

      expect(report.revenue, 340_00);
      // Só a concluída: a ida sem rota nasce paga.
      expect(report.unpaid, 100_00);
    });

    test('a ida sem rota entra pelo que foi pago, e não pelo valor cheio', () {
      final report = _report(
        routes: [
          _route(
            status: StatusRoute.semRota,
            value: 100,
            noRoutePayment: const NoRoutePayment(
              grossValue: 250,
              percent: 40,
              appliedAt: '2026-08-10T20:00:00.000',
            ),
          ),
        ],
      );

      expect(report.revenue, 100_00);
    });

    test('bate com o Resumo do mesmo período', () {
      final routes = [
        _route(id: 'a', value: 249.90, startAt: DateTime(2026, 1, 1, 6)),
        _route(id: 'b', value: 180.35, status: StatusRoute.concluido),
        _route(id: 'c', value: 99.96, status: StatusRoute.semRota),
        _route(id: 'd', value: 500, status: StatusRoute.agendado),
        _route(id: 'e', value: 310, startAt: DateTime(2025, 12, 31, 22)),
      ];
      final summary = companySummary(
        inPeriod(routes, start: DateTime(2026), end: DateTime(2026, 12, 31)),
      );

      expect(_report(routes: routes).revenue, (summary.value * 100).round());
    });

    test('vai para o mês e a empresa da rota', () {
      final report = _report(
        routes: [
          _route(id: 'a', value: 100, startAt: DateTime(2026, 3, 5, 8)),
          _route(
            id: 'b',
            value: 50,
            company: Company.amazon,
            startAt: DateTime(2026, 3, 6, 8),
          ),
          _route(id: 'c', value: 30, startAt: DateTime(2026, 4, 1, 8)),
        ],
      );

      final march = report.months[2];
      expect(march.month, 3);
      expect(march.revenueByCompany[Company.mercadolivre], 100_00);
      expect(march.revenueByCompany[Company.amazon], 50_00);
      expect(march.revenue, 150_00);
      expect(report.months[3].revenue, 30_00);
      expect(report.revenueOf(Company.mercadolivre), 130_00);
      expect(report.revenueOf(Company.shopee), 0);
    });

    test('o ano é o dia em que a rota começou, nas duas bordas', () {
      final routes = [
        _route(id: 'a', value: 1, startAt: DateTime(2025, 12, 31, 23, 59)),
        _route(id: 'b', value: 10, startAt: DateTime(2026)),
        // Começa às 22h do dia 31 e termina em 2027: é de 2026.
        _route(id: 'c', value: 100, startAt: DateTime(2026, 12, 31, 22)),
        _route(id: 'd', value: 1000, startAt: DateTime(2027)),
      ];

      expect(_report(routes: routes).revenue, 110_00);
    });

    test('exatamente o teto não passa dele por ruído de double', () {
      // A armadilha: somadas em `double`, 625 rotas de R$ 129,60 passam do teto.
      final values = List.filled(625, 129.60);
      expect(values.fold(0.0, (a, b) => a + b), greaterThan(81000));

      final report = _report(
        routes: [
          for (final (i, value) in values.indexed)
            _route(id: '$i', value: value),
        ],
      );

      expect(report.revenue, 81000_00);
      expect(report.limitStatus, MeiLimitStatus.within);
    });
  });

  group('os gastos', () {
    test('com nota e sem nota são dois totais', () {
      final report = _report(
        supplies: [
          _supply(id: 'a', value: 200, hasInvoice: true),
          _supply(id: 'b', value: 150),
        ],
        maintenances: [
          _maintenance(id: 'c', value: 120, hasInvoice: true),
          _maintenance(id: 'd', value: 80),
        ],
      );

      expect(report.fuel, 350_00);
      expect(report.maintenance, 200_00);
      expect(report.withInvoice, 320_00);
      expect(report.withoutInvoice, 230_00);
      expect(report.pendingSupplies.map((s) => s.id), ['b']);
      expect(report.pendingMaintenances.map((m) => m.id), ['d']);
    });

    test('a provisão não muda número nenhum', () {
      final plain = _report(
        routes: [_route()],
        supplies: [_supply(hasInvoice: true)],
      );
      final provisioned = _report(
        routes: [_route(provision: _provision)],
        supplies: [_supply(hasInvoice: true)],
      );

      expect(_numbers(provisioned), _numbers(plain));
    });

    test('gasto nenhum muda o número da DASN', () {
      final without = _report(routes: [_route()]);
      final withExpenses = _report(
        routes: [_route()],
        supplies: [_supply(hasInvoice: true)],
        maintenances: [_maintenance(hasInvoice: true)],
      );

      expect(withExpenses.revenue, without.revenue);
      expect(withExpenses.limitLeft, without.limitLeft);
    });

    test('só o gasto com nota sai do faturamento, e pode passar dele', () {
      expect(
        _report(
          routes: [_route(value: 250)],
          supplies: [
            _supply(id: 'a', value: 100, hasInvoice: true),
            _supply(id: 'b', value: 70),
          ],
        ).revenueMinusInvoiced,
        150_00,
      );
      expect(
        _report(
          routes: [_route(value: 250)],
          maintenances: [_maintenance(value: 900, hasInvoice: true)],
        ).revenueMinusInvoiced,
        -650_00,
      );
    });

    test('a recarga grátis não é gasto com nota nem sem nota', () {
      final report = _report(
        routes: [_route()],
        supplies: [
          _supply(value: 0, fuel: SupplyFuel.eletrico),
          // Marcada por uma versão estranha: continua sem nada a comprovar.
          _supply(
            id: 's2',
            value: 0,
            fuel: SupplyFuel.eletrico,
            hasInvoice: true,
          ),
        ],
      );

      expect(report.withInvoice, 0);
      expect(report.withoutInvoice, 0);
      expect(report.pendingSupplies, isEmpty);
      expect(report.invoiced, isEmpty);
      // Mas é um registro: agosto não está sem gasto anotado.
      expect(report.monthsWithoutExpense, isEmpty);
    });

    test('a lista com nota vai do mais antigo para o mais novo', () {
      final report = _report(
        supplies: [
          _supply(id: 'dez', hasInvoice: true, date: '2026-12-01T10:00:00.000'),
          _supply(id: 'jan', hasInvoice: true, date: '2026-01-05T10:00:00.000'),
          _supply(id: 'sem', date: '2026-02-01T10:00:00.000'),
        ],
        maintenances: [
          _maintenance(
            id: 'jun',
            hasInvoice: true,
            date: '2026-06-01T10:00:00.000',
          ),
        ],
      );

      expect(report.invoiced.map((row) => row.id), ['jan', 'jun', 'dez']);
    });

    test('o gasto das 23h de 31 de dezembro é do ano', () {
      final report = _report(
        supplies: [
          _supply(id: 'a', value: 10, date: '2026-12-31T23:10:00.000'),
          _supply(id: 'b', value: 99, date: '2027-01-01T00:05:00.000'),
        ],
      );

      expect(report.fuel, 10_00);
      expect(report.months.last.fuel, 10_00);
    });
  });

  group('o teto', () {
    test('muda de ano para ano', () {
      expect(meiLimitCents(2025), 81000_00);
      expect(meiLimitCents(2026), 81000_00);
      expect(meiLimitCents(2027), 110000_00);
      expect(meiLimitCents(2028), 140000_00);
      expect(meiLimitCents(2031), 140000_00);
    });

    test('o teto que depende do orçamento é dito, e o de 2026 não', () {
      expect(meiLimitCaveat(2026), isNull);
      expect(
        meiLimitCaveat(2027),
        allOf(contains('110.000,00'), contains('União de 2027')),
      );
      expect(meiLimitCaveat(2028), contains('140.000,00'));
    });

    test('o mensal é o que a lei escreve', () {
      expect(meiMonthlyLimitCents(2026), 6750_00);
      expect(meiMonthlyLimitCents(2027), 9166_67);
      expect(meiMonthlyLimitCents(2028), 11666_67);
    });

    test('exatamente o teto é dentro, e exatamente 20% é até 20%', () {
      expect(meiLimitStatus(81000_00, 2026), MeiLimitStatus.within);
      expect(meiLimitStatus(81000_01, 2026), MeiLimitStatus.upTo20Over);
      expect(meiLimitStatus(97200_00, 2026), MeiLimitStatus.upTo20Over);
      expect(meiLimitStatus(97200_01, 2026), MeiLimitStatus.moreThan20Over);
      // O mesmo faturamento, no ano seguinte, cabe.
      expect(meiLimitStatus(97200_01, 2027), MeiLimitStatus.within);
    });

    test('o relatório diz quanto falta', () {
      final report = _report(routes: [_route(value: 68420)]);

      expect(report.limitLeft, 12580_00);
      expect(report.limitStatus, MeiLimitStatus.within);
    });
  });

  group('o ano', () {
    test('até maio abre no que se está declarando', () {
      expect(initialMeiYear(DateTime(2027, 1, 1), firstYear: 2026), 2026);
      expect(initialMeiYear(DateTime(2027, 5, 31), firstYear: 2026), 2026);
      expect(initialMeiYear(DateTime(2027, 6, 1), firstYear: 2026), 2027);
    });

    test('quem começou este ano não abre num ano vazio', () {
      expect(initialMeiYear(DateTime(2027, 3, 1), firstYear: 2027), 2027);
    });

    int first({
      List<NewRouteModal> routes = const [],
      List<Supply> supplies = const [],
    }) => firstMeiYear(
      routes: routes,
      supplies: supplies,
      maintenances: const [],
      today: DateTime(2027, 2, 10),
    );

    test('a seta para no registro mais antigo, rota ou gasto', () {
      expect(first(), 2027);
      expect(first(routes: [_route()]), 2026);
      expect(
        first(
          routes: [_route()],
          supplies: [_supply(date: '2025-11-01T10:00:00.000')],
        ),
        2025,
      );
    });

    test('rota agendada e registro sem data não abrem ano nenhum', () {
      expect(
        first(
          routes: [
            _route(status: StatusRoute.agendado, startAt: DateTime(2024, 3, 1)),
            _route(id: 'b', startAt: DateTime(1970)),
          ],
          supplies: [_supply(date: '')],
        ),
        2027,
      );
    });
  });

  group('o que falta', () {
    test('ano fechado cobra os doze meses; o corrente, só os começados', () {
      final routes = [_route()];

      expect(_report(routes: routes).monthsWithoutRoute, [
        1, 2, 3, 4, 5, 6, 7, 9, 10, 11, 12, //
      ]);
      expect(
        _report(
          routes: routes,
          today: DateTime(2026, 10, 2),
        ).monthsWithoutRoute,
        [1, 2, 3, 4, 5, 6, 7, 9, 10],
      );
    });

    test('mês com rota e sem gasto é dito; mês parado, não', () {
      final report = _report(
        routes: [
          _route(id: 'a', startAt: DateTime(2026, 7, 5)),
          _route(id: 'b', startAt: DateTime(2026, 8, 5)),
        ],
        supplies: [_supply()],
      );

      expect(report.monthsWithoutExpense, [7]);
    });

    test('parcial só no ano corrente', () {
      final today = DateTime(2026, 12, 15);

      expect(_report(today: today).until, today);
      expect(_report(today: today).isPartial, isTrue);
      expect(_report().isPartial, isFalse);
    });

    test('o ilegível e o sem data somam, e não entram no valor', () {
      final report = _report(
        routes: [
          _route(id: 'a'),
          _route(id: 'b', startAt: DateTime(1970)),
        ],
        supplies: [_supply(date: 'ontem')],
        ignored: 2,
      );

      expect(report.unreadable, 4);
      expect(report.revenue, 250_00);
      expect(report.fuel, 0);
    });

    test('vazio é sem rota e sem gasto', () {
      expect(_report().isEmpty, isTrue);
      expect(_report(supplies: [_supply()]).isEmpty, isFalse);
      expect(
        _report(routes: [_route(status: StatusRoute.agendado)]).isEmpty,
        isTrue,
      );
    });
  });

  group('a leitura', () {
    ({List<Object> items, int ignored, bool fromCache}) read(
      List<Object> items, {
      bool fromCache = false,
    }) => (items: items, ignored: 0, fromCache: fromCache);

    test('uma que falhou derruba o relatório inteiro', () {
      expect(
        meiSourceOf([
          read([1]),
          null,
          read([1]),
        ]),
        MeiSource.failed,
      );
    });

    test('com servidor, vazio é vazio de verdade', () {
      expect(meiSourceOf([read([]), read([]), read([])]), MeiSource.ready);
    });

    test('só cache mostra o que há, e cache vazio é não saber', () {
      expect(
        meiSourceOf([
          read([1], fromCache: true),
          read([], fromCache: true),
          read([], fromCache: true),
        ]),
        MeiSource.cacheOnly,
      );
      expect(
        meiSourceOf([for (var i = 0; i < 3; i++) read([], fromCache: true)]),
        MeiSource.failed,
      );
    });

    test('uma do cache basta para o aviso', () {
      expect(
        meiSourceOf([
          read([1]),
          read([1]),
          read([1], fromCache: true),
        ]),
        MeiSource.cacheOnly,
      );
    });
  });

  group('os textos', () {
    test('meses seguidos viram intervalo a partir de três', () {
      expect(monthsLabel([]), '');
      expect(monthsLabel([3]), 'março');
      expect(monthsLabel([1, 2]), 'janeiro e fevereiro');
      expect(monthsLabel([1, 2, 3, 4, 5, 6]), 'janeiro a junho');
      expect(monthsLabel([1, 3, 7, 8, 9]), 'janeiro, março e julho a setembro');
    });

    test('centavos viram reais', () {
      expect(centsLabel(0), 'R\$ 0,00');
      expect(centsLabel(68420_05), 'R\$ 68.420,05');
    });
  });
}
