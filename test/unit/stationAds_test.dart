import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/stationAds.dart';

/// Os números de ordem dos anúncios de uma lista de [length], na posição em
/// que entram: `{índice do card antes dele: ordem}`.
Map<int, int> _ads(int length) => {
  for (var i = 0; i < length; i++) i: ?stationAdAfter(i, length),
};

void main() {
  test('um anúncio depois de cada quinto posto', () {
    expect(_ads(12), {4: 0, 9: 1});
  });

  test('nunca depois do último: colado no "Outro / não listado"', () {
    // Dez postos: o segundo anúncio cairia depois do décimo, o último.
    expect(_ads(10), {4: 0});
    expect(_ads(11), {4: 0, 9: 1});
  });

  test('até cinco postos, nenhum anúncio', () {
    expect(_ads(0), isEmpty);
    expect(_ads(3), isEmpty);
    expect(_ads(5), isEmpty);
    expect(_ads(6), {4: 0});
  });

  test('a âncora é a ordem, e não depende de qual posto veio antes', () {
    // Doze postos ou seis: o primeiro anúncio é o mesmo, e o filtro de texto
    // não pede banner novo a cada letra.
    expect(_ads(12)[4], _ads(6)[4]);
  });
}
