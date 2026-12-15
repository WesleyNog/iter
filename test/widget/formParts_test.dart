import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iter/model/vehicle.dart';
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

    testWidgets('um rótulo curto fica nos 54 px', (tester) async {
      await _pump(
        tester,
        FormPrimaryButton(
          key: const Key('salvar'),
          label: 'SALVAR',
          onPressed: () {},
        ),
      );

      expect(tester.getSize(find.byKey(const Key('salvar'))).height, 54);
    });

    // A fonte do sistema a 2×: "REGISTRAR ABASTECIMENTO" quebrava em duas
    // linhas dentro de 54 px fixos, e a segunda era cortada. O botão cresce, e
    // o rótulo inteiro cabe dentro dele.
    testWidgets('com a fonte grande, cresce em vez de cortar o rótulo', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 800),
              textScaler: TextScaler.linear(2),
            ),
            child: Scaffold(
              body: SingleChildScrollView(
                child: FormPrimaryButton(
                  key: const Key('salvar'),
                  label: 'REGISTRAR ABASTECIMENTO',
                  onPressed: () {},
                ),
              ),
            ),
          ),
        ),
      );

      final button = tester.getRect(find.byKey(const Key('salvar')));
      final label = tester.getRect(find.text('REGISTRAR ABASTECIMENTO'));
      expect(button.height, greaterThan(54));
      expect(button.top, lessThanOrEqualTo(label.top));
      expect(button.bottom, greaterThanOrEqualTo(label.bottom));
    });
  });

  group('FormHeadError', () {
    testWidgets('mostra a mensagem em branco, com o ícone', (tester) async {
      await _pump(tester, const FormHeadError('Informe o valor'));

      final text = tester.widget<Text>(find.text('Informe o valor'));
      expect(text.style!.color, Colors.white);
      expect(find.byIcon(Icons.error_outline), findsOneWidget);
    });

    testWidgets('a chave do texto fica no Text', (tester) async {
      await _pump(
        tester,
        const FormHeadError('Sem regra', textKey: Key('linha')),
      );

      expect(
        tester.widget<Text>(find.byKey(const Key('linha'))).data,
        'Sem regra',
      );
    });
  });

  group('FormHeadMoneyField', () {
    Future<TextEditingController> pumpField(
      WidgetTester tester, {
      double width = 360,
      FormFieldValidator<String>? validator,
      GlobalKey<FormState>? formKey,
    }) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: width,
                child: Form(
                  key: formKey,
                  child: FormHeadMoneyField(
                    fieldKey: const Key('valor'),
                    controller: controller,
                    validator: validator,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      return controller;
    }

    double fontSizeOf(WidgetTester tester) =>
        tester.widget<EditableText>(find.byType(EditableText)).style.fontSize!;

    // As telas leem o controller pelo `TextFormField` com a chave.
    testWidgets('a chave vai no campo', (tester) async {
      final controller = await pumpField(tester);

      expect(
        tester.widget<TextFormField>(find.byKey(const Key('valor'))).controller,
        controller,
      );
    });

    testWidgets('formata em reais', (tester) async {
      final controller = await pumpField(tester);

      await tester.enterText(find.byKey(const Key('valor')), '120000');
      expect(controller.text, contains('1.200,00'));
    });

    // Sem quem chama dar `setState`: na manutenção, o valor não muda nada
    // fora do campo, e o tamanho tem de acompanhar assim mesmo.
    testWidgets('encolhe sozinho quando o texto passa da largura', (
      tester,
    ) async {
      await pumpField(tester);
      expect(fontSizeOf(tester), FormHeadMoneyField.fontSize);

      await tester.enterText(find.byKey(const Key('valor')), '123456789');
      await tester.pump();

      expect(fontSizeOf(tester), lessThan(FormHeadMoneyField.fontSize));
    });

    // Um `FittedBox` tira do campo a largura limitada de que ele precisa.
    testWidgets('não mora num FittedBox', (tester) async {
      await pumpField(tester);

      expect(
        find.ancestor(
          of: find.byKey(const Key('valor')),
          matching: find.byType(FittedBox),
        ),
        findsNothing,
      );
    });

    testWidgets('o erro sai no aviso da cabeça, e não no vermelho', (
      tester,
    ) async {
      final formKey = GlobalKey<FormState>();
      await pumpField(
        tester,
        formKey: formKey,
        validator: (text) => (text ?? '').isEmpty ? 'Informe o valor' : null,
      );

      formKey.currentState!.validate();
      await tester.pump();

      expect(
        find.ancestor(
          of: find.text('Informe o valor'),
          matching: find.byType(FormHeadError),
        ),
        findsOneWidget,
      );
    });
  });

  group('FormVehicleRow', () {
    Vehicle vehicle(String id, String nickname) => Vehicle(
      id: id,
      type: VehicleType.carro,
      brandCode: '25',
      brandName: 'Honda',
      modelCode: '1',
      modelName: 'Fit EXL 1.5',
      yearCode: '2012-5',
      year: 2012,
      nickname: nickname,
      fuel: FuelType.flex,
      fuelPrice: 7,
      consumption: 10,
      parts: const [],
      createdAt: '2026-01-01T00:00:00.000',
    );

    final fit = vehicle('v1', 'Fit');
    final moto = vehicle('v2', 'Moto');

    Future<List<Vehicle>> pumpRow(
      WidgetTester tester, {
      required List<Vehicle> vehicles,
      required Vehicle? selected,
    }) async {
      final picked = <Vehicle>[];
      await _pump(
        tester,
        FormHeadCard(
          child: FormVehicleRow(
            vehicles: vehicles,
            selected: selected,
            emptyLine: 'Escolha o veículo',
            keyPrefix: 'teste-vehicle',
            onPicked: picked.add,
          ),
        ),
      );
      return picked;
    }

    testWidgets('apelido e "marca modelo · combustível"', (tester) async {
      await pumpRow(tester, vehicles: [fit], selected: fit);

      expect(find.text('Fit'), findsOneWidget);
      expect(find.text('Honda Fit EXL 1.5 · Flex'), findsOneWidget);
      expect(FormVehicleRow.lineOf(fit), 'Honda Fit EXL 1.5 · Flex');
    });

    testWidgets('com um veículo só, nada para trocar', (tester) async {
      await pumpRow(tester, vehicles: [fit], selected: fit);

      expect(find.byKey(const Key('teste-vehicle')), findsNothing);
    });

    testWidgets('sem veículo escolhido, "Escolher" mesmo com um só', (
      tester,
    ) async {
      await pumpRow(tester, vehicles: [fit], selected: null);

      expect(find.text('Nenhum veículo'), findsOneWidget);
      expect(find.text('Escolha o veículo'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('teste-vehicle')),
          matching: find.text('Escolher'),
        ),
        findsOneWidget,
      );
    });

    testWidgets(
      '"Trocar" abre a folha, com o atual marcado, e avisa a escolha',
      (tester) async {
        final picked = await pumpRow(
          tester,
          vehicles: [fit, moto],
          selected: fit,
        );

        await tester.tap(find.byKey(const Key('teste-vehicle')));
        await tester.pumpAndSettle();

        expect(find.text('Com qual veículo?'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('teste-vehicle-v1')),
            matching: find.byIcon(Icons.check_circle),
          ),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const ValueKey('teste-vehicle-v2')));
        await tester.pumpAndSettle();

        expect(picked, [moto]);
      },
    );

    testWidgets('fechar a folha sem escolher não avisa nada', (tester) async {
      final picked = await pumpRow(
        tester,
        vehicles: [fit, moto],
        selected: fit,
      );

      await tester.tap(find.byKey(const Key('teste-vehicle')));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(picked, isEmpty);
    });

    // A 2×, "Honda Fit EXL 1.5 Flex 16V 5p Mec · Flex" passava de duas
    // linhas, e as reticências cortavam justamente o fim — o combustível, que
    // num veículo que não é flex só aparece ali. A linha cresce em vez de
    // cortar, na cabeça e na folha.
    testWidgets('com a fonte grande, o combustível nunca é cortado', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final longo = vehicle(
        'v1',
        'Fit',
      ).copyWith(modelName: 'Fit EXL 1.5 Flex 16V 5p Mec');
      final line = FormVehicleRow.lineOf(longo);

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 1400),
              textScaler: TextScaler.linear(2),
            ),
            child: Scaffold(
              body: FormHeadCard(
                child: FormVehicleRow(
                  vehicles: [longo, moto],
                  selected: longo,
                  emptyLine: 'Escolha o veículo',
                  keyPrefix: 'teste-vehicle',
                  onPicked: (_) {},
                ),
              ),
            ),
          ),
        ),
      );

      bool cut(Finder finder) =>
          tester.renderObject<RenderParagraph>(finder).didExceedMaxLines;

      expect(cut(find.text(line)), isFalse);

      await tester.tap(find.byKey(const Key('teste-vehicle')));
      await tester.pumpAndSettle();

      expect(
        cut(
          find.descendant(
            of: find.byKey(const ValueKey('teste-vehicle-v1')),
            matching: find.text(line),
          ),
        ),
        isFalse,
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

  group('FormDetailRow.inputDecoration', () {
    // O campo dentro de uma linha do cartão: sem caixa, com a dica no estilo
    // do valor, em cinza — para o "Opcional" ficar onde o texto vai ficar.
    test('sem borda, sem recuo, a dica no estilo do valor', () {
      final decoration = FormDetailRow.inputDecoration('Opcional');

      expect(decoration.border, InputBorder.none);
      expect(decoration.contentPadding, EdgeInsets.zero);
      expect(decoration.isDense, isTrue);
      expect(decoration.hintText, 'Opcional');
      expect(decoration.hintStyle!.fontSize, FormDetailRow.valueStyle.fontSize);
      expect(decoration.hintStyle!.color, Colors.grey.shade500);
    });
  });
}
