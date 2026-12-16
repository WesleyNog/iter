/// Uma leitura única de uma coleção, com o que ela **não** trouxe.
///
/// `watchAll` e `fetchAll` devolvem só a lista: um documento fora do formato sai
/// dela com um `debugPrint`, e o cache sem servidor parece uma resposta normal.
/// Para desenhar uma tela isso basta. Para o Relatório do MEI não: uma rota que
/// some sem aviso é faturamento declarado a menos. Ver
/// `docs/specs/relatorio-mei.md`.
library;

import 'package:flutter/foundation.dart';

/// [ignored] é quantos documentos não deram para ler; [fromCache], se o servidor
/// não respondeu.
typedef CollectionRead<T> = ({List<T> items, int ignored, bool fromCache});

/// Converte documento por documento, contando os que não dão.
///
/// Recebe o id e o mapa, e não o snapshot do Firestore, para ser testada sem
/// ele.
({List<T> items, int ignored}) parseDocs<T>(
  Iterable<({String id, Map<String, dynamic> data})> docs,
  T Function(Map<String, dynamic> data) fromMap, {
  required String label,
}) {
  final items = <T>[];
  var ignored = 0;

  for (final doc in docs) {
    try {
      items.add(fromMap(doc.data));
    } catch (e) {
      ignored++;
      debugPrint('$label ${doc.id} fora do formato: $e');
    }
  }

  return (items: items, ignored: ignored);
}
