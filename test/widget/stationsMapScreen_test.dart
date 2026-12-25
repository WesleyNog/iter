import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/stationsMap.dart';
import 'package:iter/model/stationPrices.dart';
import 'package:iter/model/supply.dart';
import 'package:iter/screens/priceHistoryScreen.dart';
import 'package:iter/screens/stationsMapScreen.dart';
import 'package:iter/services/location.dart';
import 'package:iter/services/overpass.dart';
import 'package:iter/services/stationsCache.dart';
import 'package:iter/widget/stationCard.dart';

import '../support/fakeUsageSink.dart';

// O motorista no Centro; os postos com coordenadas de verdade, longe o
// bastante do ponto azul para o toque cair no posto e não nele.
const LocationResult _centro = (lat: -3.7319, lng: -38.5267, failure: null);

LocationResult _semGps(LocationFailure failure) =>
    (lat: null, lng: null, failure: failure);

const _aldeota = FuelStation(
  id: 'way-2',
  name: 'Posto Aldeota',
  brand: 'BR',
  suburb: 'Aldeota',
  lat: -3.7400,
  lng: -38.5000,
);

const _benfica = FuelStation(
  id: 'node-3',
  name: 'Posto Benfica',
  brand: 'Shell',
  lat: -3.7450,
  lng: -38.5400,
);

final List<NearbyStation> _postos = [
  (station: _benfica, meters: 2000),
  (station: _aldeota, meters: 3100),
];

MapStations _ok(List<NearbyStation> stations) =>
    (stations: stations, staleFrom: null);

/// O que a tela pediu aos carregadores falsos.
class _Chamadas {
  var locate = 0;
  var around = 0;
  var settings = 0;
  final prices = <List<String>>[];
  final directions = <(FuelStation, String)>[];
  final added = <String>[];
  final removed = <String>[];
}

