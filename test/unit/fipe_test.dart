import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:iter/model/vehicle.dart';
import 'package:iter/services/fipe.dart';

/// Trechos capturados da API real em 05/08/2026. As formas mudam de endpoint
/// para endpoint e é justamente isso que estes testes travam.
const _marcas = '''
[{"codigo":"1","nome":"Acura"},{"codigo":"21","nome":"Fiat"},
 {"codigo":"23","nome":"GM - Chevrolet"},{"codigo":"59","nome":"VW - VolksWagen"}]
''';

/// Repare no envelope e no `codigo` **inteiro** — em `/marcas` ele é string.
const _modelos = '''
{"modelos":[{"codigo":437,"nome":"147 C/ CL"},
            {"codigo":11376,"nome":"Fiorino Endurance 1.3 Flex 8V 2p"},
            {"codigo":9194,"nome":"Fiorino Endurance EVO 1.4 Flex 8V 2p"}],
 "anos":[{"codigo":"2020-1","nome":"2020 Gasolina"}]}
''';

const _anos = '''
[{"codigo":"2014-5","nome":"2014 Flex"},{"codigo":"2013-5","nome":"2013 Flex"}]
''';

/// Capturado da API em 25/12/2026.
const _preco = '''
{"TipoVeiculo":1,"Valor":"R\$ 86.170,00","Marca":"VW - VolksWagen",
 "Modelo":"AMAROK High.CD 2.0 16V TDI 4x4 Dies. Aut","AnoModelo":2014,
 "Combustivel":"Diesel","CodigoFipe":"005340-6",
 "MesReferencia":"dezembro de 2026","SiglaCombustivel":"D"}
''';

/// `FipeService.price` com a rede trocada por [status] e [body].
Future<FipePriceResult?> _price(int status, String body, {List<Uri>? urls}) =>
    http.runWithClient(
      () => FipeService.price(VehicleType.carro, '59', '5940', '2014-3'),
      () => MockClient((request) async {
        urls?.add(request.url);
        return http.Response.bytes(utf8.encode(body), status);
      }),
    );

