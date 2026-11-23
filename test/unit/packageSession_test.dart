import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/packageLabel.dart';
import 'package:iter/Utils/packageSession.dart';

LabelRead _read(
  String id, {
  PackageType? type = PackageType.residencial,
  String? bairro = 'Papicu',
  String? raw,
  String? stop,
}) => LabelRead(
  shipmentId: id,
  type: type,
  bairro: bairro,
  rawBairro: raw ?? bairro,
  stopKey: stop ?? 'cep-$id',
);

/// Uma leitura com os dois lados da evidência — o nome lido na etiqueta e o
/// bairro que a tabela de CEPs daria. Só nomes da lista e valores inventados:
/// nenhum CEP, rua ou envio de etiqueta.
LabelRead _evidence(
  String id, {
  PackageType? type = PackageType.residencial,
  String? bairro,
  String? raw,
  String? otherCity,
  String? cepBairro,
  bool confirmed = false,
  String? cep,
  String? number,
  String? street,
}) => LabelRead(
  shipmentId: id,
  type: type,
  bairro: bairro,
  rawBairro: raw ?? otherCity ?? bairro,
  otherCityBairro: otherCity,
  cep: cep,
  houseNumber: number,
  stopKey: cep == null || number == null ? null : '$cep $number',
  cepBairro: cepBairro,
  street: street,
  streetConfirmed: confirmed,
);