Future<_Chamadas> _open(
  WidgetTester tester, {
  Future<LocationResult> Function()? locate,
  Future<MapStations> Function()? around,
  Future<Map<String, StationPrices>?> Function()? prices,
  Stream<List<FuelStation>>? favorites,
  bool writeFails = false,
}) async {
  tester.view.physicalSize = const Size(600, 1000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final calls = _Chamadas();

  await tester.pumpWidget(
    MaterialApp(
      home: StationsMapScreen(
        uid: 'uid-teste',
        showTiles: false,
        favorites: () => favorites ?? Stream.value(const []),
        addFavorite: (station) async {
          if (writeFails) throw Exception('permission-denied');
          calls.added.add(station.id);
        },
        removeFavorite: (id) async {
          if (writeFails) throw Exception('permission-denied');
          calls.removed.add(id);
        },
        locate: () {
          calls.locate++;
          return (locate ?? () async => _centro)();
        },
        stationsAround: (lat, lng) {
          calls.around++;
          return (around ?? () async => _ok(_postos))();
        },
        pricesLoader: (ids) {
          calls.prices.add(ids);
          return (prices ?? () async => const {})();
        },
        openDirections: (station, label) async {
          calls.directions.add((station, label));
          return true;
        },
        onOpenSettings: () => calls.settings++,
      ),
    ),
  );
  // `pump` e não `pumpAndSettle`: com a busca pendente o indicador gira para
  // sempre e a tela nunca "assenta".
  await tester.pump();
  await tester.pump();
  return calls;
}

Finder get _contributors => find.textContaining('OpenStreetMap contributors');

void main() {
  group('localização', () {
    testWidgets('procurando: indicador, ainda sem mapa', (tester) async {
      final gps = Completer<LocationResult>();
      await _open(tester, locate: () => gps.future);

      expect(find.byKey(const Key('map-locating')), findsOneWidget);
      expect(find.byType(FlutterMap), findsNothing);

      gps.complete(_centro);
      await tester.pump();
      expect(find.byType(FlutterMap), findsOneWidget);
    });

    testWidgets('negada: a frase, sem mapa e sem atalho de ajustes', (
      tester,
    ) async {
      await _open(tester, locate: () async => _semGps(LocationFailure.denied));

      expect(
        find.text(locationFailureMessage(LocationFailure.denied)),
        findsOneWidget,
      );
      expect(find.byType(FlutterMap), findsNothing);
      expect(find.byKey(const Key('map-settings')), findsNothing);
    });

    testWidgets('bloqueada para sempre: oferece os ajustes', (tester) async {
      final calls = await _open(
        tester,
        locate: () async => _semGps(LocationFailure.deniedForever),
      );

      await tester.tap(find.byKey(const Key('map-settings')));
      expect(calls.settings, 1);
    });

    testWidgets('tentar de novo pergunta ao GPS outra vez', (tester) async {
      var vez = 0;
      final calls = await _open(
        tester,
        locate: () async =>
            vez++ == 0 ? _semGps(LocationFailure.failed) : _centro,
      );

      await tester.tap(find.byKey(const Key('map-location-retry')));
      await tester.pump();
      await tester.pump();

      expect(calls.locate, 2);
      expect(find.byType(FlutterMap), findsOneWidget);
    });
  });

  group('postos', () {
    // O motivo de o mapa existir sem esperar: a Overpass levou ~30 s nas
    // medições, e os tiles vêm de outro servidor.
    testWidgets('o mapa aparece antes dos postos chegarem', (tester) async {
      final busca = Completer<MapStations>();
      await _open(tester, around: () => busca.future);

      expect(find.byType(FlutterMap), findsOneWidget);
      expect(find.byKey(const Key('map-me')), findsOneWidget);
      expect(find.byKey(const Key('map-searching')), findsOneWidget);
      expect(_contributors, findsOneWidget);

      busca.complete(_ok(_postos));
      await tester.pump();

      expect(find.byKey(const Key('map-searching')), findsNothing);
      expect(find.byKey(const Key('map-station-way-2')), findsOneWidget);
      expect(find.byKey(const Key('map-station-node-3')), findsOneWidget);
    });

    testWidgets('falhou sem arquivo: diz que falhou e tenta de novo', (
      tester,
    ) async {
      final calls = await _open(
        tester,
        around: () async => (stations: null, staleFrom: null),
      );

      expect(find.text('Não foi possível buscar os postos'), findsOneWidget);
      expect(_contributors, findsOneWidget);

      await tester.tap(find.byKey(const Key('map-retry')));
      await tester.pump();
      expect(calls.around, 2);
    });

    testWidgets('lista vencida: os postos e a data dela', (tester) async {
      await _open(
        tester,
        around: () async =>
            (stations: _postos, staleFrom: DateTime(2026, 10, 12)),
      );

      // ignore: avoid_print
      expect(
        find.text('Lista de 12/10 · não foi possível atualizar'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('map-station-way-2')), findsOneWidget);
      expect(find.byKey(const Key('map-retry')), findsOneWidget);
    });

    // "Nenhum posto" é resposta, não falha: dizer "não foi possível" mandaria
    // tentar de novo algo que não vai mudar.
    testWidgets('nenhum posto: outra frase, sem tentar de novo', (
      tester,
    ) async {
      await _open(tester, around: () async => _ok(const []));

      expect(find.text('Nenhum posto num raio de 10 km'), findsOneWidget);
      expect(find.text('Não foi possível buscar os postos'), findsNothing);
      expect(find.byKey(const Key('map-retry')), findsNothing);
    });

    testWidgets('com postos e lista atual, nenhuma faixa', (tester) async {
      await _open(tester);

      expect(find.byKey(const Key('map-searching')), findsNothing);
      expect(find.byKey(const Key('map-error')), findsNothing);
      expect(find.byKey(const Key('map-stale')), findsNothing);
      expect(find.byKey(const Key('map-empty')), findsNothing);
    });

    // Enquadrando os 10 km — antes de a câmera descer até o motorista — o zoom
    // fica perto de 11: logos ali se sobrepõem.
    testWidgets('ao abrir, os postos são pontos e não logos', (tester) async {
      await _open(tester);

      expect(find.byType(StationLogo), findsNothing);
    });

    testWidgets('os preços são pedidos uma vez, para todos', (tester) async {
      final calls = await _open(tester);

      expect(calls.prices, [
        ['node-3', 'way-2'],
      ]);
    });

    // O `SimpleAttributionWidget` do flutter_map é um Row que não quebra
    // linha. Testa-se a causa, não a aparência: com fonte enorme num celular
    // estreito, o crédito quebra a linha em vez de estourar.
    testWidgets('a atribuição quebra a linha com fonte grande', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await _open(tester);
      tester.view.physicalSize = const Size(360, 800);
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('map-attribution')), findsOneWidget);
    });

    // Visto no simulador em 2026-10-22: o mapa vai até a borda de baixo, e o
    // crédito ficava embaixo da barra de início, cortado pelo canto
    // arredondado do iPhone ("© OpenStreetMap contribu").
    testWidgets('o crédito fica acima da barra de início', (tester) async {
      tester.view.padding = const FakeViewPadding(bottom: 34);

      await _open(tester);

      final bottom = tester
          .getBottomRight(find.byKey(const Key('map-attribution')))
          .dy;
      expect(bottom, lessThanOrEqualTo(1000 - 34));
    });

    testWidgets('recentrar não pergunta ao GPS nem refaz a busca', (
      tester,
    ) async {
      final calls = await _open(tester);

      await tester.tap(find.byKey(const Key('map-recenter')));
      await tester.pump();

      expect(calls.locate, 1);
      expect(calls.around, 1);
    });
  });

  // Como nos apps de navegação: a tela abre no círculo de 10 km, que é o que
  // ela promete, e quando os postos chegam a câmera desce até o motorista.
  group('quando os postos chegam', () {
    MapCamera camera(WidgetTester tester) =>
        MapCamera.of(tester.element(find.byKey(const Key('map-me'))));

    const vizinho = FuelStation(
      id: 'node-9',
      name: 'Posto Vizinho',
      brand: 'Shell',
      lat: -3.7326,
      lng: -38.5262,
    );

    testWidgets('a câmera desce até o motorista, com os postos mais perto na '
        'tela', (tester) async {
      final busca = Completer<MapStations>();
      await _open(tester, around: () => busca.future);
      final circulo = camera(tester).zoom;

      busca.complete(_ok(_postos));
      await tester.pumpAndSettle();

      final depois = camera(tester);
      expect(depois.zoom, greaterThan(circulo + 1));
      expect(depois.zoom, lessThanOrEqualTo(nearbyMaxZoom));
      expect(depois.center.latitude, closeTo(_centro.lat!, 1e-4));
      expect(depois.center.longitude, closeTo(_centro.lng!, 1e-4));

      // Mais perto que isso deixaria de fora o posto que o motorista procura.
      final tela = tester.getRect(find.byType(FlutterMap));
      for (final id in ['way-2', 'node-3']) {
        final posto = tester.getCenter(find.byKey(Key('map-station-$id')));
        expect(tela.contains(posto), isTrue, reason: id);
      }
    });

    testWidgets('com posto do lado, para no zoom de rua, já com logos', (
      tester,
    ) async {
      await _open(
        tester,
        around: () async => _ok([(station: vizinho, meters: 90)]),
      );
      await tester.pumpAndSettle();

      expect(camera(tester).zoom, closeTo(nearbyMaxZoom, 1e-9));
      expect(find.byType(StationLogo), findsOneWidget);
    });

    // A busca leva ~30 s sem o arquivo: quem já arrastou o mapa nesse tempo
    // está olhando outro lugar, e puxá-lo de volta seria tirar o mapa da mão.
    testWidgets('quem mexeu no mapa antes fica onde está', (tester) async {
      final busca = Completer<MapStations>();
      await _open(tester, around: () => busca.future);

      await tester.drag(find.byType(FlutterMap), const Offset(-120, 80));
      // A inércia do arrasto termina antes de a busca voltar.
      await tester.pump(const Duration(seconds: 2));
      final mexido = camera(tester);

      busca.complete(_ok(_postos));
      await tester.pumpAndSettle();

      expect(camera(tester).zoom, mexido.zoom);
      expect(camera(tester).center, mexido.center);
    });

    // "Nenhum posto num raio de 10 km" é o círculo inteiro vazio: aproximar
    // mostraria só a rua, e esconderia a resposta.
    testWidgets('sem posto, o mapa fica no círculo', (tester) async {
      final busca = Completer<MapStations>();
      await _open(tester, around: () => busca.future);
      final circulo = camera(tester).zoom;

      busca.complete(_ok(const []));
      await tester.pumpAndSettle();

      expect(camera(tester).zoom, circulo);
    });

    testWidgets('com animações desligadas no sistema, chega sem voar', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );

      final busca = Completer<MapStations>();
      await _open(tester, around: () => busca.future);
      final circulo = camera(tester).zoom;

      busca.complete(_ok(_postos));
      await tester.pump();

      expect(camera(tester).zoom, greaterThan(circulo + 1));
    });
  });

  group('favorito', () {
    Future<_Chamadas> abrirAldeota(
      WidgetTester tester, {
      Stream<List<FuelStation>>? favorites,
      bool writeFails = false,
    }) async {
      final calls = await _open(
        tester,
        favorites: favorites,
        writeFails: writeFails,
      );
      await tester.tap(find.byKey(const Key('map-station-way-2')));
      await tester.pump();
      return calls;
    }

    IconButton star(WidgetTester tester) => tester.widget<IconButton>(
      find.descendant(
        of: find.byKey(const Key('map-favorite')),
        matching: find.byType(IconButton),
      ),
    );

    testWidgets('a estrela acende para o posto que é favorito', (tester) async {
      await abrirAldeota(tester, favorites: Stream.value(const [_aldeota]));

      expect(star(tester).isSelected, isTrue);
    });

    testWidgets('estrela apagada: tocar favorita o posto tocado', (
      tester,
    ) async {
      final calls = await abrirAldeota(tester);

      expect(star(tester).isSelected, isFalse);
      await tester.tap(find.byKey(const Key('map-favorite')));
      await tester.pump();

      expect(calls.added, ['way-2']);
      expect(calls.removed, isEmpty);
    });

    testWidgets('estrela acesa: tocar tira dos favoritos', (tester) async {
      final calls = await abrirAldeota(
        tester,
        favorites: Stream.value(const [_aldeota]),
      );

      await tester.tap(find.byKey(const Key('map-favorite')));
      await tester.pump();

      expect(calls.removed, ['way-2']);
      expect(calls.added, isEmpty);
    });

    // "Ainda não sei" não pode parecer "não é favorito": um toque ali
    // gravaria por cima de um favorito que só não tinha chegado.
    testWidgets('antes de saber os favoritos, a estrela não responde', (
      tester,
    ) async {
      final nunca = StreamController<List<FuelStation>>();
      addTearDown(nunca.close);
      final calls = await abrirAldeota(tester, favorites: nunca.stream);

      expect(star(tester).onPressed, isNull);
      await tester.tap(find.byKey(const Key('map-favorite')));
      await tester.pump();
      expect(calls.added, isEmpty);
    });

    testWidgets('escrita recusada avisa', (tester) async {
      await abrirAldeota(tester, writeFails: true);

      await tester.tap(find.byKey(const Key('map-favorite')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(
        // O toast desenha a mensagem num `RichText`.
        find.text(
          'Não foi possível atualizar os favoritos.',
          findRichText: true,
        ),
        findsOneWidget,
      );
      // O toast some sozinho; sem deixar passar o tempo, o temporizador dele
      // ficaria pendente no fim do teste.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });

    // Um StreamController simples recusa um segundo `listen`: se o listener
    // fosse aberto no `build`, o arrasto e o toque o reabririam e o teste
    // quebraria aqui.
    testWidgets('o listener dos favoritos é aberto uma vez só', (tester) async {
      final favoritos = StreamController<List<FuelStation>>();
      addTearDown(favoritos.close);

      await abrirAldeota(tester, favorites: favoritos.stream);
      favoritos.add(const [_aldeota]);
      await tester.pump();
      await tester.tap(find.byKey(const Key('map-selected-close')));
      await tester.pump();

      expect(tester.takeException(), isNull);
    });
  });

  group('posto tocado', () {
    Future<_Chamadas> abrirAldeota(
      WidgetTester tester, {
      Future<Map<String, StationPrices>?> Function()? prices,
    }) async {
      final calls = await _open(tester, prices: prices);
      await tester.tap(find.byKey(const Key('map-station-way-2')));
      await tester.pump();
      return calls;
    }

    testWidgets('mostra o card daquele posto, com o preço dele', (
      tester,
    ) async {
      await abrirAldeota(
        tester,
        prices: () async => {
          'way-2': StationPrices.fromMap({
            'prices': {'gasolina': 6.14},
          }),
        },
      );

      expect(find.byKey(const Key('map-selected')), findsOneWidget);
      expect(find.text('Posto Aldeota'), findsOneWidget);
      expect(find.text('Aldeota'), findsOneWidget);
      expect(find.text('R\$ 6,14'), findsOneWidget);
      // A atribuição continua visível com o card aberto.
      expect(_contributors, findsOneWidget);
    });

    testWidgets('preços ainda carregando não mostram —', (tester) async {
      final resposta = Completer<Map<String, StationPrices>?>();
      await abrirAldeota(tester, prices: () => resposta.future);

      expect(find.text('—'), findsNothing);
      expect(find.byKey(const Key('station-price-loading')), findsWidgets);
    });

    testWidgets('Ver histórico abre o posto tocado', (tester) async {
      await abrirAldeota(tester);

      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('map-selected')),
          matching: find.byKey(const Key('station-history')),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      final screen = tester.widget<PriceHistoryScreen>(
        find.byType(PriceHistoryScreen),
      );
      expect(screen.station.id, 'way-2');
      expect(screen.uid, 'uid-teste');
      // O mapa não sabe o combustível: decide o veículo ativo.
      expect(screen.fuel, isNull);
    });

    testWidgets('Como chegar leva o posto tocado e o título do card', (
      tester,
    ) async {
      final uso = await fakeTelemetry(tester);
      final calls = await abrirAldeota(tester);

      await tester.tap(find.byKey(const Key('map-directions')));
      await tester.pump();

      expect(calls.directions, hasLength(1));
      expect(uso.events.single.$1, 'como_chegar');
      expect(calls.directions.single.$1.id, 'way-2');
      expect(calls.directions.single.$2, 'Posto Aldeota');
    });

    testWidgets('fechar tira o card', (tester) async {
      await abrirAldeota(tester);

      await tester.tap(find.byKey(const Key('map-selected-close')));
      await tester.pump();

      expect(find.byKey(const Key('map-selected')), findsNothing);
    });
  });
}
