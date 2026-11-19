import 'dart:ui';

import 'package:flutter/material.dart';

/// A janela de leitura por cima da câmera: fora dela fosco e escuro, dentro
/// nítido, com a borda.
///
/// O QR é detectado no quadro inteiro e o OCR lê o quadro inteiro — o
/// endereço às vezes passa da borda, e recortar a leitura pela janela perderia
/// o bairro. Mas a janela não é só guia: levada ao quadro por [coverToFrame],
/// ela é a **mira** que decide o que só a etiqueta da frente pode dizer — o
/// código de cima sem QR só conta com os cantos dentro dela, e o CEP sem a
/// âncora "Endereço:" só vale com o centro dentro dela. No CD os pacotes
/// ficam empilhados, e a etiqueta vizinha também está no quadro.
///
/// **No formato da etiqueta, e tão grande quanto couber.** A primeira versão
/// era 300×260, mais larga que alta — e como a etiqueta é alta, o entregador a
/// enquadrava inteira ali dentro, pequena: o QR chegava com 80–140 px e a
/// letra da tarja com ~12. Uma janela alta faz a etiqueta preencher a tela, e
/// tudo chega maior ao OCR.
class ScanFrame extends StatelessWidget {
  const ScanFrame({super.key, required this.insets, this.aspect = labelAspect});

  /// O que fica coberto em cima (o cartão da última leitura), embaixo (a barra
  /// de contagem) e dos lados: a janela vive no espaço que sobra.
  final EdgeInsets insets;

  /// Largura sobre altura.
  final double aspect;

  /// A etiqueta do Mercado Livre: ~455×760 na foto de uma etiqueta A.
  static const labelAspect = 0.62;

  static const radius = Radius.circular(18);

