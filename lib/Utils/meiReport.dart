/// O Relatório do MEI: os números de um ano, separados por declaração.
///
/// A **DASN-SIMEI** (do CNPJ) pede só o faturamento bruto; o gasto real conta no
/// **Imposto de Renda** (do CPF). Este arquivo soma os dois, e não calcula
/// imposto nenhum. Ver `docs/specs/relatorio-mei.md`.
///
/// Três escolhas que valem para tudo aqui:
///
/// - **A provisão não entra.** Ela é estimativa por quilômetro e não tem nota; o
///   gasto é o que foi registrado em abastecimento, recarga e manutenção.
/// - **A conta é em centavos inteiros.** A comparação com o teto é exata, e
///   R$ 81.000,00 não pode passar dele por ruído de `double`.
/// - **O que falta é dito.** Um relatório incompleto faz declarar a menos, e é
///   para isso que existem [MeiReport.monthsWithoutRoute],
///   [MeiReport.monthsWithoutExpense] e [MeiReport.unreadable].
library;

import 'dart:math' as math;

import 'package:iter/Utils/collectionRead.dart';
import 'package:iter/Utils/currencyFormat.dart';
import 'package:iter/Utils/dated.dart';
import 'package:iter/Utils/expenseSummary.dart';
import 'package:iter/Utils/routeStats.dart';
import 'package:iter/Utils/routeStyle.dart' show monthLabel;
import 'package:iter/model/maintenance.dart';
import 'package:iter/model/newRouteModal.dart';
import 'package:iter/model/supply.dart';

// -------------------------------------------------------------------- Teto

/// Onde o faturamento do ano está em relação ao teto do MEI.
enum MeiLimitStatus {
  within,

  /// Até 20% acima: paga sobre o excesso e sai do MEI no ano seguinte.
  upTo20Over,

  /// Mais de 20% acima: sai do MEI retroativo a 1º de janeiro do próprio ano.
  moreThan20Over,
}

/// O teto do MEI comum num ano, em centavos.
///
/// 2027 vem do art. 2 da LC 238/2026, e 2028 em diante do § 1º do art. 18-A da
/// LC 123 que ela alterou. Os dois dependem de a renúncia constar na lei
/// orçamentária (art. 3), e é isso que [meiLimitCaveat] diz na tela e no PDF.
int meiLimitCents(int year) => switch (year) {
  < 2027 => 81000_00,
  2027 => 110000_00,
  _ => 140000_00,
};

/// O teto por mês de atividade, para quem abriu o MEI no próprio ano.
///
/// Tabela, e não divisão por doze: são os valores escritos na lei, já com o
/// arredondamento dela.
int meiMonthlyLimitCents(int year) => switch (year) {
  < 2027 => 6750_00,
  2027 => 9166_67,
  _ => 11666_67,
};

/// Exatamente o teto é dentro, e exatamente 20% acima é "até 20%".
MeiLimitStatus meiLimitStatus(int revenueCents, int year) {
  final limit = meiLimitCents(year);
  if (revenueCents <= limit) return MeiLimitStatus.within;
  return revenueCents * 100 <= limit * 120
      ? MeiLimitStatus.upTo20Over
      : MeiLimitStatus.moreThan20Over;
}

// --------------------------------------------------------------------- Ano

/// O ano em que o relatório abre.
///
/// De janeiro a maio, o ano anterior: é o que se está declarando, e o prazo da
/// DASN é 31 de maio. De junho em diante, o corrente. Nunca antes de
/// [firstYear], senão quem começou em fevereiro abriria num ano vazio.
int initialMeiYear(DateTime today, {required int firstYear}) =>
    math.max(today.month <= 5 ? today.year - 1 : today.year, firstYear);

/// O ano do registro mais antigo, ou o corrente sem registro nenhum.
///
/// É onde a seta ‹ para. Só conta o que o relatório conta: uma rota agendada e
/// nunca feita não abre um ano.
int firstMeiYear({
  required List<NewRouteModal> routes,
  required List<Supply> supplies,
  required List<Maintenance> maintenances,
  required DateTime today,
}) {
  final years = [
    for (final route in _earning(routes))
      if (!_isDateless(route)) route.startAt.year,
    for (final item in <Dated>[...supplies, ...maintenances])
      ?DateTime.tryParse(item.date)?.year,
  ];
  return years.fold(today.year, math.min);
}

