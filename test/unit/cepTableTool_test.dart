import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/bairros.dart';
import 'package:iter/Utils/cepTable.dart';

import '../../tool/cepTable.dart' as tool;

/// As cidades de um `cities.csv` inventado: ids que o CEP Aberto não usa,
/// com os nomes escritos como ele escreve. "Fortaleza (Santana)" é o
/// distrito de outra cidade, de outro estado, e nunca é Fortaleza.
const _cities = '''
9001,Fortaleza,6
9002,Caucaia,6
9003,Catuana (Caucaia),6
9004,Maracanaú,6
9005,Fortaleza (Santana),4
9006,Eusébio,6
9007,Itaitinga,6
9008,Gereraú (Itaitinga),6
''';

/// Uma parte do download, com as seis colunas na ordem do CEP Aberto:
/// cep, logradouro, complemento, bairro, cidade_id, estado_id. Os CEPs são
/// todos inventados.
String _part(List<String> lines) => '${lines.join('\n')}\n';

/// O que sobra quando a tabela gerada perde o cabeçalho.
List<String> _rows(String tsv) =>
    tsv.split('\n').where((l) => l.isNotEmpty && !l.startsWith('#')).toList();

tool.CepTableBuild _build(
  List<String> lines, {
  String cities = _cities,
  Map<RegionCity, Set<String>> knownWithoutBairro = correiosNamesWithoutBairro,
}) => tool.buildTsv(
  citiesCsv: cities,
  parts: [_part(lines)],
  downloadedOn: '2000-01-01',
  knownWithoutBairro: knownWithoutBairro,
);

/// Uma linha de cada cidade, para os testes que olham outra coisa não
/// tropeçarem em "cidade sem linha".
const _oneOfEach = [
  '60999101,Rua Exemplo,,Rodolfo Teófilo,9001,6',
  '61699101,Rua Exemplo,,Toco,9002,6',
  '61939101,Rua Exemplo,,Centro,9004,6',
  '61889101,Rua Exemplo,,Gereraú,9007,6',
];

