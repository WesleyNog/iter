import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/bairros.dart';
import 'package:iter/Utils/cepTable.dart';
import 'package:iter/services/cepTableAsset.dart' show cepTableAsset;

/// Uma linha do asset: CEP, cidade, bairro dos Correios e logradouro,
/// separados por tab. Os CEPs destes testes são todos inventados.
String _line(String cep, String city, String bairro, String street) =>
    [cep, city, bairro, street].join('\t');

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

  group('CepTable.parse', () {
    test('linhas # e vazias são puladas; as # formam o cabeçalho', () {
      final table = CepTable.parse(
        [
          '# Contém informações de um banco inventado',
          '# baixado em 2000-01-01',
          '',
          _line('60999101', 'Fortaleza', 'Rodolfo Teófilo', 'Rua Exemplo'),
          '   ',
          _line('60999102', 'Fortaleza', 'Dionisio Torres', 'Rua Inventada'),
          '',
        ].join('\n'),
      );

      expect(table.length, 2);
      expect(table.malformedLines, 0);
      expect(
        table.header,
        'Contém informações de um banco inventado\nbaixado em 2000-01-01',
      );
      expect(table.entries.map((e) => e.cep), ['60999101', '60999102']);
    });

    test('linha de 3 campos e CEP de 7 dígitos contam como malformadas', () {
      final table = CepTable.parse(
        [
          _line('60999101', 'Fortaleza', 'Rodolfo Teófilo', 'Rua Exemplo'),
          ['60999102', 'Fortaleza', 'Rodolfo Teófilo'].join('\t'),
          _line('6099910', 'Fortaleza', 'Rodolfo Teófilo', 'Rua Exemplo'),
        ].join('\n'),
      );

      expect(table.length, 1);
      expect(table.malformedLines, 2);
      expect(table['60999102'], isNull);
    });

    test('um tab a mais também é malformada', () {
      // Um tab dentro do logradouro abriria uma coluna a mais: o logradouro
      // sairia cortado, e o bairro de outra coluna.
      final table = CepTable.parse(
        _line('60999101', 'Fortaleza', 'Centro', 'Rua\tExemplo'),
      );

      expect(table.length, 0);
      expect(table.malformedLines, 1);
    });

    test('cidade fora da lista, ou que não é a da faixa do CEP, é '
        'malformada', () {
      // A cidade vem da faixa do CEP: uma linha que diz outra coisa é dado
      // que se contradiz, e o "Centro" dela iria para a cidade errada.
      final table = CepTable.parse(
        [
          _line('60999101', 'Recife', 'Centro', 'Rua Exemplo'),
          _line('60999102', 'Caucaia', 'Centro', 'Rua Exemplo'),
          _line('59999901', 'Fortaleza', 'Centro', 'Rua Exemplo'),
          _line('61699901', 'Caucaia', 'Centro', 'Rua Exemplo'),
        ].join('\n'),
      );

      expect(table.length, 1);
      expect(table.malformedLines, 3);
      expect(table['61699901']?.city, RegionCity.caucaia);
    });

    test('CEP duplicado: fica o primeiro, e o outro é malformado', () {
      final table = CepTable.parse(
        [
          _line('60999101', 'Fortaleza', 'Rodolfo Teófilo', 'Rua Primeira'),
          _line('60999101', 'Fortaleza', 'Pici', 'Rua Segunda'),
        ].join('\n'),
      );

      expect(table.length, 1);
      expect(table.malformedLines, 1);
      expect(table['60999101']?.correiosBairro, 'Rodolfo Teófilo');
      expect(table['60999101']?.street, 'Rua Primeira');
    });

    test('CRLF e espaço em volta dos campos não mudam a linha', () {
      final table = CepTable.parse(
        '# cabeçalho\r\n'
        '${_line('60999101', 'Fortaleza', ' Rodolfo Teófilo ', 'Rua Exemplo')}'
        '\r\n',
      );

      expect(table.malformedLines, 0);
      expect(table.header, 'cabeçalho');
      expect(table['60999101']?.correiosBairro, 'Rodolfo Teófilo');
      expect(table['60999101']?.street, 'Rua Exemplo');
    });

    test('bairro vazio → correiosBairro nulo, e bairro nulo', () {
      final entry = CepTable.parse(
        _line('60999101', 'Fortaleza', '', 'Rua Exemplo'),
      )['60999101'];

      expect(entry, isNotNull);
      expect(entry!.correiosBairro, isNull);
      expect(entry.bairro, isNull);
      expect(entry.street, 'Rua Exemplo');
      expect(entry.coversLocality, isFalse);
    });

    test('logradouro vazio → coversLocality', () {
      // Nos distritos de Caucaia, um CEP cobre o distrito inteiro: ruas
      // diferentes dividem o CEP, e o pacote vira parada própria.
      final entry = CepTable.parse(
        _line('61699101', 'Caucaia', 'Toco (Jurema)', ''),
      )['61699101'];

      expect(entry, isNotNull);
      expect(entry!.street, isNull);
      expect(entry.coversLocality, isTrue);
      expect(entry.bairro, 'Toco');
    });

    test('a linha guarda CEP, cidade, bairro dos Correios e logradouro', () {
      final entry = CepTable.parse(
        _line('61939101', 'Maracanaú', 'Centro', 'Avenida Exemplo'),
      )['61939101'];

      expect(entry, isNotNull);
      expect(entry!.cep, '61939101');
      expect(entry.city, RegionCity.maracanau);
      expect(entry.correiosBairro, 'Centro');
      expect(entry.street, 'Avenida Exemplo');
      expect(entry.bairro, 'Centro - Maracanaú');
    });

    test('o bairro é o da lista, derivado a cada leitura', () {
      final table = CepTable.parse(
        [
          _line('60999101', 'Fortaleza', 'Dionisio Torres', 'Rua Exemplo'),
          _line('60999102', 'Fortaleza', 'São João do Tauape', 'Rua Exemplo'),
          _line('60999103', 'Fortaleza', 'Meirelles', 'Rua Exemplo'),
        ].join('\n'),
      );

      expect(table['60999101']?.bairro, 'Dionísio Torres');
      expect(table['60999102']?.bairro, 'Tauape');
      expect(table['60999103']?.bairro, isNull);
      // O nome dos Correios fica como veio: é dele que o bairro sai.
      expect(table['60999103']?.correiosBairro, 'Meirelles');
    });

    test('[]: só um CEP de 8 dígitos que está na tabela', () {
      final table = CepTable.parse(
        _line('60999101', 'Fortaleza', 'Rodolfo Teófilo', 'Rua Exemplo'),
      );

      expect(table['60999101']?.cep, '60999101');
      expect(table['60999109'], isNull);
      expect(table['6099910'], isNull);
      expect(table['6099910I'], isNull);
      expect(table[''], isNull);
      expect(table[null], isNull);
    });

    test('texto vazio → tabela vazia, sem erro', () {
      final table = CepTable.parse('');

      expect(table.length, 0);
      expect(table.entries, isEmpty);
      expect(table.header, '');
      expect(table.malformedLines, 0);
    });
  });

  group('stripCorreiosQualifier', () {
    test('tira o parêntese final', () {
      expect(stripCorreiosQualifier('Toco (Jurema)'), 'Toco');
      expect(stripCorreiosQualifier('Toco(Jurema)  '), 'Toco');
    });

    test('só o final: o do meio fica, e só o último sai', () {
      expect(
        stripCorreiosQualifier('Parque (Norte) Sul'),
        'Parque (Norte) Sul',
      );
      expect(stripCorreiosQualifier('Parque (Norte) (Sul)'), 'Parque (Norte)');
    });

    test('sem parêntese, só o espaço em volta sai', () {
      expect(stripCorreiosQualifier(' Rodolfo Teófilo '), 'Rodolfo Teófilo');
      expect(stripCorreiosQualifier('Sapiranga-Coité'), 'Sapiranga-Coité');
    });
  });

  group('bairroFromCorreios', () {
    test('exato: "Rodolfo Teófilo"', () {
      expect(
        bairroFromCorreios(RegionCity.fortaleza, 'Rodolfo Teófilo'),
        'Rodolfo Teófilo',
      );
    });

    test('a grafia do CEP Aberto: "Dionisio Torres" → "Dionísio Torres"', () {
      expect(
        bairroFromCorreios(RegionCity.fortaleza, 'Dionisio Torres'),
        'Dionísio Torres',
      );
    });

    test('o qualificador sai: "Toco (Jurema)" em Caucaia → "Toco"', () {
      expect(bairroFromCorreios(RegionCity.caucaia, 'Toco (Jurema)'), 'Toco');
    });

    test('apelido: "Ellery" e "Sapiranga-Coité"', () {
      expect(bairroFromCorreios(RegionCity.fortaleza, 'Ellery'), 'Vila Ellery');
      expect(
        bairroFromCorreios(RegionCity.fortaleza, 'Sapiranga-Coité'),
        'Sapiranga',
      );
    });

    test('"Centro" nas três cidades', () {
      expect(bairroFromCorreios(RegionCity.fortaleza, 'Centro'), 'Centro');
      expect(
        bairroFromCorreios(RegionCity.caucaia, 'Centro'),
        'Centro - Caucaia',
      );
      expect(
        bairroFromCorreios(RegionCity.maracanau, 'Centro'),
        'Centro - Maracanaú',
      );
    });

    test('restrito à cidade: "Toco" em Fortaleza não casa', () {
      expect(bairroFromCorreios(RegionCity.fortaleza, 'Toco'), isNull);
      // Nem o apelido de Fortaleza vale em outra cidade.
      expect(bairroFromCorreios(RegionCity.caucaia, 'Ellery'), isNull);
    });

    test('"Meirelles" → null: o aproximado, nunca', () {
      // "Meireles" está a uma letra. Num texto limpo, o aproximado só
      // fabrica falso positivo.
      expect(bairroFromCorreios(RegionCity.fortaleza, 'Meirelles'), isNull);
    });

    test('"Área Rural de Caucaia" → null', () {
      expect(
        bairroFromCorreios(RegionCity.caucaia, 'Área Rural de Caucaia'),
        isNull,
      );
    });

    test('nome vazio, ou só o qualificador → null', () {
      expect(bairroFromCorreios(RegionCity.fortaleza, ''), isNull);
      expect(bairroFromCorreios(RegionCity.fortaleza, '(Centro)'), isNull);
    });

    test('"São João do Tauape" → "Tauape", pelo override', () {
      expect(
        bairroFromCorreios(RegionCity.fortaleza, 'São João do Tauape'),
        'Tauape',
      );
    });

    test('um override injetado vence o exato', () {
      const overrides = {
        RegionCity.fortaleza: {'Papicu': 'Aldeota'},
      };

      expect(
        bairroFromCorreios(
          RegionCity.fortaleza,
          'Papicu',
          overrides: overrides,
        ),
        'Aldeota',
      );
      expect(
        bairroFromCorreios(
          RegionCity.fortaleza,
          'PAPICU (Fortaleza)',
          overrides: overrides,
        ),
        'Aldeota',
      );
      // Sem ele, o exato.
      expect(bairroFromCorreios(RegionCity.fortaleza, 'Papicu'), 'Papicu');
      // E o override não sai da cidade dele.
      expect(
        bairroFromCorreios(RegionCity.caucaia, 'Papicu', overrides: overrides),
        isNull,
      );
    });
  });

  // A 21: o bloco do D5 do download de 2026-11-19, aprovado pelo Wesley nome
  // por nome. Cada nome está escrito como o CEP Aberto o escreve — sem o
  // acento de "Julio", com o "(Jurema)" —, e sai daqui como o nome da lista.
  group('o bloco do D5 de 2026-11-19', () {
    void expectEach(RegionCity city, Map<String, String> names) {
      for (final MapEntry(key: correios, value: bairro) in names.entries) {
        expect(
          bairroFromCorreios(city, correios),
          bairro,
          reason: '${city.label}: $correios',
        );
      }
    }

    test('Fortaleza: os bairros oficiais que faltavam', () {
      expectEach(RegionCity.fortaleza, {
        'Lagoa Redonda': 'Lagoa Redonda',
        'Álvaro Weyne': 'Álvaro Weyne',
        'Monte Castelo': 'Monte Castelo',
        'Aracapé': 'Aracapé',
        'Jóquei Clube': 'Jóquei Clube',
        'Novo Mondubim': 'Novo Mondubim',
        'Ancuri': 'Ancuri',
        'Alto da Balança': 'Alto da Balança',
        'Padre Andrade': 'Padre Andrade',
        'Parquelândia': 'Parquelândia',
        'Coaçu': 'Coaçu',
        'José Bonifácio': 'José Bonifácio',
        'Jardim Cearense': 'Jardim Cearense',
        'Parque Presidente Vargas': 'Parque Presidente Vargas',
        'Moura Brasil': 'Moura Brasil',
      });
    });

    test('Caucaia: os bairros e os distritos', () {
      expectEach(RegionCity.caucaia, {
        'Padre Julio Maria': 'Padre Júlio Maria',
        'São Miguel (Jurema)': 'São Miguel',
        'Tabapuá Brasília': 'Tabapuá Brasília',
        'Paumirim': 'Paumirim',
        'Padre Romualdo': 'Padre Romualdo',
        'Urucutuba (Jurema)': 'Urucutuba',
        'Junco': 'Junco',
        // Os distritos: a tabela os devolve, então entram como bairro.
        'Catuana': 'Catuana',
        'Bom Princípio': 'Bom Princípio',
        'Guararu': 'Guararu',
        'Mirambé': 'Mirambé',
        'Tucunduba': 'Tucunduba',
        'Sítios Novos': 'Sítios Novos',
      });
    });

    test('Maracanaú: os bairros que faltavam', () {
      expectEach(RegionCity.maracanau, {
        'Menino Jesus de Praga': 'Menino Jesus de Praga',
        'Santo Antônio': 'Santo Antônio',
      });
    });

    test('os nomes que a etiqueta imprime e a tabela não tem', () {
      // Entram pela etiqueta, mas são bairros da lista como qualquer outro:
      // um download novo que os traga casa exato.
      expectEach(RegionCity.caucaia, {
        'Carrapicho': 'Carrapicho',
        'Santa Edwiges': 'Santa Edwiges',
      });
      expectEach(RegionCity.maracanau, {
        'Santo Sátiro': 'Santo Sátiro',
        'Pajuçara Park': 'Pajuçara Park',
        'Parque Tropical': 'Parque Tropical',
        'Senador José Afonso Sancho': 'Senador José Afonso Sancho',
      });
    });

    test('os apelidos de grafia, cada um na cidade dele', () {
      expectEach(RegionCity.fortaleza, {
        'Boa Vista-Castelão': 'Boa Vista',
        'Manuel Sátiro': 'Manoel Sátiro',
        'Manoel Dias Branco': 'Manuel Dias Branco',
        'Guajiru': 'Guajeru',
        'Parque Genibaú': 'Genibaú',
        'Parque Santa Maria': 'Santa Maria',
      });
      expectEach(RegionCity.caucaia, {
        'Tabapuá Brasília II (Jurema)': 'Tabapuá Brasília',
        'Parque São Gerardo': 'São Gerardo - Caucaia',
      });
    });

    test('"Parque Santa Maria": Santa Maria em Fortaleza, o de lá em '
        'Maracanaú', () {
      // O apelido é de Fortaleza: em Maracanaú o nome é exato, e é o
      // Parque Santa Maria de lá.
      expect(
        bairroFromCorreios(RegionCity.fortaleza, 'Parque Santa Maria'),
        'Santa Maria',
      );
      expect(
        bairroFromCorreios(RegionCity.maracanau, 'Parque Santa Maria'),
        'Parque Santa Maria',
      );
    });
  });

  group('correiosNamesWithoutBairro', () {
    test('os três do D5, escritos como o CEP Aberto os escreve', () {
      // A ferramenta compara o nome como ele veio, sem normalizar: uma
      // grafia diferente aqui devolveria o nome ao bloco do D5.
      expect(
        correiosNamesWithoutBairro[RegionCity.caucaia],
        containsAll(['Granja Lisboa', 'Área Rural de Caucaia']),
      );
      expect(
        correiosNamesWithoutBairro[RegionCity.maracanau],
        contains('Área Rural de Maracanaú'),
      );
    });

    test('nenhum conhecido sem bairro casa por bairroFromCorreios', () {
      // Um nome que casa não é "sem bairro": estar nos dois lugares
      // esconderia, no bloco do D5, que a lista passou a tê-lo.
      for (final MapEntry(key: city, value: names)
          in correiosNamesWithoutBairro.entries) {
        for (final name in names) {
          expect(
            bairroFromCorreios(city, name),
            isNull,
            reason: '${city.label}: $name',
          );
        }
      }
    });

    test('Granja Lisboa com CEP de Caucaia nunca vira a de Fortaleza', () {
      // O ViaCEP diz Urucutuba para esses CEPs, e o nome colidiria com o
      // de Fortaleza.
      final entry = CepTable.parse(
        _line('61609101', 'Caucaia', 'Granja Lisboa', 'Rua Exemplo'),
      )['61609101'];

      expect(entry?.correiosBairro, 'Granja Lisboa');
      expect(entry?.bairro, isNull);
    });
  });

  // A 21b: Itaitinga, a quarta cidade. CEPs inventados, fora o CEP geral da
  // cidade, que é público.
  group('Itaitinga', () {
    test('cityOfCep: 61880000 a 61889999', () {
      expect(cityOfCep('61879999'), isNull);
      expect(cityOfCep('61880000'), RegionCity.itaitinga);
      expect(cityOfCep('61889999'), RegionCity.itaitinga);
      expect(cityOfCep('61890000'), isNull);
    });

    test('isDistrictCep: o CEP geral 61880000 cobre a cidade inteira', () {
      // Quase toda Itaitinga usa esse CEP: CEP + número juntaria a "Rua A,
      // 100" com a "Rua B, 100".
      expect(isDistrictCep('61880000'), isTrue);
      expect(isDistrictCep('61880001'), isFalse);
    });

    test('bairroFromCorreios: as grafias do CEP Aberto e o exato', () {
      expect(bairroFromCorreios(RegionCity.itaitinga, 'Jubuti'), 'Jabuti');
      expect(bairroFromCorreios(RegionCity.itaitinga, 'Gereraú'), 'Gereraú');
      expect(
        bairroFromCorreios(RegionCity.itaitinga, 'Parque Dom Pedro II'),
        'Parque Dom Pedro',
      );
      expect(bairroFromCorreios(RegionCity.itaitinga, 'Carapió'), 'Carapió');
      expect(
        bairroFromCorreios(RegionCity.itaitinga, 'Área Rural de Itaitinga'),
        isNull,
      );
      // O apelido não sai da cidade dele.
      expect(bairroFromCorreios(RegionCity.fortaleza, 'Jubuti'), isNull);
    });

    test('"Ancuri" e "Centro": o da cidade do CEP', () {
      expect(bairroFromCorreios(RegionCity.fortaleza, 'Ancuri'), 'Ancuri');
      expect(
        bairroFromCorreios(RegionCity.itaitinga, 'Ancuri'),
        'Ancuri - Itaitinga',
      );
      expect(
        bairroFromCorreios(RegionCity.itaitinga, 'Centro'),
        'Centro - Itaitinga',
      );
    });

    test('a linha do CEP geral: Itaitinga, sem bairro e sem logradouro', () {
      final table = CepTable.parse(
        [
          _line('61880000', 'Itaitinga', '', ''),
          _line('61889101', 'Itaitinga', 'Jubuti', 'Rua Exemplo'),
        ].join('\n'),
      );

      expect(table.malformedLines, 0);
      expect(table['61880000']?.city, RegionCity.itaitinga);
      expect(table['61880000']?.coversLocality, isTrue);
      expect(table['61880000']?.bairro, isNull);
      expect(table['61889101']?.bairro, 'Jabuti');
    });
  });

  test('cepAbertoNotice dá o crédito da ODbL', () {
    expect(cepAbertoNotice, contains('CEP Aberto'));
    expect(cepAbertoNotice, contains('cepaberto.com'));
    expect(cepAbertoNotice, contains('ODbL'));
  });

  // A 24: o asset de verdade, gerado por tool/cepTable.dart. Mexer na lista
  // de bairros, nos apelidos ou trocar o download aparece aqui, e não no
  // aparelho. Lido do disco, como o teste das bandeiras dos postos: o
  // carregador real faria Isolate.run, que este teste não precisa.
  group('o asset', () {
    final file = File(cepTableAsset);
    late final text = file.readAsStringSync();
    late final table = CepTable.parse(text);
    late final rows = [
      for (final line in text.split('\n'))
        if (line.isNotEmpty && !line.startsWith('#')) line.split('\t'),
    ];

    test('o arquivo existe', () {
      expect(file.existsSync(), isTrue, reason: cepTableAsset);
    });

    test('o cabeçalho dá o crédito, a licença e a data do download', () {
      // A ODbL pede o crédito e a licença junto do banco derivado; a data
      // diz de qual download o bairro de cada CEP saiu.
      expect(table.header, contains('CEP Aberto'));
      expect(table.header, contains('ODbL'));
      expect(
        table.header,
        contains('https://opendatacommons.org/licenses/odbl/1-0/'),
      );
      expect(table.header, matches(RegExp(r'baixado em \d{4}-\d{2}-\d{2}')));
    });

    test('nenhuma linha malformada, e mais de 15 mil CEPs', () {
      expect(table.malformedLines, 0);
      expect(table.length, greaterThan(15000));
      expect(table.length, rows.length);
    });

    test('os CEPs são estritamente crescentes', () {
      // A ferramenta ordena: um CEP fora de ordem quer dizer que o arquivo
      // não saiu dela, ou saiu e foi mexido à mão.
      final ceps = [for (final fields in rows) int.tryParse(fields.first)];
      expect(ceps, isNot(contains(null)));

      var outOfOrder = -1;
      for (var i = 1; i < ceps.length; i++) {
        if (ceps[i]! <= ceps[i - 1]!) {
          outOfOrder = i;
          break;
        }
      }
      expect(outOfOrder, -1, reason: 'a primeira linha de dado fora de ordem');
    });

    test('a cidade de cada linha é a da faixa do CEP', () {
      // Pela faixa, e não por uma lista de cidades escrita aqui: Itaitinga
      // entra como as outras três, e uma quinta cidade também entraria.
      final wrong = <String>[
        for (final fields in rows)
          if (fields.length != 4 || cityOfCep(fields[0])?.label != fields[1])
            fields.join(' | '),
      ];
      expect(wrong, isEmpty, reason: '${wrong.length} linha(s)');
      expect(
        table.entries.every((entry) => entry.city == cityOfCep(entry.cep)),
        isTrue,
      );
    });

    test('todo bairro dos Correios casa, ou é um conhecido sem bairro', () {
      // O bloco do D5 de novo, agora sobre o asset embarcado: a falha lista
      // todos os nomes, com quantos CEPs usam cada um, prontos para virar
      // linha da lista, apelido ou conhecido sem bairro.
      final unmatched = <String, int>{};
      for (final entry in table.entries) {
        final name = entry.correiosBairro;
        if (name == null || entry.bairro != null) continue;
        if (correiosNamesWithoutBairro[entry.city]?.contains(name) ?? false) {
          continue;
        }
        final key = '${entry.city.label}: $name';
        unmatched[key] = (unmatched[key] ?? 0) + 1;
      }

      final ranked = unmatched.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      expect(
        unmatched,
        isEmpty,
        reason: [
          '${unmatched.length} nome(s) sem bairro na lista:',
          for (final MapEntry(key: name, value: count) in ranked)
            '- $name: $count CEP(s)',
        ].join('\n'),
      );
    });

    test('o pubspec declara o arquivo, e não a pasta', () {
      // Declarado e ausente quebra o build; presente e não declarado, o
      // carregador devolve null em silêncio. O arquivo, e não a pasta, para
      // nada mais que caia em assets/data/ embarcar.
      final lines = [
        for (final line in File('pubspec.yaml').readAsLinesSync()) line.trim(),
      ];
      expect(lines, contains('- $cepTableAsset'));
      expect(lines, isNot(contains('- assets/data/')));
      expect(lines, isNot(contains('- assets/data')));
    });

    test('a cópia do site/ tem os mesmos bytes', () {
      // É a oferta da tabela derivada que a ODbL exige, servida pelo
      // Hosting: uma cópia diferente ofereceria outro banco.
      final asset = file.readAsBytesSync();
      final site = File('site/dados/ceps_rmf.tsv');
      expect(site.existsSync(), isTrue, reason: site.path);

      final offered = site.readAsBytesSync();
      expect(offered.length, asset.length);
      var firstDifference = -1;
      for (var i = 0; i < asset.length; i++) {
        if (offered[i] != asset[i]) {
          firstDifference = i;
          break;
        }
      }
      expect(firstDifference, -1, reason: 'primeiro byte diferente');
    });
  });
}
