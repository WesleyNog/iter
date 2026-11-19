import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:iter/widget/scanFrame.dart';

/// A tela do leitor: a câmera, o fosco com a mira, o cartão de cima e o
/// painel de baixo — com a mira no espaço que o cartão e o painel deixam **de
/// fato**.
///
/// Antes, a mira vivia em insets fixos medidos num iPhone: o cartão com
/// R/C/A cobria a mira, e a fonte grande do sistema empurrava o painel por
/// cima dela. Aqui o cartão e o painel são medidos primeiro, e a mira é a
/// maior janela no formato da etiqueta que cabe entre os dois
/// ([ScanFrame.windowFor]). Ver `docs/specs/leitor-de-pacotes-2.md`,
/// tarefa 10.
///
/// **Um layout só, no mesmo quadro.** A mira depende do tamanho do cartão e
/// do painel, que só se conhece no layout. O delegado mede os dois, calcula a
/// mira e a escreve em [geometry] ali mesmo, no `performLayout`. Quem ouve
/// esse notifier são **só ouvintes de pintura** — o `reclip` do recorte e o
/// `repaint` da borda do [ScanFrame.measured]: um `ValueListenableBuilder`
/// nele agendaria um build durante o layout, que o Flutter recusa. O leitor
/// lê o valor na hora da captura, para levar a mira ao quadro por
/// [coverToFrame]; a mira desenhada e a que decide são a mesma conta.
///
/// [overlay] falso é a câmera com erro: some o que só faz sentido sobre a
/// imagem dela — a mira, o fosco, o [top], o [mark] e o [debug] — e
/// [message] ocupa o espaço acima do painel. O [bottom] fica sempre que
/// vier: se o painel aparece com a câmera morta é a tela que decide.
class ReaderLayout extends StatelessWidget {
  const ReaderLayout({
    super.key,
    required this.camera,
    required this.geometry,
    required this.overlay,
    this.top,
    this.bottom,
    this.mark,
    this.message,
    this.debug,
  });

  /// A câmera, na tela inteira. É sempre o **primeiro** filho, com o mesmo
  /// id, em todo estado: o elemento dela sobrevive às trocas de [overlay], e
  /// o `MobileScanner` não é remontado — remontá-lo para o controller e deixa
  /// a câmera preta.
  final Widget camera;

  /// Onde a mira ficou, escrito a cada layout — ver [ScanGeometry].
  final ValueNotifier<ScanGeometry> geometry;

  /// A câmera está de pé: há imagem sobre a qual desenhar.
  final bool overlay;

  /// O que fica em cima da mira: o voltar e o cartão da leitura.
  final Widget? top;

  /// O painel de baixo, na zona do polegar.
  final Widget? bottom;

  /// O ✓ ou ✗ de cada leitura, no meio da mira.
  final Widget? mark;

  /// O que a tela diz quando a câmera não abriu, no lugar da mira.
  final Widget? message;

  /// O desenho de depuração, sobre a câmera inteira.
  final Widget? debug;

  /// O mínimo de altura que o painel deixa para a mira, mesmo com a fonte do
  /// sistema no máximo: o painel rola antes de a mira sumir.
  static const minWindow = 120.0;

  /// O máximo da altura da tela que o [top] ocupa.
  static const topShare = 0.3;

  /// A folga entre as peças e a borda da tela, e entre a mira e o que fica
  /// em cima e embaixo dela — a mesma de antes, do cartão e do painel.
  static const gap = 12.0;

  /// A folga da mira dos lados da tela, a de antes.
  static const windowSide = 24.0;

  @override
  Widget build(BuildContext context) {
    final top = this.top;
    final bottom = this.bottom;
    final mark = this.mark;
    final message = this.message;
    final debug = this.debug;

    return CustomMultiChildLayout(
      delegate: _ReaderDelegate(
        geometry: geometry,
        padding: MediaQuery.paddingOf(context),
        overlay: overlay,
      ),
      // A ordem é a da pintura: o que vem depois fica por cima, e recebe o
      // toque primeiro. O fosco, a mira e o ✓ não pegam toque.
      children: [
        LayoutId(id: _Slot.camera, child: camera),
        if (overlay) ...[
          if (debug != null) LayoutId(id: _Slot.debug, child: debug),
          LayoutId(
            id: _Slot.frost,
            child: ScanFrame.measured(geometry: geometry),
          ),
          LayoutId(
            id: _Slot.window,
            child: const IgnorePointer(
              key: ValueKey('mira'),
              child: SizedBox.expand(),
            ),
          ),
          if (mark != null) LayoutId(id: _Slot.mark, child: mark),
          if (top != null) LayoutId(id: _Slot.top, child: top),
        ] else if (message != null)
          LayoutId(id: _Slot.message, child: message),
        if (bottom != null) LayoutId(id: _Slot.bottom, child: bottom),
      ],
    );
  }
}

