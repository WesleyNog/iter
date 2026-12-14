/// "Histórico de preços": as regras que não precisam de tela nem de rede. Ver
/// `docs/specs/historico-de-precos.md`.
library;

import 'dart:collection';

import 'package:iter/model/priceReport.dart';
import 'package:iter/model/stationPrices.dart';
import 'package:iter/model/supply.dart';

/// Quanto um preço pode se afastar da mediana da janela antes de sair dos
/// gráficos.
///
/// Os litros digitados errados (4 em vez de 40) dão um preço dez vezes maior.
/// Sozinho num dia, a mediana do dia não o dilui, e como a escala dos dois
/// gráficos é comum, ele achataria as duas linhas. Trinta por cento fica bem
/// acima do que o preço real anda num ano e bem abaixo do erro de digitação.
const historyOutlierTolerance = 0.30;

/// Com menos preços que isto não há corte: com dois, a mediana fica no meio
/// deles e não diz qual está errado — cortar tiraria os dois.
const historyOutlierMinimum = 3;

/// Um preço com a sua data, de qualquer das duas fontes.
typedef DatedPrice = ({DateTime at, double price});

/// Um ponto do gráfico: um dia, a mediana dos preços dele e quantos eram.
typedef PricePoint = ({DateTime day, double price, int count});

/// Os limites que os **dois** gráficos recebem. Com escalas diferentes, 10
/// centavos parecem um salto num e uma reta no outro.
typedef HistoryScale = ({
  DateTime first,
  DateTime last,
  double minY,
  double maxY,
});

// ----------------------------------------------------------------- Leitura

/// O que uma leitura do Firestore trouxe: a lista e se ela veio **só** do cache.
typedef HistoryRead<T> = ({List<T> items, bool fromCache});

/// O que a tela pode afirmar a partir de uma leitura.
enum HistorySource {
  /// Não sei: a leitura falhou, ou o cache sem servidor estava vazio.
  failed,

  /// Sem servidor, mas o cache tinha algo: desenha, avisando que pode faltar.
  cacheOnly,

  /// O servidor respondeu. Vazio aqui é "não há", e não "não sei".
  ready,
}

/// A regra do `getWeather` aplicada ao `get()` do Firestore.
///
/// Offline, o `get()` responde do cache **sem erro**, e o cache pode estar
/// vazio. Ler isso como "ninguém relatou" seria afirmar o que não se sabe.
HistorySource sourceOf<T>(HistoryRead<T>? read) {
  if (read == null) return HistorySource.failed;
  if (!read.fromCache) return HistorySource.ready;
  return read.items.isEmpty ? HistorySource.failed : HistorySource.cacheOnly;
}

// ------------------------------------------------------------------ Janela

/// O começo da janela: o mesmo dia, um ano antes.
///
/// Pelo construtor, e nunca com `Duration` (ver "Filters" no `CLAUDE.md`). Num
/// 29 de fevereiro o construtor normaliza para 1º de março, um dia a menos de
/// janela, o que não muda nada num gráfico de um ano.
DateTime historySince(DateTime now) =>
    DateTime(now.year - 1, now.month, now.day);

/// A meia-noite local do dia de [at].
DateTime dayOf(DateTime at) => DateTime(at.year, at.month, at.day);

/// Quantos dias de [first] até [day]: o X do gráfico.
///
/// Em UTC, para uma mudança de horário de verão no meio não tirar uma hora — e
/// com ela um dia — da diferença.
int dayIndex(DateTime first, DateTime day) => DateTime.utc(
  day.year,
  day.month,
  day.day,
).difference(DateTime.utc(first.year, first.month, first.day)).inDays;

/// Dentro da janela: de [historySince] até o fim do dia de [now].
bool _inWindow(DateTime at, DateTime now) =>
    !at.isBefore(historySince(now)) && !dayOf(at).isAfter(dayOf(now));

// ------------------------------------------------------------------ Fontes

/// Os preços de [fuel] nos relatos de todos, dentro da janela.
List<DatedPrice> reportPrices(
  Iterable<PriceReport> reports, {
  required SupplyFuel fuel,
  required DateTime now,
}) => [
  for (final report in reports)
    if (report.fuel == fuel && _inWindow(report.at, now))
      (at: report.at, price: report.price),
];

