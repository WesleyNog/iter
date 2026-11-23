/// Gera o asset da tabela de CEPs (`assets/data/ceps_rmf.tsv`) a partir do
/// download do Ceará no CEP Aberto.
///
/// ```bash
/// dart run tool/cepTable.dart --cidades <cities.csv> --baixado-em AAAA-MM-DD \
///   [--colunas cep=0,logradouro=1,bairro=3,cidade=4] [-o saída] \
///   <ce.cepaberto_parte_*.csv…>
/// ```
///
/// Roda com `dart run`, fora do Flutter: por isso só importa o SDK,
/// `cepTable.dart` e `bairros.dart`, que são puros, e o teste
/// (`test/unit/cepTableTool_test.dart`) confere que continuam sendo.
///
/// Escreva com `-o`, não com `>`: no Dart 3.11, `dart run` põe "Running build
/// hooks..." no **stdout** antes do `main`, e o redirecionamento grudaria
/// isso na frente do cabeçalho — a primeira linha `#` viraria uma linha de
/// dado malformada. `dart tool/cepTable.dart`, sem o `run`, não escreve nada.
///
/// O download cru nunca entra no repositório (`.gitignore`); o que entra é a
/// tabela derivada, que fica sob a mesma ODbL, com o crédito no cabeçalho.
///
/// Saída: 0 quando gerou; 64 no uso errado; 65 no dado suspeito — mais de
/// 0,5% de linhas malformadas, uma das cidades sem nenhuma linha, ou
/// acento combinante. No 65 nada é escrito: o relatório no stderr diz o
/// quê, e quem gera o asset olha antes de embarcar.
library;

import 'dart:convert';
import 'dart:io';

import 'package:iter/Utils/bairros.dart';
import 'package:iter/Utils/cepTable.dart';

/// O texto da licença, citado no cabeçalho junto com o crédito.
const odblUri = 'https://opendatacommons.org/licenses/odbl/1-0/';

/// As faixas de `cityOfCep`, escritas para o cabeçalho. A regra é a de
/// `cityOfCep`; isto é só o texto, e o teste confere as bordas contra ela
/// para o cabeçalho nunca dizer outra faixa.
const cepRanges = <(RegionCity, int, int)>[
  (RegionCity.fortaleza, 60000000, 61599999),
  (RegionCity.caucaia, 61600000, 61699999),
  (RegionCity.maracanau, 61900000, 61939999),
  (RegionCity.itaitinga, 61880000, 61889999),
];

/// Acima disto de linhas malformadas, o download é suspeito: o formato
/// provavelmente mudou, e uma tabela pela metade erraria calada.
const _maxMalformedShare = 0.005;

/// Onde está cada coluna nas partes do download. O CSV não tem cabeçalho,
/// então a posição é tudo que diz qual campo é qual.
class CsvColumns {
  const CsvColumns({
    required this.cep,
    required this.street,
    required this.bairro,
    required this.city,
  });

  /// `cep, logradouro, complemento, bairro, cidade_id, estado_id`. O
  /// complemento ("- até 999/1000") é descartado.
  static const cepAberto = CsvColumns(cep: 0, street: 1, bairro: 3, city: 4);

  final int cep;
  final int street;
  final int bairro;
  final int city;

  /// Quantos campos a linha precisa ter, no mínimo.
  int get width =>
      [cep, street, bairro, city].reduce((a, b) => a > b ? a : b) + 1;

  /// `cep=0,logradouro=1,bairro=3,cidade=4`, ou `null` quando falta uma das
  /// quatro, sobra uma desconhecida, um índice não é número ou dois se
  /// repetem.
  static CsvColumns? parse(String spec) {
    final byName = <String, int>{};
    for (final pair in spec.split(',')) {
      final pieces = pair.split('=');
      if (pieces.length != 2) return null;
      final name = pieces[0].trim();
      final value = int.tryParse(pieces[1].trim());
      if (value == null || value < 0 || byName.containsKey(name)) return null;
      byName[name] = value;
    }

    const names = {'cep', 'logradouro', 'bairro', 'cidade'};
    if (byName.length != names.length || !byName.keys.every(names.contains)) {
      return null;
    }
    if (byName.values.toSet().length != byName.length) return null;

    return CsvColumns(
      cep: byName['cep']!,
      street: byName['logradouro']!,
      bairro: byName['bairro']!,
      city: byName['cidade']!,
    );
  }
}

