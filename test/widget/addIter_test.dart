import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_easyloading/flutter_easyloading.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iter/model/newRouteModal.dart';
import 'package:iter/Utils/routeStyle.dart';
import 'package:iter/screens/addIter.dart';
import 'package:iter/widget/formParts.dart';
import 'package:iter/services/openWeather.dart';

import '../support/fakeUsageSink.dart';

/// O formulário de rota, na parte que a Sem Rota acrescentou.
///
/// A tela não tinha teste nenhum, e é onde mora a armadilha mais cara da
/// feature: `value` guarda o **líquido**, e um formulário que reabrisse com ele
/// aplicaria o percentual de novo a cada edição — R$ 250 virando R$ 100 e
/// depois R$ 40, sem exceção, sem log e sem teste vermelho.
///
/// Nada aqui toca Firestore nem rede: o percentual entra por `ruleLoader` e o
/// tempo por `weatherLoader`.
///
/// Os campos são achados por **chave**, nunca pela posição ("o primeiro
/// `TextFormField`", "a segunda `Image`"): o redesenho muda a ordem e a forma
/// de tudo, e um achador por posição quebraria sem nenhuma regra ter quebrado.

NewRouteModal _semRota({
  Company company = Company.mercadolivre,
  double grossValue = 250,
  int percent = 40,
}) {
  final payment = NoRoutePayment(
    grossValue: grossValue,
    percent: percent,
    appliedAt: '2026-06-15T10:00:00.000',
  );

  return NewRouteModal(
    id: 'r1',
    company: company,
    dateRoute: '15/06/2026',
    weekday: 1,
    status: StatusRoute.semRota,
    value: payment.paid,
    startAt: DateTime(2026, 6, 15, 8),
    noRoutePayment: payment,
    createdAt: '2026-06-15T08:00:00.000',
  );
}

/// Uma rota Concluída de verdade: com pacotes, paradas, bairro e insucesso.
///
/// Serve de ponto de partida para os testes de save porque a edição preenche a
/// hora de início — campo obrigatório que só a roleta do Cupertino escreve.
NewRouteModal _concluida() => NewRouteModal(
  id: 'r1',
  company: Company.mercadolivre,
  dateRoute: '15/06/2026',
  weekday: 1,
  status: StatusRoute.concluido,
  value: 250,
  packages: 120,
  stops: 45,
  adress: const ['Aldeota'],
  pacotesPorBairro: const {'Aldeota': 120},
  isInsucesso: true,
  insucessoQnt: 3,
  startAt: DateTime(2026, 6, 15, 8),
  createdAt: '2026-06-15T08:00:00.000',
);

Future<void> _pump(
  WidgetTester tester, {
  NewRouteModal? route,
  Future<int?> Function(Company)? ruleLoader,
  Future<void> Function(String, NewRouteModal)? saver,
  Future<CurrentWeather?> Function()? weatherLoader,
}) async {
  tester.view.physicalSize = const Size(1200, 3000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  // Desmonta o que houver antes: um `MaterialApp` novo por cima do anterior
  // reaproveita a `State` da tela montada, e o `initState` — que preenche o
  // formulário com a [route] — não roda de novo. Um teste que monta duas vezes
  // achava que reabria a rota gravada e estava olhando a tela de antes.
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(
    MaterialApp(
      home: AddIter(
        uid: 'u1',
        route: route,
        ruleLoader: ruleLoader ?? (_) async => 40,
        saver: saver,
        // Sem rede no teste: "não deu para saber", o caso que nunca vira sol.
        weatherLoader: weatherLoader ?? () async => null,
      ),
      // O caminho de salvamento passa por `EasyLoading.show`, e o overlay dele
      // é instalado por este builder — como em `main.dart`.
      builder: EasyLoading.init(),
    ),
  );
  await tester.pumpAndSettle();
}

/// Captura o que o formulário manda gravar, sem tocar no Firestore.
class _Gravacao {
  NewRouteModal? route;
  int chamadas = 0;

  Future<void> call(String uid, NewRouteModal saved) async {
    chamadas++;
    route = saved;
  }
}

Finder _key(String key) => find.byKey(Key(key));

/// O campo do valor.
Finder get _value => _key('route-value');

Future<void> _tapSave(WidgetTester tester) async {
  await tester.ensureVisible(_key('route-save'));
  await tester.tap(_key('route-save'));
  await tester.pumpAndSettle();
}

/// Abre o seletor de status.
Future<void> _openStatus(WidgetTester tester) async {
  await tester.ensureVisible(_key('route-status'));
  await tester.tap(_key('route-status'));
  await tester.pumpAndSettle();
}

/// Escolhe um status.
Future<void> _pickStatus(WidgetTester tester, StatusRoute status) async {
  await _openStatus(tester);
  await tester.tap(_key('route-status-${status.name}').last);
  await tester.pumpAndSettle();
}

/// Escolhe a empresa.
Future<void> _pickCompany(WidgetTester tester, Company company) async {
  await tester.ensureVisible(_key('route-company-${company.name}'));
  await tester.tap(_key('route-company-${company.name}'));
  await tester.pumpAndSettle();
}

/// Toca na hora de início e fecha a roleta sem girar: a tela já escreveu a
/// hora que a roleta mostra.
Future<void> _touchStart(WidgetTester tester) async {
  await tester.ensureVisible(_key('route-start'));
  await tester.tap(_key('route-start'));
  await tester.pumpAndSettle();
  await tester.tapAt(const Offset(10, 10));
  await tester.pumpAndSettle();
}

/// Digita num campo achado pela chave.
Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.ensureVisible(_key(key));
  await tester.enterText(_key(key), text);
  await tester.pump();
}

