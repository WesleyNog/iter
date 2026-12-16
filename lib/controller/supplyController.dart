import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:iter/Utils/collectionRead.dart';
import 'package:iter/Utils/dated.dart';
import 'package:iter/Utils/priceHistory.dart';
import 'package:iter/model/supply.dart';
import 'package:iter/services/firebase.dart';

/// Abastecimentos do usuário em `iter/{uid}/supply` — subcoleção irmã de
/// `routes` e `vehicles`.
class SupplyController {
  static CollectionReference<Map<String, dynamic>> collectionOf(String uid) =>
      FirestoreService.instance
          .collection('iter')
          .doc(uid)
          .collection('supply');

  /// Acompanha os abastecimentos, do mais recente para o mais antigo.
  static Stream<List<Supply>> watchAll(String uid) {
    return collectionOf(uid).snapshots().map(_parseAll);
  }

  /// Leitura única, para quando não faz sentido manter o listener aberto.
  static Future<List<Supply>> fetchAll(String uid) async {
    return _parseAll(await collectionOf(uid).get());
  }

  /// Os abastecimentos num posto, para o histórico de preços, ou `null` quando
  /// a leitura falhou.
  ///
  /// Uma igualdade no campo aninhado `station.id`, que tem índice automático; a
  /// janela e o combustível ficam para `priceHistory.dart`. Devolve
  /// `fromCache` pela mesma razão de `StationController.reportsSince`.
  static Future<HistoryRead<Supply>?> forStation(
    String uid,
    String stationId,
  ) async {
    try {
      final snapshot = await collectionOf(
        uid,
      ).where('station.id', isEqualTo: stationId).get();
      return (
        items: _parseAll(snapshot),
        fromCache: snapshot.metadata.isFromCache,
      );
    } catch (e) {
      debugPrint('Abastecimentos do posto: não foi possível ler: $e');
      return null;
    }
  }

  /// Tudo, com a conta do que não deu para ler: a leitura do Relatório do MEI.
  static Future<CollectionRead<Supply>?> readAll(String uid) =>
      readCollection(collectionOf(uid), Supply.fromMap, label: 'Abastecimento');

  /// Cria ou substitui. Mesmo `id` = edição, `id` novo = cadastro.
  static Future<void> save(String uid, Supply supply) {
    return collectionOf(uid).doc(supply.id).set(supply.toMap());
  }

  /// Marca se o gasto tem nota, sem tocar em mais nenhum campo.
  ///
  /// `update` e não `set`, pelo motivo de `RouteController.updateStatus`: o que
  /// não é enviado não pode ser sobrescrito. E não relata preço: o relato é
  /// do cadastro, e um segundo contaria o mesmo abastecimento duas vezes.
  static Future<void> setInvoice(String uid, String supplyId, bool hasInvoice) {
    return collectionOf(uid).doc(supplyId).update({'hasInvoice': hasInvoice});
  }

  static Future<void> delete(String uid, String supplyId) {
    return collectionOf(uid).doc(supplyId).delete();
  }

  static List<Supply> _parseAll(QuerySnapshot<Map<String, dynamic>> snapshot) {
    final supplies = <Supply>[];

    for (final doc in snapshot.docs) {
      try {
        supplies.add(Supply.fromMap(doc.data()));
      } catch (e) {
        // Um documento fora do formato não pode derrubar a lista inteira.
        debugPrint('Abastecimento ${doc.id} ignorado: $e');
      }
    }

    return sortByDate(supplies);
  }

  /// Do mais recente para o mais antigo.
  ///
  /// A ordenação em si mora em `Utils/dated.dart`, compartilhada com as
  /// manutenções: abastecimento e manutenção são coisas diferentes que o extrato
  /// trata igual, e duas cópias da mesma ordenação uma hora divergiriam.
  static List<Supply> sortByDate(List<Supply> supplies) =>
      sortByDateDesc(supplies);
}