/// Uma linha de CSV pela RFC 4180, ou `null` quando ela não diz onde cada
/// campo termina: aspas que não fecham, texto depois de fechar as aspas, ou
/// aspa no meio de um campo sem aspas.
///
/// É linha a linha, então um campo entre aspas com quebra de linha dentro
/// sai como aspas que não fecham — malformado, contado, nunca lido pela
/// metade. O download do CEP Aberto não tem nenhum.
List<String>? parseCsvLine(String line) {
  final fields = <String>[];
  final field = StringBuffer();
  var quoted = false;
  var closed = false;
  var empty = true;

  for (var i = 0; i < line.length; i++) {
    final char = line[i];

    if (quoted) {
      if (char != '"') {
        field.write(char);
      } else if (i + 1 < line.length && line[i + 1] == '"') {
        field.write('"');
        i++;
      } else {
        quoted = false;
        closed = true;
      }
      continue;
    }

    if (char == ',') {
      fields.add(field.toString());
      field.clear();
      closed = false;
      empty = true;
    } else if (closed) {
      return null;
    } else if (char == '"') {
      if (!empty) return null;
      quoted = true;
      empty = false;
    } else {
      field.write(char);
      empty = false;
    }
  }

  if (quoted) return null;
  fields.add(field.toString());
  return fields;
}

final _whitespace = RegExp(r'\s+');

/// O campo sem espaço nas pontas, e com todo trecho de espaço (tab, CR, LF,
/// NBSP) virado um espaço só. Um tab dentro do logradouro abriria uma coluna
/// a mais no TSV.
String tidy(String field) => field.replaceAll(_whitespace, ' ').trim();

/// Por que uma linha do download ficou de fora.
enum Discard {
  /// O CEP não é de nenhuma das cidades da região. É o normal: a maior
  /// parte do Ceará. Não conta como malformado.
  outOfRange('fora das faixas', malformed: false),
  badCsv('CSV inválido (aspas)'),
  fewFields('campos a menos'),
  badCep('CEP sem 8 dígitos'),

  /// A cidade da linha não é a da faixa do CEP, ou o `cities.csv` não a
  /// tem. A cidade sai da faixa; uma linha que diz outra se contradiz.
  wrongCity('cidade não é a da faixa'),

  /// Fica o primeiro: escolher entre dois bairros do mesmo CEP seria chute.
  duplicate('CEP repetido');

  const Discard(this.label, {this.malformed = true});

  final String label;
  final bool malformed;
}

/// O que a ferramenta gerou e o que ela viu no caminho.
class CepTableBuild {
  const CepTableBuild._({
    required this.tsv,
    required this.files,
    required this.linesRead,
    required this.rowsPerCity,
    required this.discarded,
    required this.unmatchedBairros,
    required this.problems,
  });

  /// A tabela, com o cabeçalho ODbL, ordenada por CEP, em LF.
  final String tsv;

  final int files;

  /// Linhas não vazias lidas, de todas as partes.
  final int linesRead;

  /// Linhas que entraram na tabela, por cidade — todas sempre presentes.
  final Map<RegionCity, int> rowsPerCity;

  /// Linhas que ficaram de fora, por motivo. Só os motivos que aconteceram.
  final Map<Discard, int> discarded;

  /// O bloco do D5: o nome dos Correios que `bairroFromCorreios` não casa e
  /// que não é um conhecido sem bairro, por cidade, com quantos CEPs o
  /// usam. Só as cidades que têm algum.
  final Map<RegionCity, Map<String, int>> unmatchedBairros;

  /// Por que o dado é suspeito; vazio quando não é.
  final List<String> problems;

  /// Linhas descartadas por um motivo que não é "fora das faixas".
  int get malformed => _malformedIn(discarded);

  int get exitCode => problems.isEmpty ? 0 : 65;

