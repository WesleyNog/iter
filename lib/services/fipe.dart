/// Consulta à tabela FIPE — marcas, modelos e anos do mercado brasileiro.
///
/// Sem chave e sem cadastro, 500 requisições por dia. É o que permite o
/// entregador **escolher** o carro numa lista em vez de digitar o nome dele.
///
/// Um cadastro custa cerca de três requisições: marcas ao abrir o formulário,
/// modelos ao escolher a marca, anos ao escolher o modelo.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:iter/model/vehicle.dart';

const _base = 'https://parallelum.com.br/fipe/api/v1';

/// Carro e moto são coleções diferentes na FIPE.
/// O combustível que a FIPE põe no **final do código do ano**: `2025-4` é
/// elétrico, `2012-5` é flex.
///
/// O código é mais confiável que o nome do modelo: o "Dolphin Mini GL" não
/// tem "Elétrico" no nome e vem com `-4`. Conferidos na API em 2026-12-14:
/// `-1` (Civic), `-3` (Hilux), `-4` (Dolphin Plus), `-5` (Fit) e `-6` (Song
/// Plus). O `-2` é o Álcool da convenção da FIPE, sem exemplo conferido.
///
/// Híbrido vira gasolina: abastece na bomba, e o app não tem um tipo Híbrido.
/// `null` é "a tabela não diz": a tela deixa o Tipo como está, em vez de
/// inventar um combustível. Ver `docs/specs/redesenho-cadastro-veiculo.md`.
FuelType? fuelFromFipeYear(String? yearCode) {
  if (yearCode == null) return null;

  final dash = yearCode.lastIndexOf('-');
  if (dash < 0) return null;

  return switch (yearCode.substring(dash + 1)) {
    '1' => FuelType.gasolina,
    '2' => FuelType.etanol,
    '3' => FuelType.diesel,
    '4' => FuelType.eletrico,
    '5' => FuelType.flex,
    '6' => FuelType.gasolina,
    _ => null,
  };
}

String fipePath(VehicleType type) =>
    type == VehicleType.moto ? '$_base/motos' : '$_base/carros';

/// Um item de qualquer uma das listas: `{codigo, nome}`.
@immutable
class FipeItem {
  const FipeItem({required this.code, required this.name});

  final String code;
  final String name;

  /// Igualdade por valor porque o `DropdownButton` compara o item escolhido
  /// com os da lista: sem isto, reabrir a tela de edição não marcaria o que já
  /// estava selecionado.
  @override
  bool operator ==(Object other) =>
      other is FipeItem && other.code == code && other.name == name;

  @override
  int get hashCode => Object.hash(code, name);

  @override
  String toString() => name;
}

/// Lê `[{codigo, nome}, …]` — o formato de `/marcas` e de `/anos`.
///
/// Devolve `null` quando o corpo não é uma lista legível. `null` e lista vazia
/// são coisas diferentes de propósito: "a consulta falhou" e "a marca não tem
/// modelo nenhum" levam a telas diferentes. Colapsar as duas foi o que escondeu
/// a falha do clima por meses.
List<FipeItem>? parseFipeList(String body) {
  try {
    final decoded = jsonDecode(body);
    if (decoded is! List) return null;

    return _itemsFrom(decoded);
  } catch (e) {
    debugPrint('FIPE: resposta ilegível: $e');
    return null;
  }
}

/// Lê `{"modelos": [...], "anos": [...]}` — só `/modelos` vem embrulhado assim.
///
/// Aqui o `codigo` chega como **inteiro** (`11376`), enquanto em `/marcas` ele
/// é string (`"21"`). É por isso que [_itemsFrom] converte em vez de fazer cast.
List<FipeItem>? parseFipeModels(String body) {
  try {
    final decoded = jsonDecode(body);
    if (decoded is! Map) return null;

    final models = decoded['modelos'];
    if (models is! List) return null;

    return _itemsFrom(models);
  } catch (e) {
    debugPrint('FIPE: resposta de modelos ilegível: $e');
    return null;
  }
}

/// O preço de um carro ou de uma moto na tabela do mês.
///
/// [value] é o **texto da API** (`"R$ 86.170,00"`): o app mostra e não faz
/// conta com ele. Nunca entra em custo, provisão ou lucro. Ver
/// `docs/specs/consulta-fipe.md`.
@immutable
class FipePrice {
  const FipePrice({
    required this.value,
    required this.brand,
    required this.model,
    required this.year,
    required this.fuel,
    required this.fipeCode,
    required this.referenceMonth,
  });

  final String value;
  final String brand;
  final String model;

  /// `"2024"` ou `"Zero km"`, já pronto para a tela.
  final String year;
  final String fuel;
  final String fipeCode;

  /// `"dezembro de 2026"`: aparece sempre junto do valor.
  final String referenceMonth;
}

/// O que a FIPE respondeu. [price] nulo é ela dizendo que **não tem preço**
/// para esse ano. "Não deu para saber" é o `null` de [FipeService.price], e os
/// dois levam a telas diferentes.
@immutable
class FipePriceResult {
  const FipePriceResult(this.price);

