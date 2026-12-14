import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iter/model/maintenance.dart';
import 'package:iter/model/newRouteModal.dart';
import 'package:iter/model/supply.dart';
import 'package:iter/screens/summaryScreen.dart';
import 'package:iter/widget/companySummaryCard.dart';
import 'package:iter/widget/expenseCard.dart';

/// Só o `uid` é lido pela tela; o resto do `User` nunca é tocado.
class _User extends Fake implements User {
  @override
  String get uid => 'u1';
}

/// A tela abre no mês corrente, então tudo aqui acontece hoje.
DateTime get _today {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day, 12);
}

Supply _supply() => Supply(
  id: 's1',
  vehicleId: 'v1',
  value: 250,
  liters: 40,
  date: _today.toIso8601String(),
  createdAt: _today.toIso8601String(),
);

NewRouteModal _route() {
  final day = _today;
  final date =
      '${day.day.toString().padLeft(2, '0')}/'
      '${day.month.toString().padLeft(2, '0')}/${day.year}';
  return NewRouteModal(
    id: 'r1',
    company: Company.amazon,
    dateRoute: date,
    weekday: day.weekday,
    status: StatusRoute.concluido,
    value: 180,
    startAt: DateTime(day.year, day.month, day.day, 8),
    createdAt: day.toIso8601String(),
  );
}

Future<void> _pump(
  WidgetTester tester, {
  List<NewRouteModal> routes = const [],
  Stream<List<Supply>>? supplies,
  List<Maintenance> maintenances = const [],
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SummaryScreen(
          user: _User(),
          routes: Stream.value(routes),
          supplies: supplies ?? Stream.value(const []),
          maintenances: Stream.value(maintenances),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  // Abastecer não depende de rota: na folga ele abastece, e o mês sem rota
  // nenhuma também teve gasto. Ver docs/specs/recarga-eletrica.md.
  group('período sem rota', () {
    testWidgets('com gasto, o card de gastos aparece', (tester) async {
      await _pump(tester, supplies: Stream.value([_supply()]));

      expect(find.byType(ExpenseCard), findsOneWidget);
      // A linha diz por que os cards de empresa não estão ali.
      expect(find.textContaining('Nenhuma rota entre'), findsOneWidget);
      expect(find.byType(CompanySummaryCard), findsNothing);
    });

    testWidgets('sem gasto, a mensagem de sempre', (tester) async {
      await _pump(tester);

      expect(find.byType(ExpenseCard), findsNothing);
      expect(find.textContaining('Nenhuma rota entre'), findsOneWidget);
      expect(
        find.text('Troque o período ou cadastre uma rota.'),
        findsOneWidget,
      );
    });

    // Metade dos gastos seria um total menor do que é, com cara de número
    // certo: sem conseguir ler, o card não aparece, como com rota.
    testWidgets('gastos que não carregaram não viram card', (tester) async {
      await _pump(tester, supplies: Stream.error(StateError('offline')));

      expect(find.byType(ExpenseCard), findsNothing);
      expect(
        find.text('Troque o período ou cadastre uma rota.'),
        findsOneWidget,
      );
    });
  });

  testWidgets('com rota, os cards de empresa e o de gastos', (tester) async {
    await _pump(
      tester,
      routes: [_route()],
      supplies: Stream.value([_supply()]),
    );

    expect(find.byType(CompanySummaryCard), findsWidgets);
    expect(find.textContaining('Nenhuma rota entre'), findsNothing);

    await tester.scrollUntilVisible(find.byType(ExpenseCard), 300);
    expect(find.byType(ExpenseCard), findsOneWidget);
  });
}
