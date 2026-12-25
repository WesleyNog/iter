import 'dart:async';

import 'package:flutter/material.dart';
import 'package:iter/Utils/favoriteStations.dart';
import 'package:iter/controller/favoriteStationController.dart';
import 'package:iter/controller/stationController.dart';
import 'package:iter/model/stationPrices.dart';
import 'package:iter/model/supply.dart';
import 'package:iter/services/location.dart';
import 'package:iter/screens/priceHistoryScreen.dart';
import 'package:iter/services/overpass.dart';
import 'package:iter/widget/favoriteStar.dart';
import 'package:iter/widget/stationCard.dart';

/// "Postos favoritos", aberta pelo menu da Home: quanto está o combustível nos
/// postos de sempre. Ver `docs/specs/postos-favoritos.md`.
///
/// Os carregadores são opcionais pelo mesmo motivo de `StationsScreen`: em
/// produção ficam `null` e valem os serviços de verdade; no teste a tela roda
/// sem GPS e sem Firestore.
class FavoriteStationsScreen extends StatefulWidget {
  const FavoriteStationsScreen({
    super.key,
    required this.uid,
    this.favorites,
    this.addFavorite,
    this.removeFavorite,
    this.pricesLoader,
    this.locate,
  });

  final String uid;

  /// Uma função, e não o stream pronto: "Tentar de novo" precisa de um
  /// listener novo. `null` = `FavoriteStationController`.
  final Stream<List<FuelStation>> Function()? favorites;
  final Future<void> Function(FuelStation station)? addFavorite;
  final Future<void> Function(String stationId)? removeFavorite;
  final Future<Map<String, StationPrices>?> Function(List<String> ids)?
  pricesLoader;
  final Future<LocationResult> Function()? locate;

  @override
  State<FavoriteStationsScreen> createState() => _FavoriteStationsScreenState();
}

class _FavoriteStationsScreenState extends State<FavoriteStationsScreen> {
  /// `null` enquanto o listener não respondeu.
  List<FuelStation>? _favorites;
  bool _failed = false;
  StreamSubscription<List<FuelStation>>? _subscription;

  /// Desmarcados nesta visita. Continuam na lista, com a estrela apagada, até
  /// ele sair da tela: outro toque desfaz o engano, sem diálogo.
  final _lingering = <String, FuelStation>{};

  Map<String, StationPrices>? _prices;
  PricesState _pricesState = PricesState.loading;
  Set<String> _pricedIds = const {};

  /// Só para a distância no card. A ordem não depende dele — ver
  /// [_entries].
  LocationResult? _location;

  @override
  void initState() {
    super.initState();
    _listen();
    _locate();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  void _listen() {
    _subscription?.cancel();
    _failed = false;

    final watch =
        widget.favorites ?? () => FavoriteStationController.watch(widget.uid);
    _subscription = watch().listen(
      (stations) {
        setState(() {
          _favorites = stations;
          _failed = false;
        });
        _loadPrices();
      },
      onError: (Object e) {
        debugPrint('Favoritos: não foi possível ler: $e');
        if (mounted) setState(() => _failed = true);
      },
    );
  }

  Future<void> _locate() async {
    final location = await (widget.locate ?? currentLocation)();
    if (mounted) setState(() => _location = location);
  }

  /// Uma leitura de `gastop` para a lista inteira, e de novo só quando chega
  /// um favorito que ainda não tinha preço pedido.
  Future<void> _loadPrices() async {
    final ids = {
      for (final s in _favorites ?? const <FuelStation>[]) s.id,
      ..._lingering.keys,
    };
    if (ids.isEmpty || _pricedIds.containsAll(ids)) return;
    _pricedIds = ids;

    final load = widget.pricesLoader ?? StationController.pricesFor;
    final prices = await load(ids.toList());
    if (!mounted) return;

    setState(() {
      _prices = prices;
      _pricesState = prices == null ? PricesState.failed : PricesState.ready;
    });
  }

  Future<void> _toggle(FuelStation station, {required bool on}) async {
    if (!on) setState(() => _lingering[station.id] = station);

    final add =
        widget.addFavorite ??
        (s) => FavoriteStationController.add(widget.uid, s);
    final remove =
        widget.removeFavorite ??
        (id) => FavoriteStationController.remove(widget.uid, id);

    await saveFavorite(
      context,
      () => on ? add(station) : remove(station.id),
      on: on,
    );
  }

  /// Os favoritos e os desmarcados nesta visita, **sempre pelo título**.
  ///
  /// Não pela distância, ao contrário do abastecimento: o GPS chega depois da
  /// lista, e reordenar nessa hora faria os cards pularem sob o dedo. Aqui a
  /// lista é de consulta de preços; "qual está perto" é pergunta do mapa. A
  /// distância aparece no card assim que o GPS responde.
  List<FavoriteEntry> _entries(List<FuelStation> favorites) {
    final ids = {for (final s in favorites) s.id};
    final all = [
      ...favorites,
      for (final s in _lingering.values)
        if (!ids.contains(s.id)) s,
    ];

    final lat = _location?.lat;
    final lng = _location?.lng;

    return [
      for (final entry in orderFavorites(all, titleOf: stationTitle))
        (
          station: entry.station,
          meters: lat == null || lng == null
              ? null
              : distanceMeters(lat, lng, entry.station.lat, entry.station.lng),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Postos favoritos')),
      body: _body(),
    );
  }

  Widget _body() {
    if (_failed) {
      return _message(
        key: const Key('favorites-error'),
        icon: Icons.cloud_off_outlined,
        text: 'Não foi possível carregar os favoritos.',
        action: TextButton(
          key: const Key('favorites-retry'),
          onPressed: () => setState(_listen),
          child: const Text('Tentar de novo'),
        ),
      );
    }

    final favorites = _favorites;
    // "Nenhum favorito" antes de saber seria a mentira do sol do getWeather.
    if (favorites == null) {
      return const Center(
        key: Key('favorites-loading'),
        child: CircularProgressIndicator(),
      );
    }

    final entries = _entries(favorites);
    if (entries.isEmpty) {
      return _message(
        key: const Key('favorites-empty'),
        icon: Icons.star_border_rounded,
        text:
            'Nenhum posto favorito ainda. Toque na estrela de um posto no '
            'mapa ou na lista do abastecimento.',
      );
    }

    final ids = {for (final s in favorites) s.id};

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      itemCount: entries.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, i) {
        final station = entries[i].station;
        final favorite = ids.contains(station.id);

        return StationCard(
          key: Key('favorite-item-$i'),
          station: station,
          meters: entries[i].meters,
          pricesState: _pricesState,
          prices: _prices?[station.id],
          onHistory: () =>
              openPriceHistory(context, uid: widget.uid, station: station),
          trailing: FavoriteStar(
            key: Key('favorite-star-${station.id}'),
            favorite: favorite,
            onPressed: () => _toggle(station, on: !favorite),
          ),
        );
      },
    );
  }

  Widget _message({
    required Key key,
    required IconData icon,
    required String text,
    Widget? action,
  }) {
    return Center(
      key: key,
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: Colors.grey.shade500),
            const SizedBox(height: 12),
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: Colors.grey.shade700),
            ),
            ?action,
          ],
        ),
      ),
    );
  }
}
