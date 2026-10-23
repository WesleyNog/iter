/// Postos favoritos: as regras que não precisam de Firestore nem de tela. Ver
/// `docs/specs/postos-favoritos.md`.
library;

import 'package:flutter/foundation.dart';
import 'package:iter/Utils/text.dart';
import 'package:iter/model/supply.dart';
import 'package:iter/services/overpass.dart';

/// Um favorito e a distância até ele — `null` quando não há GPS.
///
/// Não é o `NearbyStation` da Overpass: aquele sempre tem distância, porque
/// existe em volta de um centro. O favorito existe sem centro nenhum, e é
/// justamente o caso de quem registra em casa que a feature veio resolver.
typedef FavoriteEntry = ({FuelStation station, double? meters});

/// O posto guardado num documento de favorito, ou `null` quando ele não dá um
/// posto.
///
/// O id vem do **documento**, não do campo: ele é o id do OSM pela forma do
/// dado, e um campo `id` divergente é que estaria errado. Sem coordenada o
/// documento é pulado — `fromMap` poria o posto em (0, 0), no meio do
/// Atlântico, e a distância seria de milhares de km. Fora do formato também:
/// um documento ruim não pode derrubar a lista inteira.
FuelStation? favoriteFrom(String id, Map<String, dynamic> data) {
  if (data['lat'] is! num || data['lng'] is! num) return null;

  try {
    final station = FuelStation.fromMap(data);
    return FuelStation(
      id: id,
      name: station.name,
      brand: station.brand,
      suburb: station.suburb,
      address: station.address,
      lat: station.lat,
      lng: station.lng,
    );
  } catch (e) {
    debugPrint('Favorito $id ignorado: $e');
    return null;
  }
}

/// Os favoritos na ordem da tela.
///
/// Com GPS, do mais perto ao mais longe: na bomba, o favorito onde ele está
/// vem primeiro. Sem GPS — em casa, com a localização negada —, pelo título,
/// sem acento nem caixa. O id desempata, para a ordem nunca depender de como o
/// Firestore devolveu.
///
/// [titleOf] vem de quem chama (`stationTitle`), para a ordem ser a do texto
/// que aparece no card.
List<FavoriteEntry> orderFavorites(
  List<FuelStation> stations, {
  double? lat,
  double? lng,
  required String Function(FuelStation station) titleOf,
}) {
  int byTitle(FavoriteEntry a, FavoriteEntry b) {
    final title = normalizeKey(
      titleOf(a.station),
    ).compareTo(normalizeKey(titleOf(b.station)));
    return title != 0 ? title : a.station.id.compareTo(b.station.id);
  }

  if (lat == null || lng == null) {
    return [for (final station in stations) (station: station, meters: null)]
      ..sort(byTitle);
  }

  return [
    for (final station in stations)
      (
        station: station,
        meters: distanceMeters(lat, lng, station.lat, station.lng),
      ),
  ]..sort((a, b) {
    final distance = a.meters!.compareTo(b.meters!);
    return distance != 0 ? distance : byTitle(a, b);
  });
}
