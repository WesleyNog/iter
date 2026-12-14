import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/packageLabel.dart';
import 'package:iter/Utils/packageSession.dart';
import 'package:iter/Utils/packageStyle.dart';
import 'package:iter/widget/glassSurface.dart';
import 'package:iter/widget/packageCounterBar.dart';
import 'package:iter/widget/packageList.dart';

LabelRead _read(
  String id,
  PackageType? type, {
  String? stop,
  String? bairro = 'Papicu',
}) => LabelRead(
  shipmentId: id,
  type: type,
  bairro: bairro,
  stopKey: stop ?? 'cep-$id',
);

class _Taps {
  final opened = <PackageListFilter>[];
  int finished = 0;
  int torch = 0;
  final picked = <(String, PackageType)>[];
}

/// A largura de uma tela de 390 menos a margem do painel.
const _phone = 366.0;

/// Um envio inventado: nenhum dado de etiqueta.
const _id = '40000000001';

Future<_Taps> _pump(
  WidgetTester tester,
  PackageSession session, {
  bool? torchOn = false,
  String? askLetterFor,
  double? width,
  double scale = 1,
}) async {
  final taps = _Taps();
  final bar = PackageCounterBar(
    session: session,
    torchOn: torchOn,
    onTorch: () => taps.torch++,
    askLetterFor: askLetterFor,
    onPickType: (id, type) => taps.picked.add((id, type)),
    onOpenList: taps.opened.add,
    onFinish: () => taps.finished++,
  );
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: Scaffold(
            body: Center(
              child: width == null ? bar : SizedBox(width: width, child: bar),
            ),
          ),
        ),
      ),
    ),
  );
  return taps;
}

PackageTypeChip _chip(WidgetTester tester, String letter) =>
    tester.widget<PackageTypeChip>(find.byKey(ValueKey('chip-$letter')));

Finder _inPanel(Finder matching) => find.descendant(
  of: find.byKey(const ValueKey('painel')),
  matching: matching,
);

Finder _inToCheck(Finder matching) => find.descendant(
  of: find.byKey(const ValueKey('a-conferir')),
  matching: matching,
);

