import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iter/widget/chartCard.dart';
import 'package:iter/widget/formParts.dart';

Future<void> _pump(WidgetTester tester, Widget child) => tester.pumpWidget(
  MaterialApp(
    home: Scaffold(body: SingleChildScrollView(child: child)),
  ),
);

BoxDecoration _decorationOf(WidgetTester tester, Finder finder) =>
    tester.widget<DecoratedBox>(finder).decoration as BoxDecoration;

void main() {
  group('FormHeadCard', () {
    // A paleta é o conjunto inteiro (ver "A paleta de um card" no CLAUDE.md):
    // o azul da cabeça é o dos gráficos, e não um terceiro azul.
    testWidgets('pinta o gradiente azul dos gráficos', (tester) async {
      await _pump(tester, const FormHeadCard(child: Text('dentro')));

      final decoration = _decorationOf(
        tester,
        find.byKey(const Key('form-head')),
      );
      expect(
        (decoration.gradient! as LinearGradient).colors,
        ChartPalette.azul.gradient,
      );
      expect(find.text('dentro'), findsOneWidget);
    });

    testWidgets('o rótulo vai em caixa alta', (tester) async {
      await _pump(tester, const FormHeadLabel('Preço do litro'));

      expect(find.text('PREÇO DO LITRO'), findsOneWidget);
    });
  });

  group('FormDetailRow', () {
    testWidgets('rótulo e valor', (tester) async {
      await _pump(
        tester,
        const FormDetailRow(
          icon: Icons.event,
          label: 'Data',
          value: '14/12/2026 · hoje',
        ),
      );

      expect(find.text('Data'), findsOneWidget);
      expect(find.text('14/12/2026 · hoje'), findsOneWidget);
    });

    // A seta promete que a linha abre alguma coisa: sem toque, não há seta.
    testWidgets('seta só quando a linha tem toque', (tester) async {
      await _pump(
        tester,
        const FormDetailRow(icon: Icons.speed, label: 'KM', value: '—'),
      );
      expect(find.byIcon(Icons.chevron_right), findsNothing);

      await _pump(
        tester,
        FormDetailRow(
          icon: Icons.event,
          label: 'Data',
          value: 'hoje',
          onTap: () {},
        ),
      );
      expect(find.byIcon(Icons.chevron_right), findsOneWidget);
    });

    testWidgets('tocar chama onTap', (tester) async {
      var taps = 0;
      await _pump(
        tester,
        FormDetailRow(
          key: const Key('linha'),
          icon: Icons.event,
          label: 'Data',
          value: 'hoje',
          onTap: () => taps++,
        ),
      );

      await tester.tap(find.byKey(const Key('linha')));
      expect(taps, 1);
    });

    // Um campo de texto dentro da linha, como o KM do painel.
    testWidgets('um filho no lugar do valor ocupa a largura', (tester) async {
      await _pump(
        tester,
        const FormDetailRow(
          icon: Icons.speed,
          label: 'KM do painel',
          hint: 'Com dois abastecimentos seguidos, sai o consumo real',
          child: TextField(key: Key('campo')),
        ),
      );

      expect(find.byKey(const Key('campo')), findsOneWidget);
      expect(
        find.ancestor(
          of: find.byKey(const Key('campo')),
          matching: find.byType(Expanded),
        ),
        findsWidgets,
      );
      expect(
        find.text('Com dois abastecimentos seguidos, sai o consumo real'),
        findsOneWidget,
      );
    });
  });

  group('FormDetailRow sem rótulo', () {
    // O "Em casa | Fora de casa" da recarga já diz o que é.
    testWidgets('mostra só o filho ao lado do ícone', (tester) async {
      await _pump(
        tester,
        const FormDetailRow(icon: Icons.place, child: Text('Em casa')),
      );

      expect(find.text('Em casa'), findsOneWidget);
      expect(find.byType(Text), findsOneWidget);
    });
  });

  group('FormDetailCard', () {
    testWidgets('divisória entre as linhas, e não depois da última', (
      tester,
    ) async {
      await _pump(
        tester,
        const FormDetailCard(
          rows: [
            FormDetailRow(icon: Icons.event, label: 'A', value: '1'),
            FormDetailRow(icon: Icons.event, label: 'B', value: '2'),
            FormDetailRow(icon: Icons.event, label: 'C', value: '3'),
          ],
        ),
      );

      expect(find.byType(Divider), findsNWidgets(2));
    });
  });

  group('FormPrimaryButton', () {
    testWidgets('tocar chama onPressed', (tester) async {
      var taps = 0;
      await _pump(
        tester,
        FormPrimaryButton(
          key: const Key('salvar'),
          label: 'REGISTRAR',
          onPressed: () => taps++,
        ),
      );

      await tester.tap(find.byKey(const Key('salvar')));
      expect(taps, 1);
      expect(find.text('REGISTRAR'), findsOneWidget);
    });

    // Enquanto salva, o formulário passa `null`: o segundo toque não pode
    // gravar de novo.
    testWidgets('desabilitado não responde ao toque', (tester) async {
      await _pump(
        tester,
        const FormPrimaryButton(
          key: Key('salvar'),
          label: 'REGISTRAR',
          onPressed: null,
        ),
      );

      expect(
        tester.getSemantics(find.byKey(const Key('salvar'))),
        isSemantics(isButton: true, hasEnabledState: true, isEnabled: false),
      );
    });
  });

  group('FormSectionLabel', () {
    testWidgets('o rótulo vai em caixa alta, sem nada à direita', (
      tester,
    ) async {
      await _pump(tester, const FormSectionLabel('Combustível'));

      expect(find.text('COMBUSTÍVEL'), findsOneWidget);
      expect(find.byType(Text), findsOneWidget);
    });

    testWidgets('com o valor à direita, na mesma linha', (tester) async {
      await _pump(
        tester,
        const FormSectionLabel('Provisão de peças', trailing: 'R\$ 0,1193/km'),
      );

      final label = tester.getCenter(find.text('PROVISÃO DE PEÇAS'));
      final value = tester.getCenter(find.text('R\$ 0,1193/km'));
      expect(value.dy, closeTo(label.dy, 2));
      expect(value.dx, greaterThan(label.dx));
    });
  });

  group('FormDetailRow.hintKey', () {
    testWidgets('a dica leva a chave, para a tela ler o que ela diz', (
      tester,
    ) async {
      await _pump(
        tester,
        const FormDetailRow(
          icon: Icons.speed,
          label: 'Consumo',
          value: '10',
          hint: 'Combustível: R\$ 0,7000/km',
          hintKey: Key('dica'),
        ),
      );

      expect(
        tester.widget<Text>(find.byKey(const Key('dica'))).data,
        'Combustível: R\$ 0,7000/km',
      );
    });
  });
}