// --------------------------------------------------------------- Relatório

/// Um mês do relatório. Todos os valores em centavos.
class MeiMonth {
  MeiMonth._(this.month);

  /// De 1 (janeiro) a 12.
  final int month;

  final revenueByCompany = {for (final company in Company.values) company: 0};
  int fuel = 0;
  int maintenance = 0;
  int withInvoice = 0;
  int withoutInvoice = 0;

  /// Quantas rotas e idas sem rota, e quantos gastos. A recarga grátis conta
  /// como gasto registrado: o mês não está em branco.
  int routes = 0;
  int expenses = 0;

  int get revenue => revenueByCompany.values.fold(0, (a, b) => a + b);
  int get spent => fuel + maintenance;
}

class MeiReport {
  MeiReport._({
    required this.year,
    required this.months,
    required this.until,
    required this.unpaid,
    required this.unreadable,
    required this.invoiced,
    required this.pendingSupplies,
    required this.pendingMaintenances,
    required this.lastMonth,
  });

  final int year;

  /// Os doze, de janeiro a dezembro, inclusive os vazios.
  final List<MeiMonth> months;

  /// Até que dia o relatório vale, quando o ano ainda não acabou. `null` em ano
  /// fechado.
  final DateTime? until;

  /// A parte do faturamento de rotas concluídas e ainda não pagas, em centavos.
  ///
  /// Está dentro de [revenue]. É o que mudaria se o ganho contasse pela data do
  /// pagamento, e não pela da rota.
  final int unpaid;

  /// Quantos registros ficaram de fora por não darem para ler, ou por não terem
  /// data. Não se sabe de que ano são, então o número aparece em todos.
  final int unreadable;

  /// Os gastos com nota, do mais antigo para o mais novo: a ordem de quem
  /// procura o papel numa pasta.
  final List<ExpenseRow> invoiced;

  /// Os gastos do ano sem nota marcada, para a lista Gastos abrir só com eles.
  final List<Supply> pendingSupplies;
  final List<Maintenance> pendingMaintenances;

  /// O último mês que já começou: 12 num ano fechado.
  final int lastMonth;

  bool get isPartial => until != null;

  /// O número da DASN: o faturamento **bruto**, sem desconto nenhum.
  int get revenue => _sum((month) => month.revenue);

  int get fuel => _sum((month) => month.fuel);
  int get maintenance => _sum((month) => month.maintenance);
  int get withInvoice => _sum((month) => month.withInvoice);
  int get withoutInvoice => _sum((month) => month.withoutInvoice);

  int revenueOf(Company company) =>
      _sum((month) => month.revenueByCompany[company]!);

  /// Faturamento menos os gastos **com nota**.
  ///
  /// Não se chama lucro, e não é o Lucro do Resumo: aquele desconta a provisão,
  /// que é estimativa. A conta aqui parte do faturamento, sem provisão dentro, e
  /// por isso não conta a gasolina duas vezes. Pode ser negativo.
  int get revenueMinusInvoiced => revenue - withInvoice;

  int get limit => meiLimitCents(year);
  MeiLimitStatus get limitStatus => meiLimitStatus(revenue, year);

  /// Quanto ainda cabe no teto. Negativo acima dele.
  int get limitLeft => limit - revenue;

  /// Nenhuma rota e nenhum gasto no ano.
  bool get isEmpty =>
      months.every((month) => month.routes == 0 && month.expenses == 0);

  /// Meses já começados sem rota registrada. Inclui os de antes do primeiro
  /// registro: quem trabalhou neles declararia a menos.
  List<int> get monthsWithoutRoute => [
    for (final month in months)
      if (month.month <= lastMonth && month.routes == 0) month.month,
  ];

  /// Meses com rota e nenhum gasto: rodou, e o combustível não está aqui.
  List<int> get monthsWithoutExpense => [
    for (final month in months)
      if (month.routes > 0 && month.expenses == 0) month.month,
  ];

  int _sum(int Function(MeiMonth month) of) =>
      months.fold(0, (total, month) => total + of(month));
}

