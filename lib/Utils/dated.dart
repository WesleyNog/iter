/// O mínimo que um registro precisa para entrar num extrato: uma data e um id.
///
/// Existe porque abastecimento e manutenção são coisas diferentes que o app
/// trata igual em três lugares — ordenar, filtrar por período e listar juntos.
/// Sem isto, cada controller carregaria a própria cópia da mesma ordenação, e
/// uma delas um dia ficaria para trás.
library;

import 'package:flutter/foundation.dart';

abstract interface class Dated {
  String get id;

  /// ISO 8601. É o formato de propósito: ordena como texto na mesma ordem em
  /// que ordena como data, então a lista já sai certa sem o remendo em memória
  /// que `RouteController` precisou fazer com `dd/MM/yyyy`.
  String get date;
}

/// Registros com data dentro do período, **as duas pontas inclusive**.
///
/// A comparação é por **dia**: abastecer ou consertar às 23h do dia 31 é gasto
/// daquele mês, e comparar `DateTime` inteiro cortaria tudo depois da
/// meia-noite do último dia.
///
/// Data ilegível fica de fora — não dá para saber a que período pertence — em
/// vez de derrubar a conta.
List<T> inPeriodByDate<T extends Dated>(
  List<T> items, {
  required DateTime start,
  required DateTime end,
}) {
  final from = DateTime(start.year, start.month, start.day);
  final to = DateTime(end.year, end.month, end.day);

  return items.where((item) {
    final parsed = DateTime.tryParse(item.date);
    if (parsed == null) {
      debugPrint('Registro ${item.id} sem data legível: ${item.date}');
      return false;
    }

    final day = DateTime(parsed.year, parsed.month, parsed.day);
    return !day.isBefore(from) && !day.isAfter(to);
  }).toList();
}

/// Do mais recente para o mais antigo.
///
/// Data vazia — documento corrompido — vai para o fim em vez de lançar. Empate
/// desempata pelo `id`, para a ordem não dançar entre dois rebuilds.
List<T> sortByDateDesc<T extends Dated>(List<T> items) {
  final sorted = [...items];

  sorted.sort((a, b) {
    if (a.date.isEmpty && b.date.isEmpty) return a.id.compareTo(b.id);
    if (a.date.isEmpty) return 1;
    if (b.date.isEmpty) return -1;

    final byDate = b.date.compareTo(a.date);
    return byDate != 0 ? byDate : a.id.compareTo(b.id);
  });

  return sorted;
}

/// A data que o formulário grava para o dia escolhido.
///
/// Só existe o **dia** no seletor — quem registra no dia seguinte lembra do
/// dia, raramente da hora:
///
/// - **hoje** grava [now]: é o caso de sempre, e a hora real é a melhor que
///   existe;
/// - **outro dia** grava **meio-dia** daquele dia. A hora não é conhecida, e
///   meio-dia é o marcador que não escorrega para o dia vizinho.
///
/// A hora inventada só pesa com dois abastecimentos do mesmo veículo no mesmo
/// dia. Se o meio-dia cair na ordem errada, o hodômetro sai fora de ordem e
/// `measuredEconomy` devolve `kmNaoAvanca` — sem número, nunca um km/l errado.
/// Ver `docs/specs/postos-da-regiao.md`.
String expenseDateFor(DateTime picked, {required DateTime now}) {
  final sameDay =
      picked.year == now.year &&
      picked.month == now.month &&
      picked.day == now.day;
  if (sameDay) return now.toIso8601String();

  return DateTime(picked.year, picked.month, picked.day, 12).toIso8601String();
}

/// `06/10/2026 · hoje`, `05/10/2026 · ontem` ou só a data: o dia na linha
/// Data dos formulários de gasto.
String expenseDayLabel(DateTime date, {required DateTime now}) {
  final day = DateTime(date.year, date.month, date.day);
  final today = DateTime(now.year, now.month, now.day);
  final text = _dayText(date);

  if (day == today) return '$text · hoje';
  if (day == DateTime(now.year, now.month, now.day - 1)) return '$text · ontem';
  return text;
}

/// `12/12/2026 · sábado`: o dia na linha Data da rota.
///
/// Sempre com um nome, ao contrário de [expenseDayLabel]: hoje, ontem e
/// **amanhã** — a rota se agenda, o gasto não — e os outros dias pelo dia da
/// semana, que substitui o ícone de calendário que a tela tinha. É também o
/// que pega na hora o dia errado no seletor: "sábado" diz mais que "12/12".
///
/// Contas pelo construtor de `DateTime`, nunca por `Duration`: ver o
/// `CLAUDE.md`, sobre semanas.
String routeDayLabel(DateTime date, {required DateTime now}) {
  final day = DateTime(date.year, date.month, date.day);

  final String name;
  if (day == DateTime(now.year, now.month, now.day)) {
    name = 'hoje';
  } else if (day == DateTime(now.year, now.month, now.day - 1)) {
    name = 'ontem';
  } else if (day == DateTime(now.year, now.month, now.day + 1)) {
    name = 'amanhã';
  } else {
    name = _weekdays[date.weekday - 1];
  }
  return '${_dayText(date)} · $name';
}

/// Na ordem de [DateTime.weekday], que começa na segunda.
const _weekdays = [
  'segunda',
  'terça',
  'quarta',
  'quinta',
  'sexta',
  'sábado',
  'domingo',
];

String _dayText(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/'
    '${date.month.toString().padLeft(2, '0')}/${date.year}';

/// Se a data gravada [stored] cai no dia [day].
///
/// É a regra da edição: o mesmo dia mantém a data gravada, hora incluída,
/// porque refazê-la trocaria "registrado às 14:32" por meio-dia sem ninguém
/// pedir ([expenseDateFor]). Uma data que não se lê nunca é o mesmo dia.
bool storedOnDay(String stored, DateTime day) {
  final parsed = DateTime.tryParse(stored)?.toLocal();
  return parsed != null &&
      parsed.year == day.year &&
      parsed.month == day.month &&
      parsed.day == day.day;
}
