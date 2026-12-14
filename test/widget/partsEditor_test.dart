import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/currencyFormat.dart';
import 'package:iter/model/vehicle.dart';
import 'package:iter/widget/partsEditor.dart';

/// Monta o editor sozinho, sem Firebase e sem a tela de cadastro. [reported]
/// recebe o que o editor manda ao pai.
Future<void> _pump(
  WidgetTester tester, {
  List<MaintenancePart>? parts,
  void Function(List<MaintenancePart>)? reported,
}) async {
  tester.view.physicalSize = const Size(800, 2000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: PartsEditor(
            parts: parts ?? Vehicle.defaultParts(VehicleType.carro),
            onChanged: reported ?? (_) {},
          ),
        ),
      ),
    ),
  );
}

/// Toca na linha da peça e espera a folha subir.
Future<void> _open(WidgetTester tester, int index) async {
  await tester.tap(find.byKey(Key('part-row-$index')));
  await tester.pumpAndSettle();
}

Future<void> _done(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('part-done')));
  await tester.pumpAndSettle();
}

String _field(WidgetTester tester, String key) =>
    tester.widget<TextField>(find.byKey(Key(key))).controller!.text;

void main() {
  testWidgets('abre com as cinco peças da planilha', (tester) async {
    await _pump(tester);

    expect(
      find.descendant(
        of: find.byKey(const Key('part-row-0')),
        matching: find.text('Óleo'),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('part-row-4')), findsOneWidget);
    expect(find.byKey(const Key('part-row-5')), findsNothing);
  });

  testWidgets('mostra a taxa de cada peça já calculada', (tester) async {
    await _pump(tester);

    // Os números que o Wesley usa hoje, conferíveis contra a planilha sem sair
    // da tela.
    expect(_rateText(tester, 0), 'R\$ 0,0200/km'); // Óleo
    expect(_rateText(tester, 1), 'R\$ 0,0400/km'); // Pneu, já com o *4
    expect(_rateText(tester, 2), 'R\$ 0,0133/km'); // Bateria
    expect(_rateText(tester, 3), 'R\$ 0,0160/km'); // Freio
    expect(_rateText(tester, 4), 'R\$ 0,0300/km'); // Geral
  });

  testWidgets('cada linha diz de onde vem a taxa', (tester) async {
    await _pump(
      tester,
      parts: [
        ...Vehicle.defaultParts(VehicleType.carro),
        const MaintenancePart(name: 'Correia', price: 300),
      ],
    );

    expect(
      find.text('R\$ 500,00 · dura 50.000 km · 4 por troca'),
      findsOneWidget,
    );
    expect(find.text('R\$ 200,00 · dura 10.000 km'), findsOneWidget);
    expect(find.text('Taxa direta, sem preço nem duração'), findsOneWidget);
    // O `—` da taxa tem explicação na própria linha.
    expect(find.text('R\$ 300,00 · sem duração'), findsOneWidget);
  });

  testWidgets('pneu mostra 0,0400 por causa da quantidade 4', (tester) async {
    await _pump(tester);

    await _open(tester, 1);

    expect(_field(tester, 'part-qty-1'), '4');
    // Sem a quantidade seria 0,0100 — quatro vezes menos do que ele provisiona.
    expect(_rateText(tester, 1), 'R\$ 0,0400/km');
  });

  testWidgets('a "Geral" tem taxa direta, sem preço nem vida útil', (
    tester,
  ) async {
    await _pump(tester);

    await _open(tester, 4);

    expect(find.byKey(const Key('part-fixed-4')), findsOneWidget);
    expect(find.byKey(const Key('part-price-4')), findsNothing);
    expect(find.byKey(const Key('part-life-4')), findsNothing);
  });

  testWidgets('taxa incalculável mostra — e não R\$ 0,00', (tester) async {
    await _pump(
      tester,
      parts: const [MaintenancePart(name: 'Correia', price: 300)],
    );

    expect(_rateText(tester, 0), '—');
  });

  testWidgets('editar a vida útil recalcula a taxa na hora', (tester) async {
    await _pump(tester);
    await _open(tester, 0);

    await tester.enterText(find.byKey(const Key('part-life-0')), '20000');
    await tester.pump();

    // R$ 200 durando o dobro custa metade por km — na lista atrás da folha,
    // antes de fechar.
    expect(_rateText(tester, 0), 'R\$ 0,0100/km');
  });

  testWidgets('esvaziar a vida útil vira —, não zero', (tester) async {
    await _pump(tester);
    await _open(tester, 0);

    await tester.enterText(find.byKey(const Key('part-life-0')), '');
    await tester.pump();

    expect(_rateText(tester, 0), '—');
  });

  testWidgets('avisa o pai a cada edição', (tester) async {
    List<MaintenancePart>? reported;
    await _pump(tester, reported: (parts) => reported = parts);
    await _open(tester, 0);

    await tester.enterText(find.byKey(const Key('part-life-0')), '20000');
    await tester.pump();

    expect(reported, isNotNull);
    expect(reported!.first.lifeKm, 20000);
  });

  group('a folha da peça', () {
    testWidgets('escreve a conta, e ela muda enquanto se digita', (
      tester,
    ) async {
      await _pump(tester);
      await _open(tester, 1);

      expect(_formula(tester), 'R\$ 500,00 × 4 ÷ 50.000 km = R\$ 0,0400/km');

      await tester.enterText(find.byKey(const Key('part-qty-1')), '2');
      await tester.pump();

      expect(_formula(tester), 'R\$ 500,00 × 2 ÷ 50.000 km = R\$ 0,0200/km');
    });

    testWidgets('sem a quantidade 1 escrita, e dizendo o que falta', (
      tester,
    ) async {
      await _pump(
        tester,
        parts: const [
          MaintenancePart(name: 'Óleo', price: 200, lifeKm: 10000),
          MaintenancePart(name: 'Correia', price: 300),
          MaintenancePart(name: 'Geral', fixedRate: 0.03),
        ],
      );

      await _open(tester, 0);
      expect(_formula(tester), 'R\$ 200,00 ÷ 10.000 km = R\$ 0,0200/km');
      await _done(tester);

      await _open(tester, 1);
      expect(_formula(tester), 'Falta a duração');
      await _done(tester);

      await _open(tester, 2);
      expect(_formula(tester), 'R\$ 0,0300/km');
    });

    testWidgets('fechar arrastando não desfaz o que se digitou', (
      tester,
    ) async {
      List<MaintenancePart>? reported;
      await _pump(tester, reported: (parts) => reported = parts);
      await _open(tester, 0);
      await tester.enterText(find.byKey(const Key('part-life-0')), '20000');
      await tester.pump();

      // Tocar fora da folha, que é como ela fecha sem o "Pronto".
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('part-done')), findsNothing);
      expect(_rateText(tester, 0), 'R\$ 0,0100/km');
      expect(reported!.first.lifeKm, 20000);
    });
  });

  group('adicionar peça', () {
    testWidgets('abre a folha de uma linha nova, com taxa —', (tester) async {
      await _pump(tester);

      await tester.tap(find.byKey(const Key('parts-add')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('part-name-5')), findsOneWidget);
      expect(_rateText(tester, 5), '—');
    });

    testWidgets('fechada vazia, é descartada', (tester) async {
      List<MaintenancePart>? reported;
      await _pump(tester, reported: (parts) => reported = parts);

      await tester.tap(find.byKey(const Key('parts-add')));
      await tester.pumpAndSettle();
      await _done(tester);

      expect(find.byKey(const Key('part-row-5')), findsNothing);
      expect(reported!.length, 5);
    });

    testWidgets('com um nome, fica', (tester) async {
      List<MaintenancePart>? reported;
      await _pump(tester, reported: (parts) => reported = parts);

      await tester.tap(find.byKey(const Key('parts-add')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('part-name-5')), 'Correia');
      await _done(tester);

      expect(
        find.descendant(
          of: find.byKey(const Key('part-row-5')),
          matching: find.text('Correia'),
        ),
        findsOneWidget,
      );
      // Sem preço nem duração: fora da conta, e dito.
      expect(_rateText(tester, 5), '—');
      expect(reported!.length, 6);
    });
  });

  testWidgets('remover peça tira a linha e avisa o pai', (tester) async {
    List<MaintenancePart>? reported;
    await _pump(tester, reported: (parts) => reported = parts);
    await _open(tester, 0);

    await tester.tap(find.byKey(const Key('part-remove-0')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('part-row-4')), findsNothing);
    expect(reported!.length, 4);
    expect(reported!.first.name, 'Pneu');
  });

  // A tela troca as peças inteiras ao mudar Carro ↔ Moto e no elétrico novo.
  // O editor montava as linhas só uma vez e continuava mostrando as antigas.
  group('quando a tela troca as peças', () {
    testWidgets('a lista acompanha, e a próxima edição parte das novas', (
      tester,
    ) async {
      List<MaintenancePart>? reported;
      var parts = Vehicle.defaultParts(VehicleType.carro);
      late StateSetter setParent;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: StatefulBuilder(
                builder: (context, setState) {
                  setParent = setState;
                  return PartsEditor(
                    parts: parts,
                    onChanged: (updated) {
                      reported = updated;
                      setState(() => parts = updated);
                    },
                  );
                },
              ),
            ),
          ),
        ),
      );

      setParent(() => parts = Vehicle.defaultParts(VehicleType.moto));
      await tester.pump();

      expect(
        find.text('R\$ 500,00 · dura 50.000 km · 2 por troca'),
        findsOneWidget,
      );
      expect(_rateText(tester, 1), 'R\$ 0,0200/km');

      // Editar o Óleo não pode devolver os quatro pneus do carro.
      await _open(tester, 0);
      await tester.enterText(find.byKey(const Key('part-life-0')), '20000');
      await tester.pump();

      expect(reported![1].quantity, 2);
    });

    testWidgets('um rebuild com a mesma lista não refaz os campos', (
      tester,
    ) async {
      var parts = Vehicle.defaultParts(VehicleType.carro);
      late StateSetter setParent;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: StatefulBuilder(
                builder: (context, setState) {
                  setParent = setState;
                  return PartsEditor(
                    parts: parts,
                    onChanged: (updated) => setState(() => parts = updated),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await _open(tester, 0);
      final before = tester
          .widget<TextField>(find.byKey(const Key('part-life-0')))
          .controller;

      // O pai reconstrói por outro motivo (o consumo, o apelido…).
      setParent(() {});
      await tester.pump();
      await tester.enterText(find.byKey(const Key('part-life-0')), '20000');
      await tester.pump();

      expect(
        tester
            .widget<TextField>(find.byKey(const Key('part-life-0')))
            .controller,
        same(before),
      );
      expect(_rateText(tester, 0), 'R\$ 0,0100/km');
    });
  });

  group('leitura de número — pt-BR e teclado numérico', () {
    test('quilometragem: o ponto é sempre milhar', () {
      expect(parseKm('50000'), 50000);
      expect(parseKm('50.000'), 50000);
      expect(parseKm('10.000'), 10000);
      expect(parseKm(''), isNull); // vazio é "não preenchi", não zero
      expect(parseKm('abc'), isNull);
    });

    test('taxa: o ponto é decimal', () {
      // O teclado numérico do celular oferece ponto. Tratá-lo como milhar
      // faria 0.03 virar 3 — cem vezes a taxa, num campo que ninguém confere
      // de cabeça.
      expect(parseRate('0,03'), 0.03);
      expect(parseRate('0.03'), 0.03);
      expect(parseRate('0,0133'), 0.0133);
      expect(parseRate(''), isNull);
    });

    test('taxa com vírgula devolve o ponto ao papel de milhar', () {
      expect(parseRate('1.234,5'), 1234.5);
    });
  });

  testWidgets('taxa direta digitada com ponto não vira cem vezes o valor', (
    tester,
  ) async {
    await _pump(tester);
    await _open(tester, 4);

    await tester.enterText(find.byKey(const Key('part-fixed-4')), '0.05');
    await tester.pump();

    expect(_rateText(tester, 4), 'R\$ 0,0500/km');
  });

  testWidgets('vida útil digitada com ponto de milhar é lida certo', (
    tester,
  ) async {
    await _pump(tester);
    await _open(tester, 0);

    await tester.enterText(find.byKey(const Key('part-life-0')), '20.000');
    await tester.pump();

    expect(_rateText(tester, 0), 'R\$ 0,0100/km');
  });

  testWidgets('moto abre com 2 pneus', (tester) async {
    await _pump(tester, parts: Vehicle.defaultParts(VehicleType.moto));
    await _open(tester, 1);

    expect(_field(tester, 'part-qty-1'), '2');
    expect(_rateText(tester, 1), 'R\$ 0,0200/km');
  });
}

String _rateText(WidgetTester tester, int index) =>
    tester.widget<Text>(find.byKey(Key('part-rate-$index'))).data!;

String _formula(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('part-formula'))).data!;