  final FipePrice? price;
}

/// O ano que a FIPE usa para dizer zero km.
const _zeroKmYear = '32000';

/// `"32000 Flex"` vira `"Zero km Flex"`; os outros anos passam como vieram.
String fipeYearLabel(String raw) {
  final text = raw.trim();
  if (text != _zeroKmYear && !text.startsWith('$_zeroKmYear ')) return text;
  return 'Zero km${text.substring(_zeroKmYear.length)}';
}

/// Lê `{"Valor": "R$ …", "Marca": …, "MesReferencia": …}`.
///
/// Sem o valor ou sem o mês devolve `null`: um preço sem data não diz nada, e
/// um card sem valor pareceria "não tem preço".
FipePrice? parseFipePrice(String body) {
  try {
    final decoded = jsonDecode(body);
    if (decoded is! Map) return null;

    String read(String key) => decoded[key]?.toString().trim() ?? '';

    final value = read('Valor');
    final month = read('MesReferencia');
    if (value.isEmpty || month.isEmpty) return null;

    return FipePrice(
      value: value,
      brand: read('Marca'),
      model: read('Modelo'),
      year: fipeYearLabel(read('AnoModelo')),
      fuel: read('Combustivel'),
      fipeCode: read('CodigoFipe'),
      referenceMonth: month,
    );
  } catch (e) {
    debugPrint('FIPE: resposta de preço ilegível: $e');
    return null;
  }
}

/// Item fora do formato é pulado, não derruba a lista inteira.
List<FipeItem> _itemsFrom(List<dynamic> raw) {
  final items = <FipeItem>[];

  for (final entry in raw) {
    if (entry is! Map) continue;

    final code = entry['codigo'];
    final name = entry['nome'];
    if (code == null || name is! String) continue;

    // `toString()` e não cast: string em `/marcas`, int em `/modelos`.
    items.add(FipeItem(code: code.toString(), name: name));
  }

  return items;
}

/// As três listas, que o cadastro de veículo e a tela Tabela FIPE usam, e o
/// preço, que é só da tela.
///
/// Todas devolvem `null` quando **não deu para saber** — sem rede, HTTP de
/// erro, corpo inesperado. A tela usa isso para oferecer "tentar de novo" em
/// vez de dizer que a marca não tem modelos.
class FipeService {
  static Future<List<FipeItem>?> brands(VehicleType type) =>
      _fetch('${fipePath(type)}/marcas', parseFipeList);

  static Future<List<FipeItem>?> models(VehicleType type, String brandCode) =>
      _fetch('${fipePath(type)}/marcas/$brandCode/modelos', parseFipeModels);

  static Future<List<FipeItem>?> years(
    VehicleType type,
    String brandCode,
    String modelCode,
  ) => _fetch(
    '${fipePath(type)}/marcas/$brandCode/modelos/$modelCode/anos',
    parseFipeList,
  );

  /// O preço do mês.
  ///
  /// O 404 é a FIPE respondendo que esse ano não tem preço, e não uma falha:
  /// "tentar de novo" ali não resolveria nada.
  static Future<FipePriceResult?> price(
    VehicleType type,
    String brandCode,
    String modelCode,
    String yearCode,
  ) async {
    final response = await _get(
      '${fipePath(type)}/marcas/$brandCode/modelos/$modelCode/anos/$yearCode',
    );
    if (response == null) return null;
    if (response.statusCode == 404) return const FipePriceResult(null);
    if (response.statusCode != 200) return null;

    final price = _decode(response, parseFipePrice);
    return price == null ? null : FipePriceResult(price);
  }

  static Future<List<FipeItem>?> _fetch(
    String url,
    List<FipeItem>? Function(String) parse,
  ) async {
    final response = await _get(url);
    if (response == null || response.statusCode != 200) return null;
    return _decode(response, parse);
  }

  /// A resposta, com o status que vier, ou `null` sem resposta nenhuma.
  static Future<http.Response?> _get(String url) async {
    try {
      final response = await http
          .get(Uri.parse(url))
          // A FIPE é de terceiro e o cadastro não pode ficar pendurado nela:
          // estourou, a tela cai no campo de texto livre.
          .timeout(const Duration(seconds: 12));

      if (response.statusCode != 200) {
        debugPrint('FIPE: HTTP ${response.statusCode} em $url');
      }
      return response;
    } catch (e) {
      debugPrint('FIPE: falha ao consultar $url: $e');
      return null;
    }
  }

  /// `bodyBytes` decodificado como UTF-8: `response.body` assume latin-1
  /// quando o servidor não manda charset, e "Citroën" viraria "CitroÃ«n".
  static T? _decode<T>(http.Response response, T? Function(String) parse) {
    try {
      return parse(utf8.decode(response.bodyBytes));
    } catch (e) {
      debugPrint('FIPE: resposta ilegível: $e');
      return null;
    }
  }
}