  /// O relatório para o stderr: contagens, descartes, o bloco do D5 pronto
  /// para colar e, no 65, o porquê.
  String get report {
    final out = StringBuffer()
      ..writeln('$linesRead linhas lidas em $files arquivo(s).')
      ..writeln('Na tabela, por cidade:');
    for (final city in RegionCity.values) {
      out.writeln('  ${city.label}: ${rowsPerCity[city]}');
    }

    out.writeln('Descartadas:');
    if (discarded.isEmpty) out.writeln('  nenhuma');
    for (final reason in Discard.values) {
      final count = discarded[reason];
      if (count != null) out.writeln('  ${reason.label}: $count');
    }
    out.writeln(
      'Malformadas: $malformed (${_percent(malformed, linesRead)}; '
      'o limite é ${_percent(_maxMalformedShare, 1)}).',
    );

    if (unmatchedBairros.isNotEmpty) {
      out
        ..writeln()
        ..writeln('## D5 — nomes da tabela que a lista não casa')
        ..writeln()
        ..writeln(
          'Cada um vira uma linha nova na lista da cidade, um apelido em '
          'correiosAliases ou um conhecido sem bairro em '
          'correiosNamesWithoutBairro.',
        );
      for (final city in RegionCity.values) {
        final names = unmatchedBairros[city];
        if (names == null) continue;
        final ceps = names.values.fold(0, (sum, n) => sum + n);
        out
          ..writeln()
          ..writeln(
            '### ${city.label} — ${names.length} nome(s), '
            '${_ceps(ceps)}',
          );
        final ranked = names.entries.toList()
          ..sort((a, b) {
            final byCount = b.value.compareTo(a.value);
            return byCount != 0 ? byCount : a.key.compareTo(b.key);
          });
        for (final MapEntry(key: name, value: count) in ranked) {
          out.writeln('- $name: ${_ceps(count)}');
        }
      }
    }

    if (problems.isNotEmpty) {
      out
        ..writeln()
        ..writeln('Dado suspeito; nada foi escrito:');
      for (final problem in problems) {
        out.writeln('- $problem');
      }
    }

    return out.toString();
  }
}

int _malformedIn(Map<Discard, int> discarded) => discarded.entries
    .where((e) => e.key.malformed)
    .fold(0, (sum, e) => sum + e.value);

String _ceps(int count) => count == 1 ? '1 CEP' : '$count CEPs';

String _percent(num part, num whole) {
  final share = whole == 0 ? 0 : part * 100 / whole;
  return '${share.toStringAsFixed(2).replaceAll('.', ',')}%';
}

/// O nome da cidade em `cities.csv` é a cidade, ou um distrito dela
/// ("Catuana (Caucaia)", "Gereraú (Itaitinga)"). "Fortaleza (Santana)" é o
/// distrito de outra cidade, de outro estado, e não é Fortaleza.
bool _isCity(String name, RegionCity city) =>
    name == city.label || name.endsWith(' (${city.label})');

/// As quatro linhas `#` do começo. O crédito reaproveita `cepAbertoNotice`,
/// a mesma frase do crédito no app, para os dois nunca dizerem coisas
/// diferentes.
List<String> _header(String downloadedOn) {
  final ranges = [
    for (final (city, first, last) in cepRanges) '${city.label} $first–$last',
  ];
  return [
    '# $cepAbertoNotice Texto da licença: $odblUri',
    '# Banco derivado, também sob a ODbL: os CEPs de ${_cityNames()} do '
        'download do Ceará no CEP Aberto, baixado em $downloadedOn.',
    '# Faixas: ${ranges.join(', ')}.',
    '# Colunas, separadas por tab: CEP, cidade, bairro dos Correios (vazio '
        'quando o CEP não tem) e logradouro (vazio quando o CEP cobre a '
        'localidade inteira).',
  ];
}

/// "Fortaleza, Caucaia, Maracanaú e Itaitinga": as cidades de [cepRanges],
/// na ordem dele, para o cabeçalho nunca esquecer uma.
String _cityNames() {
  final names = [for (final (city, _, _) in cepRanges) city.label];
  return '${names.take(names.length - 1).join(', ')} e ${names.last}';
}

final _cepDigits = RegExp(r'^\d{8}$');
final _combining = RegExp('[\u0300-\u036f]');

