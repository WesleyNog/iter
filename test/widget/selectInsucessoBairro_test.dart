import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iter/widget/formParts.dart';
import 'package:iter/widget/selectInsucessoBairro.dart';

/// Abre a folha dos insucessos com [bairros], [total] e [distribution], e
/// conta quantas vezes ela pediu à tela atrás para redesenhar.
Future<List<int>> _open(
  WidgetTester tester, {
  required List<String> bairros,
  required int total,
  required Map<String, int> distribution,
}) async {
  final rebuilds = [0];

  await tester.pumpWidget(
    MaterialApp(
      home: StatefulBuilder(
        builder: (context, setState) => Scaffold(
          body: TextButton(
            onPressed: () => showInsucessoBairroSelect(
              context,
              bairros,
              distribution,
              total,
              (fn) => setState(() {
                fn();
                rebuilds[0]++;
              }),
            ),
            child: const Text('abrir'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
  return rebuilds;
}

Finder _key(String key) => find.byKey(ValueKey(key));

String _text(WidgetTester tester, String key) =>
    tester.widget<Text>(_key(key)).data!;

bool _enabled(WidgetTester tester, String key) =>
    tester.widget<FormStepButton>(_key(key)).onPressed != null;

void main() {
  const bairros = ['Aldeota', 'Meireles', 'Varjota'];

  testWidgets('traz só os bairros da rota, cada um com a sua quantidade', (
    tester,
  ) async {
    await _open(
      tester,
      bairros: bairros,
      total: 5,
      distribution: {'Aldeota': 2},
    );

    for (final bairro in bairros) {
      expect(find.text(bairro), findsOneWidget, reason: bairro);
    }
    expect(_text(tester, 'insucessos-qnt-Aldeota'), '2');
    expect(_text(tester, 'insucessos-qnt-Meireles'), '0');
    expect(_text(tester, 'insucessos-andamento'), 'Restam 3 de 5');
  });

  testWidgets('somar vale na hora, e a tela atrás acompanha', (tester) async {
    final distribution = <String, int>{};
    final rebuilds = await _open(
      tester,
      bairros: bairros,
      total: 2,
      distribution: distribution,
    );

    await tester.tap(_key('insucessos-mais-Meireles'));
    await tester.pumpAndSettle();

    expect(distribution, {'Meireles': 1});
    expect(_text(tester, 'insucessos-qnt-Meireles'), '1');
    expect(_text(tester, 'insucessos-andamento'), 'Restam 1 de 2');
    expect(rebuilds[0], 1);
  });

  testWidgets('tudo distribuído: o + trava e a nota do resto some', (
    tester,
  ) async {
    final distribution = {'Aldeota': 1};
    await _open(tester, bairros: bairros, total: 2, distribution: distribution);
    expect(_key('insucessos-resto'), findsOneWidget);

    await tester.tap(_key('insucessos-mais-Varjota'));
    await tester.pumpAndSettle();

    expect(_text(tester, 'insucessos-andamento'), 'Todos os 2 distribuídos');
    for (final bairro in bairros) {
      expect(_enabled(tester, 'insucessos-mais-$bairro'), isFalse);
    }
    // Distribuir tudo é opcional, mas quando está feito não há resto a
    // explicar.
    expect(_key('insucessos-resto'), findsNothing);
  });

  testWidgets('o − não passa de zero, e chegar a zero tira o bairro', (
    tester,
  ) async {
    final distribution = {'Aldeota': 1};
    await _open(tester, bairros: bairros, total: 3, distribution: distribution);
    expect(_enabled(tester, 'insucessos-menos-Meireles'), isFalse);

    await tester.tap(_key('insucessos-menos-Aldeota'));
    await tester.pumpAndSettle();

    // Zero não vira registro: o mapa fica vazio, e não {'Aldeota': 0}.
    expect(distribution, isEmpty);
    expect(_enabled(tester, 'insucessos-menos-Aldeota'), isFalse);
  });

  testWidgets('Pronto só fecha, e o que foi distribuído fica', (tester) async {
    final distribution = <String, int>{};
    await _open(tester, bairros: bairros, total: 3, distribution: distribution);

    await tester.tap(_key('insucessos-mais-Aldeota'));
    await tester.pumpAndSettle();
    await tester.tap(_key('insucessos-pronto'));
    await tester.pumpAndSettle();

    expect(_key('insucessos-pronto'), findsNothing);
    expect(distribution, {'Aldeota': 1});
  });

  testWidgets('com a fonte a 2× e muitos bairros, rola em vez de estourar', (
    tester,
  ) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showInsucessoBairroSelect(
                context,
                [for (var i = 0; i < 12; i++) 'Bairro $i'],
                {},
                4,
                (fn) => fn(),
              ),
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    // O botão continua na tela, com a lista rolando acima dele.
    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    expect(
      tester.getBottomLeft(_key('insucessos-pronto')).dy,
      lessThanOrEqualTo(screen.height),
    );
  });
}
