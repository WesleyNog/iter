import 'package:flutter/material.dart';
import 'package:iter/Utils/usageEvent.dart';
import 'package:iter/services/telemetry.dart';
import 'package:iter/widget/notificationPush.dart';

/// Grava a mudança de uma estrela e avisa se o servidor recusar.
///
/// Não mexe na estrela: o listener dos favoritos recebe a escrita local antes
/// do servidor, e é ele que a acende na hora — e que a desfaz sozinho quando a
/// escrita é recusada. Uma função só para as três telas, para o aviso ser a
/// mesma frase em todas.
Future<void> saveFavorite(
  BuildContext context,
  Future<void> Function() write, {
  required bool on,
}) async {
  try {
    await write();
    if (on) Telemetry.instance.log(UsageEvent.postoFavoritado);
  } catch (e) {
    debugPrint('Favoritos: escrita recusada: $e');
    if (!context.mounted) return;
    showNotification(
      context: context,
      type: 'error',
      msg: 'Não foi possível atualizar os favoritos.',
    );
  }
}

/// A estrela de favoritar um posto — **a mesma** no mapa, na lista do
/// abastecimento e em "Postos favoritos". Ver `docs/specs/postos-favoritos.md`.
///
/// Uma só, porque três estrelas desenhadas à parte acabam com três âmbares e
/// três tooltips, e o motorista aprende o gesto num lugar para usá-lo nos
/// outros dois.
///
/// [onPressed] `null` desenha a estrela desativada: é o estado de "ainda não
/// sei se é favorito" — o listener não respondeu —, que não pode parecer
/// "não é".
class FavoriteStar extends StatelessWidget {
  const FavoriteStar({
    super.key,
    required this.favorite,
    required this.onPressed,
    this.framed = false,
  });

  final bool favorite;
  final VoidCallback? onPressed;

  /// Com contorno e na altura dos botões de 46 px — o lugar ao lado do "Como
  /// chegar". Sem, é o ícone solto que cabe no canto de um card.
  final bool framed;

  static final Color _lit = Colors.amber.shade700;

  @override
  Widget build(BuildContext context) {
    final tooltip = favorite ? 'Tirar dos favoritos' : 'Favoritar posto';
    // `isSelected` e não dois ícones trocados à mão: é o que diz ao leitor de
    // tela que o botão é um interruptor ligado ou desligado.
    final icon = Icon(Icons.star_border_rounded, color: Colors.grey.shade600);
    final selectedIcon = Icon(Icons.star_rounded, color: _lit);

    if (!framed) {
      return IconButton(
        tooltip: tooltip,
        isSelected: favorite,
        icon: icon,
        selectedIcon: selectedIcon,
        onPressed: onPressed,
      );
    }

    return SizedBox.square(
      dimension: 46,
      child: IconButton.outlined(
        tooltip: tooltip,
        isSelected: favorite,
        icon: icon,
        selectedIcon: selectedIcon,
        onPressed: onPressed,
        style: IconButton.styleFrom(
          backgroundColor: Colors.white,
          side: BorderSide(
            color: favorite ? _lit : Colors.grey.shade300,
            width: favorite ? 1.5 : 1,
          ),
        ),
      ),
    );
  }
}
