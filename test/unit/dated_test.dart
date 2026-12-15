import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/dated.dart';
import 'package:iter/model/maintenance.dart';
import 'package:iter/model/supply.dart';

Supply _supply(String id, String date) =>
    Supply(id: id, value: 100, date: date, createdAt: date);

Maintenance _maintenance(String id, String date) =>
    Maintenance(id: id, value: 100, date: date, createdAt: date);

void main() {
  group('sortByDateDesc — a ordenação compartilhada', () {
    test('do mais recente para o mais antigo', () {
      final sorted = sortByDateDesc([
        _supply('meio', '2026-08-03T10:00:00.000'),
        _supply('novo', '2026-08-05T10:00:00.000'),
        _supply('velho', '2026-08-01T10:00:00.000'),
      ]);

      expect(sorted.map((s) => s.id), ['novo', 'meio', 'velho']);
    });

    test('vale igual para manutenção — é o ponto de ser genérica', () {
      final sorted = sortByDateDesc([
        _maintenance('velho', '2026-07-01T10:00:00.000'),
        _maintenance('novo', '2026-08-05T10:00:00.000'),
      ]);

      expect(sorted.map((m) => m.id), ['novo', 'velho']);
    });

    test('ISO ordena como texto na mesma ordem que como data', () {
      // É por isso que `date` é ISO e não `dd/MM/yyyy`, que poria 02/01/2027
      // antes de 31/12/2026.
      final sorted = sortByDateDesc([
        _supply('dez', '2026-12-31T10:00:00.000'),
        _supply('jan', '2027-01-02T10:00:00.000'),
      ]);

      expect(sorted.first.id, 'jan');
    });

    test('data vazia vai para o fim em vez de lançar', () {
      final sorted = sortByDateDesc([
        _supply('corrompido', ''),
        _supply('ok', '2026-08-01T10:00:00.000'),
      ]);

      expect(sorted.map((s) => s.id), ['ok', 'corrompido']);
    });

    test('empate desempata pelo id, para a ordem não dançar', () {
      const data = '2026-08-01T10:00:00.000';

      expect(
        sortByDateDesc([_supply('z', data), _supply('a', data)]).map((s) => s.id),
        ['a', 'z'],
      );
      expect(
        sortByDateDesc([_supply('a', data), _supply('z', data)]).map((s) => s.id),
        ['a', 'z'],
      );
    });

    test('não altera a lista recebida', () {
      final original = [
        _supply('velho', '2026-08-01T10:00:00.000'),
        _supply('novo', '2026-08-05T10:00:00.000'),
      ];
      sortByDateDesc(original);

      expect(original.map((s) => s.id), ['velho', 'novo']);
    });
  });

  group('expenseDateFor — o dia escolhido no formulário', () {
    final agora = DateTime(2026, 10, 7, 21, 15, 30);

    test('hoje grava o instante de agora — a melhor hora que existe', () {
      expect(
        expenseDateFor(DateTime(2026, 10, 7), now: agora),
        agora.toIso8601String(),
      );
    });

    test('hoje com hora qualquer no seletor ainda é agora', () {
      // A roleta devolve o dia com a hora em que foi aberta, não meia-noite.
      expect(
        expenseDateFor(DateTime(2026, 10, 7, 3, 2), now: agora),
        agora.toIso8601String(),
      );
    });

    test('outro dia grava meio-dia daquele dia', () {
      expect(
        expenseDateFor(DateTime(2026, 10, 6, 21, 15), now: agora),
        '2026-10-06T12:00:00.000',
      );
    });

    test('virada de ano e fim de mês caem no dia escolhido', () {
      final ano = DateTime(2027, 1, 1, 9);

      expect(
        expenseDateFor(DateTime(2026, 12, 31), now: ano),
        '2026-12-31T12:00:00.000',
      );
      expect(
        expenseDateFor(DateTime(2026, 9, 30, 23, 59), now: agora),
        '2026-09-30T12:00:00.000',
      );
    });

    test('o dia escolhido entra no período daquele dia, e não no de hoje', () {
      final ontem = _supply('s', expenseDateFor(DateTime(2026, 10, 6), now: agora));

      expect(
        inPeriodByDate(
          [ontem],
          start: DateTime(2026, 10, 6),
          end: DateTime(2026, 10, 6),
        ),
        hasLength(1),
      );
    });
  });

  group('expenseDayLabel — a data na linha do formulário', () {
    final now = DateTime(2026, 12, 14, 9, 30);

    test('hoje', () {
      expect(
        expenseDayLabel(DateTime(2026, 12, 14, 23), now: now),
        '14/12/2026 · hoje',
      );
    });

    test('ontem, inclusive na virada do mês', () {
      expect(
        expenseDayLabel(DateTime(2026, 12, 13), now: now),
        '13/12/2026 · ontem',
      );
      expect(
        expenseDayLabel(DateTime(2026, 11, 30), now: DateTime(2026, 12, 1)),
        '30/11/2026 · ontem',
      );
    });

    test('outro dia: só a data, com zeros', () {
      expect(expenseDayLabel(DateTime(2026, 8, 6), now: now), '06/08/2026');
    });
  });

  group('routeDayLabel — o dia na linha Data da rota', () {
    final now = DateTime(2026, 12, 14, 9);

    test('hoje, ontem e amanhã pelo nome', () {
      expect(
        routeDayLabel(DateTime(2026, 12, 14, 23), now: now),
        '14/12/2026 · hoje',
      );
      expect(
        routeDayLabel(DateTime(2026, 12, 13), now: now),
        '13/12/2026 · ontem',
      );
      expect(
        routeDayLabel(DateTime(2026, 12, 15), now: now),
        '15/12/2026 · amanhã',
      );
    });

    test('a virada do mês e do ano não perde o nome', () {
      expect(
        routeDayLabel(DateTime(2027, 1, 1), now: DateTime(2026, 12, 31, 22)),
        '01/01/2027 · amanhã',
      );
      expect(
        routeDayLabel(DateTime(2026, 11, 30), now: DateTime(2026, 12, 1)),
        '30/11/2026 · ontem',
      );
    });

    test('os outros dias, pelo dia da semana', () {
      // 07/12/2026 é uma segunda; a semana inteira, longe de hoje.
      final names = [
        for (var d = 0; d < 7; d++)
          routeDayLabel(DateTime(2026, 12, 7 + d), now: DateTime(2026, 8, 1)),
      ];
      expect(names, [
        '07/12/2026 · segunda',
        '08/12/2026 · terça',
        '09/12/2026 · quarta',
        '10/12/2026 · quinta',
        '11/12/2026 · sexta',
        '12/12/2026 · sábado',
        '13/12/2026 · domingo',
      ]);
    });
  });

  group('storedOnDay — a edição que não muda o dia', () {
    test('mesmo dia, qualquer hora', () {
      expect(
        storedOnDay('2026-08-06T09:15:00.000', DateTime(2026, 8, 6)),
        true,
      );
      expect(
        storedOnDay('2026-08-06T23:59:00.000', DateTime(2026, 8, 6, 1)),
        true,
      );
    });

    test('outro dia', () {
      expect(
        storedOnDay('2026-08-06T09:15:00.000', DateTime(2026, 8, 7)),
        false,
      );
    });

    // Uma data gravada que não se lê nunca é "o mesmo dia": manter o que não
    // se entende seria gravar de novo o que já estava quebrado.
    test('data ilegível não é o mesmo dia', () {
      expect(storedOnDay('', DateTime(2026, 8, 6)), false);
      expect(storedOnDay('ontem', DateTime(2026, 8, 6)), false);
    });
  });
}
