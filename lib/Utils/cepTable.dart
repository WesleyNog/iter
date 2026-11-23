/// O CEP do destinatário, sem rede.
///
/// Tudo aqui é **puro**: nada de `package:flutter` nem de `dart:ui`, porque a
/// ferramenta que gera a tabela de CEPs (`tool/cepTable.dart`) importa este
/// arquivo e roda com `dart run`, fora do Flutter. Pelo mesmo motivo
/// `bairros.dart` e `text.dart` também ficam puros.
library;

import 'dart:convert' show LineSplitter;

import 'package:iter/Utils/bairros.dart';
import 'package:iter/Utils/text.dart';

final _cepDigits = RegExp(r'^\d{8}$');

/// O CEP como número, ou `null` quando [cep] não tem exatamente 8 dígitos.
///
/// Sete dígitos não é um CEP com o zero da frente perdido — todas as faixas
/// da região começam em 6 —, é uma leitura incompleta, e uma leitura
/// incompleta não tem cidade.
int? _cepNumber(String? cep) =>
    cep != null && _cepDigits.hasMatch(cep) ? int.parse(cep) : null;

/// A cidade pela faixa do CEP, sem consulta nenhuma.
///
/// Fortaleza 60000000–61599999, Caucaia 61600000–61699999, Maracanaú
/// 61900000–61939999 e Itaitinga 61880000–61889999 (a faixa dos Correios).
/// É a cidade que diz de qual "Centro" a etiqueta fala: sem ela, um Centro
/// de Caucaia virava o de Fortaleza. Fora das faixas, ou sem um CEP de 8
/// dígitos, `null`.
RegionCity? cityOfCep(String? cep) {
  final number = _cepNumber(cep);
  if (number == null) return null;

  if (number >= 60000000 && number <= 61599999) return RegionCity.fortaleza;
  if (number >= 61600000 && number <= 61699999) return RegionCity.caucaia;
  if (number >= 61900000 && number <= 61939999) return RegionCity.maracanau;
  if (number >= 61880000 && number <= 61889999) return RegionCity.itaitinga;
  return null;
}

/// O CEP geral de Itaitinga, que quase toda a cidade usa.
const _itaitingaGeneralCep = 61880000;

/// O CEP que cobre uma localidade inteira: um distrito de Caucaia
/// (61677000–61699999, terminado em 000) ou o CEP geral de Itaitinga
/// (61880000).
///
/// Ali o logradouro vem vazio e ruas diferentes dividem o mesmo CEP. Juntar
/// por CEP + número contaria **menos** paradas — o lado contrário ao que a
/// contagem escolhe —, então o pacote vira parada própria. É o que vale sem
/// a tabela de CEPs; com ela, quem diz é o logradouro vazio
/// ([CepEntry.coversLocality]).
bool isDistrictCep(String cep) {
  final number = _cepNumber(cep);
  if (number == null) return false;

  return number == _itaitingaGeneralCep ||
      (number >= 61677000 && number <= 61699999 && number % 1000 == 0);
}

// ---------------------------------------------------------------------------
// A tabela de CEPs

/// O crédito que a ODbL exige de quem usa o CEP Aberto. Uma frase só, para o
/// cabeçalho do asset e o crédito no app nunca dizerem coisas diferentes. A
/// tabela derivada fica sob a mesma licença.
const cepAbertoNotice =
    'Contém informações do CEP Aberto (cepaberto.com), sob a licença ODbL.';

/// O site onde fica a cópia da tabela derivada (`site/dados/ceps_rmf.tsv`,
/// servida pelo Hosting), a oferta que a ODbL pede. A página inicial leva a
/// ela; o crédito do app diz o endereço. Fora do cabeçalho do asset de
/// propósito: o asset tem de sair igual da ferramenta, byte a byte.
const iterSite = 'iter-mn.web.app';

/// Uma linha da tabela de CEPs: o que o CEP Aberto diz de um CEP. Só existe
/// na memória do aparelho; nada daqui vai para o banco.
class CepEntry {
  const CepEntry({
    required this.cep,
    required this.city,
    this.correiosBairro,
    this.street,
  });

  /// Os 8 dígitos, sem hífen.
  final String cep;

  /// A cidade da linha, que é sempre a da faixa do CEP ([cityOfCep]):
  /// [CepTable.parse] recusa a linha que diz outra.
  final RegionCity city;

  /// O bairro como a tabela o escreve ("Toco (Jurema)", "Dionisio Torres"),
  /// ou `null` quando a tabela não dá bairro.
  final String? correiosBairro;

  /// O logradouro, ou `null` quando o CEP cobre a localidade inteira
  /// ([coversLocality]).
  final String? street;

  /// O nome da lista para [correiosBairro] ([bairroFromCorreios]), ou `null`
  /// quando ele não casa exato.
  ///
  /// Derivado a cada leitura, e não guardado no asset: mexer na lista, nos
  /// apelidos ou nos overrides muda o bairro de todo CEP na hora, sem
  /// regerar a tabela.
  String? get bairro {
    final name = correiosBairro;
    return name == null ? null : bairroFromCorreios(city, name);
  }

  /// O CEP cobre a localidade inteira, sem logradouro — os distritos de
  /// Caucaia, o CEP geral de Itaitinga. Ruas diferentes dividem o CEP, então
  /// CEP + número não é uma parada: juntar contaria **menos** paradas.
  bool get coversLocality => street == null;
}

