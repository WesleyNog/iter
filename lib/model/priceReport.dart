/// Um relato de preço, lido de `gastop/{stationId}/precos`. Ver
/// `docs/specs/historico-de-precos.md`.
library;

import 'package:iter/model/supply.dart';

/// O preço do litro que alguém pagou num posto, num dia.
///
/// Só leitura: quem grava é `StationController.priceReport`, e o documento é
/// imutável pelas regras. O `uid` do documento não entra aqui de propósito —
/// a tela de histórico nunca mostra, guarda ou imprime quem relatou.
class PriceReport {
  const PriceReport({
    required this.price,
    required this.fuel,
    required this.at,
  });

  /// R$ por litro.
  final double price;

  final SupplyFuel fuel;

  /// A data do abastecimento. Relatos anteriores à spec de
  /// `postos-da-regiao.md` têm aqui a hora do registro.
  final DateTime at;

  /// O relato, ou `null` quando o documento não serve.
  ///
  /// `precos` é gravável por qualquer usuário logado, então um documento fora
  /// do formato é esperado, e ele nunca pode derrubar a lista. Por isso os
  /// tipos são conferidos aqui, e não com `as`, que lança.
  ///
  /// Combustível desconhecido é `null`, e não o `fallback` de `readEnum`: um
  /// GNV desenhado como gasolina seria preço errado no gráfico.
  static PriceReport? fromMap(Map<String, dynamic> map) {
    final rawPrice = map['price'];
    if (rawPrice is! num) return null;
    final price = rawPrice.toDouble();
    if (!price.isFinite || price <= 0) return null;

    final rawFuel = map['fuel'];
    if (rawFuel is! String) return null;
    final fuel = SupplyFuel.values.asNameMap()[rawFuel];
    if (fuel == null) return null;

    final rawAt = map['at'];
    if (rawAt is! String) return null;
    final at = DateTime.tryParse(rawAt);
    if (at == null) return null;

    return PriceReport(price: price, fuel: fuel, at: at);
  }
}

/// Os relatos de uma lista de documentos, sem os malformados, na mesma ordem.
List<PriceReport> parsePriceReports(Iterable<Map<String, dynamic>> maps) => [
  for (final map in maps) ?PriceReport.fromMap(map),
];
