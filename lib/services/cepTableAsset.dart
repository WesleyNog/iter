/// A tabela de CEPs do asset, carregada sem rede.
library;

import 'dart:convert';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:iter/Utils/cepTable.dart';

/// O asset da tabela de CEPs, gerado por `tool/cepTable.dart` a partir do
/// CEP Aberto. Ver `docs/specs/leitor-de-pacotes-2.md`.
const cepTableAsset = 'assets/data/ceps_rmf.tsv';

/// A tabela de CEPs do asset, ou `null` quando não deu para saber.
///
/// - **`load`, nunca `loadString`**: o `CachingAssetBundle` guarda o texto
///   de `loadString` pela vida do app, e a tabela tem ~1 MB que só o leitor
///   usa, e só enquanto está aberto. Os bytes saem daqui direto para o parse.
/// - **O parse num isolate**: ~20 mil linhas tomariam a thread da interface
///   bem quando a câmera liga. A função passada só captura os bytes — nada de
///   `State` nem de widget, que nem atravessariam para o outro isolate.
/// - **Nunca lança**: sem o asset (que só entra na tarefa 24), ou com ele
///   ilegível, o leitor segue como era antes da tabela, pelo nome lido na
///   etiqueta. Em debug, só o **tipo** do erro: a mensagem não diz nada que
///   o tipo não diga, e `debugPrint` imprime em release também.
Future<CepTable?> loadCepTableAsset({AssetBundle? bundle}) async {
  try {
    final data = await (bundle ?? rootBundle).load(cepTableAsset);
    final bytes = Uint8List.sublistView(data);
    return await Isolate.run(() => CepTable.parse(utf8.decode(bytes)));
  } catch (e) {
    if (kDebugMode) debugPrint('Tabela de CEPs: ${e.runtimeType}');
    return null;
  }
}
