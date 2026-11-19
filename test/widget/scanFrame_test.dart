import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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
}
