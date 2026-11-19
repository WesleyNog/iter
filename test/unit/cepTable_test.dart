import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/bairros.dart';
import 'package:iter/Utils/cepTable.dart';

void main() {
  group('cityOfCep', () {
    test('Fortaleza: 60000000 a 61599999', () {
      expect(cityOfCep('59999999'), isNull);
      expect(cityOfCep('60000000'), RegionCity.fortaleza);
      expect(cityOfCep('61599999'), RegionCity.fortaleza);
    });

    test('Caucaia: 61600000 a 61699999', () {
      expect(cityOfCep('61600000'), RegionCity.caucaia);
      expect(cityOfCep('61699999'), RegionCity.caucaia);
    });

    test('entre Caucaia e Maracanaú, nenhuma das três', () {
      expect(cityOfCep('61700000'), isNull);
      expect(cityOfCep('61899999'), isNull);
    });

    test('Maracanaú: 61900000 a 61939999', () {
      expect(cityOfCep('61900000'), RegionCity.maracanau);
      expect(cityOfCep('61939999'), RegionCity.maracanau);
      expect(cityOfCep('61940000'), isNull);
    });

    test('só oito dígitos: sete, letras ou nada não têm cidade', () {
      // Sete dígitos não é um CEP com o zero da frente perdido: a faixa
      // começa em 6, e um dígito a menos é leitura incompleta.
      expect(cityOfCep('6099999'), isNull);
      expect(cityOfCep('6099999O'), isNull);
      expect(cityOfCep('CEP60999'), isNull);
      expect(cityOfCep(''), isNull);
      expect(cityOfCep(null), isNull);
    });
  });

  group('isDistrictCep', () {
    test('de 61677000 a 61699999, terminado em 000', () {
      expect(isDistrictCep('61676000'), isFalse);
      expect(isDistrictCep('61677000'), isTrue);
      expect(isDistrictCep('61680000'), isTrue);
      expect(isDistrictCep('61680001'), isFalse);
      expect(isDistrictCep('61699000'), isTrue);
      expect(isDistrictCep('61700000'), isFalse);
    });

    test('o que não é CEP não é distrito', () {
      expect(isDistrictCep('6168000'), isFalse);
      expect(isDistrictCep('6168O000'), isFalse);
      expect(isDistrictCep(''), isFalse);
    });
  });
}
