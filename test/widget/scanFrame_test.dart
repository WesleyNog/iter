import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/packageStyle.dart';
import 'package:iter/widget/scanFrame.dart';

void main() {
  group('ScanFrame', () {
    test('a janela é alta, no formato da etiqueta, no espaço livre', () {
      // Tela de 390×740: 100 em cima (cartão), 240 embaixo (barra), 24 dos
      // lados. Sobram 342×400, e a janela de 0,62 é limitada pela altura.
      final window = ScanFrame.windowFor(
        const Size(390, 740),
        const EdgeInsets.fromLTRB(24, 100, 24, 240),
      );

      expect(window.height, closeTo(400, 0.01));
      expect(window.width, closeTo(248, 0.01));
      expect(window.height, greaterThan(window.width));
      // Centrada no espaço livre, não na tela.
      expect(window.center, const Offset(195, 300));
    });

    test('numa tela larga, a largura é que limita', () {
      final window = ScanFrame.windowFor(
        const Size(400, 2000),
        const EdgeInsets.fromLTRB(24, 100, 24, 240),
      );

      expect(window.width, closeTo(352, 0.01));
      expect(window.width / window.height, closeTo(0.62, 0.001));
    });

    test('o fosco cobre o lado de fora e não a janela', () {
      final hole = RRect.fromRectAndRadius(
        const Rect.fromLTWH(50, 270, 300, 260),
        ScanFrame.radius,
      );
      final path = OutsideWindowClipper(hole).getClip(const Size(400, 800));

      expect(path.contains(const Offset(10, 10)), isTrue);
      expect(path.contains(const Offset(200, 790)), isTrue);
      expect(path.contains(const Offset(200, 400)), isFalse);
    });

    testWidgets('não intercepta toque', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: ScanFrame(insets: EdgeInsets.all(24))),
      );

      expect(
        find.descendant(
          of: find.byType(ScanFrame),
          matching: find.byType(IgnorePointer),
        ),
        findsWidgets,
      );
    });
  });

  group('coverToView e coverToFrame', () {
    void expectOffset(Offset actual, Offset expected) {
      expect(actual.dx, closeTo(expected.dx, 1e-6));
      expect(actual.dy, closeTo(expected.dy, 1e-6));
    }

    void expectRect(Rect actual, Rect expected) {
      expect(actual.left, closeTo(expected.left, 1e-6));
      expect(actual.top, closeTo(expected.top, 1e-6));
      expect(actual.right, closeTo(expected.right, 1e-6));
      expect(actual.bottom, closeTo(expected.bottom, 1e-6));
    }

    // Um quadro em pé de 1080×1920 numa tela de 390×844. A altura é que
    // limita: escala 844/1920, o quadro desenhado fica com 474,75 de largura,
    // e 42,375 saem de cada lado da tela. Em cima e embaixo, nada se perde.
    const frame = Size(1080, 1920);
    const view = Size(390, 844);
    const cut = 42.375;
    const scale = 844 / 1920;

    test('o quadro cobre a tela: os lados são cortados, a altura não', () {
      expectOffset(
        coverToView(const Offset(540, 960), frame: frame, view: view),
        const Offset(195, 422),
      );
      expectOffset(
        coverToView(Offset.zero, frame: frame, view: view),
        const Offset(-cut, 0),
      );
      expectOffset(
        coverToView(const Offset(1080, 1920), frame: frame, view: view),
        const Offset(390 + cut, 844),
      );
    });

    test('a metade do meio do quadro tem um lugar conhecido na tela', () {
      // 270..810 × 480..1440 no quadro: 270 × 0,4396 − 42,375 = 76,3125, e
      // 480 × 0,4396 = 211.
      expectRect(
        coverToFrame(
          const Rect.fromLTRB(76.3125, 211, 313.6875, 633),
          frame: frame,
          view: view,
        ),
        const Rect.fromLTRB(270, 480, 810, 1440),
      );
    });

    test('a tela inteira é a faixa do meio do quadro, de cima a baixo', () {
      expectRect(
        coverToFrame(Offset.zero & view, frame: frame, view: view),
        const Rect.fromLTRB(cut / scale, 0, 1080 - cut / scale, 1920),
      );
    });

    test('ida e volta, cortando dos lados ou em cima e embaixo', () {
      const box = Rect.fromLTRB(300, 200, 780, 900);
      for (final (frame, view) in const [
        (Size(1080, 1920), Size(390, 844)), // lados cortados
        (Size(1920, 1080), Size(390, 844)), // quadro deitado
        (Size(1080, 1920), Size(600, 800)), // em cima e embaixo cortados
        (Size(1080, 1920), Size(540, 960)), // mesma proporção
      ]) {
        final onScreen = Rect.fromPoints(
          coverToView(box.topLeft, frame: frame, view: view),
          coverToView(box.bottomRight, frame: frame, view: view),
        );
        expectRect(coverToFrame(onScreen, frame: frame, view: view), box);
      }
    });

    test('a mira levada ao quadro separa os pontos como a mira desenhada', () {
      // É a conta que decide se o código de cima conta: o ponto do quadro
      // está dentro da mira do quadro se, e só se, ele aparece dentro da mira
      // desenhada.
      final window = ScanFrame.windowFor(
        view,
        const EdgeInsets.fromLTRB(24, 100, 24, 244),
      );
      final inFrame = coverToFrame(window, frame: frame, view: view);

      var inside = 0, outside = 0;
      for (var x = 5.0; x < frame.width; x += 37) {
        for (var y = 5.0; y < frame.height; y += 37) {
          final point = Offset(x, y);
          final drawn = coverToView(point, frame: frame, view: view);
          expect(inFrame.contains(point), window.contains(drawn));
          inFrame.contains(point) ? inside++ : outside++;
        }
      }
      // A grade cai dos dois lados, senão o teste não provaria nada.
      expect(inside, greaterThan(0));
      expect(outside, greaterThan(0));
    });
  });

  group('ScanMark', () {
    Future<void> pump(WidgetTester tester, ScanMarkKind kind, int serial) =>
        tester.pumpWidget(
          MaterialApp(
            home: Center(
              child: ScanMark(kind: kind, serial: serial),
            ),
          ),
        );

    testWidgets('contou é ✓, não contou é ✗', (tester) async {
      await pump(tester, ScanMarkKind.counted, 1);
      expect(find.byKey(const ValueKey('marca-contou')), findsOneWidget);

      await pump(tester, ScanMarkKind.notCounted, 2);
      expect(find.byKey(const ValueKey('marca-nao-contou')), findsOneWidget);
    });

    testWidgets('aparece e some sozinho', (tester) async {
      await pump(tester, ScanMarkKind.counted, 1);
      await tester.pump(ScanMark.duration * 0.4);
      expect(tester.widget<Opacity>(find.byType(Opacity)).opacity, 1);

      await tester.pumpAndSettle();
      expect(tester.widget<Opacity>(find.byType(Opacity)).opacity, 0);
    });

    testWidgets('outro serial faz aparecer de novo', (tester) async {
      // Dois pacotes novos seguidos: o mesmo ✓, outro serial.
      await pump(tester, ScanMarkKind.counted, 1);
      await tester.pumpAndSettle();

      await pump(tester, ScanMarkKind.counted, 2);
      await tester.pump(ScanMark.duration * 0.4);
      expect(tester.widget<Opacity>(find.byType(Opacity)).opacity, 1);
    });
  });
  group('windowFor sem espaço livre', () {
    test('o retângulo sai com tamanho zero, nunca negativo', () {
      // O cartão e o painel medidos podem não deixar nada — fonte enorme numa
      // tela baixa. Uma janela negativa viraria um furo invertido no fosco e
      // uma mira que "contém" pontos ao avesso.
      const area = Size(390, 844);
      for (final insets in const [
        EdgeInsets.fromLTRB(24, 500, 24, 500), // mais alto que a tela
        EdgeInsets.fromLTRB(300, 100, 300, 100), // mais largo que a tela
        EdgeInsets.fromLTRB(24, 400, 24, 444), // altura livre exata zero
      ]) {
        final window = ScanFrame.windowFor(area, insets);

        expect(window.width, 0, reason: '$insets');
        expect(window.height, 0, reason: '$insets');
        expect((Offset.zero & area).contains(window.center), isTrue);
        expect(window.contains(window.center), isFalse);
      }
    });

    test('levada ao quadro, a mira sem espaço continua sem conter nada', () {
      // O perigo do retângulo invertido não fica no desenho: `coverToFrame`
      // o monta com `Rect.fromPoints`, que o desinverte, e a mira que decide
      // passaria a conter pontos onde nenhuma mira foi desenhada — o código
      // de cima de qualquer etiqueta ali contaria.
      const area = Size(390, 844);
      const frame = Size(1080, 1920);
      for (final insets in const [
        EdgeInsets.fromLTRB(24, 500, 24, 500),
        EdgeInsets.fromLTRB(300, 100, 300, 100),
      ]) {
        final decides = coverToFrame(
          ScanFrame.windowFor(area, insets),
          frame: frame,
          view: area,
        );

        expect(decides.isEmpty, isTrue, reason: '$insets');
        expect(decides.contains(decides.center), isFalse, reason: '$insets');
      }
    });
  });

  group('ScanFrame.measured', () {
    const view = Size(390, 844);
    const first = Rect.fromLTWH(70, 150, 250, 400);
    const second = Rect.fromLTWH(100, 200, 190, 300);
    ScanGeometry at(Rect window) => (view: view, window: window);

    Finder inFrame(Finder matching) =>
        find.descendant(of: find.byType(ScanFrame), matching: matching);

    Future<ValueNotifier<ScanGeometry>> pumpMeasured(
      WidgetTester tester,
      Rect window,
    ) async {
      tester.view.physicalSize = view;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final geometry = ValueNotifier<ScanGeometry>(at(window));
      addTearDown(geometry.dispose);
      await tester.pumpWidget(
        MaterialApp(home: ScanFrame.measured(geometry: geometry)),
      );
      return geometry;
    }

    test('o recorte lê a janela da geometria na hora de recortar', () {
      final geometry = ValueNotifier<ScanGeometry>(at(first));
      addTearDown(geometry.dispose);
      final clipper = OutsideWindowClipper.measured(geometry);

      var path = clipper.getClip(view);
      expect(path.contains(first.center), isFalse);
      expect(path.contains(const Offset(10, 10)), isTrue);

      geometry.value = at(second);
      path = clipper.getClip(view);
      // Dentro da primeira janela e fora da segunda: agora é fosco.
      expect(path.contains(const Offset(80, 160)), isTrue);
      expect(path.contains(second.center), isFalse);
    });

    testWidgets('o fosco e a borda são os do ReaderTone, no furo da '
        'geometria', (tester) async {
      await pumpMeasured(tester, first);

      expect(
        tester.widget<ColoredBox>(inFrame(find.byType(ColoredBox))).color,
        ReaderTone.frost,
      );
      expect(
        tester.renderObject(inFrame(find.byType(CustomPaint))),
        paints..rrect(
          rrect: RRect.fromRectAndRadius(first, ScanFrame.radius),
          color: ReaderTone.windowBorder,
          style: PaintingStyle.stroke,
        ),
      );
    });

    testWidgets('a geometria nova repinta o fosco e a borda, sem build', (
      tester,
    ) async {
      // Quem escreve a geometria é o layout: só ouvintes de pintura podem
      // ouvi-la. Um build agendado durante o layout é um erro.
      final geometry = await pumpMeasured(tester, first);
      final clip = tester.renderObject<RenderClipPath>(
        inFrame(find.byType(ClipPath)),
      );
      final border = tester.renderObject<RenderCustomPaint>(
        inFrame(find.byType(CustomPaint)),
      );
      expect(clip.debugNeedsPaint, isFalse);
      expect(border.debugNeedsPaint, isFalse);

      // O que reconstruir dentro do fosco. O resto da árvore (o foco do
      // `MaterialApp` se acomodando depois do primeiro quadro) não importa.
      final rebuilt = <Widget>[];
      debugOnRebuildDirtyWidget = (element, _) {
        if (element.widget is ScanFrame ||
            element.findAncestorWidgetOfExactType<ScanFrame>() != null) {
          rebuilt.add(element.widget);
        }
      };
      addTearDown(() => debugOnRebuildDirtyWidget = null);

      geometry.value = at(second);
      expect(clip.debugNeedsPaint, isTrue);
      expect(border.debugNeedsPaint, isTrue);

      await tester.pump();
      expect(rebuilt, isEmpty);
      expect(
        border,
        paints..rrect(rrect: RRect.fromRectAndRadius(second, ScanFrame.radius)),
      );
      final path = OutsideWindowClipper.measured(geometry).getClip(view);
      expect(path.contains(second.center), isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('janela vazia: fosco inteiro e nenhuma borda', (tester) async {
      await pumpMeasured(
        tester,
        Rect.fromCenter(center: const Offset(195, 422), width: 0, height: 0),
      );

      expect(
        tester.renderObject(inFrame(find.byType(CustomPaint))),
        paintsNothing,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('não intercepta toque', (tester) async {
      await pumpMeasured(tester, first);

      expect(inFrame(find.byType(IgnorePointer)), findsWidgets);
    });
  });
}
