import 'package:flutter/material.dart';
import 'package:iter/Utils/packageLabel.dart';
import 'package:iter/Utils/packageSession.dart';
import 'package:iter/Utils/packageStyle.dart';
import 'package:iter/widget/glassSurface.dart';
import 'package:iter/widget/packageList.dart';

// O destaque de cada tipo mora com as cores do leitor; quem já o importava
// daqui continua importando.
export 'package:iter/Utils/packageStyle.dart' show ChipEmphasis, emphasisOf;

/// O painel de baixo do leitor, na zona do polegar: total e paradas, cada
/// tipo, o que falta conferir, a lanterna e o Finalizar.
///
/// Tocar no total abre a lista inteira; tocar num tipo abre a lista só
/// daquele tipo — é assim que se acha a agência fechada numa carga de cem —;
/// tocar em "A conferir" abre só o que a leitura não resolveu sozinha.
///
/// **A altura não depende do que ele conta.** Cada linha é uma linha só, que
/// encolhe para caber em vez de quebrar; "A conferir" está sempre lá; e os
/// botões de letra ([askLetterFor]) cobrem linhas que ficam no lugar. A mira
/// é o espaço entre o cartão de cima e este painel: se ele crescesse com o
/// número, ela pularia enquanto o entregador mira.
///
/// Vidro claro sem desfoque, como o cartão: ele fica sobre o fosco da mira,
/// e um segundo filtro reamostraria a câmera a cada quadro. Todas as cores
/// saem de [ReaderTone] — o branco do painel preto de antes some no vidro.
class PackageCounterBar extends StatelessWidget {
  const PackageCounterBar({
    super.key,
    required this.session,
    required this.torchOn,
    required this.onTorch,
    required this.onPickType,
    required this.onOpenList,
    required this.onFinish,
    this.askLetterFor,
  });

  final PackageSession session;

  /// A lanterna acesa ou apagada — ou `null` quando não dá para mexer nela:
  /// a câmera ainda não roda (`toggleTorch` lança antes disso) ou o aparelho
  /// não tem lanterna. `null` desabilita o botão.
  final bool? torchOn;

  final VoidCallback onTorch;

  /// O pacote do cartão, lido agora e sem letra. Os botões R/C/A grandes
  /// cobrem os chips e "A conferir" e respondem por **ele**; `null` os
  /// esconde.
  ///
  /// Quem decide é a tela, e só o pacote do cartão serve: pôr a letra no
  /// "último lido sem letra" acertaria a agência num pacote que já saiu da
  /// mão — um palpite de letra por outra via.
  final String? askLetterFor;

  final void Function(String shipmentId, PackageType type) onPickType;

  final void Function(PackageListFilter filter) onOpenList;

  final VoidCallback onFinish;

  static const _filterOf = {
    PackageType.residencial: PackageListFilter.residencial,
    PackageType.comercial: PackageListFilter.comercial,
    PackageType.agencia: PackageListFilter.agencia,
  };

  /// Vidro com texto, como o cartão: mais branco que o de ícone, para a
  /// letra se ler sobre a câmera — ver [GlassSurface.opacity].
  static const _opacity = 0.75;

  /// O mínimo de "A conferir" — a altura dos chips.
  static const _rowMinHeight = 44.0;

  /// O mínimo do Finalizar e da lanterna: o do toque, sem cortar a palavra
  /// quando a fonte do sistema cresce.
  static const _actionMinHeight = 48.0;

  static const _gap = 8.0;

