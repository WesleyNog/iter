import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/priceHistory.dart';
import 'package:iter/model/priceReport.dart';
import 'package:iter/model/supply.dart';

final _now = DateTime(2026, 12, 14, 10);

PriceReport _report(
  double price,
  DateTime at, {
  SupplyFuel fuel = SupplyFuel.gasolina,
}) => PriceReport(price: price, fuel: fuel, at: at);

const _posto = FuelStation(
  id: 'way-1',
  name: 'Posto Aldeota',
  lat: -3.74,
  lng: -38.50,
);

const _outro = FuelStation(
  id: 'node-2',
  name: 'Posto Benfica',
  lat: -3.745,
  lng: -38.54,
);

var _ids = 0;

/// Um abastecimento de [liters] litros a [price] o litro.
Supply _supply(
  double? price,
  DateTime date, {
  double? liters = 40,
  SupplyFuel fuel = SupplyFuel.gasolina,
  FuelStation? station = _posto,
}) => Supply(
  id: 's${_ids++}',
  value: price == null ? 200 : price * (liters ?? 1),
  liters: price == null ? null : liters,
  fuel: fuel,
  station: station,
  date: date.toIso8601String(),
  createdAt: date.toIso8601String(),
);

DatedPrice _p(double price, DateTime at) => (at: at, price: price);

