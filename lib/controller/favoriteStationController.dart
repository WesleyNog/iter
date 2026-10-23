import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:iter/Utils/favoriteStations.dart';
import 'package:iter/model/supply.dart';
import 'package:iter/services/firebase.dart';

/// Postos favoritos do usuário em `iter/{uid}/favoriteStations` — um documento
/// por posto, com o id do OSM como id do documento.
///
/// Favoritar duas vezes é o mesmo documento, pela forma do dado e não por
/// código, como em `nicknames`; desfavoritar é apagar. Offline, a escrita fica
/// na fila do SDK e o listener mostra a estrela acesa na hora. Ver
/// `docs/specs/postos-favoritos.md`.
class FavoriteStationController {
  static CollectionReference<Map<String, dynamic>> collectionOf(String uid) =>
      FirestoreService.instance
          .collection('iter')
          .doc(uid)
          .collection('favoriteStations');

  /// Acompanha os favoritos em tempo real. **Sem ordem**: ela depende do GPS,
  /// que é de quem mostra (`orderFavorites`).
  ///
  /// Uma falha imediata — Firestore indisponível — volta como **erro do
  /// stream**, e não como exceção: quem escuta tem um caminho só para "não deu
  /// para saber", como o `pricesFor` faz com os preços.
  static Stream<List<FuelStation>> watch(String uid) {
    try {
      return collectionOf(uid).snapshots().map(_parseAll);
    } catch (e) {
      return Stream.error(e);
    }
  }

  static Future<void> add(String uid, FuelStation station) {
    return collectionOf(uid).doc(station.id).set(favoriteFields(station));
  }

  static Future<void> remove(String uid, String stationId) {
    return collectionOf(uid).doc(stationId).delete();
  }

  /// O documento de um favorito: a **cópia** do posto, como `FuelStation.toMap`
  /// a grava, e quando ele foi favoritado.
  ///
  /// A cópia, e não só o id: a lista de favoritos tem de aparecer sem a
  /// Overpass. A cópia é congelada — se o OSM renomear o posto, o favorito
  /// mantém o nome antigo até ser desmarcado e marcado de novo.
  static Map<String, dynamic> favoriteFields(FuelStation station) => {
    ...station.toMap(),
    'favoritedAt': FieldValue.serverTimestamp(),
  };

  static List<FuelStation> _parseAll(
    QuerySnapshot<Map<String, dynamic>> snapshot,
  ) {
    final stations = <FuelStation>[];

    for (final doc in snapshot.docs) {
      final station = favoriteFrom(doc.id, doc.data());
      if (station == null) {
        debugPrint('Favorito ${doc.id} ignorado: fora do formato');
        continue;
      }
      stations.add(station);
    }

    return stations;
  }
}
