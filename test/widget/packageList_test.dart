import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/bairros.dart';
import 'package:iter/Utils/packageLabel.dart';
import 'package:iter/Utils/packageSession.dart';
import 'package:iter/widget/packageList.dart';
import 'package:iter/widget/slidingIndicator.dart';

PackageSession _session() => PackageSession()
  ..add(
    const LabelRead(
      shipmentId: '47806623578',
      type: PackageType.residencial,
      bairro: 'Papicu',
      rawBairro: 'Papicu',
    ),
  )
  ..add(
    const LabelRead(
      shipmentId: '47878868074',
      type: PackageType.agencia,
      bairro: 'Meireles',
      rawBairro: 'Meireles',
    ),
  )
  ..add(const LabelRead(shipmentId: '41111111111', rawBairro: 'Água Fria'));

// Envios e CEP inventados: nenhum dado de etiqueta.
const _conflito = '42000000001';
const _peloCep = '42000000002';
const _semLetra = '42000000003';
const _caucaia = '42000000004';

/// Um CEP fictício, dentro da faixa de Caucaia.
const _cepCaucaia = '61611111';

/// A tela da câmera faria isto: mudar a sessão quando a lista pede.
Future<PackageSession> _pump(
  WidgetTester tester, {
  PackageListFilter filter = PackageListFilter.todos,
  PackageSession? session,
}) async {
  final pumped = session ?? _session();
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: PackageList(
          session: pumped,
          onRemove: pumped.remove,
          onSetType: pumped.setType,
          onSetBairro: pumped.setBairro,
          onRestore: pumped.restore,
          initialFilter: filter,
        ),
      ),
    ),
  );
  return pumped;
}

