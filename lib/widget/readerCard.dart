import 'package:flutter/material.dart';
import 'package:iter/Utils/packageLabel.dart';
import 'package:iter/Utils/packageSession.dart';
import 'package:iter/Utils/packageStyle.dart';
import 'package:iter/widget/glassSurface.dart';
import 'package:iter/widget/packageCounterBar.dart';

/// O que o cartão do topo do leitor diz. Ver
/// `docs/specs/leitor-de-pacotes-2.md`, seção 3.
sealed class ReaderCardData {
  const ReaderCardData();

  /// Nada lido ainda: o convite a enquadrar.
  const factory ReaderCardData.idle() = _Idle;

  /// O código foi lido e o OCR ainda trabalha. O pacote ainda não conta: é o
  /// que preenche, na hora, os até ~2,5 s da primeira leitura, em que nada
  /// mudava na tela.
  const factory ReaderCardData.reading(String shipmentId) = _Reading;

  /// Um pacote contado — ou completado por uma releitura.
  const factory ReaderCardData.read(PackageEntry entry) = _Read;

  /// O mesmo pacote de novo, sem nada novo: o "Já lido".
  const factory ReaderCardData.repeated(PackageEntry entry) = _Repeated;

  /// Um pacote tirado da carga, visto de novo pela câmera. Não conta, e o
  /// cartão oferece contá-lo de novo.
  const factory ReaderCardData.removed(String shipmentId) = _Removed;

  /// Um QR que não é etiqueta do Mercado Livre.
  const factory ReaderCardData.rejected() = _Rejected;

  /// Quanto destaque o cartão recebe: o da letra de um pacote **acabado de
  /// ler**, e nenhum em todo o resto.
  ///
  /// O "Já lido" de um A fica sem cor: não é uma leitura nova, e repetir o
  /// alarme a cada vez que a etiqueta segue na mira ensinaria a ignorá-lo.
  ChipEmphasis get emphasis => switch (this) {
    _Read(entry: PackageEntry(:final type?)) => emphasisOf(type),
    _ => ChipEmphasis.normal,
  };
}

class _Idle extends ReaderCardData {
  const _Idle();
}

class _Reading extends ReaderCardData {
  const _Reading(this.shipmentId);

  final String shipmentId;
}

class _Read extends ReaderCardData {
  const _Read(this.entry);

  final PackageEntry entry;
}

class _Repeated extends ReaderCardData {
  const _Repeated(this.entry);

  final PackageEntry entry;
}

class _Removed extends ReaderCardData {
  const _Removed(this.shipmentId);

  final String shipmentId;
}

class _Rejected extends ReaderCardData {
  const _Rejected();
}

/// O cartão do topo do leitor: o último pacote visto, ou o que fazer.
///
/// **A altura não depende do que ele diz.** Todo estado tem o mesmo esqueleto
/// — um quadrado de 36 à esquerda, título e subtítulo com uma linha cada, e no
/// máximo um item à direita que nunca passa da altura das duas linhas. A mira
/// é calculada pelo espaço que sobra entre este cartão e o painel: se a
/// altura mudasse entre "lendo" e "lido", a mira pularia enquanto o
/// entregador mira.
///
/// A superfície segue a ênfase da letra ([ReaderCardData.emphasis]), sobre o
/// mesmo vidro: o A é cheio, o C tem um véu, e o resto fica no vidro claro.
/// O vidro vai sem desfoque — o cartão fica sobre o fosco da mira, e um
/// segundo filtro reamostraria a câmera a cada quadro.
class ReaderCard extends StatelessWidget {
  const ReaderCard({super.key, required this.data, required this.onCountAgain});

  final ReaderCardData data;

  /// "Contar de novo" num pacote tirado da carga, com o número do envio.
  final ValueChanged<String> onCountAgain;

  /// Vidro com texto: mais branco que o de ícone, para a letra se ler sobre
  /// a câmera — ver [GlassSurface.opacity].
  static const _opacity = 0.75;

  /// O mínimo do miolo, e o do toque em "Contar de novo".
  static const _minHeight = 48.0;

  static const _badge = 36.0;

  /// O teto do final do envio à direita. "…00001" mede ~60 no aparelho, com
  /// a fonte normal: cabe inteiro até ~1,5×, e daí para cima encolhe — o
  /// título fica com o resto da linha.
  static const _tailMaxWidth = 96.0;