void main() {
  group('parseFipeList — marcas e anos vêm como array cru', () {
    test('lê as marcas preservando código e nome', () {
      final brands = parseFipeList(_marcas)!;

      expect(brands.length, 4);
      expect(brands[1].code, '21');
      expect(brands[1].name, 'Fiat');
      expect(brands[3].name, 'VW - VolksWagen');
    });

    test('lê os anos', () {
      final years = parseFipeList(_anos)!;

      expect(years.first.code, '2014-5');
      expect(years.first.name, '2014 Flex');
    });

    test('array vazio é resposta válida, não erro', () {
      expect(parseFipeList('[]'), isEmpty);
    });

    test('corpo ilegível devolve null — "falhou" não é "não achou nada"', () {
      // A mesma lição do clima: colapsar erro em resultado vazio esconde a
      // falha, e a tela mostraria "nenhuma marca" em vez de "tente de novo".
      expect(parseFipeList('não é json'), isNull);
      expect(parseFipeList(''), isNull);
      expect(parseFipeList('{"erro":"x"}'), isNull);
    });

    test('item fora do formato é pulado sem derrubar a lista', () {
      final list = parseFipeList('[{"codigo":"1","nome":"Fiat"},{"x":1},"lixo"]')!;

      expect(list.length, 1);
      expect(list.first.name, 'Fiat');
    });
  });

  group('parseFipeModels — envelope com codigo inteiro', () {
    test('lê os modelos de dentro do envelope', () {
      final models = parseFipeModels(_modelos)!;

      expect(models.length, 3);
      expect(models[1].name, 'Fiorino Endurance 1.3 Flex 8V 2p');
    });

    test('código inteiro vira string sem lançar', () {
      // `/marcas` devolve "21" e `/modelos` devolve 11376: um `as String` aqui
      // derrubaria a lista de modelos inteira.
      final models = parseFipeModels(_modelos)!;

      expect(models[1].code, '11376');
      expect(models[1].code, isA<String>());
    });

    test('envelope sem a chave modelos devolve null', () {
      expect(parseFipeModels('{"anos":[]}'), isNull);
    });

    test('corpo ilegível devolve null', () {
      expect(parseFipeModels('não é json'), isNull);
      expect(parseFipeModels('[]'), isNull);
    });

    test('lista de modelos vazia é resposta válida', () {
      expect(parseFipeModels('{"modelos":[]}'), isEmpty);
    });
  });

  group('FipeItem', () {
    test('duas instâncias com o mesmo código são iguais', () {
      // O DropdownButton compara valores por igualdade; sem isto, reabrir a
      // tela de edição não marcaria o item já escolhido.
      expect(
        const FipeItem(code: '21', name: 'Fiat'),
        const FipeItem(code: '21', name: 'Fiat'),
      );
    });
  });

  group('caminhos da API', () {
    test('carro e moto batem em coleções diferentes', () {
      expect(fipePath(VehicleType.carro), contains('/carros'));
      expect(fipePath(VehicleType.moto), contains('/motos'));
    });
  });

  // Conferidos na API em 2026-12-14: Civic (-1), Hilux (-3), Dolphin Plus
  // (-4), Fit (-5), Song Plus (-6). Ver docs/specs/redesenho-cadastro-veiculo.md.
  group('fuelFromFipeYear — o combustível no código do ano', () {
    test('cada final conhecido', () {
      expect(fuelFromFipeYear('1995-1'), FuelType.gasolina);
      expect(fuelFromFipeYear('1996-3'), FuelType.diesel);
      expect(fuelFromFipeYear('2025-4'), FuelType.eletrico);
      expect(fuelFromFipeYear('2012-5'), FuelType.flex);
    });

    // A convenção da FIPE, sem exemplo conferido na API.
    test('o -2 é Álcool, que no app é etanol', () {
      expect(fuelFromFipeYear('1990-2'), FuelType.etanol);
    });

    // Abastece na bomba, e o app não tem um tipo Híbrido.
    test('híbrido vira gasolina', () {
      expect(fuelFromFipeYear('2024-6'), FuelType.gasolina);
    });

    // O "0 km" da FIPE é o ano 32000, e o final continua valendo.
    test('o ano zero-quilômetro também', () {
      expect(fuelFromFipeYear('32000-4'), FuelType.eletrico);
    });

    // `null` deixa o Tipo como está: a tela não inventa um combustível.
    test('final desconhecido, sem hífen ou ausente devolve null', () {
      expect(fuelFromFipeYear('2025-9'), isNull);
      expect(fuelFromFipeYear('2025'), isNull);
      expect(fuelFromFipeYear('2025-'), isNull);
      expect(fuelFromFipeYear(''), isNull);
      expect(fuelFromFipeYear(null), isNull);
    });
  });

  group('o preço — docs/specs/consulta-fipe.md', () {
    test('lê a resposta real, com o valor como veio', () {
      final price = parseFipePrice(_preco)!;

      expect(price.value, r'R$ 86.170,00');
      expect(price.brand, 'VW - VolksWagen');
      expect(price.year, '2014');
      expect(price.fuel, 'Diesel');
      expect(price.fipeCode, '005340-6');
      expect(price.referenceMonth, 'dezembro de 2026');
    });

    test('o ano 32000 da FIPE é zero km', () {
      final body = _preco.replaceFirst('2014', '32000');
      expect(parseFipePrice(body)!.year, 'Zero km');

      expect(fipeYearLabel('32000 Flex'), 'Zero km Flex');
      expect(fipeYearLabel('2024 Flex'), '2024 Flex');
    });

    test('sem valor, sem mês ou ilegível devolve null', () {
      expect(parseFipePrice(_preco.replaceFirst('Valor', 'x')), isNull);
      expect(parseFipePrice(_preco.replaceFirst('MesReferencia', 'x')), isNull);
      expect(parseFipePrice('[]'), isNull);
      expect(parseFipePrice('não é json'), isNull);
    });

    test('consulta o endereço da combinação escolhida', () async {
      final urls = <Uri>[];
      final result = await _price(200, _preco, urls: urls);

      expect(result!.price!.value, r'R$ 86.170,00');
      expect(
        urls.single.path,
        endsWith('/carros/marcas/59/modelos/5940/anos/2014-3'),
      );
    });

    // "A FIPE não tem" e "não deu para saber" são telas diferentes.
    test('404 é sem preço; 500 e corpo ilegível são falha', () async {
      final missing = await _price(404, '{"error":"veículo não encontrado"}');
      expect(missing, isNotNull);
      expect(missing!.price, isNull);

      expect(await _price(500, '{"error":"x"}'), isNull);
      expect(await _price(200, 'não é json'), isNull);
    });
  });
}
