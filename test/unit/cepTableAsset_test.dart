import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/bairros.dart';
import 'package:iter/services/cepTableAsset.dart';

// O carregador da tabela de CEPs, com um bundle de mentira. `test()` comum, e
// não `testWidgets`: sob o `FakeAsync` dele, o `Isolate.run` do parse pediria
// `runAsync`. Os CEPs são fictícios.

/// Um bundle que entrega [bytes], ou lança [failure], e conta o que pediram.
///
/// `loadString` falha o teste: o `CachingAssetBundle` guarda o texto pela
/// vida do app, e a tabela é ~1 MB.
class _Bundle extends CachingAssetBundle {
  _Bundle({this.bytes, this.failure});

  final List<int>? bytes;
  final Object? failure;
  final keys = <String>[];

  @override
  Future<ByteData> load(String key) async {
    keys.add(key);
    if (failure case final failure?) throw failure;
    return ByteData.sublistView(Uint8List.fromList(bytes!));
  }

  @override
  Future<String> loadString(String key, {bool cache = true}) =>
      throw StateError('a tabela não passa por loadString');
}

const _tsv =
    '# $_notice\n'
    '60999001\tFortaleza\tPapicu\tRua Exemplo\n'
    '60999002\tFortaleza\tRodolfo Teófilo\tRua Modelo\n'
    '61699001\tCaucaia\tCentro\tRua Fictícia\n';

const _notice =
    'Contém informações do CEP Aberto (cepaberto.com), sob a licença ODbL.';

void main() {
  test('o asset que não carrega dá null, sem lançar', () async {
    // É o que acontece até a tarefa 24: o asset não existe, e o
    // `rootBundle` lança um `FlutterError`.
    final bundle = _Bundle(failure: FlutterError('Unable to load asset'));

    expect(await loadCepTableAsset(bundle: bundle), isNull);
    expect(bundle.keys, [cepTableAsset]);
  });

  test('três linhas de TSV viram a tabela, lida em UTF-8', () async {
    final bundle = _Bundle(bytes: utf8.encode(_tsv));

    final table = await loadCepTableAsset(bundle: bundle);

    expect(table, isNotNull);
    expect(table!.length, 3);
    expect(table.malformedLines, 0);
    expect(table.header, _notice);
    expect(bundle.keys, [cepTableAsset]);
    // O acento atravessa o `utf8.decode`, e a tabela que volta do isolate
    // ainda casa com a lista — a cidade é o mesmo enum dos dois lados.
    expect(table['60999002']!.correiosBairro, 'Rodolfo Teófilo');
    expect(table['60999001']!.city, RegionCity.fortaleza);
    expect(table['60999001']!.bairro, 'Papicu');
    expect(table['61699001']!.bairro, 'Centro - Caucaia');
  });

  test('o erro dentro do isolate também dá null', () async {
    // Bytes que não são UTF-8: o `utf8.decode` lança lá dentro, e o
    // `Isolate.run` devolve o erro aqui.
    final bundle = _Bundle(bytes: const [0x36, 0x30, 0xC3, 0x28, 0xFF]);

    expect(await loadCepTableAsset(bundle: bundle), isNull);
  });
}