  @override
  Widget build(BuildContext context) {
    final emphasis = data.emphasis;
    final filled = emphasis == ChipEmphasis.forte;
    final colors = chipColors(emphasis, surface: ReaderSurface.glass);
    final content = _contentOf(data, filled: filled);

    final soft = filled ? ReaderTone.onFilled : ReaderTone.inkSoft;
    final warn = filled ? ReaderTone.onFilled : ReaderTone.alerta;

    return GlassSurface(
      key: const ValueKey('cartao'),
      blur: 0,
      opacity: _opacity,
      borderRadius: BorderRadius.circular(16),
      // O véu vai **dentro** do vidro, e não no lugar dele: o mesmo recorte,
      // a mesma borda e a mesma sombra nas três ênfases, e por isso a mesma
      // altura.
      child: ColoredBox(
        key: ValueKey('cartao-${emphasis.name}'),
        color: colors.fill,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: _minHeight),
            child: Row(
              children: [
                SizedBox.square(
                  dimension: _badge,
                  child: Center(child: content.leading),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _line(
                        content.title,
                        TextStyle(
                          color: colors.text,
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      _line(
                        content.subtitle,
                        TextStyle(
                          color: content.warn ? warn : soft,
                          fontSize: 13,
                          // O alerta é só peso e cor: um ícone na linha mudaria
                          // a altura dela, e um emoji traz a métrica de outra
                          // fonte.
                          fontWeight: content.warn
                              ? FontWeight.w600
                              : FontWeight.normal,
                        ),
                      ),
                    ],
                  ),
                ),
                ?_trailing(content.trailing, filled: filled),
              ],
            ),
          ),
        ),
      ),
    );
  }

  _Content _contentOf(ReaderCardData data, {required bool filled}) {
    final icon = filled ? ReaderTone.onFilled : ReaderTone.ink;
    switch (data) {
      case _Idle():
        return (
          leading: Icon(Icons.qr_code_scanner, color: icon),
          title: 'Enquadre a etiqueta',
          subtitle: 'o endereço e o código dentro da mira',
          warn: false,
          trailing: null,
        );
      case _Reading(:final shipmentId):
        return (
          leading: const PackageTypeBadge.pending(),
          title: shipmentTail(shipmentId),
          subtitle: 'lendo a etiqueta',
          warn: false,
          trailing: null,
        );
      case _Read(:final entry):
        final line = bairroSourceLine(entry);
        final bairro = _bairroOf(entry);
        return (
          leading: PackageTypeBadge(type: entry.type),
          // Por extenso e em caixa alta: é a leitura que pede ação.
          title: entry.type == PackageType.agencia
              ? 'AGÊNCIA · $bairro'
              : bairro,
          subtitle: line.text,
          warn: line.warn,
          trailing: _Trailing.tail(entry.shipmentId),
        );
      case _Repeated(:final entry):
        final line = bairroSourceLine(entry);
        return (
          leading: PackageTypeBadge(type: entry.type),
          title: 'Já lido · ${_bairroOf(entry)}',
          subtitle: line.text,
          warn: line.warn,
          trailing: _Trailing.tail(entry.shipmentId),
        );
      case _Removed(:final shipmentId):
        return (
          leading: Icon(Icons.remove_circle_outline, color: icon),
          title: 'Tirado da carga · ${shipmentTail(shipmentId)}',
          subtitle: 'lido, mas não contado',
          warn: false,
          trailing: _Trailing.countAgain(shipmentId),
        );
      case _Rejected():
        // Morava acima do painel, onde mudava a altura dele — e com ela a
        // da mira.
        return (
          leading: Icon(Icons.block, color: icon),
          title: 'Não é etiqueta do Mercado Livre',
          subtitle: 'esse código não conta',
          warn: false,
          trailing: null,
        );
    }
  }

  /// O bairro do título: o decidido, os dois de um conflito como pergunta, ou
  /// "Sem bairro".
  static String _bairroOf(PackageEntry entry) {
    final candidates = entry.candidates;
    if (candidates.isNotEmpty) return '${candidates.join(' ou ')}?';
    return entry.bairro ?? 'Sem bairro';
  }

  /// Uma linha, sempre uma: quebrar mudaria a altura do cartão.
  static Widget _line(String text, TextStyle style) => Text(
    text,
    maxLines: 1,
    softWrap: false,
    overflow: TextOverflow.ellipsis,
    style: style,
  );

  Widget? _trailing(_Trailing? trailing, {required bool filled}) {
    switch (trailing) {
      case null:
        return null;
      case _Tail(:final shipmentId):
        // Os últimos dígitos do envio, impressos embaixo do código de barras:
        // é como achar na mão o pacote que o cartão descreve.
        return Padding(
          padding: const EdgeInsets.only(left: 8),
          // Largura limitada e o número encolhendo dentro dela, como o
          // "Contar de novo": sem isso, com a fonte do sistema no máximo numa
          // tela de 360, o número sozinho passava da largura do cartão.
          // Encolhe em vez de cortar, porque cortado ele não acha o pacote.
          child: ConstrainedBox(
            key: const ValueKey('final-do-envio'),
            constraints: const BoxConstraints(maxWidth: _tailMaxWidth),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: _line(
                shipmentTail(shipmentId),
                TextStyle(
                  color: filled ? ReaderTone.onFilled : ReaderTone.inkSoft,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        );
      case _CountAgain(:final shipmentId):
        return Padding(
          padding: const EdgeInsets.only(left: 8),
          // Largura limitada e o rótulo encolhendo dentro dela: com a fonte do
          // sistema no máximo, o botão não empurra o título para fora do
          // cartão. A altura é a do toque, 48, que as duas linhas já passam.
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 140),
            child: TextButton(
              key: const ValueKey('contar-de-novo'),
              onPressed: () => onCountAgain(shipmentId),
              style: TextButton.styleFrom(
                foregroundColor: ReaderTone.ink,
                minimumSize: const Size(_minHeight, _minHeight),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              child: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'Contar de novo',
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ),
        );
    }
  }
}

/// O que cada estado põe no esqueleto do cartão.
typedef _Content = ({
  Widget leading,
  String title,
  String subtitle,
  bool warn,
  _Trailing? trailing,
});

/// O item à direita: o final do envio, ou "Contar de novo".
sealed class _Trailing {
  const _Trailing();

  const factory _Trailing.tail(String shipmentId) = _Tail;
  const factory _Trailing.countAgain(String shipmentId) = _CountAgain;
}

class _Tail extends _Trailing {
  const _Tail(this.shipmentId);

  final String shipmentId;
}

class _CountAgain extends _Trailing {
  const _CountAgain(this.shipmentId);

  final String shipmentId;
}
