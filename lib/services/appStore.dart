import 'package:flutter/foundation.dart';
import 'package:iter/Utils/appStore.dart';
import 'package:url_launcher/url_launcher.dart';

/// Abre a página do iter na loja do aparelho — o destino do aviso de
/// atualização. Devolve se conseguiu.
///
/// **Só no Android.** O iter ainda não está na App Store: no iPhone o app roda
/// pelo cabo, em desenvolvimento, e abrir a Play Store ali não serviria a
/// ninguém. Quando ele for publicado, o link da App Store entra aqui.
///
/// Silencioso ao falhar: quem tocou num aviso de "atualize" e não foi a lugar
/// nenhum continua no app, que é um lugar razoável — e um toast de erro sobre a
/// loja de outra empresa seria ruído.
Future<bool> abrirLojaDoApp() async {
  if (defaultTargetPlatform != TargetPlatform.android) {
    debugPrint('loja: sem página de loja nesta plataforma');
    return false;
  }

  for (final link in playStoreLinks()) {
    try {
      final abriu = await launchUrl(link, mode: LaunchMode.externalApplication);
      if (abriu) return true;
    } catch (e) {
      debugPrint('loja: não foi possível abrir $link: $e');
    }
  }
  return false;
}
