import 'package:flutter_test/flutter_test.dart';
import 'package:iter/model/priceReport.dart';
import 'package:iter/model/supply.dart';

void main() {
  group('PriceReport.fromMap', () {
    test('lê preço, combustível e data, e ignora o uid', () {
      final report = PriceReport.fromMap({
        'price': 6.29,
        'fuel': 'etanol',
        'at': '2026-12-14T08:12:03.000',
        'uid': 'alguém',
      });

      expect(report, isNotNull);
      expect(report!.price, 6.29);
      expect(report.fuel, SupplyFuel.etanol);
      expect(report.at, DateTime(2026, 12, 14, 8, 12, 3));
    });

    // O Firestore devolve `int` quando o valor não tem casa decimal.
    test('preço gravado como inteiro', () {
      final report = PriceReport.fromMap({
        'price': 6,
        'fuel': 'gasolina',
        'at': '2026-12-14T08:00:00.000',
      });

      expect(report?.price, 6.0);
    });

    // Relato de conta excluída perde o `uid` e continua sendo preço.
    test('sem uid continua valendo', () {
      final report = PriceReport.fromMap({
        'price': 6.29,
        'fuel': 'gasolina',
        'at': '2026-12-14T08:00:00.000',
      });

      expect(report, isNotNull);
    });

    // Um relato malformado é descartado, e nunca derruba a lista: a coleção é
    // gravável por qualquer usuário logado.
    test('malformado vira null, sem lançar', () {
      const at = '2026-12-14T08:00:00.000';
      final broken = <Map<String, dynamic>>[
        {'fuel': 'gasolina', 'at': at},
        {'price': '6,29', 'fuel': 'gasolina', 'at': at},
        {'price': 0, 'fuel': 'gasolina', 'at': at},
        {'price': -1.5, 'fuel': 'gasolina', 'at': at},
        {'price': double.nan, 'fuel': 'gasolina', 'at': at},
        {'price': double.infinity, 'fuel': 'gasolina', 'at': at},
        {'price': 6.29, 'at': at},
        {'price': 6.29, 'fuel': 'gnv', 'at': at},
        {'price': 6.29, 'fuel': 'gasolina'},
        {'price': 6.29, 'fuel': 'gasolina', 'at': 'ontem'},
        {'price': 6.29, 'fuel': 'gasolina', 'at': 1765700000},
      ];

      for (final map in broken) {
        expect(PriceReport.fromMap(map), isNull, reason: '$map');
      }
    });

    // `readEnum` cairia em gasolina: um GNV desenhado como gasolina é preço
    // errado no gráfico, e não falta de dado.
    test('combustível desconhecido não vira gasolina', () {
      final report = PriceReport.fromMap({
        'price': 4.99,
        'fuel': 'gnv',
        'at': '2026-12-14T08:00:00.000',
      });

      expect(report, isNull);
    });
  });

  group('parsePriceReports', () {
    test('descarta os malformados e mantém os bons, na ordem', () {
      final reports = parsePriceReports([
        {'price': 6.29, 'fuel': 'gasolina', 'at': '2026-12-10T08:00:00.000'},
        {'price': 'x', 'fuel': 'gasolina', 'at': '2026-12-11T08:00:00.000'},
        {'price': 4.59, 'fuel': 'etanol', 'at': '2026-12-12T08:00:00.000'},
      ]);

      expect(reports.map((r) => r.price), [6.29, 4.59]);
    });
  });
}
