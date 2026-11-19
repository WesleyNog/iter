/// Os ajustes do iter no sistema.
library;

import 'package:geolocator/geolocator.dart';

/// Abre a página do iter nos ajustes do aparelho — no Android, os detalhes do
/// app; no iPhone, a página dele nos Ajustes. É de lá que se devolve uma
/// permissão negada, a da câmera inclusive.
///
/// Usa o atalho do `Geolocator`, que já está no app e não tem nada de
/// localização: abre a página do app inteiro. Um `permission_handler` só para
/// isto seria dependência nova. O `openLocationSettings` de `location.dart`
/// fica como está, porque o nome dele diz para que a tela de postos o chama.
Future<void> openAppSettings() => Geolocator.openAppSettings();