enum _Slot { camera, debug, frost, window, mark, top, message, bottom }

/// Mede o cartão e o painel, e põe a mira no que sobra — ver [ReaderLayout].
class _ReaderDelegate extends MultiChildLayoutDelegate {
  _ReaderDelegate({
    required this.geometry,
    required this.padding,
    required this.overlay,
  });

  final ValueNotifier<ScanGeometry> geometry;

  /// A barra de status e a de início: a tela do leitor não tem AppBar.
  final EdgeInsets padding;

  final bool overlay;

  @override
  void performLayout(Size size) {
    const gap = ReaderLayout.gap;
    final everything = BoxConstraints.tight(size);

    layoutChild(_Slot.camera, everything);
    positionChild(_Slot.camera, Offset.zero);

    final width = math.max(0.0, size.width - 2 * gap);
    // Onde o cartão começa, e onde o painel termina.
    final ceiling = padding.top + gap;
    final floor = size.height - padding.bottom - gap;

    // O cartão primeiro, até 30% da altura: a altura dele é fixa por
    // desenho, e o teto só segura a fonte do sistema no máximo.
    var topEnd = ceiling;
    if (hasChild(_Slot.top)) {
      final card = layoutChild(
        _Slot.top,
        BoxConstraints(
          minWidth: width,
          maxWidth: width,
          maxHeight: size.height * ReaderLayout.topShare,
        ),
      );
      positionChild(_Slot.top, Offset(gap, ceiling));
      topEnd = ceiling + card.height;
    }

    // Depois o painel, com o que sobra menos a mira mínima. Ele rola: com
    // menos altura do que pede, encolhe sem estourar.
    var panelStart = floor;
    if (hasChild(_Slot.bottom)) {
      final room = floor - topEnd - 2 * gap - ReaderLayout.minWindow;
      final panel = layoutChild(
        _Slot.bottom,
        BoxConstraints(
          minWidth: width,
          maxWidth: width,
          maxHeight: math.max(0.0, room),
        ),
      );
      panelStart = floor - panel.height;
      positionChild(_Slot.bottom, Offset(gap, panelStart));
    }

    final drawn = ScanFrame.windowFor(
      size,
      EdgeInsets.fromLTRB(
        ReaderLayout.windowSide,
        topEnd + gap,
        ReaderLayout.windowSide,
        size.height - panelStart + gap,
      ),
    );
    // Sem a câmera, não há mira desenhada — e a que decide também não
    // contém nada: o lado seguro, em que nenhum código de cima conta.
    final window = overlay
        ? drawn
        : Rect.fromCenter(center: drawn.center, width: 0, height: 0);
    // Antes de pôr o fosco: ele lê a geometria na hora de pintar. Só
    // ouvintes de pintura ouvem este notifier — ver [ReaderLayout].
    geometry.value = (view: size, window: window);

    if (hasChild(_Slot.debug)) {
      layoutChild(_Slot.debug, everything);
      positionChild(_Slot.debug, Offset.zero);
    }
    if (hasChild(_Slot.frost)) {
      layoutChild(_Slot.frost, everything);
      positionChild(_Slot.frost, Offset.zero);
    }
    if (hasChild(_Slot.window)) {
      layoutChild(_Slot.window, BoxConstraints.tight(window.size));
      positionChild(_Slot.window, window.topLeft);
    }
    // O ✓ no meio da mira, no tamanho dele: numa mira estreita ele passa da
    // borda, sobre o fosco, em vez de ser espremido.
    if (hasChild(_Slot.mark)) {
      final mark = layoutChild(_Slot.mark, BoxConstraints.loose(size));
      positionChild(_Slot.mark, window.center - mark.center(Offset.zero));
    }
    // A mensagem, no lugar do cartão e da mira: do teto até acima do painel.
    if (hasChild(_Slot.message)) {
      final bottomEdge = hasChild(_Slot.bottom) ? panelStart - gap : floor;
      layoutChild(
        _Slot.message,
        BoxConstraints.tight(Size(width, math.max(0.0, bottomEdge - ceiling))),
      );
      positionChild(_Slot.message, Offset(gap, ceiling));
    }
  }

  @override
  bool shouldRelayout(_ReaderDelegate oldDelegate) =>
      oldDelegate.geometry != geometry ||
      oldDelegate.padding != padding ||
      oldDelegate.overlay != overlay;
}
