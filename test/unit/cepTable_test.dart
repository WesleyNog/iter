import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/bairros.dart';
import 'package:iter/Utils/cepTable.dart';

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

  test('cepAbertoNotice dá o crédito da ODbL', () {
    expect(cepAbertoNotice, contains('CEP Aberto'));
    expect(cepAbertoNotice, contains('cepaberto.com'));
    expect(cepAbertoNotice, contains('ODbL'));
  });
}