/// Monta o relatório de [year] com as listas inteiras, de qualquer ano.
///
/// [ignored] é quantos documentos a leitura descartou
/// ([CollectionRead.ignored]).
MeiReport meiReport({
  required int year,
  required List<NewRouteModal> routes,
  required List<Supply> supplies,
  required List<Maintenance> maintenances,
  required DateTime today,
  int ignored = 0,
}) {
  final start = DateTime(year);
  final end = DateTime(year, 12, 31);
  final months = [for (var m = 1; m <= 12; m++) MeiMonth._(m)];

  final earning = _earning(routes);
  var unpaid = 0;
  for (final route in inPeriod(earning, start: start, end: end)) {
    final value = _cents(route.value);
    final month = months[route.startAt.month - 1];
    month.routes++;
    month.revenueByCompany[route.company] =
        month.revenueByCompany[route.company]! + value;
    if (route.status == StatusRoute.concluido) unpaid += value;
  }

  final yearSupplies = inPeriodByDate(supplies, start: start, end: end);
  final yearMaintenances = inPeriodByDate(maintenances, start: start, end: end);
  final rows = expenseRows(yearSupplies, yearMaintenances);
  for (final row in rows) {
    final value = _cents(row.value);
    final month = months[DateTime.parse(row.date).month - 1];
    month.expenses++;
    switch (row.kind) {
      case ExpenseKind.abastecimento:
        month.fuel += value;
      case ExpenseKind.manutencao:
        month.maintenance += value;
    }
    if (row.hasInvoice) {
      month.withInvoice += value;
    } else {
      month.withoutInvoice += value;
    }
  }

  final dateless =
      earning.where(_isDateless).length +
      <Dated>[
        ...supplies,
        ...maintenances,
      ].where((item) => DateTime.tryParse(item.date) == null).length;

  return MeiReport._(
    year: year,
    months: months,
    until: year == today.year ? today : null,
    unpaid: unpaid,
    unreadable: ignored + dateless,
    invoiced: [
      for (final row in rows.reversed)
        if (row.hasInvoice && !isFreeRecharge(row)) row,
    ],
    pendingSupplies: [
      for (final supply in yearSupplies)
        if (!supply.hasInvoice && supply.value > 0) supply,
    ],
    pendingMaintenances: [
      for (final item in yearMaintenances)
        if (!item.hasInvoice) item,
    ],
    lastMonth: year == today.year ? today.month : 12,
  );
}

/// O que entra no faturamento: concluída, paga e a ida sem rota — a mesma régua
/// do valor do Resumo (`companySummary`), para os dois totais baterem.
List<NewRouteModal> _earning(List<NewRouteModal> routes) => [
  ...realized(routes),
  ...noRouteTrips(routes),
];

/// Rota sem data nenhuma legível, que `NewRouteModal.fromMap` devolve em 1970.
///
/// Sem esta guarda a seta ‹ levaria até 1970, e o valor dela sumiria de todos
/// os anos sem aviso.
bool _isDateless(NewRouteModal route) => route.startAt.year <= 1970;

int _cents(double value) => (value * 100).round();

// ----------------------------------------------------------------- Leitura

/// O que a tela pode afirmar a partir das três leituras.
enum MeiSource {
  /// Uma delas falhou, ou só o cache respondeu e estava vazio.
  failed,

  /// Sem servidor: mostra o que há, avisa, e não gera PDF.
  cacheOnly,

  ready,
}

/// A regra do `getWeather`: "não sei" nunca vira "não há".
///
/// Basta **uma** leitura falhar para não haver relatório: só as rotas, sem os
/// gastos, sairiam com cara de ano completo. E offline, com as três vazias, o
/// `get()` responde do cache sem erro — isso é não saber.
MeiSource meiSourceOf(List<CollectionRead<Object>?> reads) {
  if (reads.any((read) => read == null)) return MeiSource.failed;
  if (!reads.any((read) => read!.fromCache)) return MeiSource.ready;
  return reads.every((read) => read!.items.isEmpty)
      ? MeiSource.failed
      : MeiSource.cacheOnly;
}

// ------------------------------------------------------------------ Textos
//
// Os da tela e os do PDF são os mesmos, para o documento não dizer menos do que
// a tela disse.