void main() {
  group('contar', () {
    test('a mesma etiqueta lida dez vezes conta uma', () {
      final session = PackageSession();

      final outcomes = [for (var i = 0; i < 10; i++) session.add(_read('1'))];

      expect(session.total, 1);
      expect(outcomes.first, ReadOutcome.added);
      expect(outcomes.skip(1), everyElement(ReadOutcome.repeated));
    });

    test('total e por tipo', () {
      final session = PackageSession()
        ..add(_read('1'))
        ..add(_read('2'))
        ..add(_read('3', type: PackageType.comercial))
        ..add(_read('4', type: PackageType.agencia));

      expect(session.total, 4);
      expect(session.count(PackageType.residencial), 2);
      expect(session.count(PackageType.comercial), 1);
      expect(session.count(PackageType.agencia), 1);
      expect(session.untyped, 0);
    });

    test('sem letra conta no total e em nenhum tipo', () {
      final session = PackageSession()
        ..add(_read('1'))
        ..add(_read('2', type: null));

      expect(session.total, 2);
      expect(session.untyped, 1);
      expect(PackageType.values.map(session.count).reduce((a, b) => a + b), 1);
    });
  });

  group('releitura do mesmo pacote', () {
    test('traz a letra que faltava sem contar de novo', () {
      final session = PackageSession()..add(_read('1', type: null));

      final outcome = session.add(_read('1'));

      expect(outcome, ReadOutcome.completed);
      expect(session.total, 1);
      expect(session['1']!.type, PackageType.residencial);
    });

    test('nunca troca o que já foi lido', () {
      final session = PackageSession()
        ..add(_read('1', type: PackageType.agencia));

      final outcome = session.add(_read('1', type: PackageType.residencial));

      expect(outcome, ReadOutcome.repeated);
      expect(session['1']!.type, PackageType.agencia);
    });

    test('nunca desfaz a escolha do entregador', () {
      final session = PackageSession()..add(_read('1', type: null));
      session.setType('1', PackageType.agencia);

      // O "R" finalmente aparece na câmera, depois do toque em "A".
      session.add(_read('1'));

      expect(session['1']!.type, PackageType.agencia);
    });

    test('bairro e texto lido vêm da mesma leitura', () {
      final session = PackageSession()
        ..add(_read('1', bairro: null, raw: 'Papicuu'));

      session.add(_read('1', bairro: 'Papicu', raw: 'Papicu'));

      expect(session['1']!.bairro, 'Papicu');
      expect(session['1']!.rawBairro, 'Papicu');
    });
  });

  group('outra olhada no pacote já lido', () {
    final t0 = DateTime(2026, 11, 19, 10);
    PackageEntry entryOf(LabelRead read) =>
        (PackageSession()..add(read))[read.shipmentId]!;

    test('completo não pede outra olhada, nem muito depois', () {
      final budget = LookBudget()..spend('1', t0);
      final entry = entryOf(_read('1'));

      expect(budget.allows(entry, t0, presented: true), isFalse);
      expect(
        budget.allows(
          entry,
          t0.add(const Duration(minutes: 5)),
          presented: true,
        ),
        isFalse,
      );
    });

    test('logo depois da leitura: até três olhadas seguidas em 1,5 s', () {
      final budget = LookBudget();
      final entry = entryOf(_read('1', type: null));

      budget.spend('1', t0);
      expect(
        budget.allows(
          entry,
          t0.add(const Duration(milliseconds: 300)),
          presented: true,
        ),
        isTrue,
      );
      budget.spend('1', t0.add(const Duration(milliseconds: 300)));
      expect(
        budget.allows(
          entry,
          t0.add(const Duration(milliseconds: 600)),
          presented: true,
        ),
        isTrue,
      );
      budget.spend('1', t0.add(const Duration(milliseconds: 600)));
      // A terceira olhada gastou a rajada: a próxima espera o intervalo.
      expect(
        budget.allows(
          entry,
          t0.add(const Duration(milliseconds: 900)),
          presented: true,
        ),
        isFalse,
      );
    });

    test('faltando algo, o pacote mostrado de novo ganha outra olhada', () {
      // O caso do Wesley: leu num ângulo ruim, ajustou a etiqueta e mostrou
      // de novo. Antes, passada a rajada, era "Já lido" para sempre.
      final budget = LookBudget();
      final entry = entryOf(_read('1', bairro: null, raw: null));
      for (var i = 0; i < 3; i++) {
        budget.spend('1', t0.add(Duration(milliseconds: 300 * i)));
      }

      // A última olhada da rajada foi em 600 ms: até 1,6 s, espera.
      expect(
        budget.allows(
          entry,
          t0.add(const Duration(milliseconds: 1200)),
          presented: true,
        ),
        isFalse,
      );
      expect(
        budget.allows(
          entry,
          t0.add(const Duration(milliseconds: 1600)),
          presented: true,
        ),
        isTrue,
      );
      expect(
        budget.allows(
          entry,
          t0.add(const Duration(minutes: 10)),
          presented: true,
        ),
        isTrue,
      );
    });

    test(
      'ilegível na frente da câmera custa no máximo uma olhada por segundo',
      () {
        final budget = LookBudget();
        final entry = entryOf(_read('1', type: null));
        for (var i = 0; i < 3; i++) {
          budget.spend('1', t0.add(Duration(milliseconds: 300 * i)));
        }

        var now = t0.add(const Duration(seconds: 2));
        var looks = 0;
        for (var ms = 0; ms < 10000; ms += 100) {
          final at = now.add(Duration(milliseconds: ms));
          if (budget.allows(entry, at, presented: true)) {
            budget.spend('1', at);
            looks++;
          }
        }

        expect(looks, lessThanOrEqualTo(10));
        expect(looks, greaterThanOrEqualTo(9));
      },
    );

    test('conflito não pede outra olhada: nenhuma leitura o desfaz', () {
      final session = PackageSession()
        ..add(_evidence('1', bairro: 'Papicu', raw: 'Papicu'))
        ..add(_evidence('1', bairro: 'Aldeota', raw: 'Aldeota'));
      final budget = LookBudget()..spend('1', t0);

      expect(session['1']!.bairroSource, BairroSource.conflict);
      expect(
        budget.allows(
          session['1']!,
          t0.add(const Duration(minutes: 1)),
          presented: true,
        ),
        isFalse,
      );
    });

    test('a escolha do entregador fecha a olhada', () {
      final session = PackageSession()..add(_read('1', type: null));
      session.setType('1', PackageType.agencia);
      final budget = LookBudget()..spend('1', t0);

      expect(
        budget.allows(
          session['1']!,
          t0.add(const Duration(minutes: 1)),
          presented: true,
        ),
        isFalse,
      );
    });

    test(
      'pacote que voltou da lista, sem olhada registrada, pode ser olhado',
      () {
        // O "Desfazer" devolve o pacote, mas [LookBudget.forget] já apagou o
        // que ele gastou: sem registro, faltando algo, vale uma olhada.
        final budget = LookBudget()
          ..spend('1', t0)
          ..forget('1');
        final entry = entryOf(_read('1', type: null));

        expect(budget.allows(entry, t0, presented: true), isTrue);
      },
    );

    test('passada a rajada, a vizinha fora da mira nunca é relida', () {
      // No CD os pacotes ficam empilhados: o QR da vizinha incompleta
      // decodifica no canto do quadro. Relida, ela levaria o endereço da
      // etiqueta que está na mão.
      final budget = LookBudget();
      final entry = entryOf(_read('1', bairro: null, raw: null));
      budget.spend('1', t0);
      final later = t0.add(const Duration(seconds: 5));

      expect(budget.allows(entry, later, presented: false), isFalse);
      expect(budget.allows(entry, later, presented: true), isTrue);
    });

    test(
      'na rajada, o pacote do cartão é olhado mesmo fora da mira; outro não',
      () {
        final budget = LookBudget()..spend('1', t0);
        final entry = entryOf(_read('1', type: null));
        final soon = t0.add(const Duration(milliseconds: 300));

        expect(
          budget.allows(entry, soon, presented: false, cardPackage: true),
          isTrue,
        );
        // O pacote recém-posto na pilha, com outro já no cartão: a rajada
        // existe porque ele ainda estaria na mão, e ele não está.
        expect(budget.allows(entry, soon, presented: false), isFalse);
      },
    );

    test('voltou da lista e está fora da mira: não é olhado', () {
      final budget = LookBudget();
      final entry = entryOf(_read('1', type: null));

      expect(budget.allows(entry, t0, presented: false), isFalse);
    });

    test(
      'CEPs de duas cidades: o bairro não pede outra olhada, a letra sim',
      () {
        // Nenhuma leitura desfaz as duas cidades (7d): reler pelo bairro seria
        // OCR a cada segundo por nada.
        final session = PackageSession()
          ..add(_evidence('1', cep: '61609001'))
          ..add(_evidence('1', cep: '60999001'));
        expect(session['1']!.bairro, isNull);
        expect(session['1']!.wantsAnotherLook, isFalse);

        final noLetter = PackageSession()
          ..add(_evidence('2', type: null, cep: '61609001'))
          ..add(_evidence('2', type: null, cep: '60999001'));
        expect(noLetter['2']!.wantsAnotherLook, isTrue);
      },
    );
  });

  group('qual etiqueta da captura ler', () {
    final t0 = DateTime(2026, 11, 19, 10);
    // A mira, em coordenadas do quadro, e QRs dentro e fora dela.
    const window = Rect.fromLTWH(200, 400, 600, 1000);
    const inside = [
      Offset(300, 600),
      Offset(500, 600),
      Offset(500, 800),
      Offset(300, 800),
    ];
    const outside = [
      Offset(850, 100),
      Offset(1000, 100),
      Offset(1000, 250),
      Offset(850, 250),
    ];
    const inside2 = [
      Offset(300, 1000),
      Offset(500, 1000),
      Offset(500, 1200),
      Offset(300, 1200),
    ];
    LabelIdentity qr(String id, List<Offset> corners) =>
        LabelIdentity(shipmentId: id, qrCorners: corners, fromQr: true);

    test('pacote novo vem antes de qualquer releitura', () {
      final session = PackageSession()..add(_read('1', type: null));
      final budget = LookBudget()..spend('1', t0);

      final pick = pickLabel(
        [qr('1', inside), qr('2', outside)],
        session: session,
        removed: const {},
        budget: budget,
        window: window,
        now: t0.add(const Duration(milliseconds: 300)),
      );

      expect(pick.read?.shipmentId, '2');
    });

    test('a vizinha incompleta fora da mira vira "Já lido", não releitura', () {
      final session = PackageSession()
        ..add(_read('1', bairro: null, raw: null));
      final budget = LookBudget()..spend('1', t0);

      final pick = pickLabel(
        [qr('1', outside)],
        session: session,
        removed: const {},
        budget: budget,
        window: window,
        now: t0.add(const Duration(seconds: 5)),
      );

      expect(pick.read, isNull);
      expect(pick.repeated, '1');
    });

    test('a etiqueta apresentada, sozinha na mira, é relida', () {
      // '2' também está incompleta, e vem antes na captura: só a da mira
      // passa.
      final session = PackageSession()
        ..add(_read('1', bairro: null, raw: null));
      final budget = LookBudget()..spend('1', t0);

      final pick = pickLabel(
        [qr('2', outside), qr('1', inside)],
        session: session..add(_read('2', type: null)),
        removed: const {},
        budget: budget..spend('2', t0),
        window: window,
        now: t0.add(const Duration(seconds: 5)),
      );

      expect(pick.read?.shipmentId, '1');
      expect(pick.presented, isTrue);
    });

    test('duas etiquetas na mira: nenhuma é relida', () {
      final session = PackageSession()
        ..add(_read('1', type: null))
        ..add(_read('2', type: null));
      final budget = LookBudget()
        ..spend('1', t0)
        ..spend('2', t0);

      final pick = pickLabel(
        [qr('1', inside), qr('2', inside2)],
        session: session,
        removed: const {},
        budget: budget,
        window: window,
        now: t0.add(const Duration(seconds: 5)),
      );

      expect(pick.read, isNull);
    });

    test('na rajada, o pacote do cartão é relido mesmo fora da mira', () {
      final session = PackageSession()..add(_read('1', type: null));
      final budget = LookBudget()..spend('1', t0);

      final pick = pickLabel(
        [qr('1', outside)],
        session: session,
        removed: const {},
        budget: budget,
        window: window,
        now: t0.add(const Duration(milliseconds: 300)),
        cardId: '1',
      );

      expect(pick.read?.shipmentId, '1');
      expect(pick.presented, isFalse);
    });

    test('na rajada, com outra etiqueta na mira, a da pilha não é relida', () {
      // A foi lida agora há pouco, sem letra, e foi para a pilha com o QR no
      // canto. B está na mão, já lido. Relida, A levaria o endereço de B.
      final session = PackageSession()
        ..add(_read('A', type: null))
        ..add(_read('B'));
      final budget = LookBudget()
        ..spend('A', t0)
        ..spend('B', t0);

      final pick = pickLabel(
        [qr('A', outside), qr('B', inside)],
        session: session,
        removed: const {},
        budget: budget,
        window: window,
        now: t0.add(const Duration(milliseconds: 700)),
        cardId: 'A',
      );

      expect(pick.read, isNull);
      expect(pick.repeated, 'B');
    });

    test('na rajada, pacote que não é o do cartão não é relido', () {
      final session = PackageSession()
        ..add(_read('A', type: null))
        ..add(_read('B'));
      final budget = LookBudget()..spend('A', t0);

      final pick = pickLabel(
        [qr('A', outside)],
        session: session,
        removed: const {},
        budget: budget,
        window: window,
        now: t0.add(const Duration(milliseconds: 300)),
        cardId: 'B',
      );

      expect(pick.read, isNull);
    });

    test(
      'o tirado da carga, ainda à vista, não toma o cartão do pacote na mão',
      () {
        final session = PackageSession()..add(_read('N'));

        final pick = pickLabel(
          [qr('R', outside), qr('N', inside)],
          session: session,
          removed: const {'R'},
          budget: LookBudget()..spend('N', t0),
          window: window,
          now: t0.add(const Duration(seconds: 1)),
          cardId: 'N',
        );

        expect(pick.read, isNull);
        expect(pick.removed, isNull);
        expect(pick.repeated, 'N');
      },
    );

    test('o tirado da carga apresentado diz que foi tirado', () {
      final pick = pickLabel(
        [qr('R', inside), qr('N', outside)],
        session: PackageSession()..add(_read('N')),
        removed: const {'R'},
        budget: LookBudget(),
        window: window,
        now: t0,
      );

      expect(pick.removed, 'R');
    });

    test('entre dois novos, o da mira é lido primeiro', () {
      final pick = pickLabel(
        [qr('V', outside), qr('M', inside)],
        session: PackageSession(),
        removed: const {},
        budget: LookBudget(),
        window: window,
        now: t0,
      );

      expect(pick.read?.shipmentId, 'M');
      expect(pick.presented, isTrue);
    });

    test('outro código encostando na mira tira a etiqueta de apresentada', () {
      // O QR da etiqueta na mão não decodificou neste quadro; o da pilha está
      // inteiro na mira, mas o código de cima da da mão também está: nenhuma
      // das duas é "a" etiqueta da mira.
      final session = PackageSession()
        ..add(_read('P', bairro: null, raw: null));
      final budget = LookBudget()..spend('P', t0);
      const otherTop = [
        Offset(250, 900),
        Offset(700, 900),
        Offset(700, 950),
        Offset(250, 950),
      ];

      final pick = pickLabel(
        [qr('P', inside)],
        codes: [
          ScannedCode('{"id":"P","t":"lm"}', CodeKind.qr, corners: inside),
          ScannedCode('48000000009', CodeKind.linear, corners: otherTop),
        ],
        session: session,
        removed: const {},
        budget: budget,
        window: window,
        now: t0.add(const Duration(seconds: 5)),
      );

      expect(pick.read, isNull);
    });

    test('a chave da DANFE na mira não tira ninguém de apresentado', () {
      final session = PackageSession()
        ..add(_read('1', bairro: null, raw: null));
      final budget = LookBudget()..spend('1', t0);
      const key = [
        Offset(250, 1300),
        Offset(750, 1300),
        Offset(750, 1350),
        Offset(250, 1350),
      ];

      final pick = pickLabel(
        [qr('1', inside)],
        codes: [
          ScannedCode('{"id":"1","t":"lm"}', CodeKind.qr, corners: inside),
          ScannedCode('1' * 44, CodeKind.linear, corners: key),
        ],
        session: session,
        removed: const {},
        budget: budget,
        window: window,
        now: t0.add(const Duration(seconds: 5)),
      );

      expect(pick.read?.shipmentId, '1');
      expect(pick.presented, isTrue);
    });

    test('um pacote tirado da carga não impede o novo ao lado', () {
      final pick = pickLabel(
        [qr('1', inside), qr('2', outside)],
        session: PackageSession(),
        removed: const {'1'},
        budget: LookBudget(),
        window: window,
        now: t0,
      );

      expect(pick.read?.shipmentId, '2');
    });

    test('só o tirado da carga: diz que foi tirado', () {
      final pick = pickLabel(
        [qr('1', inside)],
        session: PackageSession(),
        removed: const {'1'},
        budget: LookBudget(),
        window: window,
        now: t0,
      );

      expect(pick.read, isNull);
      expect(pick.removed, '1');
    });

    test('tudo completo: "Já lido" da etiqueta da mira', () {
      final session = PackageSession()
        ..add(_read('1'))
        ..add(_read('2'));

      final pick = pickLabel(
        [qr('1', outside), qr('2', inside)],
        session: session,
        removed: const {},
        budget: LookBudget(),
        window: window,
        now: t0,
      );

      expect(pick.read, isNull);
      expect(pick.repeated, '2');
    });
  });

  group('corrigir e remover', () {
    test('corrigir o tipo move entre as contagens', () {
      final session = PackageSession()..add(_read('1'));

      session.setType('1', PackageType.comercial);

      expect(session.count(PackageType.residencial), 0);
      expect(session.count(PackageType.comercial), 1);
    });

    test('remover tira do total e o bairro que ficou sem pacote some', () {
      final session = PackageSession()
        ..add(_read('1', bairro: 'Papicu'))
        ..add(_read('2', bairro: 'Aldeota', type: PackageType.agencia));

      // A agência fechada sai da carga.
      session.remove('2');

      expect(session.total, 1);
      expect(session.count(PackageType.agencia), 0);
      expect(session.bairros, ['Papicu']);
    });

    test('a lista vem do mais recente para o mais antigo', () {
      final session = PackageSession()
        ..add(_read('1'))
        ..add(_read('2'))
        ..add(_read('3'));

      expect(session.entries.map((e) => e.shipmentId), ['3', '2', '1']);
    });
  });

  group('paradas', () {
    test('mesmo prédio é uma parada', () {
      final session = PackageSession()
        ..add(_read('1', stop: '60175045 575'))
        ..add(_read('2', stop: '60175045 575'))
        ..add(_read('3', stop: '60165090 3330'));

      expect(session.total, 3);
      expect(session.stops, 2);
    });

    test('sem chave, o pacote é parada própria', () {
      final session = PackageSession()
        ..add(const LabelRead(shipmentId: '1', type: PackageType.residencial))
        ..add(const LabelRead(shipmentId: '2', type: PackageType.residencial));

      expect(session.stops, 2);
    });
  });

  group('bairros', () {
    test('ordenados por quantidade, empate pelo nome', () {
      final session = PackageSession()
        ..add(_read('1', bairro: 'Meireles'))
        ..add(_read('2', bairro: 'Papicu'))
        ..add(_read('3', bairro: 'Papicu'))
        ..add(_read('4', bairro: 'Aldeota'));

      expect(session.pacotesPorBairro, {
        'Papicu': 2,
        'Aldeota': 1,
        'Meireles': 1,
      });
      expect(session.bairros, ['Papicu', 'Aldeota', 'Meireles']);
    });

    test('o que não casou com a lista fica fora e aparece à parte', () {
      final session = PackageSession()
        ..add(_read('1', bairro: 'Papicu'))
        ..add(_read('2', bairro: null, raw: 'Água Fria'))
        ..add(_read('3', bairro: null, raw: 'Água Fria'))
        ..add(_read('4', bairro: null, raw: null));

      expect(session.pacotesPorBairro, {'Papicu': 1});
      expect(session.unmatchedBairros, {'Água Fria': 2});
      expect(session.withoutBairro, 3);
      expect(session.total, 4);
    });
  });

  group('loadOf — o que a revisão grava', () {
    PackageSession carga() => PackageSession()
      ..add(_read('1', bairro: 'Papicu'))
      ..add(_read('2', bairro: 'Papicu'))
      ..add(_read('3', bairro: 'Meireles'));

    test('sem edição, grava o que foi lido', () {
      final session = carga();
      final load = loadOf(
        session,
        packages: session.total,
        stops: session.stops,
        bairros: session.bairros,
      );

      expect(load.packages, 3);
      expect(load.bairros, ['Papicu', 'Meireles']);
      expect(load.pacotesPorBairro, {'Papicu': 2, 'Meireles': 1});
    });

    test('bairro tirado na revisão leva a parte dele para o rateio', () {
      final load = loadOf(
        carga(),
        packages: 3,
        stops: 3,
        bairros: const ['Papicu'],
      );

      expect(load.pacotesPorBairro, {'Papicu': 2});
    });

    test('bairro posto na revisão entra sem pacote medido', () {
      final load = loadOf(
        carga(),
        packages: 3,
        stops: 3,
        bairros: const ['Papicu', 'Meireles', 'Aldeota'],
      );

      expect(load.bairros, ['Papicu', 'Meireles', 'Aldeota']);
      expect(load.pacotesPorBairro, {'Papicu': 2, 'Meireles': 1});
    });

    test('total corrigido para baixo corta do bairro de menos pacotes', () {
      final load = loadOf(
        carga(),
        packages: 2,
        stops: 2,
        bairros: const ['Papicu', 'Meireles'],
      );

      expect(load.pacotesPorBairro, {'Papicu': 2});
    });
  });

  // docs/specs/leitor-de-pacotes-2.md, tarefa 7: a sessão guarda o que cada
  // lado disse e refaz a decisão a cada leitura.
  group('a evidência — conflito', () {
    test('pelo CEP sem confirmação, e depois um nome diferente lido sem CEP: '
        'conflito', () {
      final session = PackageSession()..add(_evidence('1', cepBairro: 'Pici'));
      expect(session['1']!.bairroSource, BairroSource.cepOnly);

      final outcome = session.add(_evidence('1', bairro: 'Henrique Jorge'));

      final entry = session['1']!;
      expect(outcome, ReadOutcome.completed);
      expect(entry.bairro, isNull);
      expect(entry.bairroSource, BairroSource.conflict);
      expect(entry.candidates, ['Henrique Jorge', 'Pici']);
    });

    test('nome lido sem letra, e depois uma leitura com outro bairro pelo '
        'CEP: conflito, e a letra chega', () {
      final session = PackageSession()
        ..add(_evidence('1', type: null, bairro: 'Henrique Jorge'));

      session.add(_evidence('1', cepBairro: 'Pici'));

      final entry = session['1']!;
      expect(entry.bairro, isNull);
      expect(entry.bairroSource, BairroSource.conflict);
      expect(entry.candidates, ['Henrique Jorge', 'Pici']);
      expect(entry.type, PackageType.residencial);
    });

    test('dois nomes lidos diferentes: conflito entre os dois', () {
      final session = PackageSession()
        ..add(_evidence('1', bairro: 'Papicu'))
        ..add(_evidence('1', bairro: 'Aldeota'));

      final entry = session['1']!;
      expect(entry.bairro, isNull);
      expect(entry.bairroSource, BairroSource.conflict);
      expect(entry.candidates, ['Papicu', 'Aldeota']);
    });

    test('dois bairros diferentes pelo CEP: conflito entre os dois', () {
      final session = PackageSession()
        ..add(_evidence('1', cepBairro: 'Pici', confirmed: true))
        ..add(_evidence('1', cepBairro: 'Henrique Jorge', confirmed: true));

      final entry = session['1']!;
      expect(entry.bairro, isNull);
      expect(entry.bairroSource, BairroSource.conflict);
      expect(entry.candidates, ['Pici', 'Henrique Jorge']);
    });

    test('em todo conflito: sem bairro, fora de pacotesPorBairro, e uma '
        'terceira leitura não o desfaz', () {
      final scenarios = <String, List<LabelRead>>{
        'pelo CEP, depois lido': [
          _evidence('1', cepBairro: 'Pici'),
          _evidence('1', bairro: 'Henrique Jorge'),
        ],
        'lido sem letra, depois pelo CEP': [
          _evidence('1', type: null, bairro: 'Henrique Jorge'),
          _evidence('1', cepBairro: 'Pici'),
        ],
        'dois nomes lidos': [
          _evidence('1', bairro: 'Papicu'),
          _evidence('1', bairro: 'Aldeota'),
        ],
        'dois bairros pelo CEP': [
          _evidence('1', cepBairro: 'Pici'),
          _evidence('1', cepBairro: 'Henrique Jorge'),
        ],
        'o nome e o CEP na mesma leitura': [
          _evidence('1', bairro: 'Henrique Jorge', cepBairro: 'Pici'),
        ],
        'nome de outra cidade e o CEP': [
          _evidence('1', otherCity: 'Cocó'),
          _evidence('1', cepBairro: 'Pici'),
        ],
      };

      for (final MapEntry(key: name, value: reads) in scenarios.entries) {
        final session = PackageSession()
          ..add(_evidence('2', bairro: 'Meireles'));
        for (final read in reads) {
          session.add(read);
        }
        final candidates = session['1']!.candidates;
        expect(candidates, hasLength(2), reason: name);

        // Uma releitura que perdeu um dos lados, ou que só diz um dos dois
        // nomes, resolveria o conflito sozinha — e ele nunca se resolve
        // sem o toque do entregador.
        final thirds = [
          _evidence('1'),
          for (final candidate in candidates) ...[
            _evidence('1', bairro: candidate),
            _evidence('1', otherCity: candidate),
            _evidence('1', cepBairro: candidate, confirmed: true),
            _evidence('1', bairro: candidate, cepBairro: candidate),
          ],
        ];
        for (final third in thirds) {
          session.add(third);

          final entry = session['1']!;
          expect(entry.bairro, isNull, reason: name);
          expect(entry.bairroSource, BairroSource.conflict, reason: name);
          expect(entry.candidates, candidates, reason: name);
          expect(session.pacotesPorBairro, {'Meireles': 1}, reason: name);
        }
      }
    });
  });

  group('a evidência — o que se soma', () {
    test('pelo CEP sem confirmação, e depois a rua que confirma: confirmado, '
        'e conta como leitura completada', () {
      final session = PackageSession()
        ..add(_evidence('1', cepBairro: 'Rodolfo Teófilo'));
      expect(session['1']!.bairroSource, BairroSource.cepOnly);

      final outcome = session.add(
        _evidence('1', cepBairro: 'Rodolfo Teófilo', confirmed: true),
      );

      final entry = session['1']!;
      expect(outcome, ReadOutcome.completed);
      expect(entry.bairro, 'Rodolfo Teófilo');
      expect(entry.bairroSource, BairroSource.cepStreet);
    });

    test('o nome lido e depois o mesmo bairro pelo CEP: os dois lados', () {
      final session = PackageSession()
        ..add(_evidence('1', bairro: 'Henrique Jorge'));

      final outcome = session.add(_evidence('1', cepBairro: 'Henrique Jorge'));

      expect(outcome, ReadOutcome.completed);
      expect(session['1']!.bairro, 'Henrique Jorge');
      expect(session['1']!.bairroSource, BairroSource.both);
    });

    test('a mesma evidência de novo: nada de novo', () {
      final read = _evidence('1', bairro: 'Papicu', cepBairro: 'Papicu');
      final session = PackageSession()..add(read);

      expect(session.add(read), ReadOutcome.repeated);
    });

    test('o nome de outra cidade vence o mesmo nome lido sem cidade, nas '
        'duas ordens', () {
      // Um quadro perdeu o CEP e leu "Cocó" sem cidade, que casa com o de
      // Fortaleza; outro leu o CEP de Caucaia. A cidade que não bate não
      // some porque um quadro perdeu o CEP.
      final noCity = _evidence('1', bairro: 'Cocó');
      final otherCity = _evidence('1', otherCity: 'Cocó');

      for (final reads in [
        [noCity, otherCity],
        [otherCity, noCity],
      ]) {
        final session = PackageSession();
        for (final read in reads) {
          session.add(read);
        }

        final entry = session['1']!;
        expect(entry.bairro, isNull);
        expect(entry.bairroSource, isNull);
        expect(entry.otherCityBairro, 'Cocó');
        expect(entry.checkReasons, [CheckReason.cidadeNaoBate]);
        expect(session.pacotesPorBairro, isEmpty);
      }
    });

    test('CEP, número e rua vêm da primeira leitura que os trouxe', () {
      final session = PackageSession()
        ..add(_evidence('1', bairro: 'Papicu'))
        ..add(
          _evidence(
            '1',
            bairro: 'Papicu',
            cepBairro: 'Papicu',
            cep: '60999001',
            number: '10',
            street: 'Rua Inventada Qualquer',
          ),
        )
        ..add(
          _evidence(
            '1',
            bairro: 'Papicu',
            cepBairro: 'Papicu',
            cep: '60999002',
            number: '20',
            street: 'Avenida Outra Inventada',
          ),
        );

      final entry = session['1']!;
      expect(entry.cep, '60999001');
      expect(entry.houseNumber, '10');
      expect(entry.street, 'Rua Inventada Qualquer');
      // Tarefa 19b: dois valores de CEP no mesmo pacote, e ele é parada
      // própria — a chave de um deles poria o pacote no endereço errado.
      expect(entry.stopKey, isNull);
      expect(entry.labelBairro, 'Papicu');
      expect(entry.cepBairro, 'Papicu');
    });

    test('setType sobre "pelo CEP sem confirmação" mantém a origem', () {
      final session = PackageSession()
        ..add(_evidence('1', type: null, cepBairro: 'Pici'));

      session.setType('1', PackageType.agencia);

      final entry = session['1']!;
      expect(entry.type, PackageType.agencia);
      expect(entry.bairro, 'Pici');
      expect(entry.bairroSource, BairroSource.cepOnly);
    });

    test('setType sobre um conflito mantém os candidatos', () {
      final session = PackageSession()
        ..add(_evidence('1', type: null, bairro: 'Papicu'))
        ..add(_evidence('1', type: null, bairro: 'Aldeota'));

      session.setType('1', PackageType.comercial);

      final entry = session['1']!;
      expect(entry.type, PackageType.comercial);
      expect(entry.bairroSource, BairroSource.conflict);
      expect(entry.candidates, ['Papicu', 'Aldeota']);
    });
  });

  // docs/specs/leitor-de-pacotes-2.md, tarefa 19: o CEP, o bairro pela
  // tabela, a rua e a confirmação dela vêm sempre da mesma leitura. CEPs e
  // ruas inventados.
  group('o lado do CEP é uma unidade', () {
    const primeiro = '60999001';
    const segundo = '60999002';

    test('um CEP fora da tabela e depois outro na tabela, com a rua: a '
        'unidade do segundo, mas sem confirmação', () {
      final session = PackageSession()..add(_evidence('1', cep: primeiro));
      final segundaLeitura = _evidence(
        '1',
        cep: segundo,
        cepBairro: 'Rodolfo Teófilo',
        street: 'Rua Inventada Qualquer',
        confirmed: true,
      );

      final outcome = session.add(segundaLeitura);

      var entry = session['1']!;
      expect(outcome, ReadOutcome.completed);
      expect(entry.cep, segundo);
      expect(entry.street, 'Rua Inventada Qualquer');
      expect(entry.cepBairro, 'Rodolfo Teófilo');
      expect(entry.bairro, 'Rodolfo Teófilo');
      // Dois CEPs lidos para o mesmo pacote: um deles está errado, e a rua
      // não diz qual.
      expect(entry.bairroSource, BairroSource.cepOnly);
      expect(entry.checkReasons, [CheckReason.cepSemConfirmacao]);

      // O segundo CEP com a rua de novo não tira a marca.
      session.add(segundaLeitura);
      entry = session['1']!;
      expect(entry.bairroSource, BairroSource.cepOnly);
      expect(session.pacotesPorBairro, {'Rodolfo Teófilo': 1});
    });

    test('outro CEP com outro bairro pela tabela: conflito, e a unidade fica '
        'a do primeiro', () {
      final session = PackageSession()
        ..add(
          _evidence(
            '1',
            cep: primeiro,
            cepBairro: 'Henrique Jorge',
            street: 'Rua Inventada Qualquer',
          ),
        )
        ..add(
          _evidence(
            '1',
            cep: segundo,
            cepBairro: 'Pici',
            street: 'Avenida Outra Inventada',
            confirmed: true,
          ),
        );

      final entry = session['1']!;
      expect(entry.bairro, isNull);
      expect(entry.bairroSource, BairroSource.conflict);
      expect(entry.conflictKind, ConflictKind.ceps);
      expect(entry.candidates, ['Henrique Jorge', 'Pici']);
      expect(entry.cep, primeiro);
      expect(entry.street, 'Rua Inventada Qualquer');
      expect(entry.streetConfirmed, isFalse);
    });

    test('outro CEP com o mesmo bairro: nada muda — nem a rua dele entra ao '
        'lado do primeiro', () {
      // O primeiro CEP cobre a localidade inteira, sem rua.
      final session = PackageSession()
        ..add(_evidence('1', cep: primeiro, cepBairro: 'Benfica'));

      final outcome = session.add(
        _evidence(
          '1',
          cep: segundo,
          cepBairro: 'Benfica',
          street: 'Rua Inventada Qualquer',
          confirmed: true,
        ),
      );

      final entry = session['1']!;
      expect(outcome, ReadOutcome.repeated);
      expect(entry.cep, primeiro);
      expect(entry.street, isNull);
      expect(entry.streetConfirmed, isFalse);
      expect(entry.bairroSource, BairroSource.cepOnly);
    });

    test('o mesmo CEP de novo acrescenta a rua que confirma', () {
      final session = PackageSession()
        ..add(
          _evidence(
            '1',
            cep: primeiro,
            cepBairro: 'Benfica',
            street: 'Rua Inventada Qualquer',
          ),
        );

      final outcome = session.add(
        _evidence(
          '1',
          cep: primeiro,
          cepBairro: 'Benfica',
          street: 'Rua Inventada Qualquer',
          confirmed: true,
        ),
      );

      final entry = session['1']!;
      expect(outcome, ReadOutcome.completed);
      expect(entry.streetConfirmed, isTrue);
      expect(entry.bairroSource, BairroSource.cepStreet);
    });
  });

  // docs/specs/leitor-de-pacotes-2.md, tarefa 7b: num quadro o CEP sumiu e
  // "Centro" casou sem cidade, que é o de Fortaleza; em outro, o CEP de
  // Caucaia deu "Centro - Caucaia". O texto impresso é um só, e só um dos
  // quadros sabia a cidade.
  group('o mesmo nome, com e sem cidade', () {
    // CEPs inventados, dentro da faixa de cada cidade.
    const caucaia = '61609001';
    const fortaleza = '60999001';

    final semCidade = _evidence('1', bairro: 'Centro');
    final deCaucaia = _evidence(
      '1',
      bairro: 'Centro - Caucaia',
      raw: 'Centro',
      cep: caucaia,
    );

    test('"Centro" sem cidade e depois "Centro - Caucaia": o de Caucaia, sem '
        'conflito', () {
      final session = PackageSession()..add(semCidade);

      final outcome = session.add(deCaucaia);

      final entry = session['1']!;
      expect(outcome, ReadOutcome.completed);
      expect(entry.bairro, 'Centro - Caucaia');
      expect(entry.bairroSource, BairroSource.label);
      expect(entry.candidates, isEmpty);
      expect(entry.labelBairro, 'Centro - Caucaia');
      expect(entry.checkReasons, isEmpty);
      expect(session.pacotesPorBairro, {'Centro - Caucaia': 1});
    });

    test('"Centro - Caucaia" e depois "Centro" sem cidade: o de Caucaia '
        'fica, e a leitura sem cidade não traz nada de novo', () {
      final session = PackageSession()..add(deCaucaia);

      final outcome = session.add(semCidade);

      final entry = session['1']!;
      expect(outcome, ReadOutcome.repeated);
      expect(entry.bairro, 'Centro - Caucaia');
      expect(entry.bairroSource, BairroSource.label);
      expect(entry.candidates, isEmpty);
      expect(session.pacotesPorBairro, {'Centro - Caucaia': 1});
    });

    test('"Centro" e "Papicu": conflito, como hoje, com ou sem cidade', () {
      final papicu = _evidence('1', bairro: 'Papicu');
      final scenarios = {
        'Centro, depois Papicu': [semCidade, papicu],
        'Papicu, depois Centro': [papicu, semCidade],
        'Centro - Caucaia, depois Papicu': [deCaucaia, papicu],
        'Papicu, depois Centro - Caucaia': [papicu, deCaucaia],
      };

      for (final MapEntry(key: name, value: reads) in scenarios.entries) {
        final session = PackageSession();
        for (final read in reads) {
          session.add(read);
        }

        final entry = session['1']!;
        expect(entry.bairro, isNull, reason: name);
        expect(entry.bairroSource, BairroSource.conflict, reason: name);
        expect(entry.candidates, [
          for (final read in reads) read.bairro,
        ], reason: name);
      }
    });

    test('duas cidades pelo CEP continuam conflito, nas duas ordens', () {
      // Os dois quadros sabiam a cidade, e discordam: é o dígito da cidade
      // lido errado num deles (615 × 616), e não há como saber em qual.
      final deFortaleza = _evidence('1', bairro: 'Centro', cep: fortaleza);

      for (final reads in [
        [deFortaleza, deCaucaia],
        [deCaucaia, deFortaleza],
      ]) {
        final session = PackageSession();
        for (final read in reads) {
          session.add(read);
        }

        final entry = session['1']!;
        expect(entry.bairro, isNull);
        expect(entry.bairroSource, BairroSource.conflict);
        expect(entry.candidates, [for (final read in reads) read.bairro]);
      }
    });

    test('a cidade que outro quadro deu ao mesmo nome conta', () {
      // "Centro" sem cidade, e depois o mesmo "Centro" com o CEP de
      // Fortaleza: o nome passa a ter cidade. Um terceiro quadro com o CEP
      // de Caucaia discorda dele, e não do quadro que perdeu o CEP.
      final session = PackageSession()
        ..add(semCidade)
        ..add(_evidence('1', bairro: 'Centro', cep: fortaleza))
        ..add(deCaucaia);

      final entry = session['1']!;
      expect(entry.bairro, isNull);
      expect(entry.bairroSource, BairroSource.conflict);
      expect(entry.candidates, ['Centro', 'Centro - Caucaia']);
    });
  });

  // docs/specs/leitor-de-pacotes-2.md, tarefa 7c: um quadro leu só o CEP,
  // outro só o nome. O nome casou sem cidade — o "Centro" de Fortaleza —, e a
  // cidade estava no pacote o tempo todo, no CEP do outro quadro.
  group('a cidade do pacote vale para o nome lido sem cidade', () {
    // CEPs inventados, dentro da faixa de cada cidade.
    const caucaia = '61609001';
    const fortaleza = '60999001';

    final soCep = _evidence('1', cep: caucaia);
    final soCentro = _evidence('1', bairro: 'Centro');
    final soCoco = _evidence('1', bairro: 'Cocó');

    test('só o CEP de Caucaia num quadro e só "Centro" no outro: "Centro - '
        'Caucaia", nas duas ordens', () {
      for (final reads in [
        [soCep, soCentro],
        [soCentro, soCep],
      ]) {
        final session = PackageSession()..add(reads.first);

        final outcome = session.add(reads.last);

        final entry = session['1']!;
        expect(outcome, ReadOutcome.completed);
        expect(entry.bairro, 'Centro - Caucaia');
        expect(entry.bairroSource, BairroSource.label);
        expect(entry.labelBairro, 'Centro - Caucaia');
        expect(entry.rawBairro, 'Centro');
        expect(entry.cep, caucaia);
        expect(entry.checkReasons, isEmpty);
        expect(session.pacotesPorBairro, {'Centro - Caucaia': 1});
      }
    });

    test('só um CEP de Caucaia e só "Cocó": cidade não bate, nas duas '
        'ordens', () {
      // "Cocó" existe exato em Fortaleza, e não em Caucaia: é a regra da 4
      // — o nome lido limpo de outra cidade nunca casa sozinho, nem vira o
      // Toco de Caucaia pelo parecido.
      for (final reads in [
        [soCep, soCoco],
        [soCoco, soCep],
      ]) {
        final session = PackageSession();
        for (final read in reads) {
          session.add(read);
        }

        final entry = session['1']!;
        expect(entry.bairro, isNull);
        expect(entry.bairroSource, isNull);
        expect(entry.labelBairro, isNull);
        expect(entry.otherCityBairro, 'Cocó');
        expect(entry.rawBairro, 'Cocó');
        expect(entry.checkReasons, [CheckReason.cidadeNaoBate]);
        expect(session.pacotesPorBairro, isEmpty);
        expect(session.unmatchedBairros, isEmpty);
      }
    });

    test('com o CEP da mesma cidade, o nome fica o mesmo', () {
      final session = PackageSession()
        ..add(_evidence('1', cep: fortaleza))
        ..add(soCentro);

      final entry = session['1']!;
      expect(entry.bairro, 'Centro');
      expect(entry.bairroSource, BairroSource.label);
      expect(entry.checkReasons, isEmpty);
    });

    test('o mesmo "Centro" sem CEP, lido de novo depois: nada de novo', () {
      final session = PackageSession()
        ..add(soCep)
        ..add(soCentro);

      expect(session.add(soCentro), ReadOutcome.repeated);
      expect(session['1']!.bairro, 'Centro - Caucaia');
    });

    test('a cidade que o CEP deu ao nome conta contra outra cidade', () {
      // O "Centro" sem CEP passou a ser o de Fortaleza pelo CEP de outro
      // quadro. Um terceiro quadro com o CEP de Caucaia discorda dele: é o
      // dígito da cidade lido errado num dos dois, como na 7b.
      final session = PackageSession()
        ..add(soCentro)
        ..add(_evidence('1', cep: fortaleza))
        ..add(
          _evidence(
            '1',
            bairro: 'Centro - Caucaia',
            raw: 'Centro',
            cep: caucaia,
          ),
        );

      final entry = session['1']!;
      expect(entry.bairro, isNull);
      expect(entry.bairroSource, BairroSource.conflict);
      expect(entry.candidates, ['Centro', 'Centro - Caucaia']);
    });
  });

  // docs/specs/leitor-de-pacotes-2.md, tarefa 7d: um quadro leu só o CEP de
  // Caucaia, outro leu "Centro" com o CEP de Fortaleza. Valia o primeiro CEP:
  // o pacote saía "Centro" sem marca, ou "Centro - Caucaia", conforme a ordem
  // em que a câmera viu os quadros. Um dos dois CEPs tem o dígito da cidade
  // lido errado, e não há como saber qual.
  group('CEPs de duas cidades no mesmo pacote', () {
    // CEPs inventados: dentro da faixa de cada cidade, e um fora das três.
    const caucaia = '61609001';
    const outroDeCaucaia = '61609002';
    const fortaleza = '60999001';
    const outroDeFortaleza = '60999002';
    const foraDaRegiao = '61759001';

    final soCepDeCaucaia = _evidence('1', cep: caucaia);
    final soCepDeFortaleza = _evidence('1', cep: fortaleza);
    final centroDeFortaleza = _evidence('1', bairro: 'Centro', cep: fortaleza);
    final soCentro = _evidence('1', bairro: 'Centro');

    PackageSession after(Iterable<LabelRead> reads) {
      final session = PackageSession();
      for (final read in reads) {
        session.add(read);
      }
      return session;
    }

    /// Todas as ordens de [items].
    List<List<T>> orders<T>(List<T> items) => items.length <= 1
        ? [items]
        : [
            for (final (i, first) in items.indexed)
              for (final rest in orders([...items]..removeAt(i)))
                [first, ...rest],
          ];

    /// Cada ordem das leituras de [reads], com o nome dela para o `reason`.
    Iterable<(String, List<LabelRead>)> everyOrder(
      Map<String, LabelRead> reads,
    ) => [
      for (final names in orders(reads.keys.toList()))
        (names.join(' → '), [for (final name in names) reads[name]!]),
    ];

    test('só o CEP de Caucaia e "Centro" com o CEP de Fortaleza: cidade não '
        'bate, nas duas ordens', () {
      for (final (order, reads) in everyOrder({
        'CEP de Caucaia': soCepDeCaucaia,
        'Centro com CEP de Fortaleza': centroDeFortaleza,
      })) {
        final session = after([reads.first]);

        final outcome = session.add(reads.last);

        final entry = session['1']!;
        expect(outcome, ReadOutcome.completed, reason: order);
        expect(entry.bairro, isNull, reason: order);
        expect(entry.bairroSource, isNull, reason: order);
        expect(entry.candidates, isEmpty, reason: order);
        // O nome lido passa para o lado de "outra cidade", como o "Cocó" com
        // o CEP de Caucaia: é o que faz a lista dizer 'lido "Centro", de
        // outra cidade', e não "lido na etiqueta" nem "fora da lista".
        expect(entry.labelBairro, isNull, reason: order);
        expect(entry.otherCityBairro, 'Centro', reason: order);
        expect(entry.rawBairro, 'Centro', reason: order);
        expect(entry.checkReasons, [CheckReason.cidadeNaoBate], reason: order);
        expect(session.toCheck, 1, reason: order);
        expect(session.pacotesPorBairro, isEmpty, reason: order);
        expect(session.unmatchedBairros, isEmpty, reason: order);
      }
    });

    test('um CEP de cada cidade e "Centro" sem CEP: cidade não bate, em '
        'todas as ordens', () {
      // Com o primeiro CEP valendo, "Centro" saía o de Caucaia ou o de
      // Fortaleza conforme o CEP que a câmera viu antes.
      for (final (order, reads) in everyOrder({
        'CEP de Caucaia': soCepDeCaucaia,
        'Centro sem CEP': soCentro,
        'CEP de Fortaleza': soCepDeFortaleza,
      })) {
        final session = after(reads);

        final entry = session['1']!;
        expect(entry.bairro, isNull, reason: order);
        expect(entry.bairroSource, isNull, reason: order);
        expect(entry.labelBairro, isNull, reason: order);
        expect(entry.otherCityBairro, isNotNull, reason: order);
        expect(entry.rawBairro, 'Centro', reason: order);
        expect(entry.checkReasons, [CheckReason.cidadeNaoBate], reason: order);
        expect(session.pacotesPorBairro, isEmpty, reason: order);
      }
    });

    test('sem nome lido nenhum, os dois CEPs bastam para marcar', () {
      for (final (order, reads) in everyOrder({
        'CEP de Caucaia': soCepDeCaucaia,
        'CEP de Fortaleza': soCepDeFortaleza,
      })) {
        final session = after([reads.first]);
        expect(session['1']!.checkReasons, [CheckReason.semBairro]);

        final outcome = session.add(reads.last);

        final entry = session['1']!;
        expect(outcome, ReadOutcome.completed, reason: order);
        expect(entry.bairro, isNull, reason: order);
        expect(entry.checkReasons, [CheckReason.cidadeNaoBate], reason: order);
      }
    });

    test('o bairro pelo CEP de uma das cidades não entra sozinho, nem com a '
        'rua', () {
      // O caminho da tabela (19): a rua confirma o CEP contra o dígito
      // errado de uma rua, mas não diz qual dos dois CEPs tem o dígito da
      // cidade certo.
      for (final (order, reads) in everyOrder({
        'CEP de Caucaia, com o bairro e a rua': _evidence(
          '1',
          cep: caucaia,
          cepBairro: 'Centro - Caucaia',
          confirmed: true,
        ),
        'CEP de Fortaleza': soCepDeFortaleza,
      })) {
        final session = after(reads);

        final entry = session['1']!;
        expect(entry.bairro, isNull, reason: order);
        expect(entry.bairroSource, isNull, reason: order);
        expect(entry.checkReasons, [CheckReason.cidadeNaoBate], reason: order);
        expect(session.pacotesPorBairro, isEmpty, reason: order);
      }
    });

    test('manual sobrevive, escolhido antes ou depois do segundo CEP', () {
      void expectManual(PackageSession session, String when) {
        final entry = session['1']!;
        expect(entry.bairro, 'Centro - Caucaia', reason: when);
        expect(entry.bairroSource, BairroSource.manual, reason: when);
        expect(entry.checkReasons, isEmpty, reason: when);
        expect(session.pacotesPorBairro, {'Centro - Caucaia': 1}, reason: when);
      }

      final depois = after([soCepDeCaucaia, centroDeFortaleza]);
      expect(depois.setBairro('1', 'Centro - Caucaia'), isTrue);
      depois
        ..add(soCentro)
        ..add(centroDeFortaleza)
        ..add(soCepDeCaucaia);
      expectManual(depois, 'escolhido com as duas cidades lidas');

      final antes = after([soCepDeCaucaia]);
      expect(antes.setBairro('1', 'Centro - Caucaia'), isTrue);
      antes
        ..add(centroDeFortaleza)
        ..add(soCentro);
      expectManual(antes, 'escolhido antes do CEP de Fortaleza');
    });

    test('dois CEPs da mesma cidade: como hoje, em todas as ordens', () {
      for (final (order, reads) in everyOrder({
        'CEP de Fortaleza': soCepDeFortaleza,
        'Centro com outro CEP de Fortaleza': _evidence(
          '1',
          bairro: 'Centro',
          cep: outroDeFortaleza,
        ),
      })) {
        final session = after(reads);

        final entry = session['1']!;
        expect(entry.bairro, 'Centro', reason: order);
        expect(entry.bairroSource, BairroSource.label, reason: order);
        expect(entry.labelBairro, 'Centro', reason: order);
        expect(entry.otherCityBairro, isNull, reason: order);
        expect(entry.checkReasons, isEmpty, reason: order);
        // O CEP guardado continua o da primeira leitura que trouxe um.
        expect(entry.cep, reads.first.cep, reason: order);
        expect(session.pacotesPorBairro, {'Centro': 1}, reason: order);
      }

      // E o nome sem CEP casa na cidade dos dois.
      for (final (order, reads) in everyOrder({
        'CEP de Caucaia': soCepDeCaucaia,
        'Centro sem CEP': soCentro,
        'outro CEP de Caucaia': _evidence('1', cep: outroDeCaucaia),
      })) {
        final entry = after(reads)['1']!;
        expect(entry.bairro, 'Centro - Caucaia', reason: order);
        expect(entry.bairroSource, BairroSource.label, reason: order);
        expect(entry.checkReasons, isEmpty, reason: order);
      }
    });

    test('um CEP fora das três faixas não é outra cidade, e não tira a do '
        'outro CEP, em todas as ordens', () {
      // `cityOfCep` não dá cidade a ele, como a um CEP que não foi lido: é
      // uma entrega de fora da região, ou um dígito lido errado. Com o
      // primeiro CEP valendo, lido antes do de Caucaia ele deixava o
      // "Centro" sem CEP no de Fortaleza.
      for (final (order, reads) in everyOrder({
        'CEP fora da região': _evidence('1', cep: foraDaRegiao),
        'CEP de Caucaia': soCepDeCaucaia,
        'Centro sem CEP': soCentro,
      })) {
        final entry = after(reads)['1']!;
        expect(entry.bairro, 'Centro - Caucaia', reason: order);
        expect(entry.bairroSource, BairroSource.label, reason: order);
        expect(entry.checkReasons, isEmpty, reason: order);
      }
    });
  });

  // Tarefa 7c: o conflito diz de onde veio cada lado. "Papicu ou Aldeota?"
  // de duas leituras da etiqueta não se confere do mesmo jeito que "Henrique
  // Jorge ou Pici?" entre a etiqueta e o CEP.
  group('o tipo do conflito, e a origem de cada candidato', () {
    const label = CandidateOrigin.label;
    const cep = CandidateOrigin.cep;
    const otherFrame = CandidateOrigin.otherFrame;

    test('duas leituras da etiqueta: labels', () {
      final session = PackageSession()
        ..add(_evidence('1', bairro: 'Papicu'))
        ..add(_evidence('1', bairro: 'Aldeota'));

      final entry = session['1']!;
      expect(entry.conflictKind, ConflictKind.labels);
      expect(entry.conflictCandidates, [
        (bairro: 'Papicu', origin: label),
        (bairro: 'Aldeota', origin: otherFrame),
      ]);
    });

    test('a etiqueta e o CEP: labelAndCep, na mesma leitura ou em duas, nas '
        'duas ordens', () {
      final scenarios = {
        'a mesma leitura': [
          _evidence('1', bairro: 'Henrique Jorge', cepBairro: 'Pici'),
        ],
        'o nome e depois o CEP': [
          _evidence('1', bairro: 'Henrique Jorge'),
          _evidence('1', cepBairro: 'Pici'),
        ],
        'o CEP e depois o nome': [
          _evidence('1', cepBairro: 'Pici'),
          _evidence('1', bairro: 'Henrique Jorge'),
        ],
      };

      for (final MapEntry(key: name, value: reads) in scenarios.entries) {
        final session = PackageSession();
        for (final read in reads) {
          session.add(read);
        }

        final entry = session['1']!;
        expect(entry.conflictKind, ConflictKind.labelAndCep, reason: name);
        expect(entry.conflictCandidates, [
          (bairro: 'Henrique Jorge', origin: label),
          (bairro: 'Pici', origin: cep),
        ], reason: name);
      }
    });

    test('o nome de outra cidade e o CEP: labelAndCep', () {
      final session = PackageSession()
        ..add(_evidence('1', otherCity: 'Cocó'))
        ..add(_evidence('1', cepBairro: 'Pici'));

      final entry = session['1']!;
      expect(entry.conflictKind, ConflictKind.labelAndCep);
      expect(entry.conflictCandidates, [
        (bairro: 'Cocó', origin: label),
        (bairro: 'Pici', origin: cep),
      ]);
    });

    test('dois bairros pelo CEP: ceps', () {
      final session = PackageSession()
        ..add(_evidence('1', cepBairro: 'Pici', confirmed: true))
        ..add(_evidence('1', cepBairro: 'Henrique Jorge', confirmed: true));

      final entry = session['1']!;
      expect(entry.conflictKind, ConflictKind.ceps);
      expect(entry.conflictCandidates, [
        (bairro: 'Pici', origin: cep),
        (bairro: 'Henrique Jorge', origin: otherFrame),
      ]);
    });

    test('cada candidato é um dos de candidates, na mesma ordem', () {
      final session = PackageSession()
        ..add(_evidence('labels', bairro: 'Papicu'))
        ..add(_evidence('labels', bairro: 'Aldeota'))
        ..add(_evidence('ambos', bairro: 'Papicu', cepBairro: 'Pici'))
        ..add(_evidence('ceps', cepBairro: 'Pici'))
        ..add(_evidence('ceps', cepBairro: 'Aldeota'));

      for (final id in ['labels', 'ambos', 'ceps']) {
        final entry = session[id]!;
        expect(
          entry.conflictCandidates.map((c) => c.bairro),
          entry.candidates,
          reason: id,
        );
      }
    });

    test('uma terceira leitura não muda o tipo nem as origens', () {
      final session = PackageSession()
        ..add(_evidence('1', bairro: 'Papicu'))
        ..add(_evidence('1', bairro: 'Aldeota'))
        ..add(_evidence('1', cepBairro: 'Pici'))
        ..add(_evidence('1', bairro: 'Papicu', cepBairro: 'Henrique Jorge'));

      final entry = session['1']!;
      expect(entry.conflictKind, ConflictKind.labels);
      expect(entry.conflictCandidates, [
        (bairro: 'Papicu', origin: label),
        (bairro: 'Aldeota', origin: otherFrame),
      ]);
    });

    test('setType mantém o tipo; setBairro o limpa', () {
      final session = PackageSession()
        ..add(_evidence('1', type: null, cepBairro: 'Pici'))
        ..add(_evidence('1', type: null, cepBairro: 'Aldeota'));

      session.setType('1', PackageType.agencia);
      expect(session['1']!.conflictKind, ConflictKind.ceps);
      expect(session['1']!.conflictCandidates, hasLength(2));

      session.setBairro('1', 'Aldeota');
      expect(session['1']!.conflictKind, isNull);
      expect(session['1']!.conflictCandidates, isEmpty);
    });

    test('fora de um conflito, nem tipo nem candidatos', () {
      final session = PackageSession()
        ..add(_evidence('lido', bairro: 'Papicu'))
        ..add(_evidence('cep', cepBairro: 'Pici'))
        ..add(_evidence('cidade', otherCity: 'Cocó'))
        ..add(_evidence('nada'));

      for (final id in ['lido', 'cep', 'cidade', 'nada']) {
        expect(session[id]!.conflictKind, isNull, reason: id);
        expect(session[id]!.conflictCandidates, isEmpty, reason: id);
      }
    });
  });

  group('a escolha do entregador', () {
    test('setBairro põe a origem em manual e limpa os candidatos', () {
      final session = PackageSession()
        ..add(_evidence('1', bairro: 'Papicu'))
        ..add(_evidence('1', bairro: 'Aldeota'));

      expect(session.setBairro('1', 'Aldeota'), isTrue);

      final entry = session['1']!;
      expect(entry.bairro, 'Aldeota');
      expect(entry.bairroSource, BairroSource.manual);
      expect(entry.candidates, isEmpty);
      expect(entry.needsCheck, isFalse);
      expect(session.pacotesPorBairro, {'Aldeota': 1});
    });

    test('setBairro recusa nome fora da lista', () {
      final session = PackageSession()..add(_evidence('1', bairro: 'Papicu'));

      expect(session.setBairro('1', 'Bairro Inventado'), isFalse);
      expect(session.setBairro('1', 'papicu'), isFalse);
      expect(session.setBairro('2', 'Aldeota'), isFalse);

      final entry = session['1']!;
      expect(entry.bairro, 'Papicu');
      expect(entry.bairroSource, BairroSource.label);
      expect(session['2'], isNull);
    });

    test('manual sobrevive a uma releitura', () {
      final session = PackageSession()
        ..add(_evidence('1', bairro: 'Papicu'))
        ..add(_evidence('1', cepBairro: 'Pici'));
      session.setBairro('1', 'Pici');

      session.add(
        _evidence('1', bairro: 'Papicu', cepBairro: 'Papicu', confirmed: true),
      );

      final entry = session['1']!;
      expect(entry.bairro, 'Pici');
      expect(entry.bairroSource, BairroSource.manual);
      expect(entry.candidates, isEmpty);
    });

    test('remove seguido de restore mantém a ordem de entries', () {
      final session = PackageSession()
        ..add(_read('1'))
        ..add(_read('2', type: null))
        ..add(_read('3'));
      session.setType('2', PackageType.agencia);

      final removed = session.remove('2');
      expect(session.entries.map((e) => e.shipmentId), ['3', '1']);

      // Um pacote lido enquanto o "Desfazer" está na tela: o que volta não
      // sobe para o topo, nem vira "o último lido".
      session.add(_read('4'));
      session.restore(removed!);

      expect(session.entries.map((e) => e.shipmentId), ['4', '3', '2', '1']);
      expect(session['2']!.type, PackageType.agencia);
      expect(session.total, 4);
    });

    test('tirar dois e desfazer fora de ordem: cada um volta ao seu lugar, '
        'e nenhum vira o último lido', () {
      PackageSession carga() => PackageSession()
        ..add(_read('A'))
        ..add(_read('B'))
        ..add(_read('C'));

      // O "Desfazer" do primeiro, com o segundo ainda fora: os avisos de
      // desfazer fazem fila, e o de baixo pode ser tocado primeiro.
      final session = carga();
      final b = session.remove('B')!;
      session.remove('A');
      session.restore(b);
      expect(session.entries.map((e) => e.shipmentId), ['C', 'B']);

      // Desfazer na ordem em que tirou: a carga volta inteira, na ordem.
      final again = carga();
      final a = again.remove('A')!;
      final b2 = again.remove('B')!;
      again
        ..restore(a)
        ..restore(b2);
      expect(again.entries.map((e) => e.shipmentId), ['C', 'B', 'A']);
    });

    test('remove de um pacote que não existe não guarda nada', () {
      final session = PackageSession()..add(_read('1'));

      expect(session.remove('2'), isNull);
      expect(session.total, 1);
    });
  });

  group('o que precisa de conferência', () {
    test('uma razão por caso, e a letra à parte', () {
      final session = PackageSession()
        ..add(_evidence('lido', bairro: 'Papicu'))
        ..add(_evidence('ambos', bairro: 'Papicu', cepBairro: 'Papicu'))
        ..add(_evidence('rua', cepBairro: 'Pici', confirmed: true))
        ..add(_evidence('cep', cepBairro: 'Pici'))
        ..add(_evidence('fora', raw: 'Água Fria'))
        ..add(_evidence('ilegivel'))
        ..add(_evidence('cidade', otherCity: 'Cocó'))
        ..add(_evidence('conflito', bairro: 'Papicu', cepBairro: 'Pici'))
        ..add(_evidence('letra', type: null, bairro: 'Papicu'));

      List<CheckReason> reasons(String id) => session[id]!.checkReasons;
      expect(reasons('lido'), isEmpty);
      expect(reasons('ambos'), isEmpty);
      expect(reasons('rua'), isEmpty);
      expect(reasons('cep'), [CheckReason.cepSemConfirmacao]);
      expect(reasons('fora'), [CheckReason.semBairro]);
      expect(reasons('ilegivel'), [CheckReason.semBairro]);
      expect(reasons('cidade'), [CheckReason.cidadeNaoBate]);
      expect(reasons('conflito'), [CheckReason.conflito]);
      expect(reasons('letra'), [CheckReason.semLetra]);
      expect(session['lido']!.needsCheck, isFalse);
      expect(session['cep']!.needsCheck, isTrue);
    });

    test('toCheck conta uma vez um pacote com duas razões', () {
      final session = PackageSession()
        ..add(_evidence('1', type: null, cepBairro: 'Pici'))
        ..add(_evidence('2'))
        ..add(_evidence('3', bairro: 'Papicu'));

      expect(session['1']!.checkReasons, [
        CheckReason.cepSemConfirmacao,
        CheckReason.semLetra,
      ]);
      expect(session.toCheck, 2);
      expect(session.countReason(CheckReason.cepSemConfirmacao), 1);
      expect(session.countReason(CheckReason.semLetra), 1);
      expect(session.countReason(CheckReason.semBairro), 1);
      expect(session.countReason(CheckReason.conflito), 0);
    });

    test(
      'pelo CEP sem confirmação entra em pacotesPorBairro; conflito não',
      () {
        final session = PackageSession()
          ..add(_evidence('1', cepBairro: 'Pici'))
          ..add(_evidence('2', bairro: 'Papicu'))
          ..add(_evidence('3', bairro: 'Papicu', cepBairro: 'Aldeota'));

        expect(session.pacotesPorBairro, {'Papicu': 1, 'Pici': 1});
        expect(session.withoutBairro, 1);
      },
    );

    test('unmatchedBairros conta só o que está fora da lista de verdade', () {
      // Conflito e cidade que não bate têm razão própria: '"Cocó", que não
      // está na lista' seria falso.
      final session = PackageSession()
        ..add(_evidence('1', raw: 'Água Fria'))
        ..add(_evidence('2', otherCity: 'Cocó'))
        ..add(_evidence('3', bairro: 'Papicu', cepBairro: 'Pici'))
        ..add(_evidence('4', raw: 'Santo Sátiro', cepBairro: 'Pici'));

      expect(session.unmatchedBairros, {'Água Fria': 1});
      expect(session.withoutBairro, 3);
    });

    test('wantsAnotherLook: sem letra, sem bairro fora de conflito, ou só '
        'pelo CEP', () {
      final session = PackageSession()
        ..add(_evidence('lido', bairro: 'Papicu'))
        ..add(_evidence('letra', type: null, bairro: 'Papicu'))
        ..add(_evidence('ilegivel'))
        ..add(_evidence('cidade', otherCity: 'Cocó'))
        ..add(_evidence('cep', cepBairro: 'Pici'))
        ..add(_evidence('rua', cepBairro: 'Pici', confirmed: true))
        ..add(_evidence('conflito', bairro: 'Papicu', cepBairro: 'Pici'))
        ..add(_evidence('manual', raw: 'Água Fria'));
      session.setBairro('manual', 'Aldeota');

      bool wants(String id) => session[id]!.wantsAnotherLook;
      expect(wants('lido'), isFalse);
      expect(wants('letra'), isTrue);
      expect(wants('ilegivel'), isTrue);
      expect(wants('cidade'), isTrue);
      expect(wants('cep'), isTrue);
      expect(wants('rua'), isFalse);
      expect(wants('conflito'), isFalse);
      expect(wants('manual'), isFalse);
    });

    test('usedCepTable: algum pacote tem bairro pelo CEP', () {
      final session = PackageSession()..add(_evidence('1', bairro: 'Papicu'));
      expect(session.usedCepTable, isFalse);

      session.add(_evidence('2', bairro: 'Papicu', cepBairro: 'Papicu'));
      expect(session.usedCepTable, isTrue);

      session.remove('2');
      expect(session.usedCepTable, isFalse);
    });
  });

  // docs/specs/leitor-de-pacotes-2.md, tarefa 19b: dois lados que discordam
  // sempre marcam. CEPs, ruas e números inventados.
  group('dois CEPs no mesmo pacote, nas duas ordens', () {
    const primeiro = '60999001';
    const segundo = '60999002';

    final naTabelaComRua = _evidence(
      '1',
      cep: primeiro,
      cepBairro: 'Benfica',
      street: 'Rua Inventada Qualquer',
      confirmed: true,
    );
    final foraDaTabela = _evidence('1', cep: segundo);

    test('CEP na tabela com a rua, depois outro fora dela: sem confirmação, '
        'e a unidade fica a do primeiro', () {
      final session = PackageSession()..add(naTabelaComRua);
      expect(session['1']!.bairroSource, BairroSource.cepStreet);

      final outcome = session.add(foraDaTabela);

      final entry = session['1']!;
      expect(outcome, ReadOutcome.completed);
      expect(entry.bairro, 'Benfica');
      expect(entry.bairroSource, BairroSource.cepOnly);
      expect(entry.checkReasons, [CheckReason.cepSemConfirmacao]);
      expect(entry.cep, primeiro);
      expect(entry.street, 'Rua Inventada Qualquer');
      expect(session.pacotesPorBairro, {'Benfica': 1});

      // O primeiro CEP com a rua de novo não tira a marca.
      session.add(naTabelaComRua);
      expect(session['1']!.bairroSource, BairroSource.cepOnly);
    });

    test('a ordem inversa continua sem confirmação', () {
      final session = PackageSession()
        ..add(foraDaTabela)
        ..add(naTabelaComRua);

      final entry = session['1']!;
      expect(entry.cep, primeiro);
      expect(entry.bairroSource, BairroSource.cepOnly);
    });

    test('outro CEP com o mesmo bairro não muda nada à vista, mas a rua que '
        'confirma depois não tira a marca', () {
      final session = PackageSession()
        ..add(
          _evidence(
            '1',
            cep: primeiro,
            cepBairro: 'Benfica',
            street: 'Rua Inventada Qualquer',
          ),
        );

      expect(
        session.add(_evidence('1', cep: segundo, cepBairro: 'Benfica')),
        ReadOutcome.repeated,
      );

      session.add(naTabelaComRua);
      final entry = session['1']!;
      expect(entry.streetConfirmed, isTrue);
      expect(entry.bairroSource, BairroSource.cepOnly);
    });

    test('dois CEPs diferentes: parada própria, nas duas ordens', () {
      final comPrimeiro = _evidence(
        '1',
        bairro: 'Papicu',
        cep: primeiro,
        number: '10',
      );
      final comSegundo = _evidence(
        '1',
        bairro: 'Papicu',
        cep: segundo,
        number: '10',
      );
      // Outro pacote no endereço do primeiro CEP.
      final vizinho = _evidence(
        '2',
        bairro: 'Papicu',
        cep: primeiro,
        number: '10',
      );

      for (final reads in [
        [comPrimeiro, comSegundo],
        [comSegundo, comPrimeiro],
      ]) {
        final session = PackageSession()
          ..add(vizinho)
          ..add(reads.first);
        expect(session['1']!.stopKey, isNotNull);
        expect(session.stops, reads.first == comPrimeiro ? 1 : 2);

        expect(session.add(reads.last), ReadOutcome.completed);
        expect(session['1']!.stopKey, isNull);
        expect(session.stops, 2);

        // Uma terceira leitura não traz a parada de volta.
        session.add(reads.first);
        expect(session['1']!.stopKey, isNull);
      }
    });

    test('o mesmo CEP duas vezes: a parada de sempre', () {
      final read = _evidence(
        '1',
        bairro: 'Papicu',
        cep: primeiro,
        number: '10',
      );
      final session = PackageSession()
        ..add(_evidence('2', bairro: 'Papicu', cep: primeiro, number: '10'))
        ..add(read);

      expect(session.add(read), ReadOutcome.repeated);
      expect(session['1']!.stopKey, '$primeiro 10');
      expect(session.stops, 1);
    });
  });

  // Tarefa 19b: o bairro impresso sem a âncora, diferente do da tabela, é
  // evidência do pacote, não só de um quadro.
  group('o bairro impresso sem a âncora, na sessão', () {
    const cep = '60999001';

    LabelRead semAncora({String? printed, bool confirmed = true}) => LabelRead(
      shipmentId: '1',
      type: PackageType.residencial,
      cep: cep,
      cepBairro: 'Aldeota',
      street: 'Rua Inventada Qualquer',
      streetConfirmed: confirmed,
      printedBairro: printed,
    );

    test('o quadro que não leu a linha do bairro não tira a marca, nas duas '
        'ordens', () {
      for (final reads in [
        [semAncora(printed: 'Papicu'), semAncora()],
        [semAncora(), semAncora(printed: 'Papicu')],
      ]) {
        final session = PackageSession();
        for (final read in reads) {
          session.add(read);
        }

        final entry = session['1']!;
        expect(entry.bairro, 'Aldeota');
        expect(entry.bairroSource, BairroSource.cepOnly);
        expect(entry.checkReasons, [CheckReason.cepSemConfirmacao]);
      }
    });

    test('impresso igual ao da tabela: confirmado pela rua', () {
      final session = PackageSession()
        ..add(semAncora(printed: 'Aldeota'))
        ..add(semAncora());

      expect(session['1']!.bairroSource, BairroSource.cepStreet);
    });

    test('um quadro que leu o impresso igual ao da tabela não esconde o '
        'diferente que outro leu, nas duas ordens', () {
      for (final reads in [
        [semAncora(printed: 'Aldeota'), semAncora(printed: 'Papicu')],
        [semAncora(printed: 'Papicu'), semAncora(printed: 'Aldeota')],
      ]) {
        final session = PackageSession();
        for (final read in reads) {
          session.add(read);
        }

        final entry = session['1']!;
        expect(entry.bairro, 'Aldeota');
        expect(entry.bairroSource, BairroSource.cepOnly);
        expect(entry.checkReasons, [CheckReason.cepSemConfirmacao]);
      }
    });

    test('a letra tocada não tira as marcas: nem o impresso, nem os dois '
        'CEPs', () {
      // O primeiro CEP com a rua confirmada e o número: sem marca nenhuma,
      // seria cepStreet e parada pela chave.
      LabelRead comRua(String id) => LabelRead(
        shipmentId: id,
        type: PackageType.residencial,
        cep: cep,
        houseNumber: '10',
        stopKey: '$cep 10',
        cepBairro: 'Aldeota',
        street: 'Rua Inventada Qualquer',
        streetConfirmed: true,
      );

      final session = PackageSession()
        // '1': só o impresso diferente.
        ..add(semAncora(printed: 'Papicu'))
        // '2': só os dois CEPs.
        ..add(comRua('2'))
        ..add(
          const LabelRead(
            shipmentId: '2',
            type: PackageType.residencial,
            cep: '60999002',
          ),
        )
        ..setType('1', PackageType.agencia)
        ..setType('2', PackageType.agencia)
        ..add(comRua('1'))
        ..add(comRua('2'));

      final impresso = session['1']!;
      expect(impresso.type, PackageType.agencia);
      expect(impresso.bairroSource, BairroSource.cepOnly);

      final doisCeps = session['2']!;
      expect(doisCeps.type, PackageType.agencia);
      expect(doisCeps.bairroSource, BairroSource.cepOnly);
      expect(doisCeps.stopKey, isNull);
    });

    test('o nome lido com a âncora, num quadro depois, decide como antes', () {
      final session = PackageSession()
        ..add(semAncora(printed: 'Papicu'))
        ..add(
          LabelRead(
            shipmentId: '1',
            type: PackageType.residencial,
            bairro: 'Papicu',
            rawBairro: 'Papicu',
            cep: cep,
            cepBairro: 'Aldeota',
          ),
        );

      final entry = session['1']!;
      expect(entry.bairroSource, BairroSource.conflict);
      expect(entry.candidates, ['Papicu', 'Aldeota']);
    });
  });
}
