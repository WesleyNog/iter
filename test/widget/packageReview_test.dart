import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/cepTable.dart';
import 'package:iter/Utils/packageLabel.dart';
import 'package:iter/Utils/packageSession.dart';
import 'package:iter/Utils/packageStyle.dart';
import 'package:iter/widget/packageList.dart';
import 'package:iter/widget/packageReview.dart';

LabelRead _read(
  String id, {
  String? bairro = 'Papicu',
  String? raw,
  String? stop,
  PackageType type = PackageType.residencial,
}) => LabelRead(
  shipmentId: id,
  type: type,
  bairro: bairro,
  rawBairro: raw ?? bairro,
  stopKey: stop ?? 'p-$id',
);

PackageSession _carga() => PackageSession()
  ..add(_read('1', stop: 'predio'))
  ..add(_read('2', stop: 'predio'))
  ..add(_read('3', bairro: 'Meireles', type: PackageType.agencia))
  ..add(_read('4', bairro: null, raw: 'Água Fria'));

/// Um pacote com cada razão de "A conferir", uma vez cada, e um sem nenhuma.
/// Só nomes da lista e ids inventados.
PackageSession _porConferir() => PackageSession()
  ..add(_read('1'))
  // Sem bairro: o nome lido não está na lista.
  ..add(_read('2', bairro: null, raw: 'Água Fria'))
  // Conflito: duas leituras da etiqueta com nomes diferentes.
  ..add(_read('3', bairro: 'Papicu'))
  ..add(_read('3', bairro: 'Meireles'))
  // Pelo CEP, sem a rua para conferir.
  ..add(
    const LabelRead(
      shipmentId: '4',
      type: PackageType.residencial,
      cepBairro: 'Pici',
      stopKey: 'p-4',
    ),
  )
  // O nome lido é de outra cidade.
  ..add(
    const LabelRead(
      shipmentId: '5',
      type: PackageType.residencial,
      rawBairro: 'Centro - Caucaia',
      otherCityBairro: 'Centro - Caucaia',
      stopKey: 'p-5',
    ),
  )
  // Sem letra.
  ..add(
    const LabelRead(
      shipmentId: '6',
      bairro: 'Papicu',
      rawBairro: 'Papicu',
      stopKey: 'p-6',
    ),
  );

class _Result {
  PackageLoad? saved;
  int back = 0;
  final opened = <(PackageListFilter, ReviewDraft)>[];
}

Future<_Result> _pump(
  WidgetTester tester, {
  PackageSession? session,
  List<String> previous = const [],
  bool withList = false,
  ReviewDraft? draft,
}) async {
  final result = _Result();
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: PackageReview(
          session: session ?? _carga(),
          previousBairros: previous,
          onSave: (load) => result.saved = load,
          onBack: () => result.back++,
          onOpenList: withList
              ? (filter, draft) => result.opened.add((filter, draft))
              : null,
          initialDraft: draft,
        ),
      ),
    ),
  );
  return result;
}

String _field(WidgetTester tester, String key) =>
    tester.widget<TextField>(find.byKey(ValueKey(key))).controller!.text;

bool _canSave(WidgetTester tester) =>
    tester
        .widget<FilledButton>(find.byKey(const ValueKey('salvar-carga')))
        .onPressed !=
    null;

/// O número grande do tipo [letter] — o texto dentro de `total-<letra>`.
Finder _total(String letter, String count) => find.descendant(
  of: find.byKey(ValueKey('total-$letter')),
  matching: find.text(count),
);

/// Os chips de bairro da revisão, pelo nome.
Finder _bairroChip(String bairro) => find.byWidgetPredicate(
  (widget) =>
      widget is Chip &&
      widget.label is Text &&
      (widget.label as Text).data!.startsWith(bairro),
);