/// A tabela de CEPs do asset, consultada sem rede.
///
/// O asset é texto, uma linha por CEP — `CEP⇥cidade⇥bairro⇥logradouro` —,
/// com o crédito e a data do download nas linhas `#` do começo.
class CepTable {
  CepTable._(this._byCep, this.header, this.malformedLines);

  /// Lê o texto do asset. Nunca lança: linha que não serve é contada em
  /// [malformedLines] e fica de fora.
  ///
  /// Não serve a linha que não tem exatamente 4 campos (um tab a mais
  /// cortaria o logradouro), cujo CEP não tem 8 dígitos, cuja cidade não é
  /// uma de [RegionCity] ou não é a da faixa do CEP ([cityOfCep]) — a cidade
  /// vem do CEP, e uma linha que diz outra se contradiz — e a de um CEP
  /// repetido: fica o primeiro, porque escolher entre dois bairros do mesmo
  /// CEP seria chute. O asset sai da ferramenta sem nenhuma; o teste dele
  /// exige zero.
  factory CepTable.parse(String tsv) {
    final byCep = <int, CepEntry>{};
    final header = <String>[];
    var malformed = 0;

    for (final line in LineSplitter.split(tsv)) {
      if (line.trim().isEmpty) continue;
      if (line.startsWith('#')) {
        header.add(line.substring(1).trim());
        continue;
      }

      final entry = _entryOf(line);
      final number = entry == null ? null : _cepNumber(entry.cep);
      if (entry == null || number == null || byCep.containsKey(number)) {
        malformed++;
        continue;
      }
      byCep[number] = entry;
    }

    return CepTable._(byCep, header.join('\n'), malformed);
  }

  final Map<int, CepEntry> _byCep;

  /// As linhas `#` do asset, sem o `#`, uma por linha: o crédito do CEP
  /// Aberto, a licença e a data do download.
  final String header;

  /// Quantas linhas do texto ficaram de fora — ver [CepTable.parse].
  final int malformedLines;

  /// A linha do [cep], ou `null` quando ele não está na tabela ou não tem
  /// 8 dígitos. Um CEP fora da tabela não erra: o bairro fica com o nome
  /// lido na etiqueta, como antes da tabela.
  CepEntry? operator [](String? cep) {
    final number = _cepNumber(cep);
    return number == null ? null : _byCep[number];
  }

  /// Quantos CEPs a tabela tem.
  int get length => _byCep.length;

  /// As linhas, na ordem do texto.
  Iterable<CepEntry> get entries => _byCep.values;
}

/// Uma linha de dados do asset, ou `null` quando ela não serve.
CepEntry? _entryOf(String line) {
  final fields = line.split('\t');
  if (fields.length != 4) return null;

  final [cep, cityName, bairro, street] = [
    for (final field in fields) field.trim(),
  ];
  final city = cityOfCep(cep);
  if (city == null || city.label != cityName) return null;

  return CepEntry(
    cep: cep,
    city: city,
    correiosBairro: bairro.isEmpty ? null : bairro,
    street: street.isEmpty ? null : street,
  );
}

final _finalQualifier = RegExp(r'\s*\([^()]*\)\s*$');

/// O nome sem o qualificador entre parênteses que os Correios penduram no
/// fim ("Toco (Jurema)" → "Toco"). Só o **último**, e só no fim: um
/// parêntese no meio é parte do nome.
String stripCorreiosQualifier(String name) =>
    name.trim().replaceFirst(_finalQualifier, '').trim();

/// O nome da lista de [city] para um bairro escrito como a tabela de CEPs o
/// escreve, ou `null`.
///
/// Tira o qualificador ([stripCorreiosQualifier]) e tenta, nesta ordem, com
/// [normalizeKey] dos dois lados:
///
/// 1. [overrides] (`correiosOverrides`), **antes** do exato — é para o nome
///    que casa exato com o bairro errado;
/// 2. o exato entre os nomes da cidade ([bairroKeysOf]);
/// 3. o apelido dos Correios na cidade ([correiosAliases]).
///
/// **Nunca o aproximado.** Ele existe para absorver erro de OCR; num texto
/// limpo só fabrica falso positivo — transformava "Catuana", distrito de
/// Caucaia, em "Capuan". Uma grafia diferente de um nome da lista
/// ("Meirelles") só casa quando alguém a escreve como apelido. E nunca fora
/// de [city]: o "Centro" de um CEP de Caucaia é o Centro de Caucaia.
String? bairroFromCorreios(
  RegionCity city,
  String name, {
  Map<RegionCity, Map<String, String>> overrides = correiosOverrides,
}) {
  final key = normalizeKey(stripCorreiosQualifier(name));
  if (key.isEmpty) return null;

  return _byKey(overrides[city], key) ??
      bairroKeysOf(city)[key] ??
      _byKey(correiosAliases[city], key);
}

/// O valor de [names] cuja chave, normalizada, é [key].
///
/// Percorre em vez de indexar porque os mapas são de poucas entradas e
/// escritos à mão, com acento e hífen: "Sapiranga-Coité" e "SAPIRANGA COITE"
/// são o mesmo nome.
String? _byKey(Map<String, String>? names, String key) {
  if (names == null) return null;
  for (final MapEntry(key: written, value: name) in names.entries) {
    if (normalizeKey(written) == key) return name;
  }
  return null;
}