void main() {
  testWidgets('deslizar tira o pacote da carga', (tester) async {
    final session = await _pump(tester);

    await tester.drag(
      find.byKey(const ValueKey('pacote-47878868074')),
      const Offset(-600, 0),
    );
    await tester.pumpAndSettle();

    expect(session.total, 2);
    expect(session.count(PackageType.agencia), 0);
    expect(find.text('Meireles'), findsNothing);
  });

  testWidgets('tocar na letra corrige o tipo', (tester) async {
    final session = await _pump(tester);

    await tester.tap(find.byKey(const ValueKey('pacote-41111111111')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('letra-41111111111-A')));
    await tester.pumpAndSettle();

    expect(session['41111111111']!.type, PackageType.agencia);
    expect(session.untyped, 0);
  });

  testWidgets('aberta pelo A, mostra só as agências', (tester) async {
    await _pump(tester, filter: PackageListFilter.agencia);

    expect(find.text('Meireles'), findsOneWidget);
    expect(find.text('Papicu'), findsNothing);
  });

  testWidgets('trocar o filtro mostra o resto', (tester) async {
    await _pump(tester, filter: PackageListFilter.agencia);

    await tester.tap(find.byKey(const ValueKey('filtro-todos')));
    await tester.pumpAndSettle();

    expect(find.text('Papicu'), findsOneWidget);
    expect(find.text('Meireles'), findsOneWidget);
  });

  testWidgets('bairro que não casou mostra o que foi lido', (tester) async {
    await _pump(tester);

    expect(find.text('Sem bairro'), findsOneWidget);
    expect(find.textContaining('Água Fria'), findsOneWidget);
  });

  testWidgets('os últimos dígitos do envio, para achar o pacote na mão', (
    tester,
  ) async {
    await _pump(tester);

    expect(find.text('…23578'), findsOneWidget);
  });

  testWidgets('sem letra, a linha aberta não acende segmento nenhum', (
    tester,
  ) async {
    await _pump(tester);

    await tester.tap(find.byKey(const ValueKey('pacote-41111111111')));
    await tester.pumpAndSettle();

    // O "?" não é uma quarta opção: nenhuma pílula até ele escolher.
    final letter = find.byKey(const ValueKey('letra-41111111111-A'));
    expect(letter, findsOneWidget);
    expect(find.byType(SlidingIndicator), findsNothing);

    await tester.tap(letter);
    await tester.pumpAndSettle();

    expect(find.byType(SlidingIndicator), findsOneWidget);
  });

  testWidgets('os chips contam, e o de zero fica escondido', (tester) async {
    await _pump(tester);

    expect(find.text('Todos 3'), findsOneWidget);
    expect(find.text('A conferir 1'), findsOneWidget);
    expect(find.text('A 1'), findsOneWidget);
    expect(find.text('R 1'), findsOneWidget);
    expect(find.text('? 1'), findsOneWidget);
    expect(find.byKey(const ValueKey('filtro-comercial')), findsNothing);
  });

  testWidgets('o chip de zero aparece quando é o selecionado', (tester) async {
    await _pump(tester, filter: PackageListFilter.comercial);

    expect(find.text('C 0'), findsOneWidget);
  });

  testWidgets('a busca filtra, por qualquer trecho do número', (tester) async {
    await _pump(tester);
    final search = find.byKey(const ValueKey('busca-pacote'));

    // "235" está no meio de …23578: com `endsWith`, a linha sumiria enquanto
    // se digitam os últimos dígitos.
    await tester.enterText(search, '235');
    await tester.pumpAndSettle();

    expect(find.text('Papicu'), findsOneWidget);
    expect(find.text('Meireles'), findsNothing);
    expect(find.text('Sem bairro'), findsNothing);

    await tester.enterText(search, '23578');
    await tester.pumpAndSettle();

    expect(find.text('Papicu'), findsOneWidget);
  });

  testWidgets('a busca só aceita dígitos, com o teclado numérico', (
    tester,
  ) async {
    await _pump(tester);
    final search = find.byKey(const ValueKey('busca-pacote'));

    await tester.enterText(search, '6a8b0');
    await tester.pump();

    final editable = tester.widget<EditableText>(
      find.descendant(of: search, matching: find.byType(EditableText)),
    );
    expect(editable.controller.text, '680');
    expect(editable.keyboardType, TextInputType.number);
  });

  testWidgets('desfazer devolve o pacote, no mesmo lugar', (tester) async {
    final session = await _pump(tester);
    final before = [for (final entry in session.entries) entry.shipmentId];

    await tester.drag(
      find.byKey(const ValueKey('pacote-47878868074')),
      const Offset(-600, 0),
    );
    await tester.pumpAndSettle();

    // Dentro da folha: um SnackBar sairia no Scaffold, por baixo dela.
    final bar = find.byKey(const ValueKey('desfazer'));
    expect(
      find.descendant(of: find.byType(PackageList), matching: bar),
      findsOneWidget,
    );
    expect(find.byType(SnackBar), findsNothing);
    expect(
      find.descendant(
        of: bar,
        matching: find.text('Pacote …68074 tirado da carga'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Desfazer'));
    await tester.pumpAndSettle();

    expect(session.total, 3);
    expect(session.count(PackageType.agencia), 1);
    expect([for (final entry in session.entries) entry.shipmentId], before);
    expect(find.text('Meireles'), findsOneWidget);
    expect(bar, findsNothing);
  });

  testWidgets('o conflito mostra dois botões, cada um com a origem', (
    tester,
  ) async {
    final session = PackageSession()
      ..add(
        const LabelRead(
          shipmentId: _conflito,
          type: PackageType.residencial,
          bairro: 'Papicu',
          rawBairro: 'Papicu',
        ),
      )
      ..add(
        const LabelRead(
          shipmentId: _conflito,
          bairro: 'Meireles',
          rawBairro: 'Meireles',
        ),
      );
    expect(session[_conflito]!.bairroSource, BairroSource.conflict);
    await _pump(tester, session: session, filter: PackageListFilter.aConferir);

    expect(find.text('Papicu ou Meireles?'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('pacote-$_conflito')));
    await tester.pumpAndSettle();

    final first = find.byKey(const ValueKey('candidato-$_conflito-0'));
    final second = find.byKey(const ValueKey('candidato-$_conflito-1'));
    expect(
      find.descendant(of: first, matching: find.text('Papicu · na etiqueta')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: second,
        matching: find.text('Meireles · lido em outro quadro'),
      ),
      findsOneWidget,
    );
    // Do mesmo tamanho e sem padrão: o mesmo botão, com a mesma largura.
    expect(tester.widget(first).runtimeType, tester.widget(second).runtimeType);
    expect(tester.getSize(first).width, tester.getSize(second).width);
    expect(find.text('Outro bairro…'), findsOneWidget);

    await tester.tap(second);
    await tester.pumpAndSettle();

    expect(session[_conflito]!.bairro, 'Meireles');
    expect(session[_conflito]!.bairroSource, BairroSource.manual);
  });

  testWidgets('a escolha do conflito se desfaz tocando no outro candidato', (
    tester,
  ) async {
    final session = PackageSession()
      ..add(
        const LabelRead(
          shipmentId: _conflito,
          type: PackageType.residencial,
          bairro: 'Papicu',
          rawBairro: 'Papicu',
        ),
      )
      ..add(
        const LabelRead(
          shipmentId: _conflito,
          bairro: 'Meireles',
          rawBairro: 'Meireles',
        ),
      );
    await _pump(tester, session: session, filter: PackageListFilter.aConferir);
    final first = find.byKey(const ValueKey('candidato-$_conflito-0'));
    final second = find.byKey(const ValueKey('candidato-$_conflito-1'));

    void expectBoth() {
      expect(
        find.descendant(of: first, matching: find.text('Papicu · na etiqueta')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: second,
          matching: find.text('Meireles · lido em outro quadro'),
        ),
        findsOneWidget,
      );
    }

    await tester.tap(find.byKey(const ValueKey('pacote-$_conflito')));
    await tester.pumpAndSettle();
    await tester.tap(first);
    await tester.pumpAndSettle();

    expect(session[_conflito]!.bairro, 'Papicu');
    expect(session[_conflito]!.bairroSource, BairroSource.manual);
    // Esmaecida e "conferido", e ainda com os dois: o toque errado se
    // desfaz no outro.
    expect(find.text('conferido'), findsOneWidget);
    expectBoth();
    // Quem lembra os candidatos é a lista; a sessão só tem a escolha.
    expect(session[_conflito]!.candidates, isEmpty);

    await tester.tap(second);
    await tester.pumpAndSettle();

    expect(session[_conflito]!.bairro, 'Meireles');
    expect(session[_conflito]!.bairroSource, BairroSource.manual);
    expect(find.text('conferido'), findsOneWidget);
    expectBoth();

    // Fora do "conferido", a linha volta a ser a de um bairro escolhido.
    await tester.tap(find.byKey(const ValueKey('filtro-todos')));
    await tester.pumpAndSettle();

    expect(first, findsNothing);
    expect(find.text('Trocar bairro…'), findsOneWidget);
  });

  testWidgets('no conflito com o CEP, o candidato do CEP diz que é do CEP', (
    tester,
  ) async {
    final session = PackageSession()
      ..add(
        const LabelRead(
          shipmentId: _conflito,
          type: PackageType.residencial,
          bairro: 'Papicu',
          rawBairro: 'Papicu',
          cepBairro: 'Pici',
        ),
      );
    await _pump(tester, session: session);

    await tester.tap(find.byKey(const ValueKey('pacote-$_conflito')));
    await tester.pumpAndSettle();

    expect(find.text('Papicu · na etiqueta'), findsOneWidget);
    expect(find.text('Pici · pelo CEP'), findsOneWidget);
  });

  testWidgets('pelo CEP sem confirmação, um toque confirma', (tester) async {
    final session = PackageSession()
      ..add(
        const LabelRead(
          shipmentId: _peloCep,
          type: PackageType.residencial,
          cepBairro: 'Pici',
        ),
      );
    expect(session[_peloCep]!.bairroSource, BairroSource.cepOnly);
    await _pump(tester, session: session, filter: PackageListFilter.aConferir);

    await tester.tap(find.byKey(const ValueKey('pacote-$_peloCep')));
    await tester.pumpAndSettle();

    final confirm = find.byKey(const ValueKey('confirmar-$_peloCep'));
    expect(
      find.descendant(of: confirm, matching: find.text('Confirmar Pici')),
      findsOneWidget,
    );

    await tester.tap(confirm);
    await tester.pumpAndSettle();

    expect(session[_peloCep]!.bairro, 'Pici');
    expect(session[_peloCep]!.bairroSource, BairroSource.manual);
    expect(session.toCheck, 0);
  });

  testWidgets('"conferido" fica até trocar o filtro', (tester) async {
    final session = _session()
      ..add(const LabelRead(shipmentId: _semLetra, bairro: 'Benfica'));
    await _pump(tester, session: session, filter: PackageListFilter.aConferir);

    await tester.tap(find.byKey(const ValueKey('pacote-$_semLetra')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('letra-$_semLetra-R')));
    await tester.pumpAndSettle();

    expect(session[_semLetra]!.needsCheck, isFalse);
    // Não some debaixo do dedo: esmaecida, e um toque errado se desfaz
    // tocando de novo.
    expect(find.byKey(const ValueKey('pacote-$_semLetra')), findsOneWidget);
    expect(find.text('conferido'), findsOneWidget);
    final dim = tester.widget<Opacity>(
      find
          .ancestor(of: find.text('conferido'), matching: find.byType(Opacity))
          .first,
    );
    expect(dim.opacity, lessThan(1));

    await tester.tap(find.byKey(const ValueKey('letra-$_semLetra-A')));
    await tester.pumpAndSettle();

    expect(session[_semLetra]!.type, PackageType.agencia);
    expect(find.text('conferido'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('filtro-todos')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('pacote-$_semLetra')), findsOneWidget);
    expect(find.text('conferido'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('filtro-aConferir')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('pacote-$_semLetra')), findsNothing);
  });

  testWidgets('o bairro lido se troca; o que falta se escolhe', (tester) async {
    await _pump(tester);

    await tester.tap(find.byKey(const ValueKey('pacote-47806623578')));
    await tester.pumpAndSettle();

    expect(find.text('Trocar bairro…'), findsOneWidget);
    expect(find.text('Escolher bairro…'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('pacote-41111111111')));
    await tester.pumpAndSettle();

    expect(find.text('Escolher bairro…'), findsOneWidget);
    expect(find.textContaining('lido "Água Fria"'), findsOneWidget);
  });

  testWidgets('o seletor de bairro abre como diálogo, com a cidade do CEP '
      'primeiro', (tester) async {
    final session = PackageSession()
      ..add(
        const LabelRead(
          shipmentId: _caucaia,
          type: PackageType.residencial,
          cep: _cepCaucaia,
        ),
      );
    await _pump(tester, session: session);

    await tester.tap(find.byKey(const ValueKey('pacote-$_caucaia')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Escolher bairro…'));
    await tester.pumpAndSettle();

    // Um diálogo, nunca uma folha sobre a folha da lista.
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);

    final tiles = tester.widgetList<ListTile>(
      find.descendant(of: find.byType(Dialog), matching: find.byType(ListTile)),
    );
    final firstName = (tiles.first.title! as Text).data;
    expect(RegionCity.caucaia.bairros, contains(firstName));

    await tester.enterText(
      find.byKey(const ValueKey('busca-bairro')),
      'centro',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Centro - Caucaia'));
    await tester.pumpAndSettle();

    expect(find.byType(Dialog), findsNothing);
    expect(session[_caucaia]!.bairro, 'Centro - Caucaia');
    expect(session[_caucaia]!.bairroSource, BairroSource.manual);
  });
}
