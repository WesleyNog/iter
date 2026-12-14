import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/packageLabel.dart';
import 'package:iter/Utils/packageSession.dart';
import 'package:iter/Utils/packageStyle.dart';

/// Contraste WCAG de [foreground] sobre [background], com a transparência do
/// primeiro já misturada no segundo — `computeLuminance` ignora o alfa, e o
/// preto a 87% contaria como preto puro.
double _contrast(Color foreground, Color background) {
  final front = Color.alphaBlend(foreground, background).computeLuminance();
  final back = background.computeLuminance();
  final light = front > back ? front : back;
  final dark = front > back ? back : front;
  return (light + 0.05) / (dark + 0.05);
}

const _id = '40000000001';

/// Uma leitura com a evidência pedida. Só nomes da lista e um envio
/// inventado: nenhum dado de etiqueta.
LabelRead _read({
  String? bairro,
  String? raw,
  String? otherCity,
  String? cepBairro,
  bool confirmed = false,
}) => LabelRead(
  shipmentId: _id,
  type: PackageType.residencial,
  bairro: bairro,
  rawBairro: raw ?? otherCity ?? bairro,
  otherCityBairro: otherCity,
  cepBairro: cepBairro,
  streetConfirmed: confirmed,
);

PackageEntry _entry({
  String? bairro,
  String? raw,
  String? otherCity,
  String? cepBairro,
  bool confirmed = false,
}) => PackageEntry.fromRead(
  _read(
    bairro: bairro,
    raw: raw,
    otherCity: otherCity,
    cepBairro: cepBairro,
    confirmed: confirmed,
  ),
);

/// O bairro que o entregador escolheu, por cima do lido.
PackageEntry _manual() {
  final session = PackageSession()..add(_read(bairro: 'Papicu'));
  expect(session.setBairro(_id, 'Pici'), isTrue);
  return session[_id]!;
}

