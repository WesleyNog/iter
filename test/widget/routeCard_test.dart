import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/routeStyle.dart';
import 'package:iter/model/newRouteModal.dart';
import 'package:iter/widget/routeCard.dart';
import 'package:iter/widget/sectionCard.dart';

NewRouteModal buildRoute({
  Company company = Company.amazon,
  StatusRoute status = StatusRoute.agendado,
  double value = 150.5,
  double? kmInitial,
  double? kmFinal,
  int? packages,
  int? stops,
  List<String>? adress,
  DateTime? startAt,
  DateTime? endAt,
  bool? isInsucesso,
  int? insucessoQnt,
  Map<String, int> insucessoPorBairro = const {},
  RouteProvision? provision,
  NoRoutePayment? noRoutePayment,
  String? weather,
}) {
  return NewRouteModal(
    id: 'rota-1',
    company: company,
    dateRoute: '01/08/2026',
    weekday: 6,
    weather: weather,
    status: status,
    value: value,
    kmInitial: kmInitial,
    kmFinal: kmFinal,
    packages: packages,
    stops: stops,
    adress: adress,
    startAt: startAt ?? DateTime(2026, 8, 1, 8),
    endAt: endAt,
    isInsucesso: isInsucesso,
    insucessoQnt: insucessoQnt,
    insucessoPorBairro: insucessoPorBairro,
    provision: provision,
    noRoutePayment: noRoutePayment,
    createdAt: '2026-08-01T09:00:00.000',
  );
}

/// A provisão da linha 3 de JUL da planilha: 46,9 km com a Fiorino.
RouteProvision buildProvision({
  double km = 46.9,
  double fuel = 32.83,
  double totalParts = 5.596733,
}) {
  return RouteProvision(
    vehicleId: 'v1',
    km: km,
    fuel: fuel,
    parts: const {
      'Óleo': 0.938,
      'Pneu': 1.876,
      'Bateria': 0.6253333,
      'Freio': 0.7504,
      'Geral': 1.407,
    },
    totalParts: totalParts,
    calculatedAt: '2026-07-01T20:00:00.000',
  );
}

Future<void> pumpCard(
  WidgetTester tester,
  NewRouteModal route, {
  bool isExpanded = false,
}) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: RouteCard(route: route, isExpanded: isExpanded, onTap: () {}),
      ),
    ),
  );
}

