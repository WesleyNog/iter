import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iter/model/stationPrices.dart';
import 'package:iter/model/supply.dart';
import 'package:iter/screens/priceHistoryScreen.dart';
import 'package:iter/screens/stationsScreen.dart';
import 'package:iter/services/feedBanners.dart';
import 'package:iter/services/geocoding.dart';
import 'package:iter/services/location.dart';
import 'package:iter/services/overpass.dart';
import 'package:iter/widget/feedAdSlot.dart';
import 'package:iter/widget/feedBannerSlot.dart';
import 'package:iter/widget/stationCard.dart';

import '../support/fakeUsageSink.dart';

NearbyStation _near(
  String id,
  String name,
  double meters, {
  String? brand,
  String? suburb,
}) => (
  station: FuelStation(
    id: id,
    name: name,
    brand: brand,
    suburb: suburb,
    lat: 0,
    lng: 0,
  ),
  meters: meters,
);

final _casa = [
  _near('way-1', 'Posto Apiguana', 325, brand: 'Ipiranga', suburb: 'Centro'),
  _near('node-2', 'Posto Aliança', 494, brand: 'BR', suburb: 'Joaquim Távora'),
  _near('way-3', 'Posto Prainha', 1183, brand: 'Shell'),
];

final _maraponga = [
  _near('way-9', 'Posto Maraponga', 2800, brand: 'BR', suburb: 'Maraponga'),
];

const Place _lugar = (
  title: 'Maraponga',
  detail: 'Fortaleza, Ceará',
  lat: -3.7934,
  lng: -38.5690,
);

StationsSnapshot _ok(List<NearbyStation> stations, {DateTime? staleFrom}) => (
  stations: stations,
  lat: -3.73,
  lng: -38.52,
  failure: null,
  staleFrom: staleFrom,
);

StationsSnapshot _semGps(LocationFailure failure) =>
    (stations: null, lat: null, lng: null, failure: failure, staleFrom: null);

/// O que a tela pediu aos carregadores falsos.
class _Chamadas {
  final around = <(double, double)>[];
  final prices = <List<String>>[];
  var locate = 0;
  var settings = 0;
  final added = <String>[];
  final removed = <String>[];
}

/// Abre a tela por cima de outra, para o `pop` dela ter para onde voltar, e
/// guarda o que ela devolveu.
Future<List<StationChoice?>> _open(
  WidgetTester tester, {
  Future<StationsSnapshot>? nearby,
  Future<StationsSnapshot> Function()? locate,
  Future<List<NearbyStation>?> Function(double, double)? around,
  Future<Map<String, StationPrices>?> Function(List<String>)? prices,
  Future<List<Place>?> Function(String)? places,
  StationChoice? current,
  _Chamadas? chamadas,
  Stream<List<FuelStation>> Function()? favorites,
  DateTime? aroundStaleFrom,
  FeedBanners? banners,
  SupplyFuel? fuel,
}) async {
  tester.view.physicalSize = const Size(1200, 3000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final calls = chamadas ?? _Chamadas();
  final devolvido = <StationChoice?>[];

  // Testes que abrem a tela duas vezes: sem desmontar, a primeira continuaria
  // empilhada por cima do botão "abrir".
  await tester.pumpWidget(const SizedBox());

  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async => devolvido.add(
              await Navigator.of(context).push<StationChoice>(
                MaterialPageRoute(
                  builder: (_) => StationsScreen(
                    uid: 'uid-teste',
                    favorites: favorites ?? () => Stream.value(const []),
                    addFavorite: (station) async => calls.added.add(station.id),
                    removeFavorite: (id) async => calls.removed.add(id),
                    nearby: nearby ?? Future.value(_ok(_casa)),
                    locate: () {
                      calls.locate++;
                      return (locate ?? () async => _ok(_casa))();
                    },
                    current: current,
                    fuel: fuel,
                    stationsAround: (lat, lng) async {
                      calls.around.add((lat, lng));
                      return (
                        stations: await (around ?? (_, _) async => _maraponga)(
                          lat,
                          lng,
                        ),
                        staleFrom: aroundStaleFrom,
                      );
                    },
                    pricesLoader: (ids) {
                      calls.prices.add(ids);
                      return (prices ?? (_) async => const {})(ids);
                    },
                    placeSearch: (query, {lat, lng}) =>
                        (places ?? (_) async => [_lugar])(query),
                    onOpenSettings: () => calls.settings++,
                    banners: banners,
                  ),
                ),
              ),
            ),
            child: const Text('abrir'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  // `pump` com tempo, e não `pumpAndSettle`: com a busca ainda pendente o
  // indicador de carregamento gira para sempre e a tela nunca "assenta".
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  return devolvido;
}

/// "Outra localização" → digita → busca → escolhe o primeiro resultado.
Future<void> _goTo(WidgetTester tester, String query) async {
  await tester.tap(find.byKey(const Key('stations-other')));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const Key('place-query')), query);
  await tester.tap(find.byKey(const Key('place-search')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('place-item-0')));
  await tester.pumpAndSettle();
}

