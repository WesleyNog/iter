import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iter/widget/selectAdress.dart';

/// Abre o seletor de vários bairros — o do formulário da rota e da revisão do
/// leitor — com [bairros], e devolve a lista que ele marca.
Future<List<String>> _openMultiSelect(
  WidgetTester tester,
  List<String> bairros,
) async {
  final selected = <String>[];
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
              selected,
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
  return selected;
}

const _bairros = ['José Walter', 'Maracanaú', 'Joaquim Távora', 'Centro'];

Finder _row(String bairro) => find.widgetWithText(CheckboxListTile, bairro);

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
}