/// Os preços de [fuel] nos abastecimentos do motorista em [stationId], dentro
/// da janela, e quantos deles ficaram de fora por não terem litros.
///
/// Só conta como "sem litros" o que estaria **neste** gráfico: outro posto ou
/// outro combustível não faltam aqui.
({List<DatedPrice> prices, int withoutLiters}) ownPrices(
  Iterable<Supply> supplies, {
  required String stationId,
  required SupplyFuel fuel,
  required DateTime now,
}) {
  final prices = <DatedPrice>[];
  var withoutLiters = 0;

  for (final supply in supplies) {
    if (supply.station?.id != stationId || supply.fuel != fuel) continue;
    final at = DateTime.tryParse(supply.date);
    if (at == null || !_inWindow(at, now)) continue;

    final price = supply.pricePerLiter;
    if (price == null || !price.isFinite || price <= 0) {
      withoutLiters++;
      continue;
    }
    prices.add((at: at, price: price));
  }

  return (prices: prices, withoutLiters: withoutLiters);
}

// ---------------------------------------------------------------- Mediana

/// A mediana, ou `null` sem valor nenhum. Com quantidade par, a média dos dois
/// do meio.
double? medianOf(Iterable<double> values) {
  final sorted = [...values]..sort();
  if (sorted.isEmpty) return null;
  final middle = sorted.length ~/ 2;
  return sorted.length.isOdd
      ? sorted[middle]
      : (sorted[middle - 1] + sorted[middle]) / 2;
}

/// Um ponto por dia: a mediana dos preços daquele dia, em ordem de data.
///
/// O dia é a data **local** do preço.
List<PricePoint> dailyMedian(Iterable<DatedPrice> prices) {
  final byDay = SplayTreeMap<DateTime, List<double>>();
  for (final price in prices) {
    byDay.putIfAbsent(dayOf(price.at), () => []).add(price.price);
  }

  return [
    for (final MapEntry(key: day, value: values) in byDay.entries)
      (day: day, price: medianOf(values)!, count: values.length),
  ];
}

// --------------------------------------------------------- Fora da curva

/// A referência do corte: a mediana das duas fontes juntas, ou `null` com
/// menos de [historyOutlierMinimum] preços.
///
/// Uma referência só para os dois gráficos, para o mesmo preço não entrar num
/// e sair do outro.
double? outlierReference(Iterable<DatedPrice> all, Iterable<DatedPrice> mine) {
  final prices = [for (final p in all) p.price, for (final p in mine) p.price];
  if (prices.length < historyOutlierMinimum) return null;
  return medianOf(prices);
}

/// Separa o que se afasta mais de [historyOutlierTolerance] de [reference].
/// Sem referência, nada sai.
({List<DatedPrice> kept, int dropped}) dropOutliers(
  List<DatedPrice> prices,
  double? reference,
) {
  if (reference == null) return (kept: prices, dropped: 0);

  // A folga de 1e-9 é a da aritmética de ponto flutuante: 7,80 − 6,00 sai
  // 1,7999…98, e 6,00 × 0,3 também, e "exatamente 30%" tem de ficar.
  final limit = reference * historyOutlierTolerance + 1e-9;
  final kept = [
    for (final p in prices)
      if ((p.price - reference).abs() <= limit) p,
  ];
  return (kept: kept, dropped: prices.length - kept.length);
}

// -------------------------------------------------------------- O posto

/// O que os dois gráficos de um combustível desenham.
class FuelHistory {
  const FuelHistory({
    required this.all,
    required this.mine,
    required this.droppedAll,
    required this.droppedMine,
    required this.withoutLiters,
  });

  /// "Todos os motoristas": a mediana por dia dos relatos.
  final List<PricePoint> all;

  /// "Seus abastecimentos": a mediana por dia dos seus.
  final List<PricePoint> mine;

  /// Relatos fora da curva (`historyOutlierTolerance`).
  final int droppedAll;

  /// Abastecimentos seus fora da curva.
  final int droppedMine;

  /// Abastecimentos seus sem litros, que não têm preço do litro.
  final int withoutLiters;

  /// Quantos relatos entraram em [all].
  int get reportCount => all.fold(0, (sum, p) => sum + p.count);

  /// Quantos abastecimentos seus entraram em [mine].
  int get supplyCount => mine.fold(0, (sum, p) => sum + p.count);

  bool get isEmpty => all.isEmpty && mine.isEmpty;
}

