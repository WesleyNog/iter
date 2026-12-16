import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:iter/Utils/collectionRead.dart';

class FirestoreService {
  static final FirebaseFirestore _instance = FirebaseFirestore.instance;

  static FirebaseFirestore get instance => _instance;
}

/// Lê a coleção uma vez, ou `null` quando a leitura falhou.
///
/// Sem rede o `get()` responde do cache **sem erro**; quem chama decide o que
/// isso vale, pelo `fromCache`.
Future<CollectionRead<T>?> readCollection<T>(
  CollectionReference<Map<String, dynamic>> collection,
  T Function(Map<String, dynamic> data) fromMap, {
  required String label,
}) async {
  try {
    final snapshot = await collection.get();
    final parsed = parseDocs(
      snapshot.docs.map((doc) => (id: doc.id, data: doc.data())),
      fromMap,
      label: label,
    );
    return (
      items: parsed.items,
      ignored: parsed.ignored,
      fromCache: snapshot.metadata.isFromCache,
    );
  } catch (e) {
    debugPrint('$label: não foi possível ler: $e');
    return null;
  }
}