  /// A maior janela de proporção [aspect] que cabe em [area] menos [insets],
  /// centrada nesse espaço — e não na tela, onde a barra a cobriria embaixo.
  static Rect windowFor(
    Size area,
    EdgeInsets insets, {
    double aspect = labelAspect,
  }) {
    final free = insets.deflateRect(Offset.zero & area);
    var height = free.height;
    var width = height * aspect;
    if (width > free.width) {
      width = free.width;
      height = width / aspect;
    }
    return Rect.fromCenter(center: free.center, width: width, height: height);
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final hole = RRect.fromRectAndRadius(
            windowFor(constraints.biggest, insets, aspect: aspect),
            radius,
          );

          return Stack(
            fit: StackFit.expand,
            children: [
              // O desfoque é recortado para **fora** da janela: o
              // `BackdropFilter` respeita o `ClipPath` acima dele. Sigma baixo
              // de propósito — ele repinta a cada quadro da câmera.
              ClipPath(
                clipper: OutsideWindowClipper(hole),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
                  child: ColoredBox(
                    color: Colors.black.withValues(alpha: 0.45),
                  ),
                ),
              ),
              CustomPaint(painter: _BorderPainter(hole)),
            ],
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Do quadro da câmera à tela, e de volta

/// O `MobileScanner` desenha a câmera com `BoxFit.cover`: o quadro é ampliado
/// até cobrir a tela inteira, centrado, e o que passa da borda é cortado.
///
/// Uma conta só, nas duas direções ([coverToView] e [coverToFrame]): o
/// desenho de depuração vai do quadro para a tela, e a mira vai da tela para o
/// quadro, onde a câmera dá os cantos dos códigos e o OCR dá as caixas. Duas
/// contas escritas à parte deixariam a mira desenhada num lugar e decidindo em
/// outro — e o código de cima da etiqueta da frente seria julgado fora dela.
///
/// [frame] e [view] não podem ser vazios: a câmera diz `Size.zero` enquanto
/// não sabe o tamanho do quadro, e quem chama confere antes.
({double scale, Offset shift}) _cover(Size frame, Size view) {
  assert(!frame.isEmpty && !view.isEmpty, 'quadro ou tela sem tamanho');
  final scale = [
    view.width / frame.width,
    view.height / frame.height,
  ].reduce((a, b) => a > b ? a : b);
  return (
    scale: scale,
    shift: Offset(
      (view.width - frame.width * scale) / 2,
      (view.height - frame.height * scale) / 2,
    ),
  );
}

/// Onde o ponto [p] do quadro da câmera aparece na tela — ver [_cover].
Offset coverToView(Offset p, {required Size frame, required Size view}) {
  final cover = _cover(frame, view);
  return p * cover.scale + cover.shift;
}

/// O retângulo [r] da tela, nas coordenadas do quadro da câmera — ver
/// [_cover]. É assim que a mira ([ScanFrame.windowFor]) chega ao espaço dos
/// cantos dos códigos e das linhas do OCR.
Rect coverToFrame(Rect r, {required Size frame, required Size view}) {
  final cover = _cover(frame, view);
  return Rect.fromPoints(
    (r.topLeft - cover.shift) / cover.scale,
    (r.bottomRight - cover.shift) / cover.scale,
  );
}

/// A tela inteira menos a janela: `evenOdd` faz do retângulo de dentro um
/// furo.
class OutsideWindowClipper extends CustomClipper<Path> {
  const OutsideWindowClipper(this.hole);

  final RRect hole;

  @override
  Path getClip(Size size) => Path()
    ..fillType = PathFillType.evenOdd
    ..addRect(Offset.zero & size)
    ..addRRect(hole);

  @override
  bool shouldReclip(OutsideWindowClipper oldClipper) => oldClipper.hole != hole;
}

class _BorderPainter extends CustomPainter {
  const _BorderPainter(this.hole);

  final RRect hole;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
      hole,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(_BorderPainter oldDelegate) => oldDelegate.hole != hole;
}

/// O que o sinal no meio da tela diz.
enum ScanMarkKind {
  /// Pacote novo, contado: ✓ verde.
  counted,

  /// Lido, mas não contado — já estava na carga, ou foi tirado dela: ✗.
  notCounted,
}

/// O sinal no meio da tela a cada leitura, que aparece e some sozinho.
///
/// [serial] é o que faz ele aparecer **de novo**: o ✓ do pacote seguinte é o
/// mesmo ✓ com outro serial, e a chave nova reinicia a animação. Sem isso, dois
/// pacotes novos seguidos mostrariam um sinal só.
class ScanMark extends StatelessWidget {
  const ScanMark({super.key, required this.kind, required this.serial});

  final ScanMarkKind kind;
  final int serial;

  /// Curto o bastante para não cobrir a próxima etiqueta, longo o bastante para
  /// o olho pegar de relance.
  static const duration = Duration(milliseconds: 900);

  @override
  Widget build(BuildContext context) {
    final counted = kind == ScanMarkKind.counted;
    final color = counted ? Colors.green.shade600 : Colors.red.shade600;

    return IgnorePointer(
      child: TweenAnimationBuilder<double>(
        key: ValueKey(serial),
        tween: Tween(begin: 0, end: 1),
        duration: duration,
        builder: (context, t, child) {
          // Entra rápido, fica, e sai no último terço.
          final opacity = t < 0.15
              ? t / 0.15
              : t > 0.7
              ? (1 - t) / 0.3
              : 1.0;
          final grow = Curves.easeOutBack.transform((t / 0.3).clamp(0.0, 1.0));
          return Opacity(
            opacity: opacity.clamp(0.0, 1.0),
            child: Transform.scale(scale: 0.7 + 0.3 * grow, child: child),
          );
        },
        child: Container(
          width: 120,
          height: 120,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color.withValues(alpha: 0.9),
          ),
          child: Icon(
            counted ? Icons.check_rounded : Icons.close_rounded,
            key: ValueKey(counted ? 'marca-contou' : 'marca-nao-contou'),
            color: Colors.white,
            size: 76,
          ),
        ),
      ),
    );
  }
}
