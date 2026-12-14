import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/bairros.dart';
import 'package:iter/Utils/text.dart';

/// As chaves que aparecem em mais de uma cidade.
Set<String> _sharedKeys() {
  final seen = <String>{};
  final shared = <String>{};
  for (final city in RegionCity.values) {
    for (final key in bairroKeysOf(city).keys) {
      if (!seen.add(key)) shared.add(key);
    }
  }
  return shared;
}

/// Nomes de fora de Fortaleza que já estavam na lista, sem sufixo, quando
/// outra cidade chegou com a mesma chave. Nada é renomeado — a rota gravada
/// mudaria de barra —, então quem chegou depois é que leva o sufixo
/// ("Boa Esperança - Itaitinga").
const _keptWithoutSuffix = {(RegionCity.maracanau, 'Boa Esperança')};

void main() {
  group('RegionCity', () {
    test('cada cidade tem o nome e a lista dela', () {
      expect(RegionCity.fortaleza.label, 'Fortaleza');
      expect(RegionCity.caucaia.label, 'Caucaia');
      expect(RegionCity.maracanau.label, 'Maracanaú');

      expect(RegionCity.fortaleza.bairros, contains('Rodolfo Teófilo'));
      expect(RegionCity.caucaia.bairros, contains('Centro - Caucaia'));
      expect(RegionCity.maracanau.bairros, contains('Centro - Maracanaú'));
    });
  });

  group('bairroKeysOf', () {
    test(
      'a chave é o nome sem o sufixo da cidade; o valor, o nome da lista',
      () {
        expect(bairroKeysOf(RegionCity.fortaleza)['centro'], 'Centro');
        expect(bairroKeysOf(RegionCity.caucaia)['centro'], 'Centro - Caucaia');
        expect(
          bairroKeysOf(RegionCity.maracanau)['boavista'],
          'Boa Vista - Maracanaú',
        );
        expect(
          bairroKeysOf(RegionCity.fortaleza)['dionisiotorres'],
          'Dionísio Torres',
        );
      },
    );

    test('só tem os nomes da própria cidade', () {
      expect(bairroKeysOf(RegionCity.fortaleza), isNot(contains('toco')));
      expect(bairroKeysOf(RegionCity.caucaia), contains('toco'));
      expect(bairroKeysOf(RegionCity.caucaia), isNot(contains('coco')));
    });

    test('fica em cache: a mesma instância a cada chamada', () {
      for (final city in RegionCity.values) {
        expect(identical(bairroKeysOf(city), bairroKeysOf(city)), isTrue);
      }
    });
  });

  // Invariantes da lista. Todas valem hoje; o que as quebrar é um nome que se
  // fundiu em silêncio, ou um apelido que nunca seria alcançado.
  group('invariantes', () {
    test(
      'bairrosDaRegiao tem todos os nomes de todas as cidades, sem fundir',
      () {
        // A soma é calculada, nunca escrita: acrescentar nomes (D5) não quebra
        // o teste, mas dois nomes iguais em cidades diferentes viram um só no
        // Set e somem de uma das barras.
        final total = RegionCity.values.fold<int>(
          0,
          (sum, city) => sum + city.bairros.length,
        );
        expect(bairrosDaRegiao.length, total);
      },
    );

    test('dentro de uma cidade, nenhum nome tem a chave de outro', () {
      for (final city in RegionCity.values) {
        expect(
          bairroKeysOf(city).length,
          city.bairros.length,
          reason: city.label,
        );
      }
    });

    test('chave em duas cidades leva o sufixo fora de Fortaleza', () {
      final shared = _sharedKeys();

      // Os de hoje. `containsAll`, e não igualdade: um nome novo do D5 pode
      // acrescentar um par, e o teste abaixo é que diz se ele veio certo.
      expect(
        shared,
        containsAll(['centro', 'boavista', 'siqueira', 'saogerardo']),
      );

      for (final key in shared) {
        for (final city in RegionCity.values) {
          final name = bairroKeysOf(city)[key];
          if (name == null) continue;

          if (city == RegionCity.fortaleza ||
              _keptWithoutSuffix.contains((city, name))) {
            expect(name, isNot(contains(' - ')), reason: key);
          } else {
            expect(name, endsWith(' - ${city.label}'), reason: key);
          }
        }
      }
    });

    test('todo alvo de apelido está na lista da cidade', () {
      for (final MapEntry(key: city, value: aliases)
          in correiosAliases.entries) {
        for (final target in aliases.values) {
          expect(
            city.bairros,
            contains(target),
            reason: '${city.label}: $target',
          );
        }
      }
    });

    test('todo alvo de override está na lista da cidade', () {
      for (final MapEntry(key: city, value: overrides)
          in correiosOverrides.entries) {
        for (final target in overrides.values) {
          expect(
            city.bairros,
            contains(target),
            reason: '${city.label}: $target',
          );
        }
      }
    });

    test('nenhum apelido é chave exata da mesma cidade', () {
      // O exato vem antes do apelido, então esse apelido nunca seria usado.
      for (final MapEntry(key: city, value: aliases)
          in correiosAliases.entries) {
        for (final correios in aliases.keys) {
          expect(
            bairroKeysOf(city),
            isNot(contains(normalizeKey(correios))),
            reason: '${city.label}: $correios',
          );
        }
      }
    });
  });

  group('correiosAliases', () {
    test('os dois da spec, em Fortaleza', () {
      // `containsPair`, e não igualdade: a 21 acrescenta apelidos.
      final fortaleza = correiosAliases[RegionCity.fortaleza];
      expect(fortaleza, containsPair('Ellery', 'Vila Ellery'));
      expect(fortaleza, containsPair('Sapiranga-Coité', 'Sapiranga'));
    });

    test('toda cidade tem a sua entrada, mesmo vazia', () {
      expect(correiosAliases.keys, unorderedEquals(RegionCity.values));
    });
  });

  group('correiosOverrides', () {
    test('São João do Tauape → Tauape, em Fortaleza', () {
      // O exato venceria um apelido: "São João do Tauape" está na lista.
      expect(
        correiosOverrides[RegionCity.fortaleza],
        containsPair('São João do Tauape', 'Tauape'),
      );
    });

    test('toda cidade tem a sua entrada, mesmo vazia', () {
      expect(correiosOverrides.keys, unorderedEquals(RegionCity.values));
    });
  });

  group('correiosNamesWithoutBairro', () {
    test('toda cidade tem a sua entrada, mesmo vazia', () {
      expect(
        correiosNamesWithoutBairro.keys,
        unorderedEquals(RegionCity.values),
      );
    });
  });

  // A 21b: Itaitinga, a quarta cidade.
  group('Itaitinga', () {
    test('a cidade tem o nome e a lista dela, e a lista está na região', () {
      expect(RegionCity.itaitinga.label, 'Itaitinga');
      expect(bairrosDaRegiao, containsAll(RegionCity.itaitinga.bairros));
    });

    test('a lista é a aprovada, nome por nome', () {
      // Nome novo na lista é barra nova nos gráficos: cada um entra de
      // propósito, e um a mais aqui é um nome que ninguém aprovou.
      expect(RegionCity.itaitinga.bairros, [
        'Ancuri - Itaitinga',
        'Angorá',
        'Antônio Miguel',
        'Barrocão',
        'Boa Esperança - Itaitinga',
        'Caracanga',
        'Carapió',
        'Centro - Itaitinga',
        'Gereraú',
        'Jabuti',
        'Jibóia',
        'Lagoa de Dentro',
        'Parque Dom Pedro',
        'Parque Genezaré',
        'Parque Santo Antônio',
        'Pedras - Itaitinga',
        'Ponta da Serra',
        'Riachão',
        'Vila Machado',
      ]);
    });

    test('nome que outra cidade já tem leva o sufixo de Itaitinga', () {
      for (final (key, name) in [
        ('ancuri', 'Ancuri - Itaitinga'),
        ('centro', 'Centro - Itaitinga'),
        ('boaesperanca', 'Boa Esperança - Itaitinga'),
        ('pedras', 'Pedras - Itaitinga'),
      ]) {
        expect(bairroKeysOf(RegionCity.itaitinga)[key], name, reason: key);
      }

      // E todo nome dela que colide com outra cidade, não só os quatro.
      final shared = _sharedKeys();
      for (final MapEntry(:key, value: name) in bairroKeysOf(
        RegionCity.itaitinga,
      ).entries) {
        expect(
          name,
          shared.contains(key)
              ? endsWith(' - Itaitinga')
              : isNot(contains(' - ')),
          reason: key,
        );
      }
    });

    test('nada de outra cidade é renomeado', () {
      expect(
        RegionCity.fortaleza.bairros,
        containsAll(['Ancuri', 'Centro', 'Pedras']),
      );
      expect(RegionCity.maracanau.bairros, contains('Boa Esperança'));
    });

    test('as grafias do CEP Aberto e o conhecido sem bairro', () {
      final aliases = correiosAliases[RegionCity.itaitinga];
      expect(aliases, containsPair('Jubuti', 'Jabuti'));
      expect(aliases, containsPair('Parque Dom Pedro II', 'Parque Dom Pedro'));
      expect(
        correiosNamesWithoutBairro[RegionCity.itaitinga],
        contains('Área Rural de Itaitinga'),
      );
    });
  });
}