void main() {
  testWidgets('mostra data com dia da semana, valor e status', (tester) async {
    await pumpCard(tester, buildRoute());

    expect(find.text('Sáb, 01/08/2026'), findsOneWidget);
    expect(find.text('R\$ 150,50'), findsOneWidget);
    expect(find.text('Agendado'), findsOneWidget);
  });

  testWidgets('a superfície é a do SectionCard, não um Card do tema', (
    tester,
  ) async {
    // O `Card` do Material 3 é tingido pelo lilás do tema, e com a borda e o
    // logo cinza a lista inteira ficava num tom só. Branco e a sombra azulada
    // do Ranking e do Feed.
    await pumpCard(tester, buildRoute());

    expect(find.byType(Card), findsNothing);
    final box = tester.widget<DecoratedBox>(
      find
          .ancestor(
            of: find.byType(InkWell),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    expect(
      (box.decoration as BoxDecoration).boxShadow,
      SectionCard.decoration.boxShadow,
    );
  });

  testWidgets('o toque não desenha a onda', (tester) async {
    // O raio da onda é calculado no toque, com o card ainda fechado, e o card
    // cresce logo depois: o círculo cinza ficava solto no meio do card aberto.
    // Teste da causa — a onda em si só se vê no aparelho.
    await pumpCard(tester, buildRoute());

    final ink = tester.widget<InkWell>(find.byType(InkWell));
    expect(ink.splashFactory, NoSplash.splashFactory);
  });

  testWidgets('o logo fica sobre a cor da empresa', (tester) async {
    await pumpCard(tester, buildRoute(company: Company.mercadolivre));

    final tile = tester.widget<Container>(
      find
          .ancestor(of: find.byType(Image), matching: find.byType(Container))
          .first,
    );
    expect(
      (tile.decoration as BoxDecoration).color,
      companyTint(Company.mercadolivre),
    );
  });

  testWidgets('mostra R\$ 0,00 quando o valor é zero', (tester) async {
    // formatDoubleToMoney devolve string vazia para zero; o card precisa
    // exibir o valor mesmo assim.
    await pumpCard(tester, buildRoute(value: 0));

    expect(find.text('R\$ 0,00'), findsOneWidget);
  });

  testWidgets('usa o rótulo certo de cada status', (tester) async {
    await pumpCard(tester, buildRoute(status: StatusRoute.andamento));
    expect(find.text('Em rota'), findsOneWidget);

    await pumpCard(tester, buildRoute(status: StatusRoute.pago));
    expect(find.text('Pago'), findsOneWidget);

    await pumpCard(tester, buildRoute(status: StatusRoute.semRota));
    expect(find.text('Sem Rota'), findsOneWidget);
  });

  group('Sem Rota', () {
    NewRouteModal ida({
      double grossValue = 250,
      int percent = 40,
      double? kmInitial,
      double? kmFinal,
      RouteProvision? provision,
    }) {
      final payment = NoRoutePayment(
        grossValue: grossValue,
        percent: percent,
        appliedAt: '2026-08-01T10:00:00.000',
      );

      return buildRoute(
        status: StatusRoute.semRota,
        value: payment.paid,
        kmInitial: kmInitial,
        kmFinal: kmFinal,
        provision: provision,
        noRoutePayment: payment,
      );
    }

    testWidgets('o cabeçalho mostra o que entrou, não o valor cheio', (
      tester,
    ) async {
      await pumpCard(tester, ida());

      expect(find.text('R\$ 100,00'), findsOneWidget);
      expect(find.text('R\$ 250,00'), findsNothing);
    });

    testWidgets('aberto, explica de onde saiu o número', (tester) async {
      // Sem esta linha, R$ 100,00 numa rota que valia R$ 250,00 é um número
      // sem procedência, e refazer a conta de cabeça toda vez é o que o app
      // existe para evitar.
      await pumpCard(tester, ida(), isExpanded: true);
      await tester.pumpAndSettle();

      expect(find.text('40% de R\$ 250,00'), findsOneWidget);
    });

    testWidgets('a linha só aparece nela', (tester) async {
      await pumpCard(
        tester,
        buildRoute(status: StatusRoute.pago),
        isExpanded: true,
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('% de R\$'), findsNothing);
    });

    testWidgets('o lucro da ida aparece como em qualquer rota', (tester) async {
      // O KM até o CD e de volta queimou gasolina de verdade: sem o bloco de
      // lucro, esse custo não existiria em lugar nenhum da tela.
      await pumpCard(
        tester,
        ida(kmInitial: 1000, kmFinal: 1046.9, provision: buildProvision()),
        isExpanded: true,
      );
      await tester.pumpAndSettle();

      expect(_money(tester, 'route-fuel'), 'R\$ 32,83');
      expect(_money(tester, 'route-provision'), 'R\$ 5,60');
      // 100,00 − 32,83 − 5,596733.
      expect(_money(tester, 'route-profit'), 'R\$ 61,57');
    });

    testWidgets('sem KM, pede o KM em vez de ficar muda', (tester) async {
      await pumpCard(tester, ida(), isExpanded: true);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('route-profit-hint')), findsOneWidget);
    });
  });

  testWidgets('esconde os detalhes quando fechado', (tester) async {
    await pumpCard(tester, buildRoute(packages: 120, stops: 85));

    expect(find.text('120'), findsNothing);
    expect(find.text('85'), findsNothing);
  });

  testWidgets('expandido mostra KM, pacotes, paradas, horário e bairros', (
    tester,
  ) async {
    await pumpCard(
      tester,
      buildRoute(
        kmInitial: 1000,
        kmFinal: 1042.5,
        packages: 120,
        stops: 85,
        startAt: DateTime(2026, 8, 1, 8),
        endAt: DateTime(2026, 8, 1, 17, 30),
        adress: ['Aldeota', 'Meireles'],
      ),
      isExpanded: true,
    );
    await tester.pumpAndSettle();

    // Vírgula, como o ritmo do lado: "42.5 km" ao lado de "6,7" eram duas
    // línguas no mesmo painel.
    expect(_metric(tester, 'route-km'), ['42,5', 'km']);
    expect(_metric(tester, 'route-packages'), ['120', 'pacotes']);
    expect(_metric(tester, 'route-stops'), ['85', 'paradas']);
    expect(find.text('08:00 às 17:30 · 9h30'), findsOneWidget);
    // 570 minutos em 85 paradas.
    expect(_metric(tester, 'route-pace'), ['6,7', 'min/parada']);
    // E **embaixo** da duração, porque responde a outra pergunta: "9h30" é
    // quanto durou, o ritmo é se foi rápido. `find.text` não olha posição, e
    // sem esta linha o teste passa com o ritmo no topo do card.
    expect(
      tester.getTopLeft(find.byKey(const Key('route-pace'))).dy,
      greaterThan(tester.getTopLeft(find.text('08:00 às 17:30 · 9h30')).dy),
    );
    expect(find.text('Aldeota'), findsOneWidget);
    expect(find.text('Meireles'), findsOneWidget);
  });

  testWidgets('um pacote e uma parada no singular', (tester) async {
    // Embaixo de um número grande, "1 pacotes" salta aos olhos justamente por
    // estar em destaque.
    await pumpCard(tester, buildRoute(packages: 1, stops: 1), isExpanded: true);
    await tester.pumpAndSettle();

    expect(_metric(tester, 'route-packages'), ['1', 'pacote']);
    expect(_metric(tester, 'route-stops'), ['1', 'parada']);
  });

  testWidgets('o número tem a mesma largura com um ou com quatro', (
    tester,
  ) async {
    // Esticado para caber, um número sozinho virava uma faixa da largura do
    // card — a ida ao CD, que só tem KM, parecia um aviso.
    await pumpCard(
      tester,
      buildRoute(kmInitial: 1000, kmFinal: 1022),
      isExpanded: true,
    );
    await tester.pumpAndSettle();
    final alone = tester.getSize(find.byKey(const Key('route-km'))).width;

    await pumpCard(
      tester,
      buildRoute(
        kmInitial: 1000,
        kmFinal: 1042.5,
        packages: 120,
        stops: 85,
        endAt: DateTime(2026, 8, 1, 17, 30),
      ),
      isExpanded: true,
    );
    await tester.pumpAndSettle();
    final together = tester.getSize(find.byKey(const Key('route-km'))).width;

    expect(alone, together);
  });

  testWidgets('o clima diz o nome do tempo', (tester) async {
    // "Clima no dia" ao lado de um sol só repetia a pergunta.
    await pumpCard(tester, buildRoute(weather: 'clouds'), isExpanded: true);
    await tester.pumpAndSettle();

    expect(find.text('Nublado'), findsOneWidget);
    expect(find.text('Clima no dia'), findsNothing);
  });

  testWidgets('sem paradas informadas não há linha de ritmo', (tester) async {
    // Sem denominador não há número, e um "—" ali seria uma métrica quebrada
    // onde só falta um campo do formulário.
    await pumpCard(
      tester,
      buildRoute(
        packages: 120,
        startAt: DateTime(2026, 8, 1, 8),
        endAt: DateTime(2026, 8, 1, 17, 30),
      ),
      isExpanded: true,
    );
    await tester.pumpAndSettle();

    expect(find.text('08:00 às 17:30 · 9h30'), findsOneWidget);
    expect(find.byKey(const Key('route-pace')), findsNothing);
  });

  testWidgets('rota em andamento não tem ritmo, só o início', (tester) async {
    // Sem hora de fim não há duração para dividir. É a rota que ainda está
    // acontecendo, e ela não pode aparecer com ritmo nenhum.
    await pumpCard(
      tester,
      buildRoute(
        status: StatusRoute.andamento,
        stops: 85,
        startAt: DateTime(2026, 8, 1, 8),
      ),
      isExpanded: true,
    );
    await tester.pumpAndSettle();

    expect(find.text('Início às 08:00'), findsOneWidget);
    expect(find.byKey(const Key('route-pace')), findsNothing);
  });

  testWidgets('insucesso sem distribuição mostra só o total', (tester) async {
    await pumpCard(
      tester,
      buildRoute(
        adress: ['Aldeota', 'Centro'],
        isInsucesso: true,
        insucessoQnt: 3,
      ),
      isExpanded: true,
    );

    expect(find.text('3'), findsOneWidget);
  });

  testWidgets('insucesso distribuído mostra em quais bairros foi', (
    tester,
  ) async {
    await pumpCard(
      tester,
      buildRoute(
        adress: ['Aldeota', 'Centro'],
        isInsucesso: true,
        insucessoQnt: 3,
        insucessoPorBairro: const {'Aldeota': 2, 'Centro': 1},
      ),
      isExpanded: true,
    );

    expect(find.text('3 (Aldeota 2, Centro 1)'), findsOneWidget);
  });

  testWidgets('distribuição parcial deixa a diferença visível', (tester) async {
    await pumpCard(
      tester,
      buildRoute(
        adress: ['Aldeota', 'Centro'],
        isInsucesso: true,
        insucessoQnt: 5,
        insucessoPorBairro: const {'Aldeota': 2},
      ),
      isExpanded: true,
    );

    // 5 no total, 2 com bairro: os outros 3 são os que o gráfico rateia.
    expect(find.text('5 (Aldeota 2)'), findsOneWidget);
  });

  testWidgets('sem hora de fim mostra só o início', (tester) async {
    await pumpCard(tester, buildRoute(), isExpanded: true);
    await tester.pumpAndSettle();

    expect(find.text('Início às 08:00'), findsOneWidget);
  });

  testWidgets('rota que vira o dia calcula a duração certa', (tester) async {
    // 22:00 às 02:00: o fim está no dia seguinte, não 20h antes do início.
    await pumpCard(
      tester,
      buildRoute(
        startAt: DateTime(2026, 8, 1, 22),
        endAt: DateTime(2026, 8, 2, 2),
      ),
      isExpanded: true,
    );
    await tester.pumpAndSettle();

    expect(find.text('22:00 às 02:00 · 4h'), findsOneWidget);
  });

  group('provisão e lucro', () {
    testWidgets('mostra gasolina, provisão e lucro da planilha', (
      tester,
    ) async {
      await pumpCard(
        tester,
        buildRoute(
          status: StatusRoute.pago,
          value: 152.50,
          kmInitial: 1000,
          kmFinal: 1046.9,
          provision: buildProvision(),
        ),
        isExpanded: true,
      );
      await tester.pumpAndSettle();

      // As colunas F, L e O da linha 3 de JUL.
      expect(find.byKey(const Key('route-fuel')), findsOneWidget);
      expect(_money(tester, 'route-fuel'), 'R\$ 32,83');
      expect(_money(tester, 'route-provision'), 'R\$ 5,60');
      expect(_money(tester, 'route-profit'), 'R\$ 114,07');
    });

    testWidgets('a gasolina fica fora da provisão', (tester) async {
      await pumpCard(
        tester,
        buildRoute(
          status: StatusRoute.pago,
          value: 152.50,
          kmInitial: 1000,
          kmFinal: 1046.9,
          provision: buildProvision(),
        ),
        isExpanded: true,
      );
      await tester.pumpAndSettle();

      // Se a gasolina entrasse em `Total P.`, a provisão seria R$ 38,43.
      expect(_money(tester, 'route-provision'), 'R\$ 5,60');
    });

    testWidgets('rota sem provisão não mostra a seção', (tester) async {
      await pumpCard(
        tester,
        buildRoute(kmInitial: 1000, kmFinal: 1046.9),
        isExpanded: true,
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('route-fuel')), findsNothing);
      expect(find.byKey(const Key('route-profit')), findsNothing);
      expect(find.byKey(const Key('route-profit-hint')), findsNothing);
    });

    testWidgets('concluída sem KM pede o KM em vez de mostrar lucro zero', (
      tester,
    ) async {
      await pumpCard(
        tester,
        buildRoute(status: StatusRoute.concluido),
        isExpanded: true,
      );
      await tester.pumpAndSettle();

      // "Lucro R$ 0,00" seria falso: o app não sabe o custo, e não saber é
      // diferente de não ter custo.
      expect(find.byKey(const Key('route-profit-hint')), findsOneWidget);
      expect(find.byKey(const Key('route-profit')), findsNothing);
    });

    testWidgets('prejuízo aparece em vermelho', (tester) async {
      await pumpCard(
        tester,
        buildRoute(
          status: StatusRoute.pago,
          value: 20,
          kmInitial: 1000,
          kmFinal: 1046.9,
          provision: buildProvision(),
        ),
        isExpanded: true,
      );
      await tester.pumpAndSettle();

      expect(_money(tester, 'route-profit'), 'R\$ -18,43');
      final style = tester
          .widget<Text>(find.byKey(const Key('route-profit')))
          .style!;
      expect(style.color, Colors.red.shade600);
    });

    testWidgets('a conta começa no valor da rota', (tester) async {
      // Com o valor em cima, a subtração se lê inteira de cima para baixo:
      // 152,50 − 32,83 − 5,60 = 114,07.
      await pumpCard(
        tester,
        buildRoute(
          status: StatusRoute.pago,
          value: 152.50,
          kmInitial: 1000,
          kmFinal: 1046.9,
          provision: buildProvision(),
        ),
        isExpanded: true,
      );
      await tester.pumpAndSettle();

      expect(_money(tester, 'route-value'), 'R\$ 152,50');
      expect(
        tester.getTopLeft(find.byKey(const Key('route-value'))).dy,
        lessThan(tester.getTopLeft(find.byKey(const Key('route-fuel'))).dy),
      );
    });

    testWidgets('o lucro aparece no card fechado', (tester) async {
      // A pergunta que o app existe para responder não pode exigir abrir rota
      // por rota.
      await pumpCard(
        tester,
        buildRoute(
          status: StatusRoute.pago,
          value: 152.50,
          kmInitial: 1000,
          kmFinal: 1046.9,
          provision: buildProvision(),
        ),
      );

      expect(_money(tester, 'route-header-profit'), 'R\$ 114,07');
    });

    testWidgets('sem provisão o card fechado não inventa lucro', (
      tester,
    ) async {
      // Nem "lucro R$ 0,00", nem o valor no lugar do lucro: sem KM o app não
      // sabe o custo.
      await pumpCard(tester, buildRoute(status: StatusRoute.concluido));

      expect(find.byKey(const Key('route-header-profit')), findsNothing);
    });

    testWidgets('prejuízo no card fechado também é vermelho', (tester) async {
      await pumpCard(
        tester,
        buildRoute(
          status: StatusRoute.pago,
          value: 20,
          kmInitial: 1000,
          kmFinal: 1046.9,
          provision: buildProvision(),
        ),
      );

      expect(_money(tester, 'route-header-profit'), 'R\$ -18,43');
      final style = tester
          .widget<Text>(find.byKey(const Key('route-header-profit')))
          .style!;
      expect(style.color, Colors.red.shade700);
    });

    testWidgets('card fechado não monta a seção', (tester) async {
      await pumpCard(
        tester,
        buildRoute(
          status: StatusRoute.pago,
          kmInitial: 1000,
          kmFinal: 1046.9,
          provision: buildProvision(),
        ),
      );

      expect(find.byKey(const Key('route-profit')), findsNothing);
    });
  });
}

String _money(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data!;

/// O número e a unidade de um quadro do painel, na ordem em que aparecem.
List<String> _metric(WidgetTester tester, String key) => tester
    .widgetList<Text>(
      find.descendant(of: find.byKey(Key(key)), matching: find.byType(Text)),
    )
    .map((text) => text.data!)
    .toList();