/// Os dois gráficos de [fuel] neste posto.
///
/// [reports] ou [supplies] `null` é uma leitura que falhou: a outra continua
/// desenhando o que sabe, e a tela diz qual falhou.
FuelHistory fuelHistory({
  required SupplyFuel fuel,
  required String stationId,
  required DateTime now,
  required List<PriceReport>? reports,
  required List<Supply>? supplies,
}) {
  final all = reportPrices(reports ?? const [], fuel: fuel, now: now);
  final own = ownPrices(
    supplies ?? const [],
    stationId: stationId,
    fuel: fuel,
    now: now,
  );

  final reference = outlierReference(all, own.prices);
  final keptAll = dropOutliers(all, reference);
  final keptMine = dropOutliers(own.prices, reference);

  return FuelHistory(
    all: dailyMedian(keptAll.kept),
    mine: dailyMedian(keptMine.kept),
    droppedAll: keptAll.dropped,
    droppedMine: keptMine.dropped,
    withoutLiters: own.withoutLiters,
  );
}

/// Os combustíveis da bomba ([pumpFuels]) com algum ponto, na ordem da bomba.
/// Vazio quando o posto não tem dado nenhum.
Map<SupplyFuel, FuelHistory> stationHistory({
  required String stationId,
  required DateTime now,
  required List<PriceReport>? reports,
  required List<Supply>? supplies,
}) => {
  for (final fuel in pumpFuels)
    if (fuelHistory(
          fuel: fuel,
          stationId: stationId,
          now: now,
          reports: reports,
          supplies: supplies,
        )
        case final history when !history.isEmpty)
      fuel: history,
};

// ------------------------------------------------------------------ Escala

/// Os limites comuns de [all] e [mine], ou `null` sem ponto nenhum.
///
/// - **X:** do primeiro ponto entre as duas até hoje. Com os 12 meses fixos,
///   um posto com três semanas de relato ficaria espremido no canto.
/// - **Y:** do menor ao maior preço, com 5 centavos de margem, arredondado
///   para R$ 0,10. Em centavos inteiros, para o arredondamento não errar por
///   ponto flutuante.
HistoryScale? sharedScale(
  List<PricePoint> all,
  List<PricePoint> mine, {
  required DateTime now,
}) {
  final points = [...all, ...mine];
  if (points.isEmpty) return null;

  var first = points.first.day;
  var low = points.first.price;
  var high = points.first.price;
  for (final p in points) {
    if (p.day.isBefore(first)) first = p.day;
    if (p.price < low) low = p.price;
    if (p.price > high) high = p.price;
  }

  final lowCents = ((low * 100).round() - 5) ~/ 10 * 10;
  final highCents = (((high * 100).round() + 5) / 10).ceil() * 10;

  return (
    first: first,
    last: dayOf(now),
    minY: (lowCents < 0 ? 0 : lowCents) / 100,
    maxY: highCents / 100,
  );
}

// ------------------------------------------------- Combustível inicial

/// O combustível com que a tela abre: o primeiro desta ordem que tiver dado.
///
/// 1. [asked], o que quem abriu informou (o formulário de abastecimento);
/// 2. [vehicle], o do veículo ativo quando ele obriga um — flex e "sem
///    veículo" chegam como `null`;
/// 3. [lastOwn], o do seu último abastecimento no posto;
/// 4. o primeiro de [available].
///
/// `null` só quando [available] é vazio.
SupplyFuel? initialFuel({
  SupplyFuel? asked,
  SupplyFuel? vehicle,
  SupplyFuel? lastOwn,
  required Iterable<SupplyFuel> available,
}) {
  for (final candidate in [asked, vehicle, lastOwn]) {
    if (candidate != null && available.contains(candidate)) return candidate;
  }
  return available.isEmpty ? null : available.first;
}

/// O combustível do seu abastecimento mais recente em [stationId], com ou sem
/// litros, ou `null` quando você nunca abasteceu ali.
SupplyFuel? lastOwnFuel(Iterable<Supply> supplies, String stationId) {
  Supply? latest;
  DateTime? latestAt;
  for (final supply in supplies) {
    if (supply.station?.id != stationId) continue;
    final at = DateTime.tryParse(supply.date);
    if (at == null) continue;
    if (latestAt == null || at.isAfter(latestAt)) {
      latest = supply;
      latestAt = at;
    }
  }
  return latest?.fuel;
}