/// Os índices dos cards desenhados como escolhidos (borda de 2 px).
List<int> _selectedCards(WidgetTester tester) => [
  for (var i = 0; find.byKey(Key('station-item-$i')).evaluate().isNotEmpty; i++)
    if ((tester
                    .widget<Material>(
                      find
                          .descendant(
                            of: find.byKey(Key('station-item-$i')),
                            matching: find.byType(Material),
                          )
                          .first,
                    )
                    .shape!
                as RoundedRectangleBorder)
            .side
            .width ==
        2)
      i,
];

List<String> _titles(WidgetTester tester) => tester
    .widgetList<Text>(find.byKey(const Key('station-title')))
    .map((t) => t.data!)
    .toList();

class _FakeBanner implements LoadedBanner {
  @override
  Widget get view => const ColoredBox(key: Key('banner'), color: Colors.orange);

  @override
  double get height => 60;

  @override
  void dispose() {}
}

void main() {
  group('a lista', () {
    testWidgets('na ordem recebida, com distância e bairro', (tester) async {
      // Quem ordena é o `parseStations`; a tela não reordena por conta
      // própria, senão haveria duas noções de "mais próximo".
      await _open(tester);

      expect(_titles(tester), [
        'Posto Apiguana',
        'Posto Aliança',
        'Posto Prainha',
      ]);
      expect(find.text('325 m'), findsOneWidget);
      expect(find.text('Joaquim Távora'), findsOneWidget);
    });

    testWidgets('nada vem marcado', (tester) async {
      // Em casa, o mais próximo é justamente o errado, e seria salvo calado.
      await _open(tester);

      expect(_selectedCards(tester), isEmpty);
    });

    testWidgets('tocar num posto devolve ele, perto de mim', (tester) async {
      final uso = await fakeTelemetry(tester);
      final devolvido = await _open(tester);

      await tester.tap(find.text('Posto Aliança'));
      await tester.pumpAndSettle();

      expect(devolvido.single!.station!.id, 'node-2');
      expect(devolvido.single!.nearMe, isTrue);
      expect(uso.events.single.$1, 'posto_escolhido');
      expect(uso.events.single.$2, {'origem': 'perto'});
    });

    testWidgets('o já escolhido aparece marcado', (tester) async {
      await _open(
        tester,
        current: StationChoice.picked(_casa[1].station, nearMe: true),
      );

      expect(_selectedCards(tester), [1]);
    });
  });

  group('preços', () {
    testWidgets('pede os preços dos postos da lista, numa chamada', (
      tester,
    ) async {
      final chamadas = _Chamadas();
      await _open(tester, chamadas: chamadas);

      expect(chamadas.prices, [
        ['way-1', 'node-2', 'way-3'],
      ]);
    });

    testWidgets('relatado aparece, ausente é —', (tester) async {
      await _open(
        tester,
        prices: (_) async => {
          'way-1': StationPrices.fromMap({
            'prices': {'gasolina': 6.14},
          }),
        },
      );

      expect(find.text('R\$ 6,14'), findsOneWidget);
      // 2 colunas vazias no primeiro, 3 em cada um dos outros dois.
      expect(find.text('—'), findsNWidgets(8));
    });

    testWidgets('carregando NÃO mostra —', (tester) async {
      final resposta = Completer<Map<String, StationPrices>?>();
      await _open(tester, prices: (_) => resposta.future);

      expect(find.text('—'), findsNothing);
      expect(find.byKey(const Key('station-price-loading')), findsWidgets);

      resposta.complete(const {});
      await tester.pumpAndSettle();
      expect(find.text('—'), findsNWidgets(9));
    });

    testWidgets('falha diz que falhou, sem — em lugar nenhum', (tester) async {
      await _open(tester, prices: (_) async => null);

      expect(find.text('—'), findsNothing);
      expect(find.byKey(const Key('station-prices-failed')), findsNWidgets(3));
      // A lista continua escolhível.
      expect(_titles(tester), hasLength(3));
    });
  });

  group('filtro', () {
    testWidgets('por bairro, sem acento', (tester) async {
      await _open(tester);

      await tester.enterText(
        find.byKey(const Key('stations-filter')),
        'joaquim tavora',
      );
      await tester.pumpAndSettle();

      expect(_titles(tester), ['Posto Aliança']);
    });

    testWidgets('sem resultado cita o que foi buscado e deixa limpar', (
      tester,
    ) async {
      await _open(tester);

      await tester.enterText(
        find.byKey(const Key('stations-filter')),
        'Texaco',
      );
      await tester.pumpAndSettle();

      expect(find.text('Nenhum posto com "Texaco" por aqui.'), findsOneWidget);

      await tester.tap(find.text('Limpar busca'));
      await tester.pumpAndSettle();

      expect(_titles(tester), hasLength(3));
    });
  });

  group('outra localização — quem registra em casa', () {
    testWidgets('recentra a lista no lugar escolhido', (tester) async {
      final chamadas = _Chamadas();
      await _open(tester, chamadas: chamadas);

      await _goTo(tester, 'Maraponga');

      expect(chamadas.around, [(-3.7934, -38.5690)]);
      expect(_titles(tester), ['Posto Maraponga']);
      expect(find.text('2,8 km'), findsOneWidget);
    });

    testWidgets('o botão mostra o lugar, para saber de onde é a distância', (
      tester,
    ) async {
      await _open(tester);

      await _goTo(tester, 'Maraponga');

      expect(
        find.descendant(
          of: find.byKey(const Key('stations-other')),
          matching: find.text('Maraponga'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('posto de lá volta marcado como não sendo perto de mim', (
      tester,
    ) async {
      final uso = await fakeTelemetry(tester);
      final devolvido = await _open(tester);

      await _goTo(tester, 'Maraponga');
      await tester.tap(find.text('Posto Maraponga'));
      await tester.pumpAndSettle();

      expect(devolvido.single!.station!.id, 'way-9');
      expect(devolvido.single!.nearMe, isFalse);
      expect(uso.events.single.$2, {'origem': 'outro_local'});
    });

    testWidgets('funciona sem permissão de localização', (tester) async {
      // Antes desta tela, quem negava o GPS só podia digitar o nome — e o
      // relato de preço nunca chegava em `gastop`.
      await _open(
        tester,
        nearby: Future.value(_semGps(LocationFailure.denied)),
      );

      expect(find.byKey(const Key('stations-error')), findsOneWidget);

      await _goTo(tester, 'Maraponga');

      expect(_titles(tester), ['Posto Maraponga']);
    });

    testWidgets('voltar para "Minha localização" não pergunta ao GPS de novo', (
      tester,
    ) async {
      final chamadas = _Chamadas();
      await _open(tester, chamadas: chamadas);

      await _goTo(tester, 'Maraponga');
      await tester.tap(find.byKey(const Key('stations-near-me')));
      await tester.pumpAndSettle();

      expect(_titles(tester), hasLength(3));
      expect(chamadas.locate, 0);
    });

    testWidgets('resposta atrasada da busca anterior não cobre a nova', (
      tester,
    ) async {
      // Trocou de lugar com a lista de casa ainda carregando: quando ela chega,
      // a tela já é da Maraponga.
      final casa = Completer<StationsSnapshot>();
      await _open(tester, nearby: casa.future);

      await _goTo(tester, 'Maraponga');
      casa.complete(_ok(_casa));
      await tester.pumpAndSettle();

      expect(_titles(tester), ['Posto Maraponga']);
    });

    testWidgets('Overpass fora do ar no outro lugar: tentar de novo', (
      tester,
    ) async {
      var tentativas = 0;
      final chamadas = _Chamadas();
      await _open(
        tester,
        chamadas: chamadas,
        around: (_, _) async => ++tentativas == 1 ? null : _maraponga,
      );

      await _goTo(tester, 'Maraponga');
      expect(
        find.text('Não foi possível buscar os postos agora.'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('stations-retry')));
      await tester.pumpAndSettle();

      expect(_titles(tester), ['Posto Maraponga']);
      expect(chamadas.locate, 0);
    });
  });

  // A lista do abastecimento lê o arquivo da região. Vencido e com a
  // Overpass fora, ela continua escolhível — o posto não sumiu porque a
  // Overpass caiu —, mas diz a idade.
  group('lista vencida', () {
    const aviso = 'Lista de 12/10 · não foi possível atualizar';

    testWidgets('em Minha localização: a data, e os postos escolhíveis', (
      tester,
    ) async {
      final calls = _Chamadas();
      await _open(
        tester,
        chamadas: calls,
        nearby: Future.value(_ok(_casa, staleFrom: DateTime(2026, 10, 12))),
      );

      expect(find.text(aviso), findsOneWidget);
      expect(_titles(tester), hasLength(3));

      await tester.tap(find.byKey(const Key('stations-stale-retry')));
      await tester.pump();
      expect(calls.locate, 1);
    });

    testWidgets('em Outra localização: a mesma frase', (tester) async {
      await _open(tester, aroundStaleFrom: DateTime(2026, 10, 12));
      await _goTo(tester, 'Maraponga');

      expect(find.text(aviso), findsOneWidget);
      expect(_titles(tester), ['Posto Maraponga']);
    });

    testWidgets('lista atual não mostra aviso nenhum', (tester) async {
      await _open(tester);

      expect(find.byKey(const Key('stations-stale')), findsNothing);
    });
  });

  group('estados', () {
    testWidgets('carregando mostra o aviso e nenhuma lista', (tester) async {
      final casa = Completer<StationsSnapshot>();
      await _open(tester, nearby: casa.future);

      expect(find.byKey(const Key('stations-loading')), findsOneWidget);
      expect(find.byKey(const Key('station-title')), findsNothing);

      casa.complete(_ok(_casa));
      await tester.pumpAndSettle();
    });

    testWidgets('sem permissão: a frase do motivo e tentar de novo', (
      tester,
    ) async {
      final chamadas = _Chamadas();
      await _open(
        tester,
        chamadas: chamadas,
        nearby: Future.value(_semGps(LocationFailure.denied)),
      );

      expect(
        find.text(locationFailureMessage(LocationFailure.denied)),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('stations-retry')));
      await tester.pumpAndSettle();

      expect(chamadas.locate, 1);
      expect(_titles(tester), hasLength(3));
    });

    testWidgets('"abrir ajustes" só aparece quando é o que resolve', (
      tester,
    ) async {
      await _open(
        tester,
        nearby: Future.value(_semGps(LocationFailure.denied)),
      );
      expect(find.byKey(const Key('stations-settings')), findsNothing);

      final chamadas = _Chamadas();
      await _open(
        tester,
        chamadas: chamadas,
        nearby: Future.value(_semGps(LocationFailure.deniedForever)),
      );
      await tester.tap(find.byKey(const Key('stations-settings')));
      expect(chamadas.settings, 1);
    });

    testWidgets('GPS certo e Overpass fora do ar não culpa a localização', (
      tester,
    ) async {
      await _open(
        tester,
        nearby: Future.value((
          stations: null,
          lat: -3.73,
          lng: -38.52,
          failure: null,
          staleFrom: null,
        )),
      );

      expect(
        find.text('Não foi possível buscar os postos agora.'),
        findsOneWidget,
      );
      expect(
        find.text(locationFailureMessage(LocationFailure.failed)),
        findsNothing,
      );
    });

    testWidgets('lista vazia diz que não achou, e não parece erro', (
      tester,
    ) async {
      // Zona rural existe: "nenhum posto no raio" é resposta, não falha.
      await _open(tester, nearby: Future.value(_ok(const [])));

      expect(find.byKey(const Key('stations-empty')), findsOneWidget);
      expect(find.byKey(const Key('stations-error')), findsNothing);
    });
  });

  group('favoritos — o posto de sempre, sem GPS e sem Overpass', () {
    // Coordenadas de verdade: a ordem com GPS é pela distância até elas. O GPS
    // do `_ok` está em (-3.73, -38.52): o Centro a ~100 m, a Maraponga a ~10 km.
    const centro = FuelStation(
      id: 'node-7',
      name: 'Posto Centro',
      lat: -3.7310,
      lng: -38.5210,
    );
    const maraponga = FuelStation(
      id: 'way-9',
      name: 'Posto Maraponga',
      brand: 'BR',
      suburb: 'Maraponga',
      lat: -3.7891,
      lng: -38.5872,
    );

    Future<void> abrirFavoritos(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('stations-favorites')));
      await tester.pump();
      await tester.pump();
    }

    IconButton star(WidgetTester tester, String id) =>
        tester.widget<IconButton>(
          find.descendant(
            of: find.byKey(Key('station-star-$id')),
            matching: find.byType(IconButton),
          ),
        );

    testWidgets('lista os favoritos, o mais perto primeiro, sem Overpass', (
      tester,
    ) async {
      final calls = _Chamadas();
      await _open(
        tester,
        chamadas: calls,
        favorites: () => Stream.value(const [maraponga, centro]),
      );
      await abrirFavoritos(tester);

      expect(_titles(tester), ['Posto Centro', 'Posto Maraponga']);
      expect(calls.around, isEmpty);
      expect(calls.locate, 0);
    });

    // Em casa, o GPS é a casa: o favorito leva as próprias coordenadas, e o
    // abastecimento não grava as do aparelho — como em "Outra localização".
    testWidgets('escolher um favorito devolve o posto, sem o GPS', (
      tester,
    ) async {
      final devolvido = await _open(
        tester,
        favorites: () => Stream.value(const [maraponga, centro]),
      );
      await abrirFavoritos(tester);

      await tester.tap(find.byKey(const Key('station-favorite-1')));
      await tester.pumpAndSettle();

      expect(devolvido.single!.station!.id, 'way-9');
      expect(devolvido.single!.nearMe, isFalse);
    });

    testWidgets('o histórico abre também nos favoritos', (tester) async {
      final devolvido = await _open(
        tester,
        favorites: () => Stream.value(const [maraponga, centro]),
      );
      await abrirFavoritos(tester);

      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('station-favorite-1')),
          matching: find.byKey(const Key('station-history')),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<PriceHistoryScreen>(find.byType(PriceHistoryScreen))
            .station
            .id,
        'way-9',
      );
      expect(devolvido, isEmpty);
    });

    testWidgets('os preços dos favoritos vêm numa leitura só', (tester) async {
      final calls = _Chamadas();
      await _open(
        tester,
        chamadas: calls,
        favorites: () => Stream.value(const [maraponga, centro]),
      );
      await abrirFavoritos(tester);

      expect(calls.prices.last.toSet(), {'node-7', 'way-9'});
    });

    testWidgets('o filtro de texto vale para os favoritos', (tester) async {
      await _open(
        tester,
        favorites: () => Stream.value(const [maraponga, centro]),
      );
      await abrirFavoritos(tester);

      await tester.enterText(find.byKey(const Key('stations-filter')), 'marap');
      await tester.pump();

      expect(_titles(tester), ['Posto Maraponga']);
    });

    // "Nenhum favorito" antes de saber seria a mentira do sol do getWeather.
    testWidgets('carregando não diz que não há favoritos', (tester) async {
      final nunca = StreamController<List<FuelStation>>();
      addTearDown(nunca.close);
      await _open(tester, favorites: () => nunca.stream);
      await abrirFavoritos(tester);

      expect(find.text('Carregando favoritos...'), findsOneWidget);
      expect(find.byKey(const Key('stations-favorites-empty')), findsNothing);
    });

    testWidgets('nenhum favorito tem a sua frase', (tester) async {
      await _open(tester);
      await abrirFavoritos(tester);

      expect(find.byKey(const Key('stations-favorites-empty')), findsOneWidget);
    });

    testWidgets('falha tem outra frase, e tentar de novo reabre o listener', (
      tester,
    ) async {
      var aberturas = 0;
      await _open(
        tester,
        favorites: () => aberturas++ == 0
            ? Stream.error(Exception('permission-denied'))
            : Stream.value(const [centro]),
      );
      await abrirFavoritos(tester);

      expect(
        find.text('Não foi possível carregar os favoritos.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('stations-favorites-empty')), findsNothing);

      await tester.tap(find.byKey(const Key('stations-retry')));
      await tester.pump();
      await tester.pump();

      expect(aberturas, 2);
      expect(_titles(tester), ['Posto Centro']);
    });

    testWidgets('a estrela no card favorita sem escolher o posto', (
      tester,
    ) async {
      final uso = await fakeTelemetry(tester);
      final calls = _Chamadas();
      final devolvido = await _open(tester, chamadas: calls);

      await tester.tap(find.byKey(const Key('station-star-way-1')));
      await tester.pumpAndSettle();

      expect(calls.added, ['way-1']);
      expect(uso.events.single.$1, 'posto_favoritado');
      expect(devolvido, isEmpty);
      expect(find.byType(StationsScreen), findsOneWidget);
    });

    testWidgets('a estrela acende nos favoritos, em qualquer modo', (
      tester,
    ) async {
      const apiguana = FuelStation(
        id: 'way-1',
        name: 'Posto Apiguana',
        lat: 0,
        lng: 0,
      );
      await _open(tester, favorites: () => Stream.value(const [apiguana]));

      expect(star(tester, 'way-1').isSelected, isTrue);
      expect(star(tester, 'node-2').isSelected, isFalse);
    });

    // Um toque errado na estrela não pode sumir com o posto de sempre: o card
    // fica, apagado, e outro toque desfaz. Some só quando ele sai do modo.
    testWidgets('desmarcar em Favoritos mantém o card até sair do modo', (
      tester,
    ) async {
      final uso = await fakeTelemetry(tester);
      final favoritos = StreamController<List<FuelStation>>();
      addTearDown(favoritos.close);
      final calls = _Chamadas();
      await _open(tester, chamadas: calls, favorites: () => favoritos.stream);
      favoritos.add(const [centro]);
      await abrirFavoritos(tester);

      await tester.tap(find.byKey(const Key('station-star-node-7')));
      await tester.pump();
      expect(calls.removed, ['node-7']);
      expect(uso.events, isEmpty);

      // O listener confirma a remoção.
      favoritos.add(const []);
      await tester.pump();
      expect(_titles(tester), ['Posto Centro']);
      expect(star(tester, 'node-7').isSelected, isFalse);

      await tester.tap(find.byKey(const Key('stations-near-me')));
      await tester.pump();
      await abrirFavoritos(tester);
      expect(find.byKey(const Key('stations-favorites-empty')), findsOneWidget);
    });
  });

  group('"Outro / não listado"', () {
    testWidgets('existe em todos os estados', (tester) async {
      // A Overpass pode responder certinho e não ter o posto do abastecimento.
      await _open(tester);
      expect(find.byKey(const Key('station-other')), findsOneWidget);

      await _open(
        tester,
        nearby: Future.value(_semGps(LocationFailure.denied)),
      );
      expect(find.byKey(const Key('station-other')), findsOneWidget);

      await _open(tester, nearby: Future.value(_ok(const [])));
      expect(find.byKey(const Key('station-other')), findsOneWidget);

      final casa = Completer<StationsSnapshot>();
      await _open(tester, nearby: casa.future);
      expect(find.byKey(const Key('station-other')), findsOneWidget);
      casa.complete(_ok(_casa));
      await tester.pumpAndSettle();
    });

    testWidgets('o campo só aparece depois de tocar', (tester) async {
      await _open(tester);
      expect(find.byKey(const Key('station-typed')), findsNothing);

      await tester.tap(find.byKey(const Key('station-other')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('station-typed')), findsOneWidget);
    });

    testWidgets('nome vazio não é escolha', (tester) async {
      final devolvido = await _open(tester);

      await tester.tap(find.byKey(const Key('station-other')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('station-typed-confirm')));
      await tester.pumpAndSettle();

      expect(devolvido, isEmpty);
    });

    testWidgets('devolve só o nome, sem id', (tester) async {
      final devolvido = await _open(tester);

      await tester.tap(find.byKey(const Key('station-other')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('station-typed')),
        ' Posto do Zé ',
      );
      // O botão só liga depois do rebuild que o texto provoca.
      await tester.pump();
      await tester.tap(find.byKey(const Key('station-typed-confirm')));
      await tester.pumpAndSettle();

      expect(devolvido.single!.typedName, 'Posto do Zé');
      expect(devolvido.single!.station, isNull);
    });

    testWidgets('com um nome digitado, nenhum posto da lista fica marcado', (
      tester,
    ) async {
      await _open(
        tester,
        current: const StationChoice.typed('Posto do Zé', nearMe: true),
      );

      expect(_selectedCards(tester), isEmpty);
    });

    testWidgets('reabrir com um nome digitado já mostra o campo preenchido', (
      tester,
    ) async {
      await _open(
        tester,
        current: const StationChoice.typed('Posto do Zé', nearMe: true),
      );

      expect(find.text('Posto do Zé'), findsOneWidget);
    });
  });
  group('anúncio — um a cada cinco postos', () {
    /// Doze postos, metade no Centro: o filtro "centro" deixa seis.
    final doze = [
      for (var i = 0; i < 12; i++)
        _near(
          'node-$i',
          'Posto $i',
          100.0 * (i + 1),
          suburb: i.isEven ? 'Centro' : 'Benfica',
        ),
    ];

    late List<int> widths;

    /// Os banners falsos. Criados **dentro** do teste, pela razão que o
    /// `feedBannerSlot_test` registra: fora da zona de tempo simulado, o
    /// `Future` do carregador conclui numa fila que o `pump` não esvazia.
    FeedBanners banners() {
      widths = [];
      final banners = FeedBanners(
        unitId: 'unidade',
        load: ({required unitId, required width, required maxHeight}) async {
          widths.add(width);
          return _FakeBanner();
        },
      );
      addTearDown(banners.dispose);
      return banners;
    }

    Future<void> settle(WidgetTester tester) async {
      await tester.pump();
      await tester.pump();
    }

    double top(WidgetTester tester, String key) =>
        tester.getTopLeft(find.byKey(Key(key))).dy;

    testWidgets('depois do quinto e do décimo posto', (tester) async {
      await _open(tester, nearby: Future.value(_ok(doze)), banners: banners());
      await settle(tester);

      expect(find.byType(FeedBannerSlot), findsNWidgets(2));
      expect(
        top(tester, 'stations-ad-0'),
        greaterThan(top(tester, 'station-item-4')),
      );
      expect(
        top(tester, 'stations-ad-0'),
        lessThan(top(tester, 'station-item-5')),
      );
      expect(
        top(tester, 'stations-ad-1'),
        greaterThan(top(tester, 'station-item-9')),
      );
      expect(
        top(tester, 'stations-ad-1'),
        lessThan(top(tester, 'station-item-10')),
      );
      expect(find.byKey(const Key('banner')), findsNWidgets(2));
    });

    testWidgets('na largura dos cards de posto', (tester) async {
      // A causa, não o sintoma: o banner é pedido com a largura de dentro da
      // moldura, e a moldura ocupa a mesma coluna que os cards.
      await _open(tester, nearby: Future.value(_ok(doze)), banners: banners());
      await settle(tester);

      final card = tester.getSize(find.byKey(const Key('station-item-0')));
      expect(
        widths.first,
        (card.width - 2 * FeedAdSlot.borderWidth).truncate(),
      );
    });

    testWidgets('filtrar não pede banner novo a cada letra', (tester) async {
      await _open(tester, nearby: Future.value(_ok(doze)), banners: banners());
      await settle(tester);
      expect(widths, hasLength(2));

      await tester.enterText(find.byKey(const Key('stations-filter')), 'cen');
      await settle(tester);
      await tester.enterText(
        find.byKey(const Key('stations-filter')),
        'centro',
      );
      await settle(tester);

      // Seis postos: só o primeiro anúncio, e é o mesmo banner de antes.
      expect(find.byType(FeedBannerSlot), findsOneWidget);
      expect(find.byKey(const Key('stations-ad-0')), findsOneWidget);
      expect(widths, hasLength(2));
    });

    testWidgets('até cinco postos, nenhum anúncio', (tester) async {
      await _open(
        tester,
        nearby: Future.value(_ok(doze.take(5).toList())),
        banners: banners(),
      );
      await settle(tester);

      expect(find.byType(FeedBannerSlot), findsNothing);
      expect(widths, isEmpty);
    });

    testWidgets('sem anúncio para aquele pedido, o slot some inteiro', (
      tester,
    ) async {
      final semAnuncio = FeedBanners(
        unitId: 'unidade',
        load: ({required unitId, required width, required maxHeight}) async =>
            null,
      );
      addTearDown(semAnuncio.dispose);

      await _open(tester, nearby: Future.value(_ok(doze)), banners: semAnuncio);
      await settle(tester);

      expect(find.text('PUBLICIDADE'), findsNothing);
      expect(find.byType(StationCard), findsNWidgets(12));
    });

    testWidgets('não imita o card de posto', (tester) async {
      // O card de posto é branco, de cantos 18. A moldura do anúncio não tem
      // cor própria e tem cantos de 6 — e o rótulo em cima.
      await _open(tester, nearby: Future.value(_ok(doze)), banners: banners());
      await settle(tester);

      final card = tester.widget<Material>(
        find
            .descendant(
              of: find.byKey(const Key('station-item-0')),
              matching: find.byType(Material),
            )
            .first,
      );
      final moldura =
          tester
                  .widget<Container>(
                    find
                        .descendant(
                          of: find.byKey(const Key('stations-ad-0')),
                          matching: find.byType(Container),
                        )
                        .first,
                  )
                  .decoration!
              as BoxDecoration;

      final raioCard =
          ((card.shape! as RoundedRectangleBorder).borderRadius as BorderRadius)
              .topLeft
              .x;
      final raioMoldura = (moldura.borderRadius! as BorderRadius).topLeft.x;

      expect(moldura.color, isNot(card.color));
      expect((raioCard - raioMoldura).abs(), greaterThanOrEqualTo(4));
      expect(
        find.descendant(
          of: find.byKey(const Key('stations-ad-0')),
          matching: find.text('PUBLICIDADE'),
        ),
        findsOneWidget,
      );
    });
  });

  // Na lista, tocar no card escolhe o posto e fecha a tela. O histórico é
  // consulta: abre por cima, e voltar dele devolve a lista ainda por escolher.
  group('ver histórico', () {
    Finder historyOf(String item) => find.descendant(
      of: find.byKey(Key(item)),
      matching: find.byKey(const Key('station-history')),
    );

    testWidgets('abre o posto no combustível do formulário', (tester) async {
      await _open(tester, fuel: SupplyFuel.etanol);

      await tester.tap(historyOf('station-item-1'));
      await tester.pumpAndSettle();

      final screen = tester.widget<PriceHistoryScreen>(
        find.byType(PriceHistoryScreen),
      );
      expect(screen.station.id, 'node-2');
      expect(screen.fuel, SupplyFuel.etanol);
      expect(screen.uid, 'uid-teste');
    });

    testWidgets('não escolhe o posto, e voltar devolve a lista', (
      tester,
    ) async {
      final devolvido = await _open(tester);

      await tester.tap(historyOf('station-item-0'));
      await tester.pumpAndSettle();
      expect(devolvido, isEmpty);

      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(find.byType(PriceHistoryScreen), findsNothing);
      expect(find.byType(StationsScreen), findsOneWidget);
      expect(find.byKey(const Key('station-item-0')), findsOneWidget);
      expect(devolvido, isEmpty);
    });
  });
}
