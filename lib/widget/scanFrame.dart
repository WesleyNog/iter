import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:iter/Utils/packageStyle.dart';

/// Onde a mira está: o tamanho da tela em que ela foi medida e o retângulo
/// dela nessa tela.
///
/// Quem mede é o layout (`ReaderLayout`), pelo que o cartão e o painel
/// ocupam de fato; quem lê é o fosco, para desenhar o furo, e o leitor, para
/// levar a mira ao quadro por [coverToFrame]. A tela vai junto porque a mira
/// só tem sentido nela: levada ao quadro com outra tela, decidiria noutro
/// lugar.
typedef ScanGeometry = ({Size view, Rect window});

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
  const ScanFrame({
    super.key,
    required EdgeInsets this.insets,
    this.aspect = labelAspect,
  }) : geometry = null;

  /// A mira que o layout mediu (`ReaderLayout`), desenhada onde [geometry]
  /// diz.
  ///
  /// Nada aqui reconstrói quando ela muda: o recorte e a borda **ouvem** o
  /// notifier e só se repintam. Quem o escreve é o layout, e um build
  /// agendado durante o layout é um erro do Flutter.
  const ScanFrame.measured({
    super.key,
    required ValueListenable<ScanGeometry> this.geometry,
  }) : insets = null,
       aspect = labelAspect;

  /// O que fica coberto em cima (o cartão da última leitura), embaixo (a barra
  /// de contagem) e dos lados: a janela vive no espaço que sobra.
  final EdgeInsets? insets;

  /// A mira medida — ver [ScanFrame.measured].
  final ValueListenable<ScanGeometry>? geometry;

  /// Largura sobre altura.
  final double aspect;

  /// A etiqueta do Mercado Livre: ~455×760 na foto de uma etiqueta A.
  static const labelAspect = 0.62;

  static const radius = Radius.circular(18);

  /// A maior janela de proporção [aspect] que cabe em [area] menos [insets],
  /// centrada nesse espaço — e não na tela, onde a barra a cobriria embaixo.
  ///
  /// Sem espaço livre — fonte enorme numa tela baixa —, a janela sai com
  /// tamanho **zero** no meio do que seria o espaço, nunca negativa: um
  /// retângulo invertido viraria um furo torto no fosco, e [coverToFrame],
  /// que monta o retângulo do quadro com `Rect.fromPoints`, o desinverteria
  /// — a mira que decide passaria a conter pontos onde nenhuma foi desenhada.
  static Rect windowFor(
    Size area,
    EdgeInsets insets, {
    double aspect = labelAspect,
  }) {
    final free = insets.deflateRect(Offset.zero & area);
    if (free.width <= 0 || free.height <= 0) {
      return Rect.fromCenter(center: free.center, width: 0, height: 0);
    }
    var height = free.height;
    var width = height * aspect;
    if (width > free.width) {
      width = free.width;
      height = width / aspect;
    }
    return Rect.fromCenter(center: free.center, width: width, height: height);
  }

  /// O furo com os cantos da mira.
  static RRect holeOf(Rect window) => RRect.fromRectAndRadius(window, radius);

  @override
  Widget build(BuildContext context) {
    final geometry = this.geometry;
    if (geometry != null) {
      return IgnorePointer(
        child: _frosted(
          OutsideWindowClipper.measured(geometry),
          _BorderPainter.measured(geometry),
        ),
      );
    }

    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final hole = holeOf(
            windowFor(constraints.biggest, insets!, aspect: aspect),
          );
          return _frosted(OutsideWindowClipper(hole), _BorderPainter(hole));
        },
      ),
    );
  }

  static Widget _frosted(CustomClipper<Path> clipper, CustomPainter border) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // O desfoque é recortado para **fora** da janela: o
        // `BackdropFilter` respeita o `ClipPath` acima dele. Sigma baixo de
        // propósito — ele repinta a cada quadro da câmera.
        ClipPath(
          clipper: clipper,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
            child: const ColoredBox(color: ReaderTone.frost),
          ),
        ),
        CustomPaint(painter: border),
      ],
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
  /// Um furo fixo.
  const OutsideWindowClipper(RRect hole) : _hole = hole, _geometry = null;

  /// O furo onde [geometry] diz, lido na hora de recortar. O `reclip` é o
  /// que refaz o recorte quando o layout mede outra mira — sem build.
  OutsideWindowClipper.measured(ValueListenable<ScanGeometry> geometry)
    : _hole = null,
      _geometry = geometry,
      super(reclip: geometry);

  final RRect? _hole;
  final ValueListenable<ScanGeometry>? _geometry;

  RRect get hole => _hole ?? ScanFrame.holeOf(_geometry!.value.window);

  @override
  Path getClip(Size size) => Path()
    ..fillType = PathFillType.evenOdd
    ..addRect(Offset.zero & size)
    ..addRRect(hole);

  @override
  bool shouldReclip(OutsideWindowClipper oldClipper) =>
      oldClipper._geometry != _geometry || oldClipper._hole != _hole;
}

class _BorderPainter extends CustomPainter {
  const _BorderPainter(RRect hole) : _hole = hole, _geometry = null;

  /// Como [OutsideWindowClipper.measured]: o `repaint` redesenha a borda
  /// quando o layout mede outra mira, sem build.
  _BorderPainter.measured(ValueListenable<ScanGeometry> geometry)
    : _hole = null,
      _geometry = geometry,
      super(repaint: geometry);

  final RRect? _hole;
  final ValueListenable<ScanGeometry>? _geometry;

  RRect get _current => _hole ?? ScanFrame.holeOf(_geometry!.value.window);

  @override
  void paint(Canvas canvas, Size size) {
    final hole = _current;
    // Sem espaço para a mira, não há mira: uma borda em volta de nada seria
    // um ponto branco no meio do fosco.
    if (hole.outerRect.isEmpty) return;
    canvas.drawRRect(
      hole,
      Paint()
        ..color = ReaderTone.windowBorder
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(_BorderPainter oldDelegate) =>
      oldDelegate._geometry != _geometry || oldDelegate._hole != _hole;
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
