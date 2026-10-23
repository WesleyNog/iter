import 'package:flutter/foundation.dart';
import 'package:iter/Utils/stationsMap.dart';
import 'package:iter/model/supply.dart';
import 'package:url_launcher/url_launcher.dart';

/// "Como chegar": abre o app de navegação no posto. Devolve se conseguiu.
///
/// Tenta os links de `directionsUris` em ordem — no Android o `geo:`, que
/// oferece Maps e Waze, e depois o Google Maps pela web. Quem chama avisa
/// quando nenhum abriu: aqui o toque é um pedido explícito, e não ir a lugar
/// nenhum em silêncio pareceria botão quebrado.
Future<bool> openDirections(
  FuelStation station, {
  required String label,
}) async {
  final links = directionsUris(
    station,
    label: label,
    platform: defaultTargetPlatform,
  );

  for (final link in links) {
    try {
      final abriu = await launchUrl(link, mode: LaunchMode.externalApplication);
      if (abriu) return true;
    } catch (e) {
      debugPrint('Como chegar: não foi possível abrir $link: $e');
    }
  }
  return false;
}