/// Monta a tabela, sem processo nem arquivo: [citiesCsv] é o texto de
/// `cities.csv` (`cidade_id, nome, estado_id`) e [parts] o texto de cada
/// parte do download, na ordem dada.
///
/// Entra só o CEP das faixas de `cityOfCep` cuja cidade, pelo `cities.csv`,
/// é a da faixa. Todo campo passa por [tidy]; o bairro vazio fica, porque
/// ainda dá a rua e o sinal de distrito. A saída sai ordenada por CEP, e
/// nada nela depende da hora: mesma entrada, mesmos bytes.
CepTableBuild buildTsv({
  required String citiesCsv,
  required List<String> parts,
  required String downloadedOn,
  CsvColumns columns = CsvColumns.cepAberto,
  Map<RegionCity, Set<String>> knownWithoutBairro = correiosNamesWithoutBairro,
}) {
  final cityNames = <String, String>{};
  for (final line in LineSplitter.split(_withoutBom(citiesCsv))) {
    final fields = parseCsvLine(line);
    if (fields == null || fields.length < 2) continue;
    cityNames[tidy(fields[0])] = tidy(fields[1]);
  }

  final rows = <int, String>{};
  final rowsPerCity = {for (final city in RegionCity.values) city: 0};
  final discarded = <Discard, int>{};
  final unmatched = <RegionCity, Map<String, int>>{};
  final combining = <String>[];
  var linesRead = 0;

  void discard(Discard reason) =>
      discarded[reason] = (discarded[reason] ?? 0) + 1;

  for (final part in parts) {
    for (final line in LineSplitter.split(_withoutBom(part))) {
      if (line.trim().isEmpty) continue;
      linesRead++;

      final fields = parseCsvLine(line);
      if (fields == null) {
        discard(Discard.badCsv);
        continue;
      }
      if (fields.length < columns.width) {
        discard(Discard.fewFields);
        continue;
      }

      final cep = tidy(fields[columns.cep]);
      if (!_cepDigits.hasMatch(cep)) {
        discard(Discard.badCep);
        continue;
      }
      final city = cityOfCep(cep);
      if (city == null) {
        discard(Discard.outOfRange);
        continue;
      }
      final cityName = cityNames[tidy(fields[columns.city])];
      if (cityName == null || !_isCity(cityName, city)) {
        discard(Discard.wrongCity);
        continue;
      }
      final number = int.parse(cep);
      if (rows.containsKey(number)) {
        discard(Discard.duplicate);
        continue;
      }

      final bairro = tidy(fields[columns.bairro]);
      final street = tidy(fields[columns.street]);
      rows[number] = [cep, city.label, bairro, street].join('\t');
      rowsPerCity[city] = rowsPerCity[city]! + 1;

      if (_combining.hasMatch(bairro) || _combining.hasMatch(street)) {
        combining.add(cep);
      }
      if (bairro.isNotEmpty &&
          bairroFromCorreios(city, bairro) == null &&
          !(knownWithoutBairro[city]?.contains(bairro) ?? false)) {
        final names = unmatched.putIfAbsent(city, () => {});
        names[bairro] = (names[bairro] ?? 0) + 1;
      }
    }
  }

  final ordered = rows.keys.toList()..sort();
  final tsv = [
    ..._header(downloadedOn),
    for (final number in ordered) rows[number]!,
  ].map((line) => '$line\n').join();

  final malformed = _malformedIn(discarded);
  final problems = [
    if (malformed > linesRead * _maxMalformedShare)
      '$malformed linhas malformadas (${_percent(malformed, linesRead)}), '
          'acima de ${_percent(_maxMalformedShare, 1)}: o formato do '
          'download pode ter mudado.',
    for (final city in RegionCity.values)
      if (rowsPerCity[city] == 0)
        '${city.label} sem nenhuma linha: o cities.csv não tem a cidade, ou '
            'as partes não são do Ceará.',
    if (combining.isNotEmpty)
      '${combining.length} linha(s) com acento combinante '
          '(U+0300–U+036F), que normalizeKey não conhece: '
          '${combining.take(5).join(', ')}'
          '${combining.length > 5 ? '…' : ''}.',
  ];

  return CepTableBuild._(
    tsv: tsv,
    files: parts.length,
    linesRead: linesRead,
    rowsPerCity: rowsPerCity,
    discarded: discarded,
    unmatchedBairros: unmatched,
    problems: problems,
  );
}

String _withoutBom(String text) =>
    text.startsWith('\ufeff') ? text.substring(1) : text;

/// As opções da linha de comando.
class ToolOptions {
  const ToolOptions({
    required this.cities,
    required this.downloadedOn,
    required this.columns,
    required this.output,
    required this.parts,
  });