void main() {
  group('counterEmphasis', () {
    test('o zero não acende, em nenhum tipo', () {
      // O "A 0" em vermelho cheio, visto no iPhone no checkpoint C.
      for (final type in PackageType.values) {
        expect(counterEmphasis(type, 0), ChipEmphasis.normal, reason: '$type');
      }
    });

    test('a partir de 1, o destaque é o do tipo', () {
      for (final type in PackageType.values) {
        for (final count in [1, 2, 100]) {
          expect(
            counterEmphasis(type, count),
            emphasisOf(type),
            reason: '$type $count',
          );
        }
      }
    });
  });

  group('chipColors', () {
    // O painel preto saiu com a tarefa 13, e com ele o `ReaderSurface.dark`:
    // o chip só existe no painel, que agora é vidro.

    test('em glass, o forte é cheio, o alerta só tem véu e o normal não tem '
        'cor', () {
      final forte = chipColors(
        ChipEmphasis.forte,
        surface: ReaderSurface.glass,
      );
      final alerta = chipColors(
        ChipEmphasis.alerta,
        surface: ReaderSurface.glass,
      );
      final normal = chipColors(
        ChipEmphasis.normal,
        surface: ReaderSurface.glass,
      );

      expect(forte.fill.a, 1);
      expect(alerta.fill.a, inExclusiveRange(0, 0.5));
      expect(alerta.border.a, 1);
      expect(normal.fill.a, 0);
    });

    test('em glass, nenhum texto some no vidro claro', () {
      // O defeito que pede o conjunto novo: o âmbar e o R branco de hoje, sobre
      // branco. O piso é o do texto comum; quem julga a leitura é o aparelho.
      for (final emphasis in ChipEmphasis.values) {
        final colors = chipColors(emphasis, surface: ReaderSurface.glass);
        final behind = Color.alphaBlend(colors.fill, Colors.white);
        expect(
          _contrast(colors.text, behind),
          greaterThanOrEqualTo(4.5),
          reason: emphasis.name,
        );
      }
    });
  });

  test('o texto do painel se lê no vidro claro', () {
    // O total e as paradas eram brancos sobre o painel preto; sobre o vidro,
    // somem. O piso é o do texto comum, contra o branco do vidro.
    for (final (name, color) in [
      ('ink', ReaderTone.ink),
      ('inkSoft', ReaderTone.inkSoft),
    ]) {
      expect(
        _contrast(color, Colors.white),
        greaterThanOrEqualTo(4.5),
        reason: name,
      );
    }
  });

  group('badgeColors', () {
    const types = [...PackageType.values, null];

    test('é um quadrado cheio, um para cada letra e para o "?"', () {
      final fills = {for (final type in types) badgeColors(type).fill};

      expect(fills, hasLength(types.length));
      for (final fill in fills) {
        expect(fill.a, 1);
      }
    });

    test('a letra se lê sobre o quadrado, qualquer que seja o fundo', () {
      for (final type in types) {
        final colors = badgeColors(type);
        expect(
          _contrast(colors.text, colors.fill),
          greaterThanOrEqualTo(4.5),
          reason: '$type',
        );
      }
    });

    test('segue a ênfase do chip: o A é o mesmo laranja cheio', () {
      expect(
        badgeColors(PackageType.agencia).fill,
        chipColors(ChipEmphasis.forte, surface: ReaderSurface.glass).fill,
      );
    });
  });

  test('a câmera, a lista e a revisão guardam as cores de hoje', () {
    // As tarefas seguintes trocam a cor escrita no widget por estas; iguais,
    // a troca não muda nada na tela.
    expect(ReaderTone.background, Colors.black);
    expect(ReaderTone.frost, Colors.black.withValues(alpha: 0.45));
    expect(ReaderTone.windowBorder, Colors.white.withValues(alpha: 0.85));
    expect(ReaderTone.ok, Colors.green.shade600);
    expect(ReaderTone.notCounted, Colors.red.shade600);
    expect(ReaderTone.onFilled, Colors.white);
    expect(ReaderTone.remove, Colors.red.shade600);
    expect(ReaderTone.toCheckVeil, Colors.amber.withValues(alpha: 0.15));
    expect(ReaderTone.debugOcr, Colors.yellowAccent);
    expect(ReaderTone.debugQr, Colors.greenAccent);
    expect(ReaderTone.debugLinear, Colors.pinkAccent);
  });

  group('bairroSourceLine', () {
    final cases = <String, (PackageEntry Function(), String, bool)>{
      'lido na etiqueta': (
        () => _entry(bairro: 'Papicu'),
        'lido na etiqueta',
        false,
      ),
      'etiqueta e CEP iguais': (
        () => _entry(bairro: 'Papicu', cepBairro: 'Papicu'),
        'etiqueta e CEP · confirmado',
        false,
      ),
      'pelo CEP, com a rua': (
        () => _entry(cepBairro: 'Pici', confirmed: true),
        'pelo CEP · confirmado pela rua',
        false,
      ),
      'pelo CEP, sem a rua': (
        () => _entry(cepBairro: 'Pici'),
        'pelo CEP · sem confirmação',
        true,
      ),
      'etiqueta e CEP diferentes': (
        () => _entry(bairro: 'Papicu', cepBairro: 'Pici'),
        'etiqueta e CEP discordam',
        true,
      ),
      'escolhido à mão': (_manual, 'escolhido por você', false),
      'lido fora da lista': (
        () => _entry(raw: 'Água Fria'),
        'lido "Água Fria", fora da lista',
        true,
      ),
      'lido de outra cidade': (
        () => _entry(otherCity: 'Cocó'),
        'lido "Cocó", de outra cidade',
        true,
      ),
      'nada lido': (() => _entry(), 'endereço ilegível', true),
    };

    for (final MapEntry(key: name, value: (build, text, warn))
        in cases.entries) {
      test(name, () {
        expect(bairroSourceLine(build()), (text: text, warn: warn));
      });
    }

    test('uma frase por caso, nenhuma repetida', () {
      final texts = {for (final (_, text, _) in cases.values) text};
      expect(texts, hasLength(cases.length));
    });

    test('o alerta é o mesmo "A conferir" da sessão', () {
      // Duas regras para a mesma marca divergem no primeiro ajuste: a linha
      // avisa exatamente quando o bairro tem razão para conferir.
      for (final MapEntry(key: name, value: (build, _, _)) in cases.entries) {
        final entry = build();
        expect(
          bairroSourceLine(entry).warn,
          entry.checkReasons.any((reason) => reason != CheckReason.semLetra),
          reason: name,
        );
      }
    });
  });

  // docs/specs/leitor-de-pacotes-2.md, tarefa 7c: o conflito diz de onde
  // veio cada lado.
  group('bairroSourceLine — o tipo do conflito', () {
    /// O pacote depois de [reads], todas do mesmo envio.
    PackageEntry after(List<LabelRead> reads) {
      final session = PackageSession();
      for (final read in reads) {
        session.add(read);
      }
      return session[_id]!;
    }

    final cases = <ConflictKind, (PackageEntry Function(), String)>{
      ConflictKind.labels: (
        () => after([_read(bairro: 'Papicu'), _read(bairro: 'Aldeota')]),
        'dois bairros lidos na etiqueta',
      ),
      ConflictKind.labelAndCep: (
        () => _entry(bairro: 'Papicu', cepBairro: 'Pici'),
        'etiqueta e CEP discordam',
      ),
      ConflictKind.ceps: (
        () => after([_read(cepBairro: 'Pici'), _read(cepBairro: 'Aldeota')]),
        'dois CEPs lidos',
      ),
    };

    test('todo tipo tem o seu caso', () {
      expect(cases.keys, unorderedEquals(ConflictKind.values));
    });

    for (final MapEntry(key: kind, value: (build, text)) in cases.entries) {
      test('${kind.name}: "$text", com alerta', () {
        final entry = build();

        expect(entry.conflictKind, kind);
        expect(bairroSourceLine(entry), (text: text, warn: true));
        expect(entry.checkReasons, [CheckReason.conflito]);
      });
    }

    test('uma frase por tipo, nenhuma igual à de outra origem', () {
      final conflicts = {
        for (final (build, _) in cases.values) bairroSourceLine(build()).text,
      };
      final others = {
        for (final entry in [
          _entry(bairro: 'Papicu'),
          _entry(bairro: 'Papicu', cepBairro: 'Papicu'),
          _entry(cepBairro: 'Pici', confirmed: true),
          _entry(cepBairro: 'Pici'),
          _manual(),
          _entry(raw: 'Água Fria'),
          _entry(otherCity: 'Cocó'),
          _entry(),
        ])
          bairroSourceLine(entry).text,
      };

      expect(conflicts, hasLength(ConflictKind.values.length));
      expect(conflicts.intersection(others), isEmpty);
    });
  });

  group('candidateOriginLabel', () {
    test('uma frase por origem', () {
      expect(candidateOriginLabel(CandidateOrigin.label), 'na etiqueta');
      expect(candidateOriginLabel(CandidateOrigin.cep), 'pelo CEP');
      expect(
        candidateOriginLabel(CandidateOrigin.otherFrame),
        'lido em outro quadro',
      );
    });

    test('cada candidato de um conflito com a sua origem', () {
      final session = PackageSession()
        ..add(_read(bairro: 'Papicu'))
        ..add(_read(cepBairro: 'Pici'));

      expect(
        [
          for (final (:bairro, :origin) in session[_id]!.conflictCandidates)
            '$bairro · ${candidateOriginLabel(origin)}',
        ],
        ['Papicu · na etiqueta', 'Pici · pelo CEP'],
      );
    });
  });

  group('checkReasonLabel', () {
    test('uma frase por razão, no singular e no plural', () {
      expect(
        checkReasonLabel(CheckReason.semBairro, 1),
        '1 pacote sem bairro reconhecido',
      );
      expect(
        checkReasonLabel(CheckReason.semBairro, 3),
        '3 pacotes sem bairro reconhecido',
      );
      expect(
        checkReasonLabel(CheckReason.conflito, 1),
        '1 pacote com bairro em conflito',
      );
      expect(
        checkReasonLabel(CheckReason.conflito, 3),
        '3 pacotes com bairro em conflito',
      );
      expect(
        checkReasonLabel(CheckReason.cepSemConfirmacao, 1),
        '1 pacote pelo CEP, sem confirmação',
      );
      expect(
        checkReasonLabel(CheckReason.cepSemConfirmacao, 3),
        '3 pacotes pelo CEP, sem confirmação',
      );
      expect(
        checkReasonLabel(CheckReason.cidadeNaoBate, 1),
        '1 pacote com bairro de outra cidade',
      );
      expect(
        checkReasonLabel(CheckReason.cidadeNaoBate, 3),
        '3 pacotes com bairro de outra cidade',
      );
      expect(checkReasonLabel(CheckReason.semLetra, 1), '1 pacote sem letra');
      expect(checkReasonLabel(CheckReason.semLetra, 3), '3 pacotes sem letra');
    });

    test('nenhuma razão repete a frase de outra', () {
      final texts = {
        for (final reason in CheckReason.values) checkReasonLabel(reason, 2),
      };
      expect(texts, hasLength(CheckReason.values.length));
    });
  });

  group('shipmentTail', () {
    test('os cinco últimos dígitos, impressos embaixo do código', () {
      expect(shipmentTail(_id), '…00001');
    });

    test('um número curto vai inteiro', () {
      expect(shipmentTail('12345'), '…12345');
      expect(shipmentTail('123'), '…123');
    });
  });
}