/// Leva o insucesso até [count] pelo contador; 0 é nenhum.
Future<void> _setFailures(WidgetTester tester, int count) async {
  int current() =>
      int.parse(tester.widget<Text>(_key('route-failures-count')).data!);

  await tester.ensureVisible(_key('route-failures-count'));
  while (current() < count) {
    await tester.tap(_key('route-failures-plus'));
    await tester.pump();
  }
  while (current() > count) {
    await tester.tap(_key('route-failures-minus'));
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

String _line(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('no-route-line'))).data!;

String _valueField(WidgetTester tester) =>
    tester.widget<TextFormField>(_value).controller!.text;

void main() {
  group('o menu de status', () {
    testWidgets('tem os cinco, e o rótulo vem de statusLabel', (tester) async {
      await _pump(tester);

      await _openStatus(tester);

      for (final label in [
        'Agendado',
        'Em rota',
        'Concluído',
        'Pago',
        'Sem Rota',
      ]) {
        expect(find.text(label), findsWidgets, reason: '$label sumiu do menu');
      }
    });

    testWidgets('o botão ganha o verbo do status escolhido', (tester) async {
      await _pump(tester);
      expect(find.text('AGENDAR ROTA'), findsOneWidget);

      await _pickStatus(tester, StatusRoute.semRota);

      // "Desconhecido Rota" é o que apareceria com o `default` que existia no
      // switch sobre String.
      expect(find.text('REGISTRAR IDA SEM ROTA'), findsOneWidget);
      expect(find.textContaining('Desconhecido'), findsNothing);
    });

    testWidgets('editando, o botão salva, qualquer que seja o status', (
      tester,
    ) async {
      await _pump(tester, route: _concluida());
      expect(find.text('SALVAR ALTERAÇÕES'), findsOneWidget);

      await _pickStatus(tester, StatusRoute.pago);

      expect(find.text('SALVAR ALTERAÇÕES'), findsOneWidget);
    });

    testWidgets('a folha diz o que cada status significa, e marca o atual', (
      tester,
    ) async {
      await _pump(tester, route: _concluida());
      await _openStatus(tester);

      expect(find.text('Em que pé está a rota?'), findsOneWidget);
      for (final value in StatusRoute.values) {
        final tile = _key('route-status-${value.name}');
        expect(
          find.descendant(of: tile, matching: find.text(statusMeaning(value))),
          findsOneWidget,
          reason: 'a folha não explica ${statusLabel(value)}',
        );
        expect(
          find.descendant(of: tile, matching: find.byIcon(Icons.check)),
          value == StatusRoute.concluido ? findsOneWidget : findsNothing,
        );
      }
    });

    testWidgets('escolher na folha troca a faixa', (tester) async {
      await _pump(tester, route: _concluida());

      await _pickStatus(tester, StatusRoute.pago);

      expect(
        tester.widget<Text>(_key('route-status-label')).data,
        statusLabel(StatusRoute.pago),
      );
      expect(find.text('Em que pé está a rota?'), findsNothing);
    });
  });

  group('a linha do valor líquido', () {
    testWidgets('só existe na Sem Rota', (tester) async {
      await _pump(tester);

      expect(find.byKey(const Key('no-route-line')), findsNothing);

      await _pickStatus(tester, StatusRoute.semRota);
      expect(find.byKey(const Key('no-route-line')), findsOneWidget);

      await _pickStatus(tester, StatusRoute.pago);
      expect(find.byKey(const Key('no-route-line')), findsNothing);
    });

    testWidgets('mostra a empresa, o percentual e o que entra no bolso', (
      tester,
    ) async {
      await _pump(tester, ruleLoader: (_) async => 40);

      await tester.enterText(_value, '25000');
      await _pickStatus(tester, StatusRoute.semRota);

      expect(_line(tester), 'Sem rota: a Mercado Livre paga 40% → R\$ 100,00');
    });

    testWidgets('acompanha a digitação em vez de ficar um caractere atrás', (
      tester,
    ) async {
      // Sem `onChanged` no campo, nada reconstrói a tela enquanto se digita: a
      // linha nasceria certa e mostraria R$ 25,00 para quem digitou 250.
      await _pump(tester, ruleLoader: (_) async => 40);
      await _pickStatus(tester, StatusRoute.semRota);

      await tester.enterText(_value, '25000');
      await tester.pump();
      expect(_line(tester), contains('R\$ 100,00'));

      await tester.enterText(_value, '50000');
      await tester.pump();
      expect(_line(tester), contains('R\$ 200,00'));
    });

    testWidgets('sem valor digitado, pede o valor em vez de mostrar zero', (
      tester,
    ) async {
      await _pump(tester);
      await _pickStatus(tester, StatusRoute.semRota);

      expect(_line(tester), contains('Informe o valor cheio'));
    });

    testWidgets('enquanto a busca está em voo, NÃO acusa falta de regra', (
      tester,
    ) async {
      // O caso mais provável dos quatro: numa conexão ruim a leitura demora
      // segundos, e a primeira leitura desta coleção num aparelho nunca vem do
      // cache. Cair na frase final aqui mandaria cadastrar no console uma regra
      // que existe e está chegando — em vermelho.
      final resposta = Completer<int?>();
      await _pump(tester, ruleLoader: (_) => resposta.future);

      await tester.enterText(_value, '25000');
      await _pickStatus(tester, StatusRoute.semRota);

      expect(_line(tester), 'Buscando a regra de pagamento…');
      expect(_line(tester), isNot(contains('cadastrada')));

      resposta.complete(40);
      await tester.pumpAndSettle();

      expect(_line(tester), contains('paga 40% → R\$ 100,00'));
    });

    testWidgets('durante a busca o save não grava nem libera', (tester) async {
      final resposta = Completer<int?>();
      final gravacao = _Gravacao();
      await _pump(
        tester,
        route: _concluida(),
        ruleLoader: (_) => resposta.future,
        saver: gravacao.call,
      );

      await _pickStatus(tester, StatusRoute.semRota);
      await _tapSave(tester);

      expect(gravacao.chamadas, 0);

      resposta.complete(40);
      await tester.pumpAndSettle();
    });

    testWidgets('empresa sem regra diz o que falta cadastrar', (tester) async {
      // A Shopee não tem documento em `norouterule`.
      await _pump(tester, ruleLoader: (_) async => null);
      await tester.enterText(_value, '25000');
      await _pickStatus(tester, StatusRoute.semRota);

      expect(_line(tester), contains('Sem regra de pagamento cadastrada'));
    });

    testWidgets('falha de leitura NÃO vira "sem regra cadastrada"', (
      tester,
    ) async {
      // A distinção que a feature inteira depende: um manda cadastrar no
      // console, o outro manda tentar de novo. Offline é o caso comum — a
      // primeira leitura desta coleção nunca vem do cache.
      await _pump(
        tester,
        ruleLoader: (_) async => throw Exception('sem rede'),
      );
      await tester.enterText(_value, '25000');
      await _pickStatus(tester, StatusRoute.semRota);

      expect(_line(tester), contains('Não foi possível ler a regra'));
      expect(_line(tester), isNot(contains('cadastrada')));
    });

    testWidgets('trocar de empresa rebusca a regra', (tester) async {
      // O seletor de empresa são três `GestureDetector` separados. Instrumentar
      // dois e esquecer um deixaria o percentual da empresa anterior na tela e
      // no documento gravado.
      await _pump(
        tester,
        ruleLoader: (company) async =>
            company == Company.amazon ? 100 : 40,
      );

      await tester.enterText(_value, '25000');
      await _pickStatus(tester, StatusRoute.semRota);
      expect(_line(tester), contains('Mercado Livre paga 40%'));

      await _pickCompany(tester, Company.amazon);
      await tester.pumpAndSettle();

      expect(_line(tester), contains('Amazon paga 100%'));
      expect(_line(tester), contains('R\$ 250,00'));

      await _pickCompany(tester, Company.shopee);
      await tester.pumpAndSettle();

      expect(_line(tester), contains('Shopee paga 40%'));
    });
  });

  group('editar uma ida já gravada', () {
    testWidgets('O TESTE DO PERCENTUAL APLICADO DUAS VEZES: reabre com o '
        'valor CHEIO', (tester) async {
      // `route.value` é R$ 100 (o líquido). Se o campo abrisse com ele, salvar
      // sem tocar em nada gravaria R$ 40 — e de novo R$ 16 na edição seguinte.
      await _pump(tester, route: _semRota());

      expect(_valueField(tester), 'R\$ 250,00');
    });

    testWidgets('a linha usa o percentual CONGELADO, não o de hoje', (
      tester,
    ) async {
      // O pilar do app. A regra global virou 30 desde junho; a ida de junho
      // continua valendo 40%.
      await _pump(tester, route: _semRota(), ruleLoader: (_) async => 30);

      expect(_line(tester), 'Sem rota: a Mercado Livre paga 40% → R\$ 100,00');
    });

    testWidgets('editar funciona mesmo com a leitura da regra falhando', (
      tester,
    ) async {
      // O bloco congelado já responde qual percentual vale, então corrigir uma
      // rota antiga offline não pode ficar impossível.
      await _pump(
        tester,
        route: _semRota(),
        ruleLoader: (_) async => throw Exception('sem rede'),
      );

      expect(_line(tester), contains('paga 40%'));
      expect(_line(tester), contains('R\$ 100,00'));
    });

    testWidgets('trocar de empresa larga o percentual congelado', (
      tester,
    ) async {
      // O percentual do Mercado Livre não descreve uma ida da Amazon.
      await _pump(
        tester,
        route: _semRota(),
        ruleLoader: (company) async =>
            company == Company.amazon ? 100 : 40,
      );

      await _pickCompany(tester, Company.amazon);
      await tester.pumpAndSettle();

      expect(_line(tester), contains('Amazon paga 100%'));
      expect(_line(tester), contains('R\$ 250,00'));
    });

    testWidgets('salvar sem tocar em nada NÃO reaplica o percentual', (
      tester,
    ) async {
      // O ciclo completo da armadilha: reabrir uma ida de R$ 250 (gravada como
      // R$ 100) e salvar. Se o campo tivesse reaberto com o líquido, ou se o
      // save gravasse `gross` em vez de `payment.paid`, isto daria R$ 40.
      final gravacao = _Gravacao();
      await _pump(
        tester,
        route: _semRota(),
        ruleLoader: (_) async => 40,
        saver: gravacao.call,
      );

      await _tapSave(tester);

      expect(gravacao.chamadas, 1);
      expect(gravacao.route!.value, 100.0);
      expect(gravacao.route!.noRoutePayment!.grossValue, 250.0);
      expect(gravacao.route!.noRoutePayment!.percent, 40);
      // A invariante, em igualdade exata.
      expect(gravacao.route!.value, gravacao.route!.noRoutePayment!.paid);
    });

    testWidgets('salvar duas vezes seguidas não compõe o desconto', (
      tester,
    ) async {
      // O defeito era composto: cada edição aplicava de novo. Salvar, reabrir o
      // que foi gravado e salvar outra vez tem de dar o mesmo número.
      final primeira = _Gravacao();
      await _pump(
        tester,
        route: _semRota(),
        ruleLoader: (_) async => 40,
        saver: primeira.call,
      );
      await _tapSave(tester);

      final segunda = _Gravacao();
      await _pump(
        tester,
        route: primeira.route,
        ruleLoader: (_) async => 40,
        saver: segunda.call,
      );
      await _tapSave(tester);

      expect(segunda.route!.value, 100.0);
      expect(segunda.route!.noRoutePayment!.grossValue, 250.0);
    });

    testWidgets('o percentual congelado é o que vai para o banco', (
      tester,
    ) async {
      // A regra global virou 30; a ida de junho continua gravando 40%.
      final gravacao = _Gravacao();
      await _pump(
        tester,
        route: _semRota(),
        ruleLoader: (_) async => 30,
        saver: gravacao.call,
      );

      await _tapSave(tester);

      expect(gravacao.route!.noRoutePayment!.percent, 40);
      expect(gravacao.route!.value, 100.0);
      expect(
        gravacao.route!.noRoutePayment!.appliedAt,
        '2026-06-15T10:00:00.000',
      );
    });

    testWidgets('trocar de Sem Rota para Pago larga o bloco e o valor cheio', (
      tester,
    ) async {
      // Sem isto, uma rota `pago` ficaria com `value` líquido e um bloco vivo —
      // e reabrir mostraria o valor cheio num status que não aplica percentual.
      final gravacao = _Gravacao();
      await _pump(tester, route: _semRota(), saver: gravacao.call);

      await _pickStatus(tester, StatusRoute.pago);
      await _tapSave(tester);

      expect(gravacao.route!.noRoutePayment, isNull);
      // O campo mostra R$ 250,00 e é isso que a rota paga passa a valer.
      expect(gravacao.route!.value, 250.0);
    });
  });

  group('o que o save recusa', () {
    testWidgets('empresa sem regra não grava nada', (tester) async {
      final gravacao = _Gravacao();
      await _pump(
        tester,
        route: _concluida(),
        ruleLoader: (_) async => null,
        saver: gravacao.call,
      );

      await _pickStatus(tester, StatusRoute.semRota);
      await _tapSave(tester);

      expect(gravacao.chamadas, 0);
    });

    testWidgets('falha de leitura também não grava', (tester) async {
      final gravacao = _Gravacao();
      await _pump(
        tester,
        route: _concluida(),
        ruleLoader: (_) async => throw Exception('sem rede'),
        saver: gravacao.call,
      );

      await _pickStatus(tester, StatusRoute.semRota);
      await _tapSave(tester);

      expect(gravacao.chamadas, 0);
    });

    testWidgets('a rota normal continua salvando normalmente', (tester) async {
      final uso = await fakeTelemetry(tester);
      // O contrapeso dos dois acima: os guardas novos só valem na Sem Rota.
      final gravacao = _Gravacao();
      await _pump(
        tester,
        route: _concluida(),
        ruleLoader: (_) async => null,
        saver: gravacao.call,
      );

      await _tapSave(tester);

      expect(gravacao.chamadas, 1);
      expect(gravacao.route!.value, 250.0);
      expect(gravacao.route!.packages, 120);
      expect(uso.events, hasLength(1));
      expect(uso.events.single.$1, 'rota_salva');
      expect(uso.events.single.$2, {
        'modo': 'editar',
        'empresa': gravacao.route!.company.name,
        'status': 'concluido',
      });
    });
  });

  group('campos que não existem numa ida sem rota', () {
    testWidgets('pacotes, paradas, bairros e insucesso não são gravados', (
      tester,
    ) async {
      // Reabrir uma rota Concluída com 120 pacotes e trocar para Sem Rota:
      // `_fillFromRoute` deixou os controllers cheios, e sem a guarda o card
      // passaria a exibir "Pacotes: 120" embaixo do chip "Sem Rota".
      final gravacao = _Gravacao();
      await _pump(
        tester,
        route: _concluida(),
        ruleLoader: (_) async => 40,
        saver: gravacao.call,
      );

      await _pickStatus(tester, StatusRoute.semRota);
      await _tapSave(tester);

      final salva = gravacao.route!;
      expect(salva.status, StatusRoute.semRota);
      expect(salva.value, 100.0);
      expect(salva.packages, isNull);
      expect(salva.stops, isNull);
      expect(salva.adress, isEmpty);
      expect(salva.isInsucesso, isFalse);
      expect(salva.insucessoQnt, isNull);
      expect(salva.insucessoPorBairro, isEmpty);
      expect(salva.pacotesPorBairro, isEmpty);
    });
  });

  group('a medição do leitor de pacotes', () {
    // A tela não mostra `pacotesPorBairro` — e é exatamente por isso que pode
    // apagá-lo sem ninguém ver: o save é um `set` do documento inteiro.
    NewRouteModal lida() => NewRouteModal(
      id: 'r1',
      company: Company.mercadolivre,
      dateRoute: '15/06/2026',
      weekday: 1,
      status: StatusRoute.andamento,
      value: 250,
      packages: 48,
      stops: 30,
      adress: const ['Aeroporto', 'Vila União'],
      pacotesPorBairro: const {'Aeroporto': 40, 'Vila União': 8},
      startAt: DateTime(2026, 6, 15, 8),
      createdAt: '2026-06-15T08:00:00.000',
    );

    testWidgets('salvar sem tocar em nada mantém', (tester) async {
      final gravacao = _Gravacao();
      await _pump(tester, route: lida(), saver: gravacao.call);

      await _tapSave(tester);

      expect(gravacao.route!.pacotesPorBairro, {
        'Aeroporto': 40,
        'Vila União': 8,
      });
    });

    testWidgets('concluir a rota lida mantém', (tester) async {
      // O caminho que passa por `withProvision` com provisão calculada: é aqui
      // que a rota vira dado de gráfico, e é aqui que um campo esquecido some.
      final gravacao = _Gravacao();
      await _pump(tester, route: lida(), saver: gravacao.call);

      await _pickStatus(tester, StatusRoute.concluido);
      await _tapSave(tester);

      expect(gravacao.route!.status, StatusRoute.concluido);
      expect(gravacao.route!.pacotesPorBairro, {
        'Aeroporto': 40,
        'Vila União': 8,
      });
    });

    testWidgets('baixar Pacotes corta a partir do bairro de menos pacotes', (
      tester,
    ) async {
      // A remoção de um bairro passa pela mesma `reconcileDistribution`, que
      // tem os próprios testes; aqui o que se prova é a fiação com a tela.
      final gravacao = _Gravacao();
      await _pump(tester, route: lida(), saver: gravacao.call);

      await _type(tester, 'route-packages', '44');
      await _tapSave(tester);

      expect(gravacao.route!.packages, 44);
      expect(gravacao.route!.pacotesPorBairro, {
        'Aeroporto': 40,
        'Vila União': 4,
      });
    });
  });

  group('reabrir', () {
    testWidgets('rota normal reabre com o próprio valor', (tester) async {
      final paga = NewRouteModal(
        id: 'r1',
        company: Company.amazon,
        dateRoute: '15/06/2026',
        weekday: 1,
        status: StatusRoute.pago,
        value: 250,
        startAt: DateTime(2026, 6, 15, 8),
        createdAt: '2026-06-15T08:00:00.000',
      );

      await _pump(tester, route: paga);

      // O campo é o valor da rota, e não o "cheio", fora da Sem Rota.
      expect(find.text('VALOR DA ROTA'), findsOneWidget);
      expect(find.byKey(const Key('no-route-line')), findsNothing);
    });
  });

  group('a empresa', () {
    testWidgets('a tocada é a gravada', (tester) async {
      final gravacao = _Gravacao();
      await _pump(tester, route: _concluida(), saver: gravacao.call);

      await _pickCompany(tester, Company.amazon);
      await _tapSave(tester);

      expect(gravacao.route!.company, Company.amazon);
    });
  });

  group('data e horário', () {
    testWidgets('a edição grava a data e a hora com que reabriu', (
      tester,
    ) async {
      final gravacao = _Gravacao();
      await _pump(tester, route: _concluida(), saver: gravacao.call);

      await _tapSave(tester);

      final saved = gravacao.route!;
      expect(saved.dateRoute, '15/06/2026');
      expect(saved.weekday, DateTime(2026, 6, 15).weekday);
      expect(saved.startAt, DateTime(2026, 6, 15, 8));
      expect(saved.endAt, isNull);
    });

    // 22:00 → 02:00 é uma rota de 4h, não de -20h: `RouteTime.resolveEnd`.
    testWidgets('fim antes do início termina no dia seguinte', (tester) async {
      final gravacao = _Gravacao();
      final noturna = NewRouteModal(
        id: 'r1',
        company: Company.amazon,
        dateRoute: '15/06/2026',
        weekday: 1,
        status: StatusRoute.concluido,
        value: 180,
        startAt: DateTime(2026, 6, 15, 22),
        endAt: DateTime(2026, 6, 16, 2),
        createdAt: '2026-06-15T08:00:00.000',
      );
      await _pump(tester, route: noturna, saver: gravacao.call);

      expect(
        tester.widget<TextFormField>(_key('route-end')).controller!.text,
        '02:00',
      );
      await _tapSave(tester);

      expect(gravacao.route!.endAt, DateTime(2026, 6, 16, 2));
    });

    testWidgets('sem hora de início não grava', (tester) async {
      final uso = await fakeTelemetry(tester);
      final gravacao = _Gravacao();
      await _pump(tester, saver: gravacao.call);

      await tester.enterText(_value, '25000');
      await _tapSave(tester);

      expect(gravacao.chamadas, 0);
      expect(uso.events, isEmpty);
      expect(find.text('Informe a hora de início'), findsOneWidget);
    });

    // Fechar a roleta sem girar não pode deixar o campo vazio com uma hora
    // aparecendo na tela.
    testWidgets('tocar no início já escreve a hora que a roleta mostra', (
      tester,
    ) async {
      final gravacao = _Gravacao();
      await _pump(tester, saver: gravacao.call);

      await tester.enterText(_value, '25000');
      await _touchStart(tester);
      final shown = tester
          .widget<TextFormField>(_key('route-start'))
          .controller!
          .text;
      expect(shown, matches(RegExp(r'^\d\d:\d\d$')));

      await _tapSave(tester);

      final start = gravacao.route!.startAt;
      expect(
        '${start.hour.toString().padLeft(2, '0')}:'
        '${start.minute.toString().padLeft(2, '0')}',
        shown,
      );
    });
  });

  group('KM, pacotes e paradas', () {
    testWidgets('chegam ao banco, com vírgula no KM', (tester) async {
      final gravacao = _Gravacao();
      await _pump(tester, route: _concluida(), saver: gravacao.call);

      await _type(tester, 'route-km-start', '48210');
      await _type(tester, 'route-km-end', '48273,5');
      await _type(tester, 'route-stops', '40');
      await _tapSave(tester);

      final saved = gravacao.route!;
      expect(saved.kmInitial, 48210);
      expect(saved.kmFinal, 48273.5);
      expect(saved.packages, 120);
      expect(saved.stops, 40);
    });

    testWidgets('KM inicial sem o final não grava', (tester) async {
      final gravacao = _Gravacao();
      await _pump(tester, route: _concluida(), saver: gravacao.call);

      await _type(tester, 'route-km-start', '48210');
      await _tapSave(tester);

      expect(gravacao.chamadas, 0);
      expect(find.text('Informe o KM final'), findsOneWidget);
    });

    testWidgets('pacotes sem paradas não grava', (tester) async {
      final gravacao = _Gravacao();
      await _pump(tester, route: _concluida(), saver: gravacao.call);

      await _type(tester, 'route-stops', '');
      await _tapSave(tester);

      expect(gravacao.chamadas, 0);
      expect(find.text('Informe as paradas'), findsOneWidget);
    });
  });

  group('o tempo', () {
    Future<NewRouteModal> saveNew(
      WidgetTester tester,
      Future<CurrentWeather?> Function() loader, {
      Future<void> Function()? before,
    }) async {
      final gravacao = _Gravacao();
      await _pump(tester, saver: gravacao.call, weatherLoader: loader);
      await before?.call();
      await tester.enterText(_value, '25000');
      await _touchStart(tester);
      await _tapSave(tester);
      return gravacao.route!;
    }

    testWidgets('a rota nova grava o tempo que a busca trouxe', (tester) async {
      final saved = await saveNew(
        tester,
        () async => const CurrentWeather(type: WeatherType.rain),
      );

      expect(saved.weather, 'rain');
    });

    // "Não deu para saber" e "céu limpo" desenhando o mesmo sol foi o que
    // escondeu uma busca quebrada por meses.
    testWidgets('busca sem resposta não grava tempo, nunca o sol', (
      tester,
    ) async {
      final saved = await saveNew(tester, () async => null);

      expect(saved.weather, isNull);
    });

    // A busca só sabe o céu de agora: na rota de semana passada, ela trocaria
    // um dado certo por um errado.
    testWidgets('editar não busca, e grava o tempo que estava gravado', (
      tester,
    ) async {
      var buscas = 0;
      final gravacao = _Gravacao();
      final nublada = NewRouteModal(
        id: 'r1',
        company: Company.mercadolivre,
        dateRoute: '15/06/2026',
        weekday: 1,
        status: StatusRoute.concluido,
        value: 250,
        weather: 'clouds',
        startAt: DateTime(2026, 6, 15, 8),
        createdAt: '2026-06-15T08:00:00.000',
      );
      await _pump(
        tester,
        route: nublada,
        saver: gravacao.call,
        weatherLoader: () async {
          buscas++;
          return const CurrentWeather(type: WeatherType.clear);
        },
      );

      await _tapSave(tester);

      expect(buscas, 0);
      expect(gravacao.route!.weather, 'clouds');
    });

    testWidgets('a escolha na mão vence a busca que chega depois', (
      tester,
    ) async {
      final busca = Completer<CurrentWeather?>();
      final saved = await saveNew(
        tester,
        () => busca.future,
        before: () async {
          await tester.ensureVisible(_key('route-weather'));
          await tester.tap(_key('route-weather'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Chuva'));
          await tester.pumpAndSettle();
          busca.complete(const CurrentWeather(type: WeatherType.clear));
          await tester.pumpAndSettle();
        },
      );

      expect(saved.weather, 'rain');
    });
  });

  group('insucesso', () {
    // Com um bairro só não há o que distribuir: todos são dele, e a
    // atribuição é exata sem custar um toque.
    testWidgets('um bairro só leva todos os insucessos', (tester) async {
      final gravacao = _Gravacao();
      await _pump(tester, route: _concluida(), saver: gravacao.call);

      await _tapSave(tester);

      final saved = gravacao.route!;
      expect(saved.isInsucesso, isTrue);
      expect(saved.insucessoQnt, 3);
      expect(saved.insucessoPorBairro, {'Aldeota': 3});
    });

    testWidgets('mudar a quantidade chega ao banco', (tester) async {
      final gravacao = _Gravacao();
      await _pump(tester, route: _concluida(), saver: gravacao.call);

      await _setFailures(tester, 5);
      await _tapSave(tester);

      expect(gravacao.route!.insucessoQnt, 5);
      expect(gravacao.route!.insucessoPorBairro, {'Aldeota': 5});
    });

    testWidgets('sem insucesso grava falso, sem quantidade e sem bairro', (
      tester,
    ) async {
      final gravacao = _Gravacao();
      await _pump(tester, route: _concluida(), saver: gravacao.call);

      await _setFailures(tester, 0);
      await _tapSave(tester);

      final saved = gravacao.route!;
      expect(saved.isInsucesso, isFalse);
      expect(saved.insucessoQnt, isNull);
      expect(saved.insucessoPorBairro, isEmpty);
    });
  });

  group('a cabeça', () {
    testWidgets('o ✓ e o leitor de tela seguem a empresa escolhida', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester);

      Finder check(Company c) => find.descendant(
        of: _key('route-company-${c.name}'),
        matching: _key('route-company-check'),
      );
      expect(check(Company.mercadolivre), findsOneWidget);
      expect(check(Company.amazon), findsNothing);

      await _pickCompany(tester, Company.amazon);

      expect(check(Company.mercadolivre), findsNothing);
      expect(check(Company.amazon), findsOneWidget);
      // O logo não diz nada ao leitor de tela: o ladrilho diz o nome, que é
      // um botão, e se está escolhido.
      expect(
        tester.getSemantics(find.bySemanticsLabel('Amazon')),
        isSemantics(
          label: 'Amazon',
          isButton: true,
          isSelected: true,
          hasTapAction: true,
        ),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Mercado Livre')),
        isSemantics(label: 'Mercado Livre', isSelected: false),
      );
      semantics.dispose();
    });

    testWidgets('na Sem Rota o rótulo é o valor cheio', (tester) async {
      await _pump(tester, route: _concluida());
      expect(find.text('VALOR DA ROTA'), findsOneWidget);

      await _pickStatus(tester, StatusRoute.semRota);
      expect(find.text('VALOR CHEIO DA ROTA'), findsOneWidget);

      await _pickStatus(tester, StatusRoute.concluido);
      expect(find.text('VALOR DA ROTA'), findsOneWidget);
    });

    // O vermelho do Material sobre o azul tem contraste perto de 1:1.
    testWidgets('valor vazio: o erro aparece branco, dentro da cabeça', (
      tester,
    ) async {
      await _pump(tester);

      await _tapSave(tester);

      expect(
        find.widgetWithText(FormHeadError, 'Informe o valor da rota'),
        findsOneWidget,
      );
    });

    Finder lineAsError() => find.ancestor(
      of: _key('no-route-line'),
      matching: find.byType(FormHeadError),
    );

    // A regra que falta impede salvar: lê-se como o erro do valor.
    testWidgets('a regra que falta é erro da cabeça', (tester) async {
      await _pump(tester, ruleLoader: (_) async => null);
      await tester.enterText(_value, '25000');
      await _pickStatus(tester, StatusRoute.semRota);

      expect(_line(tester), contains('Sem regra de pagamento cadastrada'));
      expect(lineAsError(), findsOneWidget);
    });

    testWidgets('o pagamento resolvido é texto, não erro', (tester) async {
      await _pump(tester);
      await tester.enterText(_value, '25000');
      await _pickStatus(tester, StatusRoute.semRota);

      expect(_line(tester), contains('paga 40%'));
      expect(lineAsError(), findsNothing);
    });

    // A linha diz "Tente de novo", e escolher Sem Rota outra vez é como se
    // tenta sem trocar de empresa: o menu de antes já relia a regra assim.
    testWidgets('escolher Sem Rota de novo relê a regra que falhou', (
      tester,
    ) async {
      var leituras = 0;
      await _pump(
        tester,
        ruleLoader: (_) async {
          leituras++;
          if (leituras == 1) throw Exception('sem rede');
          return 40;
        },
      );
      await tester.enterText(_value, '25000');
      await _pickStatus(tester, StatusRoute.semRota);
      expect(_line(tester), contains('Não foi possível ler a regra'));

      await _pickStatus(tester, StatusRoute.semRota);

      expect(leituras, 2);
      expect(_line(tester), contains('paga 40%'));
    });
  });

  group('quando', () {
    NewRouteModal timed(DateTime start, DateTime? end, {String? weather}) =>
        NewRouteModal(
          id: 'r1',
          company: Company.amazon,
          dateRoute:
              '${start.day.toString().padLeft(2, '0')}/'
              '${start.month.toString().padLeft(2, '0')}/${start.year}',
          weekday: start.weekday,
          status: StatusRoute.concluido,
          value: 180,
          weather: weather,
          startAt: start,
          endAt: end,
          createdAt: '2026-06-15T08:00:00.000',
        );

    String? duration(WidgetTester tester) {
      final found = _key('route-duration');
      return found.evaluate().isEmpty ? null : tester.widget<Text>(found).data;
    }

    String weatherText(WidgetTester tester) =>
        tester.widget<Text>(_key('route-weather-label')).data!;

    testWidgets('a data diz o dia da semana', (tester) async {
      await _pump(tester, route: _concluida());

      expect(
        find.descendant(
          of: _key('route-date'),
          matching: find.text('15/06/2026 · segunda'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('a rota nova começa hoje, e diz isso', (tester) async {
      await _pump(tester);

      expect(
        find.descendant(
          of: _key('route-date'),
          matching: find.textContaining(' · hoje'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('a duração sai do início e do fim', (tester) async {
      await _pump(
        tester,
        route: timed(DateTime(2026, 6, 15, 8), DateTime(2026, 6, 15, 14, 30)),
      );

      expect(duration(tester), '6h30 de rota');
    });

    // A mesma conta do save: 22:00 → 02:00 é uma rota de 4h, não de -20h.
    testWidgets('o fim que vira o dia avisa que termina no dia seguinte', (
      tester,
    ) async {
      await _pump(
        tester,
        route: timed(DateTime(2026, 6, 15, 22), DateTime(2026, 6, 16, 2)),
      );

      expect(duration(tester), '4h de rota · termina no dia seguinte');
    });

    // As caixas têm meia largura. Numa linha só, o erro do início saía
    // "Informe a hora …" e, a 2×, a dica do fim saía "ao te…". O texto inteiro
    // existe no widget mesmo cortado, então o que se testa é a causa: os dois
    // podem quebrar, em todas as caixas.
    testWidgets('erro e dica das caixas podem quebrar a linha', (tester) async {
      await _pump(tester);

      for (final key in [
        'route-start',
        'route-end',
        'route-km-start',
        'route-km-end',
        'route-packages',
        'route-stops',
      ]) {
        final field = tester.widget<TextField>(
          find.descendant(of: _key(key), matching: find.byType(TextField)),
        );
        expect(field.decoration!.errorMaxLines, greaterThan(1), reason: key);
        expect(field.decoration!.hintMaxLines, greaterThan(1), reason: key);
      }
    });

    testWidgets('sem fim, não há duração a dizer', (tester) async {
      await _pump(tester, route: _concluida());

      expect(duration(tester), isNull);
    });

    testWidgets('a busca traz o céu, e diz que é o de agora', (tester) async {
      await _pump(
        tester,
        weatherLoader: () async => const CurrentWeather(type: WeatherType.rain),
      );

      expect(weatherText(tester), 'Chuva');
      expect(find.text('Consultado agora, no horário da rota'), findsOneWidget);
    });

    // "Não deu para saber" e "céu limpo" desenhando o mesmo sol foi o que
    // escondeu uma busca quebrada por meses.
    testWidgets('a busca sem resposta não deu para saber, nunca sol', (
      tester,
    ) async {
      await _pump(tester, weatherLoader: () async => null);

      expect(weatherText(tester), 'Não deu para saber');
      expect(find.text('Sol'), findsNothing);
    });

    testWidgets('enquanto a busca não volta, está consultando', (tester) async {
      final busca = Completer<CurrentWeather?>();
      await _pump(tester, weatherLoader: () => busca.future);

      expect(weatherText(tester), 'Consultando…');

      busca.complete(null);
      await tester.pumpAndSettle();

      expect(weatherText(tester), 'Não deu para saber');
    });

    testWidgets('sem informar é uma escolha, não uma falha', (tester) async {
      await _pump(
        tester,
        weatherLoader: () async =>
            const CurrentWeather(type: WeatherType.clear),
      );

      await tester.ensureVisible(_key('route-weather'));
      await tester.tap(_key('route-weather'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sem informar'));
      await tester.pumpAndSettle();

      expect(weatherText(tester), 'Sem informar');
      expect(find.text('Consultado agora, no horário da rota'), findsNothing);
    });

    testWidgets('editar mostra o tempo gravado, sem a dica da busca', (
      tester,
    ) async {
      await _pump(
        tester,
        route: timed(DateTime(2026, 6, 15, 8), null, weather: 'clouds'),
      );

      expect(weatherText(tester), 'Nublado');
      expect(find.text('Consultado agora, no horário da rota'), findsNothing);
    });

    testWidgets('editar uma rota gravada sem tempo diz que não há', (
      tester,
    ) async {
      await _pump(tester, route: _concluida());

      expect(weatherText(tester), 'Não registrado');
    });
  });

  group('para os gráficos', () {
    NewRouteModal measured({
      double? kmInitial,
      double? kmFinal,
      List<String> bairros = const [],
      bool? isInsucesso,
      int? insucessoQnt,
    }) => NewRouteModal(
      id: 'r1',
      company: Company.mercadolivre,
      dateRoute: '15/06/2026',
      weekday: 1,
      status: StatusRoute.concluido,
      value: 250,
      kmInitial: kmInitial,
      kmFinal: kmFinal,
      adress: bairros,
      isInsucesso: isInsucesso,
      insucessoQnt: insucessoQnt,
      startAt: DateTime(2026, 6, 15, 8),
      createdAt: '2026-06-15T08:00:00.000',
    );

    String field(WidgetTester tester, String key) =>
        tester.widget<TextFormField>(_key(key)).controller!.text;

    String? kmHint(WidgetTester tester) {
      final found = _key('route-km-driven');
      return found.evaluate().isEmpty ? null : tester.widget<Text>(found).data;
    }

    String failuresLabel(WidgetTester tester) =>
        tester.widget<Text>(_key('route-failures-label')).data!;

    testWidgets('o KM reabre como se digita, sem ".0"', (tester) async {
      await _pump(tester, route: measured(kmInitial: 48210, kmFinal: 48273.5));

      expect(field(tester, 'route-km-start'), '48210');
      expect(field(tester, 'route-km-end'), '48273,5');
      expect(kmHint(tester), '63,5 km rodados');
    });

    // Reabrir arredondado trocaria o número ao salvar sem tocar em nada.
    testWidgets('salvar sem tocar mantém o KM exato', (tester) async {
      final gravacao = _Gravacao();
      await _pump(
        tester,
        route: measured(kmInitial: 48210.25, kmFinal: 48273.75),
        saver: gravacao.call,
      );

      await _tapSave(tester);

      expect(gravacao.route!.kmInitial, 48210.25);
      expect(gravacao.route!.kmFinal, 48273.75);
    });

    // O save grava 0.0 quando o campo fica em branco: reabrir "0" diria que
    // alguém digitou um hodômetro zerado.
    testWidgets('KM zero reabre vazio, e volta zero', (tester) async {
      final gravacao = _Gravacao();
      await _pump(
        tester,
        route: measured(kmInitial: 0, kmFinal: 0),
        saver: gravacao.call,
      );

      expect(field(tester, 'route-km-start'), '');
      expect(field(tester, 'route-km-end'), '');
      expect(kmHint(tester), isNull);

      await _tapSave(tester);

      expect(gravacao.route!.kmInitial, 0);
      expect(gravacao.route!.kmFinal, 0);
    });

    testWidgets('os km rodados acompanham o que se digita', (tester) async {
      await _pump(tester, route: _concluida());

      await _type(tester, 'route-km-start', '48210');
      await _type(tester, 'route-km-end', '48273');
      expect(kmHint(tester), '63 km rodados');

      // 4827 no lugar de 48273: o aviso, nunca "-43383 km".
      await _type(tester, 'route-km-end', '4827');
      expect(kmHint(tester), 'O KM final não passa do inicial');
    });

    testWidgets('os bairros por extenso', (tester) async {
      await _pump(
        tester,
        route: measured(bairros: ['Aldeota', 'Meireles', 'Varjota']),
      );

      expect(
        find.descendant(
          of: _key('route-bairros'),
          matching: find.text('Aldeota, Meireles e Varjota'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('sem bairro, o convite para escolher', (tester) async {
      await _pump(tester);

      expect(
        find.descendant(
          of: _key('route-bairros'),
          matching: find.text('Escolher os bairros'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('a rota nova não tem insucesso, e o − não desce de zero', (
      tester,
    ) async {
      await _pump(tester);

      expect(failuresLabel(tester), 'Nenhum');
      expect(
        tester.widget<FormStepButton>(_key('route-failures-minus')).onPressed,
        isNull,
      );

      await _setFailures(tester, 1);
      expect(failuresLabel(tester), '1 pacote');
      await _setFailures(tester, 2);
      expect(failuresLabel(tester), '2 pacotes');
    });

    testWidgets('com insucesso e sem quantidade, reabre com 1', (tester) async {
      await _pump(tester, route: measured(isInsucesso: true));

      expect(failuresLabel(tester), '1 pacote');
    });

    testWidgets('sem insucesso reabre com nenhum, qualquer quantidade', (
      tester,
    ) async {
      await _pump(tester, route: measured(isInsucesso: false, insucessoQnt: 5));

      expect(failuresLabel(tester), 'Nenhum');
    });

    testWidgets('com um bairro só não há o que distribuir', (tester) async {
      // _concluida: um bairro só, três insucessos.
      await _pump(tester, route: _concluida());

      expect(_key('route-failures-where'), findsNothing);
    });

    testWidgets('a distribuição só aparece com insucesso e dois bairros', (
      tester,
    ) async {
      await _pump(
        tester,
        route: measured(
          bairros: ['Aldeota', 'Meireles'],
          isInsucesso: true,
          insucessoQnt: 2,
        ),
      );
      expect(_key('route-failures-where'), findsOneWidget);

      await _setFailures(tester, 0);
      expect(_key('route-failures-where'), findsNothing);
    });

    testWidgets('na Sem Rota o cartão vira "A ida" e mostra só o KM', (
      tester,
    ) async {
      await _pump(tester, route: _concluida());
      expect(find.text('PARA OS GRÁFICOS'), findsOneWidget);

      await _pickStatus(tester, StatusRoute.semRota);

      expect(find.text('A IDA'), findsOneWidget);
      expect(_key('route-km-start'), findsOneWidget);
      expect(_key('route-no-route-note'), findsOneWidget);
      for (final key in [
        'route-packages',
        'route-stops',
        'route-bairros',
        'route-failures-count',
      ]) {
        expect(_key(key), findsNothing, reason: '$key continua na Sem Rota');
      }
    });

    // Esconder não é apagar: quem trocou de status por engano volta e
    // encontra o que tinha.
    testWidgets('voltar da Sem Rota traz de volta o que estava digitado', (
      tester,
    ) async {
      await _pump(tester, route: _concluida());

      await _pickStatus(tester, StatusRoute.semRota);
      await _pickStatus(tester, StatusRoute.concluido);

      expect(field(tester, 'route-packages'), '120');
      expect(field(tester, 'route-stops'), '45');
      expect(failuresLabel(tester), '3 pacotes');
    });

    // O save não grava paradas numa ida sem rota; exigir que estejam
    // preenchidas seria barrar o registro por um campo que vai ser descartado.
    testWidgets('na Sem Rota, paradas em branco não impedem salvar', (
      tester,
    ) async {
      final gravacao = _Gravacao();
      await _pump(tester, route: _concluida(), saver: gravacao.call);

      await _type(tester, 'route-stops', '');
      await _pickStatus(tester, StatusRoute.semRota);
      await _tapSave(tester);

      expect(gravacao.chamadas, 1);
      expect(gravacao.route!.status, StatusRoute.semRota);
    });
  });
}
