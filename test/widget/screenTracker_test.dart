import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/appScreen.dart';
import 'package:iter/services/appRoute.dart';
import 'package:iter/services/telemetry.dart';

import '../support/fakeUsageSink.dart';

void main() {
  late FakeUsageSink sink;
  late ScreenTracker tracker;
  final navigator = GlobalKey<NavigatorState>();

  Future<void> pump(WidgetTester tester) async {
    sink = await fakeTelemetry(tester);
    tracker = ScreenTracker(telemetry: Telemetry.instance);
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        navigatorObservers: [tracker],
        routes: {addIterRoute: (_) => const Scaffold()},
        home: const Scaffold(),
      ),
    );
    tracker.showBase(AppScreen.lista);
    await tester.pumpAndSettle();
  }

  void push(AppScreen screen) => navigator.currentState!.push(
    appRoute<void>(screen, (_) => const Scaffold()),
  );

  testWidgets('abrir conta a tela, e voltar conta a aba', (tester) async {
    await pump(tester);
    push(AppScreen.veiculos);
    await tester.pumpAndSettle();
    navigator.currentState!.pop();
    await tester.pumpAndSettle();

    expect(sink.screens, ['lista', 'veiculos', 'lista']);
  });

  testWidgets('a rota nomeada é a Nova rota', (tester) async {
    await pump(tester);
    navigator.currentState!.pushNamed(addIterRoute);
    await tester.pumpAndSettle();

    expect(sink.screens, ['lista', 'nova_rota']);
  });

  testWidgets('folha e diálogo não são telas', (tester) async {
    await pump(tester);
    final context = navigator.currentContext!;
    showDialog<void>(context: context, builder: (_) => const Dialog());
    await tester.pumpAndSettle();
    navigator.currentState!.pop();
    await tester.pumpAndSettle();

    expect(sink.screens, ['lista']);
  });

  testWidgets('popUntil não conta as telas do meio', (tester) async {
    await pump(tester);
    push(AppScreen.gastos);
    await tester.pumpAndSettle();
    push(AppScreen.abastecimento);
    await tester.pumpAndSettle();
    navigator.currentState!.popUntil((route) => route.isFirst);
    await tester.pumpAndSettle();

    expect(sink.screens, ['lista', 'gastos', 'abastecimento', 'lista']);
  });

  // O toque numa notificação troca a aba por baixo de uma tela aberta.
  testWidgets('a aba trocada por baixo só conta ao voltar', (tester) async {
    await pump(tester);
    push(AppScreen.tabelaFipe);
    await tester.pumpAndSettle();
    tracker.showBase(AppScreen.mural);
    await tester.pumpAndSettle();
    expect(sink.screens, ['lista', 'tabela_fipe']);

    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(sink.screens, ['lista', 'tabela_fipe', 'mural']);
  });
}
