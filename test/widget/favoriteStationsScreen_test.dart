import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iter/model/stationPrices.dart';
import 'package:iter/model/supply.dart';
import 'package:iter/screens/priceHistoryScreen.dart';
import 'package:iter/screens/favoriteStationsScreen.dart';
import 'package:iter/services/location.dart';

const _centro = FuelStation(
  id: 'node-7',
  name: 'Posto Centro',
  lat: -3.7310,
  lng: -38.5210,
);

const _aguaFria = FuelStation(
  id: 'way-3',
  name: 'Água Fria',
  lat: -3.7800,
  lng: -38.4800,
);

const LocationResult _gps = (lat: -3.73, lng: -38.52, failure: null);

class _Chamadas {
  final added = <String>[];
  final removed = <String>[];
  final prices = <List<String>>[];
  var aberturas = 0;
}

Future<_Chamadas> _open(
  WidgetTester tester, {
  Stream<List<FuelStation>> Function()? favorites,
  Future<Map<String, StationPrices>?> Function()? prices,
  Future<LocationResult> Function()? locate,
}) async {
  tester.view.physicalSize = const Size(1200, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final calls = _Chamadas();

  await tester.pumpWidget(
    MaterialApp(
      home: FavoriteStationsScreen(
        uid: 'uid-teste',
        favorites: () {
          calls.aberturas++;
          return (favorites ?? () => Stream.value(const []))();
        },
        addFavorite: (station) async => calls.added.add(station.id),
        removeFavorite: (id) async => calls.removed.add(id),
        pricesLoader: (ids) {
          calls.prices.add(ids);
          return (prices ?? () async => const {})();
        },
        locate: locate ?? () async => _gps,
      ),
    ),
  );
  // `pump` e não `pumpAndSettle`: carregando, o indicador gira para sempre.
  await tester.pump();
  await tester.pump();
  return calls;
}

List<String> _titles(WidgetTester tester) => tester
    .widgetList<Text>(find.byKey(const Key('station-title')))
    .map((t) => t.data!)
    .toList();

IconButton _star(WidgetTester tester, String id) => tester.widget<IconButton>(
  find.descendant(
    of: find.byKey(Key('favorite-star-$id')),
    matching: find.byType(IconButton),
  ),
);

void main() {
  group('estados — cada um com a sua frase', () {
    testWidgets('carregando não diz que não há favoritos', (tester) async {
      final nunca = StreamController<List<FuelStation>>();
      addTearDown(nunca.close);
      await _open(tester, favorites: () => nunca.stream);

      expect(find.byKey(const Key('favorites-loading')), findsOneWidget);
      expect(find.byKey(const Key('favorites-empty')), findsNothing);
    });

    testWidgets('nenhum favorito explica como favoritar', (tester) async {
      await _open(tester);

      expect(find.byKey(const Key('favorites-empty')), findsOneWidget);
      expect(find.textContaining('Toque na estrela'), findsOneWidget);
    });

    testWidgets('falha tem outra frase, e tentar de novo reabre o listener', (
      tester,
    ) async {
      var vez = 0;
      final calls = await _open(
        tester,
        favorites: () => vez++ == 0
            ? Stream.error(Exception('permission-denied'))
            : Stream.value(const [_centro]),
      );

      expect(
        find.text('Não foi possível carregar os favoritos.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('favorites-empty')), findsNothing);

      await tester.tap(find.byKey(const Key('favorites-retry')));
      await tester.pump();
      await tester.pump();

      expect(calls.aberturas, 2);
      expect(_titles(tester), ['Posto Centro']);
    });
  });

  group('a lista', () {
    // Pelo título mesmo com GPS: ele chega depois da lista, e reordenar
    // nessa hora faria os cards pularem sob o dedo.
    testWidgets('pelo título, com GPS ou sem, e a distância quando ele vem', (
      tester,
    ) async {
      await _open(
        tester,
        favorites: () => Stream.value(const [_centro, _aguaFria]),
      );

      // O Centro está a ~100 m do GPS; mesmo assim, "Água Fria" vem antes.
      expect(_titles(tester), ['Água Fria', 'Posto Centro']);
      expect(find.byKey(const Key('station-distance')), findsNWidgets(2));
    });

    testWidgets('sem GPS, a lista vem igual e sem distância', (tester) async {
      await _open(
        tester,
        favorites: () => Stream.value(const [_centro, _aguaFria]),
        locate: () async =>
            (lat: null, lng: null, failure: LocationFailure.denied),
      );

      expect(_titles(tester), ['Água Fria', 'Posto Centro']);
      expect(find.byKey(const Key('station-distance')), findsNothing);
    });

    testWidgets('Ver histórico abre o favorito tocado', (tester) async {
      await _open(
        tester,
        favorites: () => Stream.value(const [_centro, _aguaFria]),
      );

      // "Água Fria" vem primeiro: o histórico tem que ser o do segundo card.
      await tester.tap(find.byKey(const Key('station-history')).last);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(
        tester
            .widget<PriceHistoryScreen>(find.byType(PriceHistoryScreen))
            .station
            .id,
        _centro.id,
      );
    });

    testWidgets('mostra o preço de hoje de cada favorito', (tester) async {
      final calls = await _open(
        tester,
        favorites: () => Stream.value(const [_centro]),
        prices: () async => {
          'node-7': StationPrices.fromMap({
            'prices': {'gasolina': 6.14},
          }),
        },
      );
      await tester.pump();

      expect(calls.prices, [
        ['node-7'],
      ]);
      expect(find.text('R\$ 6,14'), findsOneWidget);
    });
  });

  group('a estrela', () {
    // Um toque errado não some com o posto de sempre: o card fica, apagado,
    // e outro toque desfaz. Some só na próxima vez que a tela abrir.
    testWidgets('tirar mantém o card, apagado, e outro toque desfaz', (
      tester,
    ) async {
      final favoritos = StreamController<List<FuelStation>>();
      addTearDown(favoritos.close);
      final calls = await _open(tester, favorites: () => favoritos.stream);
      favoritos.add(const [_centro]);
      await tester.pump();

      expect(_star(tester, 'node-7').isSelected, isTrue);
      await tester.tap(find.byKey(const Key('favorite-star-node-7')));
      await tester.pump();
      expect(calls.removed, ['node-7']);

      // O listener confirma a remoção; o card continua.
      favoritos.add(const []);
      await tester.pump();
      expect(_titles(tester), ['Posto Centro']);
      expect(_star(tester, 'node-7').isSelected, isFalse);

      await tester.tap(find.byKey(const Key('favorite-star-node-7')));
      await tester.pump();
      expect(calls.added, ['node-7']);
    });

    testWidgets('tirar não pede os preços de novo', (tester) async {
      final favoritos = StreamController<List<FuelStation>>();
      addTearDown(favoritos.close);
      final calls = await _open(tester, favorites: () => favoritos.stream);
      favoritos.add(const [_centro, _aguaFria]);
      await tester.pump();

      await tester.tap(find.byKey(const Key('favorite-star-node-7')));
      favoritos.add(const [_aguaFria]);
      await tester.pump();

      expect(calls.prices, hasLength(1));
    });
  });
}