/// O que o ano [report] pode não ter, ou lista vazia.
List<String> meiWarnings(MeiReport report) {
  final until = report.until;
  final noRoute = report.monthsWithoutRoute;
  final noExpense = report.monthsWithoutExpense;
  final unreadable = report.unreadable;

  return [
    if (until != null) 'Parcial, até ${dayText(until)}.',
    if (noRoute.isNotEmpty) 'Sem rota registrada: ${monthsLabel(noRoute)}.',
    if (noExpense.isNotEmpty)
      'Sem gasto registrado: ${monthsLabel(noExpense)}.',
    if (unreadable == 1) '1 registro não pôde ser lido e ficou de fora.',
    if (unreadable > 1)
      '$unreadable registros não puderam ser lidos e ficaram de fora.',
  ];
}

/// O que vale para todo relatório: o que ele não separa e o que não traz.
const meiRemarks = [
  'Os gastos do carro estão inteiros, sem separar o uso pessoal.',
  'Só entram abastecimento, recarga e manutenção. Seguro, IPVA, celular e '
      'outros gastos não estão aqui.',
];

/// Onde o faturamento está em relação ao teto, com a consequência quando passa.
String meiLimitLabel(MeiReport report) {
  final limit = centsInline(report.limit);
  final left = report.limitLeft;

  return switch (report.limitStatus) {
    MeiLimitStatus.within when left == 0 => 'Chegou ao teto de $limit.',
    MeiLimitStatus.within =>
      'Faltam ${centsInline(left)} para o teto de $limit.',
    MeiLimitStatus.upTo20Over =>
      'Passou ${centsInline(-left)} do teto de $limit. Até 20% acima, há imposto '
          'sobre o excesso e a saída do MEI é em 1º de janeiro de '
          '${report.year + 1}. Procure um contador.',
    MeiLimitStatus.moreThan20Over =>
      'Passou ${centsInline(-left)} do teto de $limit. Mais de 20% acima, a '
          'saída do MEI vale desde 1º de janeiro de ${report.year}. Procure um '
          'contador.',
  };
}

/// O aviso dos tetos que dependem do orçamento, ou `null` até 2026.
///
/// Em 2026-12-15 nenhuma fonte confirmava a renúncia na lei orçamentária de
/// 2027. Mostrar R$ 110 mil como certo erra para o lado que agrada: quem parasse
/// nos 100 mil teria passado do teto antigo em mais de 20%. Confirmado um ano,
/// ele sai daqui.
String? meiLimitCaveat(int year) => year < 2027
    ? null
    : 'O teto de ${centsInline(meiLimitCents(year))} só vale se o orçamento da '
          'União de $year incluir a mudança. Confirme antes de contar com ele.';

/// Quanto do teto já foi, em porcentagem inteira e **para baixo**: 99,99% não
/// pode dizer 100%.
int meiLimitPercent(MeiReport report) => report.revenue * 100 ~/ report.limit;

/// `R$ 1.234,56`, a partir de centavos.
String centsLabel(int cents) =>
    CurrencyFormatterHelper.formatMoney(cents / 100);

/// [centsLabel] para o meio de uma frase: o espaço não quebra, e o "R$" não fica
/// no fim de uma linha com o número na outra.
String centsInline(int cents) => centsLabel(cents).replaceAll(' ', '\u00A0');

/// `janeiro a junho`, `março`, `janeiro, março e julho a setembro`.
///
/// Meses seguidos viram intervalo a partir de **três**: "janeiro a fevereiro" é
/// mais comprido que "janeiro e fevereiro" e diz o mesmo.
String monthsLabel(List<int> months) {
  final parts = <String>[];
  for (var i = 0; i < months.length; i++) {
    var last = i;
    while (last + 1 < months.length && months[last + 1] == months[last] + 1) {
      last++;
    }
    if (last - i >= 2) {
      parts.add('${_monthName(months[i])} a ${_monthName(months[last])}');
      i = last;
    } else {
      parts.add(_monthName(months[i]));
    }
  }

  if (parts.length < 2) return parts.join();
  return '${parts.sublist(0, parts.length - 1).join(', ')} e ${parts.last}';
}

String _monthName(int month) => monthLabel(month).toLowerCase();