/// Marca ou desmarca [bairro] no seletor de Editar, achando-o pela busca: a
/// lista inteira não cabe na folha.
Future<void> _toggleInEditor(WidgetTester tester, String bairro) async {
  await tester.enterText(find.byKey(const ValueKey('busca-bairros')), bairro);
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(CheckboxListTile, bairro));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('abre com o que a leitura contou', (tester) async {
    await _pump(tester);

    expect(_field(tester, 'campo-pacotes'), '4');
    // Os dois do mesmo prédio são uma parada.
    expect(_field(tester, 'campo-paradas'), '3');
    expect(_total('R', '3'), findsOneWidget);
    expect(_total('C', '0'), findsOneWidget);
    expect(_total('A', '1'), findsOneWidget);
  });

  testWidgets('R, C e A lado a lado, com a mesma largura', (tester) async {
    // A causa, não o número caber: os três dividem a linha por igual, e o A
    // não é maior que os outros — só a cor da ênfase muda.
    await _pump(tester);

    final r = tester.getRect(find.byKey(const ValueKey('total-R')));
    final c = tester.getRect(find.byKey(const ValueKey('total-C')));
    final a = tester.getRect(find.byKey(const ValueKey('total-A')));
    expect([c.top, a.top], [r.top, r.top]);
    expect([c.height, a.height], [r.height, r.height]);
    expect(c.width, closeTo(r.width, 1));
    expect(a.width, closeTo(r.width, 1));
    expect(r.right, lessThan(c.left));
    expect(c.right, lessThan(a.left));
  });

  testWidgets('com a fonte do sistema grande, o número que encolhe não muda o '
      'tamanho do R, C ou A', (tester) async {
    // A causa: um "100" que não cabe encolhe dentro de uma linha de altura
    // fixa. Sem ela, o R de três dígitos ficava mais baixo que o C e o A de
    // um, e o tamanho mudava pelo número — não só a cor pela ênfase.
    final session = PackageSession();
    for (var i = 0; i < 100; i++) {
      session.add(_read('r$i'));
    }
    session.add(_read('a1', type: PackageType.agencia));

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(3)),
          child: Scaffold(
            body: PackageReview(
              session: session,
              previousBairros: const [],
              onSave: (_) {},
              onBack: () {},
            ),
          ),
        ),
      ),
    );

    final r = tester.getRect(find.byKey(const ValueKey('total-R')));
    final c = tester.getRect(find.byKey(const ValueKey('total-C')));
    final a = tester.getRect(find.byKey(const ValueKey('total-A')));
    expect([c.top, a.top], [r.top, r.top]);
    expect([c.height, a.height], [r.height, r.height]);
  });

  testWidgets('"A conferir" acima de Pacotes e Paradas, uma linha por razão', (
    tester,
  ) async {
    await _pump(tester, session: _porConferir());

    final block = tester.getRect(find.byKey(const ValueKey('a-conferir')));
    final pacotes = tester.getRect(find.byKey(const ValueKey('campo-pacotes')));
    final tipos = tester.getRect(find.byKey(const ValueKey('total-R')));
    expect(block.top, greaterThanOrEqualTo(tipos.bottom));
    expect(block.bottom, lessThanOrEqualTo(pacotes.top));

    for (final reason in CheckReason.values) {
      final group = find.byKey(ValueKey('grupo-${reason.name}'));
      expect(group, findsOneWidget, reason: reason.name);
      expect(
        find.descendant(
          of: group,
          matching: find.text(checkReasonLabel(reason, 1)),
        ),
        findsOneWidget,
        reason: reason.name,
      );
    }
    // A frase de hoje do que não casou continua, dentro do grupo dele.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('grupo-semBairro')),
        matching: find.textContaining('"Água Fria", que não está na lista'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('razão sem pacote não tem linha, e sem nada a conferir não há '
      'bloco', (tester) async {
    await _pump(tester);

    expect(find.byKey(const ValueKey('grupo-semBairro')), findsOneWidget);
    for (final reason in CheckReason.values.skip(1)) {
      expect(
        find.byKey(ValueKey('grupo-${reason.name}')),
        findsNothing,
        reason: reason.name,
      );
    }

    await _pump(tester, session: PackageSession()..add(_read('1')));
    expect(find.byKey(const ValueKey('a-conferir')), findsNothing);
  });

  testWidgets('sem a lista, as linhas não são tocáveis', (tester) async {
    await _pump(tester, session: _porConferir());

    for (final reason in CheckReason.values) {
      final ink = tester.widget<InkWell>(
        find.byKey(ValueKey('grupo-${reason.name}')),
      );
      expect(ink.onTap, isNull, reason: reason.name);
    }
  });

  testWidgets('tocar num grupo abre a lista em "A conferir", com o que foi '
      'mudado em Editar', (tester) async {
    final result = await _pump(tester, withList: true);

    await tester.tap(find.byKey(const ValueKey('editar-bairros')));
    await tester.pumpAndSettle();
    await _toggleInEditor(tester, 'Meireles');
    await _toggleInEditor(tester, 'Aldeota');
    await tester.tap(find.byKey(const ValueKey('bairros-pronto')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('campo-pacotes')), '3');
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('grupo-semBairro')));

    expect(result.opened, hasLength(1));
    final (filter, draft) = result.opened.single;
    expect(filter, PackageListFilter.aConferir);
    expect(draft.removed, {'Meireles'});
    expect(draft.added, ['Aldeota']);
    expect(draft.packages, 3);
    // Paradas não foi mexido: nada a guardar.
    expect(draft.stops, isNull);
    expect(draft.sessionTotal, 4);
    expect(draft.sessionStops, 3);
    expect(result.saved, isNull);
  });

  testWidgets('com um rascunho que tirou Meireles, a revisão abre sem '
      'Meireles', (tester) async {
    final result = await _pump(
      tester,
      draft: const ReviewDraft(
        removed: {'Meireles'},
        added: ['Aldeota'],
        sessionTotal: 4,
        sessionStops: 3,
      ),
    );

    expect(_bairroChip('Meireles'), findsNothing);
    expect(_bairroChip('Papicu'), findsOneWidget);
    // O bairro posto continua posto.
    expect(_bairroChip('Aldeota'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('salvar-carga')));
    expect(result.saved!.bairros, ['Papicu', 'Aldeota']);
  });

  testWidgets('bairro tirado que saiu da sessão não fica no rascunho', (
    tester,
  ) async {
    // Tirou Meireles em Editar, e na lista tirou o pacote de Meireles: o
    // bairro não existe mais, e não há o que manter tirado.
    final session = _carga()..remove('3');
    final result = await _pump(
      tester,
      session: session,
      withList: true,
      draft: const ReviewDraft(
        removed: {'Meireles'},
        sessionTotal: 4,
        sessionStops: 3,
      ),
    );

    await tester.tap(find.byKey(const ValueKey('grupo-semBairro')));

    expect(result.opened.single.$2.removed, isEmpty);
  });

  testWidgets('o número digitado volta quando a sessão não mudou', (
    tester,
  ) async {
    await _pump(
      tester,
      draft: const ReviewDraft(
        packages: 3,
        stops: 2,
        sessionTotal: 4,
        sessionStops: 3,
      ),
    );

    expect(_field(tester, 'campo-pacotes'), '3');
    expect(_field(tester, 'campo-paradas'), '2');
    expect(find.textContaining('era '), findsNothing);
  });

  testWidgets('com o total da sessão diferente do rascunho, aparece "era N"', (
    tester,
  ) async {
    // O rascunho foi feito com 5 pacotes e 4 paradas na sessão; na lista,
    // ele tirou um pacote, e a sessão agora tem 4 e 3.
    await _pump(
      tester,
      draft: const ReviewDraft(
        packages: 3,
        stops: 2,
        sessionTotal: 5,
        sessionStops: 4,
      ),
    );

    expect(_field(tester, 'campo-pacotes'), '4');
    expect(_field(tester, 'campo-paradas'), '3');
    expect(find.text('era 3'), findsOneWidget);
    expect(find.text('era 2'), findsOneWidget);
  });

  testWidgets('salvar com conflito pendente é permitido, e o pacote fica sem '
      'bairro', (tester) async {
    final session = PackageSession()
      ..add(_read('1'))
      ..add(_read('2', bairro: 'Aldeota'))
      ..add(_read('2', bairro: 'Meireles'));
    final result = await _pump(tester, session: session);

    expect(find.byKey(const ValueKey('grupo-conflito')), findsOneWidget);
    expect(_canSave(tester), isTrue);

    await tester.tap(find.byKey(const ValueKey('salvar-carga')));
    expect(result.saved!.packages, 2);
    expect(result.saved!.bairros, ['Papicu']);
    expect(result.saved!.pacotesPorBairro, {'Papicu': 1});
  });

  testWidgets('pacotes e paradas lado a lado, dividindo a largura', (
    tester,
  ) async {
    // A causa, não o texto caber: os dois campos na mesma linha.
    await _pump(tester);

    final pacotes = tester.getRect(find.byKey(const ValueKey('campo-pacotes')));
    final paradas = tester.getRect(find.byKey(const ValueKey('campo-paradas')));
    expect(pacotes.top, paradas.top);
    expect(pacotes.width, closeTo(paradas.width, 1));
  });

  testWidgets('salvar sem editar grava o que foi lido', (tester) async {
    final result = await _pump(tester);

    await tester.tap(find.byKey(const ValueKey('salvar-carga')));

    final load = result.saved!;
    expect(load.packages, 4);
    expect(load.stops, 3);
    expect(load.bairros, ['Papicu', 'Meireles']);
    expect(load.pacotesPorBairro, {'Papicu': 2, 'Meireles': 1});
  });

  testWidgets('o total corrigido é o que vai, e a medição acompanha', (
    tester,
  ) async {
    // Tirou a caixa da agência fechada sem ler de novo.
    final result = await _pump(tester);

    await tester.enterText(find.byKey(const ValueKey('campo-pacotes')), '2');
    await tester.enterText(find.byKey(const ValueKey('campo-paradas')), '1');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('salvar-carga')));

    expect(result.saved!.packages, 2);
    expect(result.saved!.pacotesPorBairro, {'Papicu': 2});
  });

  testWidgets('zero pacotes ou mais paradas que pacotes não salva', (
    tester,
  ) async {
    await _pump(tester);

    await tester.enterText(find.byKey(const ValueKey('campo-pacotes')), '0');
    await tester.pump();
    expect(_canSave(tester), isFalse);

    await tester.enterText(find.byKey(const ValueKey('campo-pacotes')), '2');
    await tester.enterText(find.byKey(const ValueKey('campo-paradas')), '3');
    await tester.pump();
    expect(_canSave(tester), isFalse);
    expect(find.text('Mais paradas que pacotes.'), findsOneWidget);
  });

  testWidgets('o que não casou com a lista aparece, com a contagem', (
    tester,
  ) async {
    await _pump(tester);

    expect(find.text('1 pacote sem bairro reconhecido'), findsOneWidget);
    expect(find.textContaining('"Água Fria"'), findsOneWidget);
  });

  testWidgets('diz quais bairros do agendamento a leitura substitui', (
    tester,
  ) async {
    await _pump(tester, previous: const ['Aldeota', 'Papicu']);

    expect(
      find.text('Substitui o que estava marcado no agendamento: Aldeota.'),
      findsOneWidget,
    );
  });

  testWidgets('sem diferença do agendamento, nada a avisar', (tester) async {
    await _pump(tester, previous: const ['Papicu']);

    expect(find.byKey(const ValueKey('substitui')), findsNothing);
  });

  testWidgets('com um pacote pelo CEP, a revisão dá o crédito do CEP Aberto, '
      'visível', (tester) async {
    // A ODbL pede o crédito onde o dado aparece, como o do OpenStreetMap no
    // mapa: uma linha na própria revisão, nunca atrás de um botão.
    final session = PackageSession()
      ..add(_read('1'))
      ..add(
        const LabelRead(
          shipmentId: '2',
          type: PackageType.residencial,
          cepBairro: 'Pici',
          stopKey: 'p-2',
        ),
      );
    expect(session['2']!.bairroSource, BairroSource.cepOnly);
    expect(session.usedCepTable, isTrue);

    await _pump(tester, session: session);

    final credit = find.byKey(const ValueKey('atribuicao-cep'));
    expect(credit, findsOneWidget);
    final text = tester.widget<Text>(credit);
    expect(
      text.data,
      'Bairros pelo CEP: contém informações do CEP Aberto (cepaberto.com), '
      'sob a licença ODbL. A tabela está em iter-mn.web.app.',
    );
    // A mesma frase do cabeçalho do asset (cepAbertoNotice): os dois nunca
    // dizem coisas diferentes.
    expect(
      text.data!.toLowerCase(),
      contains(cepAbertoNotice.substring(1).toLowerCase()),
    );
    // E onde está a cópia da tabela derivada, a oferta que a ODbL pede: a
    // página inicial do site leva a ela.
    expect(text.data, endsWith('A tabela está em $iterSite.'));
    final theme = Theme.of(tester.element(credit));
    expect(text.style, theme.textTheme.bodySmall);
    // Na própria folha, abaixo dos bairros e antes de salvar: o entregador
    // passa por ela a caminho do botão.
    final bairros = tester.getRect(find.text('Bairros'));
    final salvar = tester.getRect(find.byKey(const ValueKey('salvar-carga')));
    final line = tester.getRect(credit);
    expect(line.top, greaterThan(bairros.bottom));
    expect(line.bottom, lessThanOrEqualTo(salvar.top));
  });

  testWidgets('sem nenhum pacote pelo CEP, sem crédito', (tester) async {
    final session = _carga();
    expect(session.usedCepTable, isFalse);

    await _pump(tester, session: session);

    expect(find.byKey(const ValueKey('atribuicao-cep')), findsNothing);
    expect(find.textContaining('CEP Aberto'), findsNothing);
  });

  testWidgets('voltar a ler não salva', (tester) async {
    final result = await _pump(tester);

    await tester.tap(find.byKey(const ValueKey('voltar-a-ler')));

    expect(result.back, 1);
    expect(result.saved, isNull);
  });
}