void main() {
  testWidgets('conta cada tipo, o total e as paradas', (tester) async {
    final session = PackageSession()
      ..add(_read('1', PackageType.residencial, stop: 'p1'))
      ..add(_read('2', PackageType.residencial, stop: 'p1'))
      ..add(_read('3', PackageType.comercial))
      ..add(_read('4', PackageType.agencia));
    await _pump(tester, session);

    expect(find.textContaining('4 pacotes'), findsOneWidget);
    expect(find.textContaining('3 paradas'), findsOneWidget);
    expect(_chip(tester, 'R').count, 2);
    expect(_chip(tester, 'C').count, 1);
    expect(_chip(tester, 'A').count, 1);
  });

  testWidgets('A tem o destaque mais forte, C o do meio, R nenhum', (
    tester,
  ) async {
    // A causa, não o pixel: qual nível cada chip recebe. Como o nível vira
    // cor e tamanho é coisa de aparelho.
    await _pump(
      tester,
      PackageSession()
        ..add(_read('1', PackageType.residencial))
        ..add(_read('2', PackageType.comercial))
        ..add(_read('3', PackageType.agencia)),
    );

    expect(_chip(tester, 'A').emphasis, ChipEmphasis.forte);
    expect(_chip(tester, 'C').emphasis, ChipEmphasis.alerta);
    expect(_chip(tester, 'R').emphasis, ChipEmphasis.normal);
  });

  testWidgets('o zero não acende, e o primeiro acende no lugar', (
    tester,
  ) async {
    // O "A 0" em vermelho cheio, visto no iPhone: atenção para o que não
    // existe. Sem A nem C, os dois ficam como o R — no mesmo retângulo.
    final session = PackageSession()..add(_read('1', PackageType.residencial));
    await _pump(tester, session);

    expect(_chip(tester, 'A').emphasis, ChipEmphasis.normal);
    expect(_chip(tester, 'C').emphasis, ChipEmphasis.normal);
    final before = tester.getRect(find.byKey(const ValueKey('chip-A')));

    session.add(_read('2', PackageType.agencia));
    await _pump(tester, session);

    expect(_chip(tester, 'A').emphasis, ChipEmphasis.forte);
    expect(_chip(tester, 'C').emphasis, ChipEmphasis.normal);
    expect(tester.getRect(find.byKey(const ValueKey('chip-A'))), before);
  });

  testWidgets('R, C, A e "?" têm o mesmo tamanho, na mesma linha', (
    tester,
  ) async {
    // A causa, e não "parece alinhado": no aparelho o A era mais alto que os
    // outros. Com o destaque só de cor e cada um num `Expanded`, os quatro
    // retângulos são iguais — qualquer que seja a fonte.
    await _pump(
      tester,
      PackageSession()
        ..add(_read('1', PackageType.agencia))
        ..add(_read('2', null)),
    );

    final rects = [
      for (final key in ['chip-R', 'chip-C', 'chip-A', 'chip-?'])
        tester.getRect(find.byKey(ValueKey(key))),
    ];
    for (final rect in rects.skip(1)) {
      expect(rect.top, rects.first.top);
      expect(rect.height, rects.first.height);
      expect(rect.width, closeTo(rects.first.width, 0.5));
    }
  });

  testWidgets('A conferir conta as cinco razões, cada pacote uma vez', (
    tester,
  ) async {
    // Só nomes da lista e envios inventados.
    final session = PackageSession()
      // Sem bairro.
      ..add(_read('1', PackageType.residencial, bairro: null))
      // Conflito: a etiqueta diz um, o CEP outro.
      ..add(
        const LabelRead(
          shipmentId: '2',
          type: PackageType.residencial,
          bairro: 'Papicu',
          rawBairro: 'Papicu',
          cepBairro: 'Pici',
          stopKey: 'cep-2',
        ),
      )
      // Pelo CEP, sem a rua para confirmar.
      ..add(
        const LabelRead(
          shipmentId: '3',
          type: PackageType.residencial,
          cepBairro: 'Pici',
          stopKey: 'cep-3',
        ),
      )
      // O nome lido é de outra cidade.
      ..add(
        const LabelRead(
          shipmentId: '4',
          type: PackageType.residencial,
          rawBairro: 'Cocó',
          otherCityBairro: 'Cocó',
          stopKey: 'cep-4',
        ),
      )
      // Sem letra.
      ..add(_read('5', null))
      // Duas razões — sem letra e sem bairro —, um pacote só.
      ..add(_read('6', null, bairro: null))
      // Nada a conferir.
      ..add(_read('7', PackageType.agencia));

    // A sessão de teste cobre as cinco razões.
    for (final reason in CheckReason.values) {
      expect(session.countReason(reason), greaterThan(0), reason: reason.name);
    }

    final taps = await _pump(tester, session);

    expect(_inToCheck(find.text('A conferir 6')), findsOneWidget);
    // O chip "Bairros" saiu: abria a mesma lista do total.
    expect(find.byKey(const ValueKey('chip-bairros')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('a-conferir')));

    expect(taps.opened, [PackageListFilter.aConferir]);
  });

  testWidgets('A conferir está sempre lá, com "Nada a conferir" no zero', (
    tester,
  ) async {
    // Sempre presente: aparecer e sumir mudaria a altura do painel — e com
    // ela a da mira.
    for (final session in [
      PackageSession(),
      PackageSession()..add(_read('1', PackageType.agencia)),
    ]) {
      final taps = await _pump(tester, session);

      expect(_inToCheck(find.text('Nada a conferir')), findsOneWidget);

      // Abrir uma lista vazia não ajuda ninguém.
      await tester.tap(find.byKey(const ValueKey('a-conferir')));
      expect(taps.opened, isEmpty);
    }
  });

  testWidgets('o "?" só aparece quando há pacote sem letra', (tester) async {
    await _pump(tester, PackageSession()..add(_read('1', PackageType.agencia)));
    expect(find.byKey(const ValueKey('chip-?')), findsNothing);

    await _pump(tester, PackageSession()..add(_read('1', null)));
    expect(_chip(tester, '?').count, 1);
  });

  testWidgets('singular para um pacote e uma parada', (tester) async {
    await _pump(tester, PackageSession()..add(_read('1', PackageType.agencia)));

    expect(find.textContaining('1 pacote'), findsOneWidget);
    expect(find.textContaining('1 parada'), findsOneWidget);
  });

  testWidgets('tocar num tipo abre a lista daquele tipo', (tester) async {
    final taps = await _pump(
      tester,
      PackageSession()..add(_read('1', PackageType.agencia)),
    );

    await tester.tap(find.byKey(const ValueKey('chip-A')));
    await tester.tap(find.byKey(const ValueKey('total')));

    expect(taps.opened, [PackageListFilter.agencia, PackageListFilter.todos]);
  });

  testWidgets('Finalizar não existe sem nenhum pacote', (tester) async {
    final taps = await _pump(tester, PackageSession());

    await tester.tap(find.byKey(const ValueKey('finalizar')));

    expect(taps.finished, 0);
  });

  group('a lanterna', () {
    testWidgets('fica no painel, ao lado do Finalizar', (tester) async {
      // Na zona do polegar, e não no canto da AppBar.
      await _pump(
        tester,
        PackageSession()..add(_read('1', PackageType.agencia)),
      );

      expect(_inPanel(find.byKey(const ValueKey('lanterna'))), findsOneWidget);
      expect(find.byTooltip('Lanterna'), findsOneWidget);

      final torch = tester.getRect(find.byKey(const ValueKey('lanterna')));
      final finish = tester.getRect(find.byKey(const ValueKey('finalizar')));
      expect(torch.center.dy, closeTo(finish.center.dy, 0.5));
      expect(torch.right, lessThanOrEqualTo(finish.left));
    });

    testWidgets('sem câmera, fica desabilitada', (tester) async {
      // `toggleTorch` lança antes de a câmera rodar.
      final taps = await _pump(tester, PackageSession(), torchOn: null);

      final button = tester.widget<IconButton>(
        find.byKey(const ValueKey('lanterna')),
      );
      expect(button.onPressed, isNull);

      await tester.tap(find.byKey(const ValueKey('lanterna')));
      expect(taps.torch, 0);
    });

    testWidgets('com a câmera rodando, liga e desliga', (tester) async {
      final taps = await _pump(tester, PackageSession(), torchOn: false);

      expect(_inPanel(find.byIcon(Icons.flash_off)), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('lanterna')));
      expect(taps.torch, 1);

      await _pump(tester, PackageSession(), torchOn: true);
      expect(_inPanel(find.byIcon(Icons.flash_on)), findsOneWidget);
    });
  });

  group('sem letra, os botões R/C/A', () {
    PackageSession untyped() => PackageSession()
      ..add(_read('1', PackageType.residencial))
      ..add(_read(_id, null));

    testWidgets('cobrem os chips e o A conferir, com o final do envio', (
      tester,
    ) async {
      await _pump(tester, untyped(), askLetterFor: _id, width: _phone);

      for (final letter in ['R', 'C', 'A']) {
        expect(
          _inPanel(find.byKey(ValueKey('escolher-$letter'))).hitTestable(),
          findsOneWidget,
          reason: letter,
        );
      }
      // O vínculo à vista: a letra é deste pacote, e não do próximo.
      expect(_inPanel(find.textContaining('…00001')), findsOneWidget);
      // O que ficou por baixo não recebe toque.
      expect(find.byKey(const ValueKey('chip-R')).hitTestable(), findsNothing);
      expect(
        find.byKey(const ValueKey('a-conferir')).hitTestable(),
        findsNothing,
      );
      // O Finalizar e a lanterna continuam: ler o próximo sem responder
      // deixa este como "?".
      expect(
        find.byKey(const ValueKey('finalizar')).hitTestable(),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('lanterna')).hitTestable(),
        findsOneWidget,
      );
    });

    testWidgets('tocar escolhe a letra daquele pacote', (tester) async {
      final taps = await _pump(
        tester,
        untyped(),
        askLetterFor: _id,
        width: _phone,
      );

      await tester.tap(find.byKey(const ValueKey('escolher-A')));

      expect(taps.picked, [(_id, PackageType.agencia)]);
      expect(taps.opened, isEmpty);
    });

    testWidgets('sem pacote pedindo letra, não existem', (tester) async {
      await _pump(tester, untyped(), width: _phone);

      expect(find.byKey(const ValueKey('escolher-A')), findsNothing);
      expect(
        find.byKey(const ValueKey('chip-R')).hitTestable(),
        findsOneWidget,
      );
    });

    for (final scale in [1.0, 3.0]) {
      testWidgets('o painel não muda de tamanho, com fonte $scale×', (
        tester,
      ) async {
        // As linhas cobertas ficam no lugar: se o painel crescesse, a mira
        // pularia enquanto o entregador responde.
        await _pump(tester, untyped(), width: _phone, scale: scale);
        final without = tester.getRect(find.byKey(const ValueKey('painel')));
        final chips = tester.getRect(find.byKey(const ValueKey('chip-R')));

        await _pump(
          tester,
          untyped(),
          askLetterFor: _id,
          width: _phone,
          scale: scale,
        );

        expect(tester.takeException(), isNull);
        expect(tester.getRect(find.byKey(const ValueKey('painel'))), without);
        expect(tester.getRect(find.byKey(const ValueKey('chip-R'))), chips);
      });
    }
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('o painel tem a mesma altura com 1 e com 100 pacotes, com '
        'fonte $scale×', (tester) async {
      // A causa: total, paradas e "A conferir" numa linha só, que encolhe
      // para caber em vez de quebrar — e numa caixa de altura fixa, para o
      // número encolhido não levar a linha junto.
      final one = PackageSession()..add(_read('0', null));
      final hundred = PackageSession();
      for (var i = 0; i < 100; i++) {
        hundred.add(_read('$i', null, bairro: null));
      }

      await _pump(tester, one, width: _phone, scale: scale);
      expect(tester.takeException(), isNull);
      final small = tester.getSize(find.byKey(const ValueKey('painel')));

      await _pump(tester, hundred, width: _phone, scale: scale);
      expect(tester.takeException(), isNull);
      final large = tester.getSize(find.byKey(const ValueKey('painel')));

      expect(large.height, small.height);
    });
  }

  testWidgets('o painel é vidro sem desfoque, com o conteúdo rolável', (
    tester,
  ) async {
    // Sobre o fosco da mira, um segundo filtro reamostraria a câmera a cada
    // quadro. Rolável: com a fonte do sistema no máximo, o painel não estoura
    // o espaço que a tela lhe dá.
    await _pump(tester, PackageSession()..add(_read('1', PackageType.agencia)));

    final glass = tester.widget<GlassSurface>(
      find.byKey(const ValueKey('painel')),
    );
    expect(glass.blur, 0);
    expect(_inPanel(find.byType(BackdropFilter)), findsNothing);
    expect(_inPanel(find.byType(SingleChildScrollView)), findsOneWidget);
  });

  testWidgets('o chip usa as cores do vidro claro', (tester) async {
    // O que o widget declara, nunca a cor do pixel: o painel preto saiu, e
    // o chip de hoje some sobre o vidro. Um de cada tipo, porque o zero não
    // acende.
    await _pump(
      tester,
      PackageSession()
        ..add(_read('1', PackageType.residencial))
        ..add(_read('2', PackageType.comercial))
        ..add(_read('3', PackageType.agencia)),
    );

    for (final (letter, emphasis) in [
      ('R', ChipEmphasis.normal),
      ('C', ChipEmphasis.alerta),
      ('A', ChipEmphasis.forte),
    ]) {
      final colors = chipColors(emphasis, surface: ReaderSurface.glass);
      final material = tester.widget<Material>(
        find
            .descendant(
              of: find.byKey(ValueKey('chip-$letter')),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(material.color, colors.fill, reason: letter);
      expect(
        (material.shape! as StadiumBorder).side.color,
        colors.border,
        reason: letter,
      );
    }
  });
}