void main() {
  group('parseCsvLine', () {
    test('campos simples, e vazios no meio e no fim', () {
      expect(tool.parseCsvLine('a,b,c'), ['a', 'b', 'c']);
      expect(tool.parseCsvLine('a,,b,'), ['a', '', 'b', '']);
      expect(tool.parseCsvLine(''), ['']);
    });

    test('vírgula entre aspas é parte do campo', () {
      // O CEP Aberto escreve assim o logradouro com "s/n": sem as aspas, o
      // bairro e a cidade andariam uma coluna.
      expect(tool.parseCsvLine('60999101,"Rua Exemplo, s/n",,Centro,9001,6'), [
        '60999101',
        'Rua Exemplo, s/n',
        '',
        'Centro',
        '9001',
        '6',
      ]);
    });

    test('"" dentro das aspas é uma aspa', () {
      expect(tool.parseCsvLine('"Rua ""Exemplo""",x'), ['Rua "Exemplo"', 'x']);
      expect(tool.parseCsvLine('"",x'), ['', 'x']);
    });

    test('aspas desbalanceadas → null', () {
      expect(tool.parseCsvLine('60999101,"Rua Exemplo,,Centro'), isNull);
      expect(tool.parseCsvLine('"'), isNull);
    });

    test('aspa fora do lugar → null, pela RFC 4180', () {
      // Texto depois de fechar as aspas, ou aspa no meio de um campo sem
      // aspas: a linha não diz onde o campo termina.
      expect(tool.parseCsvLine('"Rua"x,Centro'), isNull);
      expect(tool.parseCsvLine('Rua "Exemplo",Centro'), isNull);
    });
  });

  group('tidy', () {
    test('tab, CR, LF e NBSP no meio do logradouro → um espaço só', () {
      // Um tab dentro do logradouro abriria uma coluna a mais no TSV.
      expect(
        tool.tidy('Rua\tdas\r\nFlores\u00a0 Novas'),
        'Rua das Flores Novas',
      );
    });

    test('as pontas saem', () {
      expect(tool.tidy('  Centro \u00a0'), 'Centro');
      expect(tool.tidy('\t'), '');
    });
  });

  group('buildTsv', () {
    test('a tabela de um CSV de sete linhas: ordenada, só a região, sem o '
        'complemento', () {
      final build = _build([
        '61939102,Avenida Exemplo,,Centro,9004,6',
        // Bairro vazio fica: ainda dá a rua.
        '60999102,"Rua Exemplo, s/n",,,9001,6',
        // Eusébio, fora das três faixas.
        '61780001,Rua Fora,,Centro,9006,6',
        // Distrito de Caucaia: a cidade é "… (Caucaia)" e o logradouro vem
        // vazio, que é o sinal de que o CEP cobre a localidade inteira.
        '61699100,,,Toco (Jurema),9003,6',
        // O complemento é descartado.
        '60999101,Rua Inventada,- até 99/100,Rodolfo Teófilo,9001,6',
        '60999103,Travessa Exemplo,,Bairro Inventado,9001,6',
        // O CEP geral de Itaitinga: sem bairro e sem logradouro.
        '61880000,,,,9007,6',
      ]);

      expect(build.exitCode, 0);
      expect(_rows(build.tsv), [
        '60999101\tFortaleza\tRodolfo Teófilo\tRua Inventada',
        '60999102\tFortaleza\t\tRua Exemplo, s/n',
        '60999103\tFortaleza\tBairro Inventado\tTravessa Exemplo',
        '61699100\tCaucaia\tToco (Jurema)\t',
        '61880000\tItaitinga\t\t',
        '61939102\tMaracanaú\tCentro\tAvenida Exemplo',
      ]);
      expect(build.tsv, isNot(contains('até')));
      expect(build.linesRead, 7);
      expect(build.rowsPerCity, {
        RegionCity.fortaleza: 3,
        RegionCity.caucaia: 1,
        RegionCity.maracanau: 1,
        RegionCity.itaitinga: 1,
      });
      expect(build.discarded, {tool.Discard.outOfRange: 1});
      expect(build.malformed, 0);

      // O app lê o que a ferramenta escreve, sem perder linha.
      final table = CepTable.parse(build.tsv);
      expect(table.malformedLines, 0);
      expect(table.length, 6);
      expect(table.header, contains('baixado em 2000-01-01'));
      expect(table['60999102']?.correiosBairro, isNull);
      expect(table['60999102']?.street, 'Rua Exemplo, s/n');
      expect(table['61699100']?.coversLocality, isTrue);
      expect(table['61699100']?.bairro, 'Toco');
      expect(table['61939102']?.bairro, 'Centro - Maracanaú');
    });

    test('UTF-8, LF e mesma entrada → mesmos bytes, em qualquer ordem', () {
      final lines = [..._oneOfEach, '60999102,Rua Exemplo,,Pici,9001,6'];
      final once = _build(lines).tsv;

      expect(_build(lines.reversed.toList()).tsv, once);
      expect(once, isNot(contains('\r')));
      expect(once, endsWith('\n'));
      expect(once, isNot(endsWith('\n\n')));
    });

    test('tidy em todo campo: um tab no logradouro não abre coluna', () {
      final build = _build([
        ..._oneOfEach,
        '60999102,"Rua\tdas\u00a0Flores ",, Pici ,9001,6',
      ]);

      expect(
        _rows(build.tsv),
        contains('60999102\tFortaleza\tPici\tRua das Flores'),
      );
      expect(CepTable.parse(build.tsv).malformedLines, 0);
    });

    test('cada descarte com o seu motivo; só "fora das faixas" não é '
        'malformado', () {
      final build = _build([
        ..._oneOfEach,
        '59999999,Rua Exemplo,,Centro,9001,6',
        '6099910,Rua Exemplo,,Centro,9001,6',
        '60999102,"Rua Exemplo,,Centro,9001,6',
        '60999103,Rua Exemplo,,Centro',
        // A cidade da linha não é a da faixa: Eusébio, e a Fortaleza de
        // outro estado.
        '60999104,Rua Exemplo,,Centro,9006,6',
        '60999105,Rua Exemplo,,Centro,9005,6',
        // Cidade que o cities.csv não tem.
        '60999106,Rua Exemplo,,Centro,9999,6',
        // Fica o primeiro.
        '60999101,Rua Outra,,Pici,9001,6',
      ]);

      expect(build.discarded, {
        tool.Discard.outOfRange: 1,
        tool.Discard.badCep: 1,
        tool.Discard.badCsv: 1,
        tool.Discard.fewFields: 1,
        tool.Discard.wrongCity: 3,
        tool.Discard.duplicate: 1,
      });
      expect(build.malformed, 7);
      expect(
        _rows(build.tsv),
        contains(startsWith('60999101\tFortaleza\tRodolfo')),
      );
      expect(_rows(build.tsv), hasLength(_oneOfEach.length));
    });

    test('mais de 0,5% malformado → 65', () {
      // 1 em 200 é exatamente 0,5%, e passa; 2 em 201 não.
      final good = [
        ..._oneOfEach,
        for (var i = 0; i < 199 - _oneOfEach.length; i++)
          '60${(990000 + i).toString()},Rua Exemplo,,Pici,9001,6',
      ];

      final atLimit = _build([...good, '6099910,Rua,,Centro,9001,6']);
      expect(atLimit.linesRead, 200);
      expect(atLimit.malformed, 1);
      expect(atLimit.exitCode, 0);

      final over = _build([
        ...good,
        '6099910,Rua,,Centro,9001,6',
        '6099911,Rua,,Centro,9001,6',
      ]);
      expect(over.exitCode, 65);
      expect(over.problems, hasLength(1));
      expect(over.report, contains('malformad'));
    });

    test('cidade sem linha → 65', () {
      final build = _build([
        for (final line in _oneOfEach)
          if (!line.endsWith(',9004,6')) line,
      ]);

      expect(build.rowsPerCity[RegionCity.maracanau], 0);
      expect(build.exitCode, 65);
      expect(build.problems.single, contains('Maracanaú'));
    });

    test('o cities.csv sem a cidade também é cidade sem linha → 65', () {
      final build = _build(
        _oneOfEach,
        cities: _cities.replaceFirst('9004,Maracanaú,6', '9004,Maracanau,6'),
      );

      expect(build.exitCode, 65);
      expect(build.discarded, {tool.Discard.wrongCity: 1});
    });

    test('acento combinante → 65, porque normalizeKey não o conhece', () {
      // "José" escrito como "Jose" + U+0301. O download de hoje vem todo
      // composto; um que viesse decomposto mudaria a forma do texto sem
      // aviso. normalizeKey só conhece o acento composto, e o combinante só
      // some porque não é letra: por acaso, não por regra.
      final build = _build([
        ..._oneOfEach,
        '60999102,Rua Exemplo,,Jose\u0301 Walter,9001,6',
      ]);

      expect(build.exitCode, 65);
      expect(build.problems.single, contains('combinante'));
      expect(build.problems.single, contains('60999102'));
    });

    group('o bloco do D5', () {
      test('o nome que a lista não casa, por cidade e por número de CEPs', () {
        final build = _build(
          [
            ..._oneOfEach,
            '60999102,Rua Exemplo,,Bairro Inventado,9001,6',
            '60999103,Rua Exemplo,,Bairro Inventado,9001,6',
            '60999104,Rua Exemplo,,Meirelles,9001,6',
            // Casa: exato, apelido, override, qualificador.
            '60999105,Rua Exemplo,,Dionisio Torres,9001,6',
            '60999106,Rua Exemplo,,Ellery,9001,6',
            '60999107,Rua Exemplo,,São João do Tauape,9001,6',
            '61699102,Rua Exemplo,,Toco (Jurema),9002,6',
            // Bairro vazio não é nome nenhum.
            '61699103,Rua Exemplo,,,9002,6',
            // "Toco" é de Caucaia: num CEP de Fortaleza, não casa.
            '60999108,Rua Exemplo,,Toco,9001,6',
            '61699104,Rua Exemplo,,Área Rural de Caucaia,9002,6',
          ],
          knownWithoutBairro: {for (final city in RegionCity.values) city: {}},
        );

        expect(build.unmatchedBairros, {
          RegionCity.fortaleza: {
            'Bairro Inventado': 2,
            'Meirelles': 1,
            'Toco': 1,
          },
          RegionCity.caucaia: {'Área Rural de Caucaia': 1},
        });
        // Nome sem bairro na lista não é dado suspeito: é a tarefa da lista.
        expect(build.exitCode, 0);

        final block = build.report.substring(build.report.indexOf('D5'));
        expect(block, contains('Fortaleza'));
        expect(block, contains('- Bairro Inventado: 2 CEPs'));
        expect(block, contains('- Meirelles: 1 CEP'));
        expect(block, contains('Caucaia'));
        expect(block, contains('- Área Rural de Caucaia: 1 CEP'));
        // O mais frequente primeiro.
        expect(
          block.indexOf('Bairro Inventado'),
          lessThan(block.indexOf('Meirelles')),
        );
      });

      test('o conhecido sem bairro sai do bloco, pelo nome exato', () {
        final build = _build(
          [..._oneOfEach, '61699102,Rua Exemplo,,Área Rural de Caucaia,9002,6'],
          knownWithoutBairro: {
            RegionCity.fortaleza: {'Área Rural de Caucaia'},
            RegionCity.caucaia: {'Área Rural de Caucaia'},
            RegionCity.maracanau: {},
          },
        );

        expect(build.unmatchedBairros, isEmpty);
      });

      test('sem nome novo, nenhum bloco', () {
        final build = _build(_oneOfEach);

        expect(build.unmatchedBairros, isEmpty);
        expect(build.report, isNot(contains('D5')));
      });
    });

    test('Itaitinga, pelo nome e pelo distrito "… (Itaitinga)"', () {
      final build = _build([
        ..._oneOfEach,
        // O CEP geral: sem bairro e sem logradouro, cobre a cidade.
        '61880000,,,,9007,6',
        '61889102,Rua Exemplo,,Jubuti,9007,6',
        '61889103,,,Gereraú,9008,6',
      ]);

      expect(build.exitCode, 0);
      expect(build.discarded, isEmpty);
      // A de _oneOfEach e as três daqui.
      expect(build.rowsPerCity[RegionCity.itaitinga], 4);
      // Jubuti é apelido, Gereraú é exato: nada para o bloco do D5.
      expect(build.unmatchedBairros, isEmpty);
      expect(
        _rows(build.tsv),
        containsAll([
          '61880000\tItaitinga\t\t',
          '61889102\tItaitinga\tJubuti\tRua Exemplo',
          '61889103\tItaitinga\tGereraú\t',
        ]),
      );

      final table = CepTable.parse(build.tsv);
      expect(table.malformedLines, 0);
      expect(table['61880000']?.coversLocality, isTrue);
      expect(table['61889102']?.bairro, 'Jabuti');
    });

    test('outra ordem de colunas, por CsvColumns', () {
      final build = tool.buildTsv(
        citiesCsv: _cities,
        parts: [
          _part([
            '9001,Rodolfo Teófilo,60999101,Rua Exemplo',
            '9002,Toco,61699101,Rua Exemplo',
            '9004,Centro,61939101,',
            '9007,Gereraú,61889101,',
          ]),
        ],
        downloadedOn: '2000-01-01',
        columns: const tool.CsvColumns(cep: 2, street: 3, bairro: 1, city: 0),
      );

      expect(build.exitCode, 0);
      expect(_rows(build.tsv), [
        '60999101\tFortaleza\tRodolfo Teófilo\tRua Exemplo',
        '61699101\tCaucaia\tToco\tRua Exemplo',
        '61889101\tItaitinga\tGereraú\t',
        '61939101\tMaracanaú\tCentro\t',
      ]);
    });

    test('as partes somam, na ordem dada', () {
      final build = tool.buildTsv(
        citiesCsv: _cities,
        parts: [
          _part([_oneOfEach[2], '60999102,Rua Primeira,,Pici,9001,6']),
          _part([_oneOfEach[0], _oneOfEach[1], '60999102,Rua,,Centro,9001,6']),
        ],
        downloadedOn: '2000-01-01',
      );

      expect(build.linesRead, 5);
      expect(_rows(build.tsv), hasLength(4));
      expect(
        _rows(build.tsv),
        contains('60999102\tFortaleza\tPici\tRua Primeira'),
      );
      expect(build.discarded, {tool.Discard.duplicate: 1});
    });
  });

  group('o cabeçalho ODbL', () {
    final header = _build(
      _oneOfEach,
    ).tsv.split('\n').takeWhile((l) => l.startsWith('#'));

    test('quatro linhas #: crédito e licença, derivado e data, faixas, '
        'colunas', () {
      expect(header, hasLength(4));
      final [credit, derived, ranges, columns] = header.toList();

      expect(credit, contains(cepAbertoNotice));
      expect(credit, contains(tool.odblUri));
      expect(derived, contains('também sob a ODbL'));
      expect(derived, contains('baixado em 2000-01-01'));
      expect(ranges, contains('60000000–61599999'));
      expect(columns, contains('CEP'));
      expect(columns, contains('logradouro'));
    });

    test('as faixas do cabeçalho são as de cityOfCep', () {
      // O texto é escrito à mão; a regra está em cityOfCep. Uma faixa que
      // mude lá sem mudar aqui deixaria o cabeçalho mentindo.
      for (final (city, first, last) in tool.cepRanges) {
        expect(cityOfCep('$first'), city, reason: '$first');
        expect(cityOfCep('$last'), city, reason: '$last');
        expect(cityOfCep('${first - 1}'), isNot(city), reason: '${first - 1}');
        expect(cityOfCep('${last + 1}'), isNot(city), reason: '${last + 1}');
        expect(header.elementAt(2), contains('${city.label} $first–$last'));
      }
      expect(tool.cepRanges.map((r) => r.$1), RegionCity.values);
    });

    test('o derivado nomeia as quatro cidades', () {
      expect(
        header.elementAt(1),
        contains('os CEPs de Fortaleza, Caucaia, Maracanaú e Itaitinga do '),
      );
    });
  });

  group('CsvColumns.parse', () {
    test('a ordem do CEP Aberto', () {
      final columns = tool.CsvColumns.parse(
        'cep=0,logradouro=1,bairro=3,cidade=4',
      );

      expect(columns, isNotNull);
      expect(
        [columns!.cep, columns.street, columns.bairro, columns.city],
        [0, 1, 3, 4],
      );
    });

    test('faltando coluna, repetida, desconhecida ou sem número → null', () {
      expect(tool.CsvColumns.parse('cep=0,logradouro=1,bairro=3'), isNull);
      expect(
        tool.CsvColumns.parse('cep=0,logradouro=0,bairro=3,cidade=4'),
        isNull,
      );
      expect(
        tool.CsvColumns.parse('cep=0,logradouro=1,bairro=3,cidade=4,uf=5'),
        isNull,
      );
      expect(
        tool.CsvColumns.parse('cep=a,logradouro=1,bairro=3,cidade=4'),
        isNull,
      );
      expect(
        tool.CsvColumns.parse('cep=-1,logradouro=1,bairro=3,cidade=4'),
        isNull,
      );
      expect(tool.CsvColumns.parse(''), isNull);
    });
  });

  group('parseArgs', () {
    test('o uso completo', () {
      final (:options, :error) = tool.parseArgs([
        '--cidades',
        'cities.csv',
        '--baixado-em',
        '2000-01-31',
        '--colunas',
        'cep=2,logradouro=3,bairro=1,cidade=0',
        '-o',
        'saida.tsv',
        'parte_1.csv',
        'parte_2.csv',
      ]);

      expect(error, isNull);
      expect(options!.cities, 'cities.csv');
      expect(options.downloadedOn, '2000-01-31');
      expect(options.columns.cep, 2);
      expect(options.output, 'saida.tsv');
      expect(options.parts, ['parte_1.csv', 'parte_2.csv']);
    });

    test('sem --colunas, a ordem do CEP Aberto; sem -o, o stdout', () {
      final (:options, :error) = tool.parseArgs([
        '--cidades',
        'cities.csv',
        '--baixado-em',
        '2000-01-31',
        'parte_1.csv',
      ]);

      expect(error, isNull);
      expect(options!.columns.bairro, tool.CsvColumns.cepAberto.bairro);
      expect(options.output, isNull);
    });

    test('uso errado → a frase que diz o quê, e nenhuma opção', () {
      for (final args in [
        <String>[],
        ['--baixado-em', '2000-01-31', 'parte_1.csv'],
        ['--cidades', 'cities.csv', 'parte_1.csv'],
        ['--cidades', 'cities.csv', '--baixado-em', '2000-02-30', 'p.csv'],
        ['--cidades', 'cities.csv', '--baixado-em', '31/01/2000', 'p.csv'],
        ['--cidades', 'cities.csv', '--baixado-em', '2000-01-31'],
        ['--cidades', 'c.csv', '--baixado-em', '2000-01-31', '--x', 'p.csv'],
        [
          '--cidades',
          'c.csv',
          '--baixado-em',
          '2000-01-31',
          '--colunas',
          'cep=0',
          'p.csv',
        ],
        ['--cidades', 'c.csv', '--baixado-em', '2000-01-31', 'p.csv', '-o'],
      ]) {
        final (:options, :error) = tool.parseArgs(args);
        expect(options, isNull, reason: '$args');
        expect(error, isNotEmpty, reason: '$args');
      }
    });
  });

  group('a ferramenta roda fora do Flutter', () {
    // `dart run` não está no `flutter test`: se um destes arquivos passar a
    // importar Flutter, a ferramenta para de compilar sem ninguém ver. Olha
    // as diretivas, e não o texto — o comentário de cepTable.dart cita
    // `package:flutter` justamente para dizer que não o importa.
    final directive = RegExp(
      r'''^\s*(?:import|export|part)\s+['"]([^'"]+)['"]''',
      multiLine: true,
    );
    List<String> importsOf(String path) => [
      for (final match in directive.allMatches(File(path).readAsStringSync()))
        match.group(1)!,
    ];

    const pure = {
      'package:iter/Utils/cepTable.dart',
      'package:iter/Utils/bairros.dart',
      'package:iter/Utils/text.dart',
    };

    test('cepTable.dart, bairros.dart e text.dart não importam '
        'package:flutter nem dart:ui, nem nada que importe', () {
      for (final uri in pure) {
        final path = uri.replaceFirst('package:iter/', 'lib/');
        for (final imported in importsOf(path)) {
          expect(imported, isNot(startsWith('package:flutter')), reason: path);
          expect(imported, isNot('dart:ui'), reason: path);
          // Fechado: só o SDK e os três. Um quarto arquivo do app poderia
          // trazer o Flutter de carona.
          expect(
            imported.startsWith('dart:') || pure.contains(imported),
            isTrue,
            reason: '$path importa $imported',
          );
        }
      }
    });

    test('a ferramenta só importa dart:io, dart:convert, cepTable.dart e '
        'bairros.dart', () {
      expect(importsOf('tool/cepTable.dart').toSet(), {
        'dart:io',
        'dart:convert',
        'package:iter/Utils/cepTable.dart',
        'package:iter/Utils/bairros.dart',
      });
    });

    test('e escreve por stdout/stderr, nunca por print', () {
      expect(
        File('tool/cepTable.dart').readAsStringSync(),
        isNot(contains(RegExp(r'(^|[^.\w])print\('))),
      );
    });
  });
}
