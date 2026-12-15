import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iter/widget/selectAdress.dart';

/// Abre o seletor de vários bairros — o do formulário da rota e da revisão do
/// leitor — com [bairros], e devolve a lista que ele marca.
Future<List<String>> _openMultiSelect(
  WidgetTester tester,
  List<String> bairros, {
  List<String>? selected,
}) async {
  final chosen = selected ?? <String>[];
  final search = TextEditingController();
  addTearDown(search.dispose);

  await tester.pumpWidget(
    MaterialApp(
      home: StatefulBuilder(
        builder: (context, setState) => Scaffold(
          body: TextButton(
            onPressed: () => showBairrosMultiSelect(
              context,
              bairros,
              chosen,
              search,
              setState,
            ),
            child: const Text('abrir'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
  return chosen;
}

const _bairros = ['José Walter', 'Maracanaú', 'Joaquim Távora', 'Centro'];

Finder _row(String bairro) => find.widgetWithText(CheckboxListTile, bairro);

String _countLine(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const ValueKey('bairros-escolhidos'))).data!;

void main() {
  group('a busca do seletor de vários bairros', () {
    testWidgets('sem acento acha o nome com acento', (tester) async {
      // O defeito: "jose" não achava "José Walter", e quem digita no celular
      // quase nunca põe o acento.
      await _openMultiSelect(tester, _bairros);

      await tester.enterText(find.byType(TextField), 'jose');
      await tester.pumpAndSettle();

      expect(_row('José Walter'), findsOneWidget);
      expect(_row('Maracanaú'), findsNothing);
    });

    testWidgets('com acento, em maiúsculas ou com espaço, acha igual', (
      tester,
    ) async {
      await _openMultiSelect(tester, _bairros);

      for (final (typed, expected) in [
        ('MARACANAU', 'Maracanaú'),
        ('távora', 'Joaquim Távora'),
        ('joaquim tav', 'Joaquim Távora'),
      ]) {
        await tester.enterText(find.byType(TextField), typed);
        await tester.pumpAndSettle();
        expect(_row(expected), findsOneWidget, reason: typed);
        expect(_row('Centro'), findsNothing, reason: typed);
      }
    });

    testWidgets('apagar a busca mostra todos de novo', (tester) async {
      await _openMultiSelect(tester, _bairros);

      await tester.enterText(find.byType(TextField), 'jose');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();

      for (final bairro in _bairros) {
        expect(_row(bairro), findsOneWidget, reason: bairro);
      }
    });
  });

  group('a folha de vários bairros', () {
    testWidgets('marcar vale na hora e Pronto só fecha', (tester) async {
      final selected = await _openMultiSelect(tester, _bairros);
      expect(_countLine(tester), 'Nenhum escolhido');

      await tester.tap(_row('Centro'));
      await tester.pumpAndSettle();
      expect(selected, ['Centro']);
      expect(_countLine(tester), '1 escolhido');

      await tester.tap(find.byKey(const ValueKey('bairros-pronto')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('bairros-pronto')), findsNothing);
      expect(selected, ['Centro']);
    });

    testWidgets('um marcado fora da busca continua contado', (tester) async {
      // A lista tem mais de duzentos nomes: buscar esconde o que já foi
      // marcado, e a contagem é o que diz que ele não se perdeu.
      await _openMultiSelect(
        tester,
        _bairros,
        selected: ['Centro', 'Maracanaú'],
      );

      await tester.enterText(
        find.byKey(const ValueKey('busca-bairros')),
        'jose',
      );
      await tester.pumpAndSettle();

      expect(_row('Centro'), findsNothing);
      expect(_countLine(tester), '2 escolhidos');
    });

    testWidgets('busca sem resultado diz que não há', (tester) async {
      await _openMultiSelect(tester, _bairros);

      await tester.enterText(
        find.byKey(const ValueKey('busca-bairros')),
        'xyz',
      );
      await tester.pumpAndSettle();

      expect(find.byType(CheckboxListTile), findsNothing);
      expect(
        find.text('Nenhum bairro da lista com esse nome.'),
        findsOneWidget,
      );
    });

    testWidgets('com o teclado aberto, o Pronto fica acima dele', (
      tester,
    ) async {
      // Antes a folha tinha altura fixa e não subia: o teclado cobria o fim
      // da lista e o botão.
      tester.view.viewInsets = const FakeViewPadding(bottom: 250);
      addTearDown(tester.view.resetViewInsets);
      await _openMultiSelect(tester, _bairros);

      final keyboardTop =
          tester.view.physicalSize.height / tester.view.devicePixelRatio -
          250 / tester.view.devicePixelRatio;
      final button = find.byKey(const ValueKey('bairros-pronto'));
      expect(tester.getBottomLeft(button).dy, lessThanOrEqualTo(keyboardTop));
      expect(tester.takeException(), isNull);
    });
  });
}