  static const _totalStyle = TextStyle(
    color: ReaderTone.ink,
    fontSize: 22,
    fontWeight: FontWeight.bold,
  );
  static const _stopsStyle = TextStyle(color: ReaderTone.inkSoft, fontSize: 16);
  static const _toCheckStyle = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w600,
  );

  @override
  Widget build(BuildContext context) {
    final ask = askLetterFor;

    return GlassSurface(
      key: const ValueKey('painel'),
      blur: 0,
      opacity: _opacity,
      borderRadius: BorderRadius.circular(20),
      // O vidro não é um `Material`: sem este, o toque no total e em "A
      // conferir" não teria onde desenhar.
      child: Material(
        type: MaterialType.transparency,
        // Rolável: com a fonte do sistema no máximo, o painel pode passar do
        // espaço que a tela lhe dá — e rola em vez de estourar.
        child: SingleChildScrollView(
          primary: false,
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _total(),
              const SizedBox(height: 10),
              Stack(
                children: [
                  // As duas linhas ficam no lugar, invisíveis e sem toque,
                  // debaixo dos botões: a altura do painel — e a da mira —
                  // não muda quando a letra é pedida.
                  Visibility(
                    visible: ask == null,
                    maintainSize: true,
                    maintainAnimation: true,
                    maintainState: true,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _chips(),
                        const SizedBox(height: _gap),
                        _toCheck(),
                      ],
                    ),
                  ),
                  if (ask != null)
                    Positioned.fill(
                      child: PackageTypeButtons(
                        shipmentId: ask,
                        onPick: (type) => onPickType(ask, type),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              _actions(),
            ],
          ),
        ),
      ),
    );
  }

  /// Total e paradas numa linha só.
  Widget _total() {
    final total = session.total;
    final stops = session.stops;

    return InkWell(
      key: const ValueKey('total'),
      onTap: () => onOpenList(PackageListFilter.todos),
      borderRadius: BorderRadius.circular(8),
      child: _OneLine(
        style: _totalStyle,
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: total == 1 ? '1 pacote' : '$total pacotes',
                style: _totalStyle,
              ),
              TextSpan(
                text: stops == 1 ? '  ·  1 parada' : '  ·  $stops paradas',
                style: _stopsStyle,
              ),
            ],
          ),
          maxLines: 1,
          softWrap: false,
        ),
      ),
    );
  }

  /// R, C, A e o "?", cada contador com a mesma fatia da largura.
  Widget _chips() {
    final untyped = session.untyped;
    final chips = [
      // R, C, A: a ordem da etiqueta, com o mais importante no fim, onde o
      // polegar já está a caminho do Finalizar.
      for (final type in PackageType.values)
        PackageTypeChip(
          key: ValueKey('chip-${packageTypeLetter(type)}'),
          letter: packageTypeLetter(type),
          count: session.count(type),
          emphasis: counterEmphasis(type, session.count(type)),
          onTap: () => onOpenList(_filterOf[type]!),
        ),
      // Só aparece quando existe: um "? 0" fixo ensinaria a ignorar o chip
      // no dia em que ele importasse.
      if (untyped > 0)
        PackageTypeChip(
          key: const ValueKey('chip-?'),
          letter: '?',
          count: untyped,
          emphasis: ChipEmphasis.normal,
          onTap: () => onOpenList(PackageListFilter.semLetra),
        ),
    ];

    return Row(
      children: [
        for (final (i, chip) in chips.indexed) ...[
          if (i > 0) const SizedBox(width: _gap),
          Expanded(child: chip),
        ],
      ],
    );
  }

  /// Quantos pacotes a leitura não resolveu sozinha — sem bairro, conflito,
  /// pelo CEP sem confirmação, cidade que não bate e "?" —, cada um uma vez
  /// ([PackageSession.toCheck]).
  ///
  /// Sempre presente, com "Nada a conferir" no zero: aparecer e sumir mudaria
  /// a altura do painel. No zero não abre nada — a lista estaria vazia.
  Widget _toCheck() {
    final count = session.toCheck;
    final pending = count > 0;
    // O alerta é o do C — "pede atenção" —, com o mesmo véu e o mesmo
    // contorno; no zero, só o texto de apoio.
    final ChipColors colors = pending
        ? chipColors(ChipEmphasis.alerta, surface: ReaderSurface.glass)
        : (
            fill: Colors.transparent,
            border: Colors.transparent,
            text: ReaderTone.inkSoft,
          );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(color: colors.border, width: 1.5),
    );

    return Material(
      color: colors.fill,
      shape: shape,
      child: InkWell(
        key: const ValueKey('a-conferir'),
        onTap: pending ? () => onOpenList(PackageListFilter.aConferir) : null,
        customBorder: shape,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: _rowMinHeight),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Icon(
                  pending
                      ? Icons.warning_amber_rounded
                      : Icons.check_circle_outline,
                  color: colors.text,
                  size: 20,
                ),
                const SizedBox(width: _gap),
                Expanded(
                  child: _OneLine(
                    style: _toCheckStyle,
                    child: Text(
                      pending ? 'A conferir $count' : 'Nada a conferir',
                      maxLines: 1,
                      softWrap: false,
                      style: _toCheckStyle.copyWith(color: colors.text),
                    ),
                  ),
                ),
                if (pending)
                  Icon(Icons.chevron_right, color: colors.text, size: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// A lanterna ao lado do Finalizar: os dois botões da mão que segura o
  /// celular, longe do canto da AppBar.
  Widget _actions() {
    final torchOn = this.torchOn;
    final lit = torchOn == true;

    return Row(
      children: [
        IconButton(
          key: const ValueKey('lanterna'),
          tooltip: 'Lanterna',
          onPressed: torchOn == null ? null : onTorch,
          icon: Icon(lit ? Icons.flash_on : Icons.flash_off),
          // Acesa é cheia: ligada e desligada se distinguem sem depender só
          // do desenho do ícone.
          style: IconButton.styleFrom(
            foregroundColor: lit ? ReaderTone.onFilled : ReaderTone.ink,
            backgroundColor: lit ? ReaderTone.ink : null,
            disabledForegroundColor: ReaderTone.disabledInk,
            minimumSize: const Size.square(_actionMinHeight),
            side: BorderSide(
              color: torchOn == null
                  ? ReaderTone.disabledInk
                  : lit
                  ? ReaderTone.ink
                  : ReaderTone.inkLine,
            ),
          ),
        ),
        const SizedBox(width: 12),
        // Verde é "deu certo", a mesma cor do ✓ de cada leitura — ver
        // [ReaderTone.ok].
        Expanded(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: _actionMinHeight),
            child: FilledButton(
              key: const ValueKey('finalizar'),
              onPressed: session.isEmpty ? null : onFinish,
              style: FilledButton.styleFrom(
                backgroundColor: ReaderTone.ok,
                foregroundColor: ReaderTone.onFilled,
                disabledBackgroundColor: ReaderTone.disabledFill,
                disabledForegroundColor: ReaderTone.disabledInk,
              ),
              child: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'Finalizar',
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Uma linha que nunca quebra nem muda de altura: o texto encolhe para caber
/// na largura, dentro de uma caixa com a altura que a fonte do aparelho dá a
/// [style] — a medida de `RankTile.heightFor`.
///
/// Sem a caixa, o texto encolhido levaria a altura junto, e "100 pacotes ·
/// 100 paradas" deixaria o painel mais baixo que "1 pacote · 1 parada".
class _OneLine extends StatelessWidget {
  const _OneLine({required this.style, required this.child});

  /// O estilo mais alto da linha.
  final TextStyle style;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final painter = TextPainter(
      text: TextSpan(
        text: 'Ág',
        style: DefaultTextStyle.of(context).style.merge(style),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final height = painter.height;
    painter.dispose();

    return SizedBox(
      height: height,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: child,
      ),
    );
  }
}

/// Os três botões de letra, grandes, para o pacote [shipmentId] — o do
/// cartão, lido sem letra. Cada um é a letra num quadrado cheio, com as cores
/// de [badgeColors]: o entregador olha a tarja da etiqueta e toca na igual.
///
/// O final do envio vai junto ("Letra de …00001"), para o vínculo ficar à
/// vista: a letra é deste pacote, e não do próximo que a câmera ler.
///
/// Ocupa o espaço que recebe — no painel, o dos chips e de "A conferir".
class PackageTypeButtons extends StatelessWidget {
  const PackageTypeButtons({
    super.key,
    required this.shipmentId,
    required this.onPick,
  });

  final String shipmentId;

  final ValueChanged<PackageType> onPick;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            'Letra de ${shipmentTail(shipmentId)}',
            maxLines: 1,
            softWrap: false,
            style: const TextStyle(
              color: ReaderTone.ink,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, type) in PackageType.values.indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(child: _button(type)),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _button(PackageType type) {
    final colors = badgeColors(type);
    final letter = packageTypeLetter(type);

    return FilledButton(
      key: ValueKey('escolher-$letter'),
      onPressed: () => onPick(type),
      style: FilledButton.styleFrom(
        backgroundColor: colors.fill,
        foregroundColor: colors.text,
        // O tamanho é o que sobra no painel: o botão o ocupa inteiro, sem
        // mínimo próprio que o fizesse passar dele.
        minimumSize: Size.zero,
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          letter,
          maxLines: 1,
          style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}

/// Um contador do painel: um tipo e quantos.
class PackageTypeChip extends StatelessWidget {
  const PackageTypeChip({
    super.key,
    required this.letter,
    required this.count,
    required this.emphasis,
    required this.onTap,
  });

  final String letter;
  final int count;
  final ChipEmphasis emphasis;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = chipColors(emphasis, surface: ReaderSurface.glass);

    return Material(
      // O forte é cheio; o alerta, só contorno e um véu da cor; o normal não
      // tem cor nenhuma — ver [chipColors].
      color: colors.fill,
      shape: StadiumBorder(side: BorderSide(color: colors.border, width: 1.5)),
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        // Altura fixa e conteúdo centrado: o tamanho não depende do número
        // nem do destaque.
        child: SizedBox(
          height: 44,
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '$letter $count',
                style: TextStyle(
                  color: colors.text,
                  fontSize: 18,
                  fontWeight: emphasis == ChipEmphasis.normal
                      ? FontWeight.w500
                      : FontWeight.bold,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A letra do tipo num quadrado, como a tarja da etiqueta. Sem tipo, "?".
///
/// As cores são as de [badgeColors]: o quadrado é cheio, e a letra se lê
/// contra ele — no cartão de vidro, na lista branca ou sobre a câmera.
class PackageTypeBadge extends StatelessWidget {
  const PackageTypeBadge({super.key, required this.type}) : pending = false;

  /// O código já foi lido e o OCR ainda lê a etiqueta: a letra está a
  /// caminho. Uma ampulheta **parada** — um spinner prenderia o
  /// `pumpAndSettle` de qualquer teste com uma leitura em voo.
  const PackageTypeBadge.pending({super.key}) : type = null, pending = true;

  final PackageType? type;

  final bool pending;

  @override
  Widget build(BuildContext context) {
    final type = this.type;
    final colors = badgeColors(type);

    return Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: colors.fill,
        borderRadius: BorderRadius.circular(6),
      ),
      child: pending
          ? Icon(
              Icons.hourglass_empty,
              color: colors.text,
              size: 20,
              semanticLabel: 'lendo',
            )
          // O quadrado tem tamanho fixo; com a fonte do sistema grande, a
          // letra encolhe para dentro dele em vez de sair cortada.
          : FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                type == null ? '?' : packageTypeLetter(type),
                maxLines: 1,
                style: TextStyle(
                  color: colors.text,
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                ),
              ),
            ),
    );
  }
}