void main() {
  group('janela', () {
    test('começa no mesmo dia do ano passado, pelo construtor', () {
      expect(historySince(_now), DateTime(2025, 12, 14));
    });

    test('a borda de 12 meses entra, a véspera não, e o futuro não', () {
      final reports = [
        _report(6.00, DateTime(2025, 12, 14)),
        _report(6.10, DateTime(2025, 12, 13, 23, 59)),
        _report(6.20, DateTime(2026, 12, 14, 23, 59)),
        _report(6.30, DateTime(2026, 12, 15, 0, 1)),
      ];

      final prices = reportPrices(
        reports,
        fuel: SupplyFuel.gasolina,
        now: _now,
      );

      expect(prices.map((p) => p.price), [6.00, 6.20]);
    });
  });

  group('mediana por dia', () {
    test('ímpar: o do meio; par: a média dos dois do meio', () {
      expect(medianOf([6.29, 5.99, 6.09]), 6.09);
      expect(medianOf([6.00, 6.40, 6.10, 6.20]), closeTo(6.15, 1e-9));
      expect(medianOf(const []), isNull);
    });

    test('um ponto por dia, pela data local, em ordem', () {
      final points = dailyMedian([
        _p(6.40, DateTime(2026, 12, 10, 23, 50)),
        _p(6.00, DateTime(2026, 12, 10, 7)),
        _p(6.10, DateTime(2026, 12, 10, 12)),
        _p(5.90, DateTime(2026, 12, 9, 8)),
        _p(6.30, DateTime(2026, 12, 11, 0, 5)),
      ]);

      expect(points.map((p) => p.day), [
        DateTime(2026, 12, 9),
        DateTime(2026, 12, 10),
        DateTime(2026, 12, 11),
      ]);
      expect(points.map((p) => p.price), [5.90, 6.10, 6.30]);
      expect(points.map((p) => p.count), [1, 3, 1]);
    });

    test('só o combustível pedido', () {
      final prices = reportPrices(
        [
          _report(6.29, DateTime(2026, 12, 10)),
          _report(4.59, DateTime(2026, 12, 10), fuel: SupplyFuel.etanol),
        ],
        fuel: SupplyFuel.etanol,
        now: _now,
      );

      expect(prices.map((p) => p.price), [4.59]);
    });
  });

  group('seus abastecimentos', () {
    test('só deste posto, deste combustível e da janela', () {
      final own = ownPrices(
        [
          _supply(6.29, DateTime(2026, 12, 10)),
          _supply(6.19, DateTime(2026, 12, 10), station: _outro),
          _supply(4.59, DateTime(2026, 12, 10), fuel: SupplyFuel.etanol),
          _supply(5.99, DateTime(2025, 11, 1)),
          _supply(6.09, DateTime(2026, 12, 1), station: null),
        ],
        stationId: _posto.id,
        fuel: SupplyFuel.gasolina,
        now: _now,
      );

      expect(own.prices.map((p) => p.price), [closeTo(6.29, 1e-9)]);
      expect(own.withoutLiters, 0);
    });

    // A frase "N abastecimentos sem litros ficaram de fora" conta só os que
    // estariam neste gráfico: outro posto ou outro combustível não faltam aqui.
    test('conta os sem litros que seriam deste gráfico', () {
      final own = ownPrices(
        [
          _supply(6.29, DateTime(2026, 12, 10)),
          _supply(null, DateTime(2026, 12, 11)),
          _supply(null, DateTime(2026, 12, 12)),
          _supply(null, DateTime(2026, 12, 12), station: _outro),
          _supply(null, DateTime(2026, 12, 12), fuel: SupplyFuel.etanol),
          _supply(null, DateTime(2025, 1, 1)),
        ],
        stationId: _posto.id,
        fuel: SupplyFuel.gasolina,
        now: _now,
      );

      expect(own.prices, hasLength(1));
      expect(own.withoutLiters, 2);
    });

    test('data ilegível não vira ponto nem quebra', () {
      final broken = Supply(
        id: 'x',
        value: 250,
        liters: 40,
        station: _posto,
        date: 'ontem',
        createdAt: 'ontem',
      );

      final own = ownPrices(
        [broken],
        stationId: _posto.id,
        fuel: SupplyFuel.gasolina,
        now: _now,
      );

      expect(own.prices, isEmpty);
    });
  });

  group('fora da curva', () {
    // Referência 6,00: até 30% para cada lado fica, além disso sai.
    test('30% da mediana fica, além disso sai', () {
      final prices = [
        _p(6.00, DateTime(2026, 12, 1)),
        _p(6.00, DateTime(2026, 12, 2)),
        _p(7.80, DateTime(2026, 12, 3)),
        _p(7.81, DateTime(2026, 12, 4)),
        _p(4.20, DateTime(2026, 12, 5)),
        _p(4.19, DateTime(2026, 12, 6)),
      ];

      final result = dropOutliers(prices, 6.00);

      expect(result.kept.map((p) => p.price), [6.00, 6.00, 7.80, 4.20]);
      expect(result.dropped, 2);
    });

    // Com dois preços, a mediana fica no meio deles e não diz qual está
    // errado: cortar tiraria os dois.
    test('com menos de três preços, não há referência', () {
      expect(outlierReference([_p(5.90, _now)], [_p(59.0, _now)]), isNull);
      expect(
        outlierReference([_p(5.90, _now), _p(6.00, _now)], [_p(59.0, _now)]),
        6.00,
      );
    });

    // Os litros digitados errados (4 em vez de 40) dão um preço dez vezes
    // maior. A referência é a mesma para os dois gráficos.
    test('o seu abastecimento digitado errado sai do seu gráfico', () {
      final history = fuelHistory(
        fuel: SupplyFuel.gasolina,
        stationId: _posto.id,
        now: _now,
        reports: [
          _report(6.19, DateTime(2026, 12, 1)),
          _report(6.29, DateTime(2026, 12, 5)),
          _report(6.39, DateTime(2026, 12, 9)),
        ],
        supplies: [
          _supply(6.29, DateTime(2026, 12, 5)),
          _supply(62.9, DateTime(2026, 12, 7)),
        ],
      );

      expect(history.mine.map((p) => p.price), [closeTo(6.29, 1e-9)]);
      expect(history.droppedMine, 1);
      expect(history.droppedAll, 0);
      expect(history.all, hasLength(3));
    });
  });

  group('escala comum', () {
    test('as duas séries, com margem, arredondada para R\$ 0,10', () {
      final scale = sharedScale(
        [(day: DateTime(2026, 11, 2), price: 6.29, count: 2)],
        [(day: DateTime(2026, 10, 20), price: 5.89, count: 1)],
        now: _now,
      );

      expect(scale, isNotNull);
      expect(scale!.first, DateTime(2026, 10, 20));
      expect(scale.last, DateTime(2026, 12, 14));
      expect(scale.minY, closeTo(5.80, 1e-9));
      expect(scale.maxY, closeTo(6.40, 1e-9));
    });

    test('um preço só ainda tem altura', () {
      final scale = sharedScale(
        [(day: DateTime(2026, 12, 1), price: 6.00, count: 1)],
        const [],
        now: _now,
      );

      expect(scale!.minY, closeTo(5.90, 1e-9));
      expect(scale.maxY, closeTo(6.10, 1e-9));
    });

    test('sem ponto nenhum, sem escala', () {
      expect(sharedScale(const [], const [], now: _now), isNull);
    });

    test('o índice do dia atravessa meses', () {
      expect(dayIndex(DateTime(2026, 10, 20), DateTime(2026, 10, 20)), 0);
      expect(dayIndex(DateTime(2026, 10, 20), DateTime(2026, 11, 2)), 13);
      expect(dayIndex(DateTime(2025, 12, 14), DateTime(2026, 12, 14)), 365);
    });
  });

  group('combustível inicial', () {
    const todos = [SupplyFuel.gasolina, SupplyFuel.etanol, SupplyFuel.diesel];

    test('o que quem abriu informou vem primeiro', () {
      expect(
        initialFuel(
          asked: SupplyFuel.etanol,
          vehicle: SupplyFuel.gasolina,
          available: todos,
        ),
        SupplyFuel.etanol,
      );
    });

    test('depois o do veículo', () {
      expect(
        initialFuel(
          vehicle: SupplyFuel.diesel,
          lastOwn: SupplyFuel.gasolina,
          available: todos,
        ),
        SupplyFuel.diesel,
      );
    });

    // Flex e "sem veículo" chegam aqui como `null`.
    test('flex: o do seu último abastecimento no posto', () {
      expect(
        initialFuel(lastOwn: SupplyFuel.etanol, available: todos),
        SupplyFuel.etanol,
      );
    });

    test('um candidato sem dado é pulado', () {
      expect(
        initialFuel(
          asked: SupplyFuel.diesel,
          vehicle: SupplyFuel.etanol,
          available: const [SupplyFuel.gasolina, SupplyFuel.etanol],
        ),
        SupplyFuel.etanol,
      );
    });

    test('sem candidato: o primeiro com dado; sem dado: nenhum', () {
      expect(
        initialFuel(available: const [SupplyFuel.etanol, SupplyFuel.diesel]),
        SupplyFuel.etanol,
      );
      expect(initialFuel(available: const []), isNull);
    });

    test('o último abastecimento é o deste posto, pela data', () {
      final supplies = [
        _supply(4.59, DateTime(2026, 12, 1), fuel: SupplyFuel.etanol),
        _supply(6.29, DateTime(2026, 11, 1)),
        _supply(5.99, DateTime(2026, 12, 10), station: _outro),
      ];

      expect(lastOwnFuel(supplies, _posto.id), SupplyFuel.etanol);
      expect(lastOwnFuel(supplies, 'way-999'), isNull);
    });
  });

  group('o que a leitura respondeu', () {
    test('null é falha', () {
      expect(sourceOf<int>(null), HistorySource.failed);
    });

    // Offline, o `get()` responde do cache sem erro, e o cache pode estar
    // vazio: "não sei", e não "ninguém relatou".
    test('vazio vindo só do cache é falha', () {
      expect(sourceOf((items: <int>[], fromCache: true)), HistorySource.failed);
    });

    test('com algo vindo só do cache desenha, avisando', () {
      expect(sourceOf((items: [1], fromCache: true)), HistorySource.cacheOnly);
    });

    test('do servidor, vazio ou não, é resposta', () {
      expect(sourceOf((items: <int>[], fromCache: false)), HistorySource.ready);
      expect(sourceOf((items: [1], fromCache: false)), HistorySource.ready);
    });
  });

  group('o posto inteiro', () {
    test('só os combustíveis da bomba com dado, na ordem da bomba', () {
      final history = stationHistory(
        stationId: _posto.id,
        now: _now,
        reports: [
          _report(5.89, DateTime(2026, 12, 1), fuel: SupplyFuel.diesel),
          _report(6.29, DateTime(2026, 12, 1)),
        ],
        supplies: [
          _supply(4.59, DateTime(2026, 12, 2), fuel: SupplyFuel.etanol),
        ],
      );

      expect(history.keys, [
        SupplyFuel.gasolina,
        SupplyFuel.etanol,
        SupplyFuel.diesel,
      ]);
      expect(history[SupplyFuel.etanol]!.all, isEmpty);
      expect(history[SupplyFuel.etanol]!.mine, hasLength(1));
    });

    // Uma das leituras falhou: a outra continua desenhando o que sabe.
    test('uma fonte que falhou não apaga a outra', () {
      final history = stationHistory(
        stationId: _posto.id,
        now: _now,
        reports: null,
        supplies: [_supply(6.29, DateTime(2026, 12, 2))],
      );

      expect(history.keys, [SupplyFuel.gasolina]);
      expect(history[SupplyFuel.gasolina]!.mine, hasLength(1));
    });

    test('sem nada, vazio', () {
      expect(
        stationHistory(
          stationId: _posto.id,
          now: _now,
          reports: const [],
          supplies: const [],
        ),
        isEmpty,
      );
    });

    test('os relatos usados em "todos"', () {
      final history = fuelHistory(
        fuel: SupplyFuel.gasolina,
        stationId: _posto.id,
        now: _now,
        reports: [
          _report(6.19, DateTime(2026, 12, 1, 8)),
          _report(6.29, DateTime(2026, 12, 1, 9)),
          _report(6.39, DateTime(2026, 12, 9)),
        ],
        supplies: const [],
      );

      expect(history.reportCount, 3);
      expect(history.all, hasLength(2));
    });
  });
}