  final String cities;
  final String downloadedOn;
  final CsvColumns columns;

  /// O arquivo de saída, ou `null` para o stdout.
  final String? output;

  final List<String> parts;
}

const usage =
    'Uso: dart run tool/cepTable.dart --cidades <cities.csv> '
    '--baixado-em AAAA-MM-DD [--colunas cep=0,logradouro=1,bairro=3,'
    'cidade=4] [-o saída] <ce.cepaberto_parte_*.csv…>';

final _isoDate = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

/// A data como o cabeçalho a escreve, e só se ela existe: 2000-02-30 não.
bool _isDate(String text) {
  final match = _isoDate.firstMatch(text);
  if (match == null) return false;
  final [year, month, day] = [
    for (var group = 1; group <= 3; group++) int.parse(match.group(group)!),
  ];
  final date = DateTime.utc(year, month, day);
  return date.year == year && date.month == month && date.day == day;
}

/// As opções, ou a frase que diz o que está errado no uso.
({ToolOptions? options, String? error}) parseArgs(List<String> args) {
  String? cities;
  String? downloadedOn;
  String? output;
  var columns = CsvColumns.cepAberto;
  final parts = <String>[];

  ({ToolOptions? options, String? error}) fail(String error) =>
      (options: null, error: error);

  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    if (!arg.startsWith('-')) {
      parts.add(arg);
      continue;
    }
    if (!const {'--cidades', '--baixado-em', '--colunas', '-o'}.contains(arg)) {
      return fail('opção desconhecida: $arg');
    }
    if (i + 1 >= args.length) return fail('$arg pede um valor');
    final value = args[++i];
    switch (arg) {
      case '--cidades':
        cities = value;
      case '--baixado-em':
        if (!_isDate(value)) {
          return fail('--baixado-em não é AAAA-MM-DD: $value');
        }
        downloadedOn = value;
      case '--colunas':
        final parsed = CsvColumns.parse(value);
        if (parsed == null) return fail('--colunas não serve: $value');
        columns = parsed;
      case '-o':
        output = value;
    }
  }

  if (cities == null) return fail('falta --cidades');
  if (downloadedOn == null) return fail('falta --baixado-em');
  if (parts.isEmpty) return fail('falta ao menos uma parte do download');

  return (
    options: ToolOptions(
      cities: cities,
      downloadedOn: downloadedOn,
      columns: columns,
      output: output,
      parts: parts,
    ),
    error: null,
  );
}

Future<void> main(List<String> args) async {
  final (:options, :error) = parseArgs(args);
  if (options == null) {
    stderr
      ..writeln('cepTable: $error')
      ..writeln(usage);
    exitCode = 64;
    return;
  }

  final String citiesCsv;
  final List<String> parts;
  try {
    citiesCsv = _read(options.cities);
    parts = [for (final path in options.parts) _read(path)];
  } on FileSystemException catch (e) {
    stderr
      ..writeln('cepTable: não deu para ler ${e.path}: ${e.message}')
      ..writeln(usage);
    exitCode = 64;
    return;
  } on FormatException catch (e) {
    stderr.writeln('cepTable: um dos arquivos não é UTF-8 (${e.message}).');
    exitCode = 65;
    return;
  }

  final build = buildTsv(
    citiesCsv: citiesCsv,
    parts: parts,
    downloadedOn: options.downloadedOn,
    columns: options.columns,
  );
  stderr.write(build.report);

  if (build.exitCode == 0) {
    final bytes = utf8.encode(build.tsv);
    final output = options.output;
    if (output == null) {
      stdout.add(bytes);
      await stdout.flush();
    } else {
      // Um -o numa pasta que não existe é uso errado, como uma parte que
      // não abre: sem isto, saía com 255 e o rastro da exceção.
      try {
        File(output).writeAsBytesSync(bytes);
      } on FileSystemException catch (e) {
        stderr
          ..writeln('cepTable: não deu para escrever ${e.path}: ${e.message}')
          ..writeln(usage);
        exitCode = 64;
        return;
      }
    }
  }
  exitCode = build.exitCode;
}

/// O arquivo como texto UTF-8, estrito: um download em Latin-1 lança
/// [FormatException] em vez de virar "CitroÃ«n" na tabela.
String _read(String path) => utf8.decode(File(path).readAsBytesSync());
