import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:iter/Utils/stationFlag.dart';
import 'package:iter/Utils/stationsMap.dart';
import 'package:iter/Utils/usageEvent.dart';
import 'package:iter/controller/favoriteStationController.dart';
import 'package:iter/controller/stationController.dart';
import 'package:iter/model/stationPrices.dart';
import 'package:iter/model/supply.dart';
import 'package:iter/screens/priceHistoryScreen.dart';
import 'package:iter/services/directions.dart';
import 'package:iter/services/location.dart';
import 'package:iter/services/overpass.dart';
import 'package:iter/services/stationsCache.dart';
import 'package:iter/services/telemetry.dart';
import 'package:iter/widget/favoriteStar.dart';
import 'package:iter/widget/glassSurface.dart';
import 'package:iter/widget/notificationPush.dart';
import 'package:iter/widget/stationCard.dart';
import 'package:latlong2/latlong.dart';

/// "Postos perto de você": a posição atual e os postos num raio de 10 km.
///
/// É o contrário de "Postos da região". Lá a lista serve para escolher o posto
/// de um abastecimento já feito, muitas vezes de casa, e o GPS é o lugar
/// errado; aqui a pergunta é "onde tem posto por aqui?", e o GPS é exatamente
/// o centro certo. Ver `docs/specs/mapa-de-postos.md`.
///
/// Os carregadores são opcionais pelo mesmo motivo de `StationsScreen`: em
/// produção ficam `null` e valem os serviços de verdade; no teste a tela roda
/// sem GPS, sem rede, sem Firestore e sem tiles.
class StationsMapScreen extends StatefulWidget {
  const StationsMapScreen({
    super.key,
    required this.uid,
    this.locate,
    this.stationsAround,
    this.pricesLoader,
    this.openDirections,
    this.onOpenSettings,
    this.favorites,
    this.addFavorite,
    this.removeFavorite,
    this.showTiles = true,
  });

  /// De quem são os favoritos da estrela.
  final String uid;

  final Future<LocationResult> Function()? locate;
  final Future<MapStations> Function(double lat, double lng)? stationsAround;
  final Future<Map<String, StationPrices>?> Function(List<String> ids)?
  pricesLoader;
  final Future<bool> Function(FuelStation station, String label)?
  openDirections;
  final VoidCallback? onOpenSettings;

  /// `null` = `FavoriteStationController` com o [uid]. Ver
  /// `docs/specs/postos-favoritos.md`.
  final Stream<List<FuelStation>> Function()? favorites;
  final Future<void> Function(FuelStation station)? addFavorite;
  final Future<void> Function(String stationId)? removeFavorite;

  /// `false` no teste: sem rede todo tile falha, e um tile que falha não testa
  /// nada desta tela.
  final bool showTiles;

  @override
  State<StationsMapScreen> createState() => _StationsMapScreenState();
}

class _StationsMapScreenState extends State<StationsMapScreen>
    with SingleTickerProviderStateMixin {
  final _map = MapController();

  /// O mapa já está na árvore e o controller responde. Antes disso,
  /// `_map.camera` lança.
  bool _mapReady = false;

  /// O motorista arrastou ou deu zoom. Daí em diante a câmera é dele: a busca
  /// que voltar depois não a move.
  bool _touched = false;

  /// A descida até o motorista acontece uma vez por abertura da tela — um
  /// "Tentar de novo" que volta não puxa a câmera outra vez.
  bool _framedNearby = false;

  /// A animação da descida. Criada só quando há descida.
  AnimationController? _flight;

  /// Criada uma vez: cada `osmTileLayer()` abre um cliente HTTP.
  late final TileLayer? _tiles = widget.showTiles ? osmTileLayer() : null;

  /// `null` enquanto o GPS não respondeu.
  LocationResult? _location;

  /// A busca dos postos ainda não voltou. O mapa já está na tela: os tiles vêm
  /// de outro servidor, e a Overpass levou ~30 s nas medições.
  bool _searching = false;
  MapStations? _result;

  /// Os marcadores dos dois zooms, montados uma vez por resultado — e não a
  /// cada quadro do arrasto.
  List<Marker> _dots = const [];
  List<Marker> _logos = const [];

  Map<String, StationPrices>? _prices;
  PricesState _pricesState = PricesState.loading;

  NearbyStation? _selected;

  /// Resposta de uma busca que não é mais a da tela — "Tentar de novo" no
  /// meio de outra — é descartada.
  int _generation = 0;

  /// Os ids dos postos favoritos. `null` enquanto o listener não respondeu —
  /// e então a estrela fica desativada: "ainda não sei" não pode parecer "não
  /// é favorito".
  Set<String>? _favoriteIds;
  StreamSubscription<List<FuelStation>>? _favorites;

  @override
  void initState() {
    super.initState();
    _locate();
    // Aberto uma vez, aqui, e não no `build`: lá ele se reinscreveria a cada
    // reconstrução — e o mapa reconstrói a cada quadro de arrasto.
    _favorites =
        (widget.favorites?.call() ??
                FavoriteStationController.watch(widget.uid))
            .listen(
              (stations) => setState(
                () => _favoriteIds = {for (final s in stations) s.id},
              ),
              // Regra fora do ar, sem rede na primeira leitura: a estrela
              // continua desativada, que é a verdade.
              onError: (Object e) =>
                  debugPrint('Favoritos: não foi possível ler: $e'),
            );
  }

  @override
  void dispose() {
    _favorites?.cancel();
    _flight?.dispose();
    _map.dispose();
    super.dispose();
  }

  // ----------------------------------------------------------- Carregar

  Future<void> _locate() async {
    final generation = ++_generation;

    final load = widget.locate ?? currentLocation;
    final location = await load();
    if (!mounted || generation != _generation) return;

    setState(() => _location = location);

    final lat = location.lat;
    final lng = location.lng;
    if (location.failure == null && lat != null && lng != null) {
      _search(lat, lng);
    }
  }

  Future<void> _search(double lat, double lng) async {
    final generation = ++_generation;
    // O resultado anterior fica na tela enquanto a nova busca não volta: a
    // lista vencida continua útil durante o "Tentar de novo".
    setState(() => _searching = true);

    final load = widget.stationsAround ?? StationsCache().around;
    final result = await load(lat, lng);
    if (!mounted || generation != _generation) return;

    final stations = result.stations ?? const <NearbyStation>[];
    setState(() {
      _searching = false;
      _result = result;
      _dots = _markers(stations, StationMarkerKind.dot);
      _logos = _markers(stations, StationMarkerKind.logo);
      _prices = null;
      _pricesState = PricesState.loading;
      _selected = null;
    });

    _frameNearby();
    if (stations.isNotEmpty) _loadPrices(generation, stations);
  }

  /// Desce a câmera do círculo de 10 km até o motorista, como num app de
  /// navegação, enquadrando os postos mais perto dele (`nearbyFrame`) e
  /// parando no zoom de rua (`nearbyMaxZoom`).
  ///
  /// Espera as duas coisas — o mapa pronto e os postos — porque qualquer uma
  /// chega primeiro: do arquivo, os postos voltam antes do primeiro quadro do
  /// mapa; da Overpass, ~30 s depois. Sem posto não desce: "nenhum posto num
  /// raio de 10 km" é o círculo inteiro vazio, e é ele que responde.
  void _frameNearby() {
    final lat = _location?.lat;
    final lng = _location?.lng;
    final stations = _result?.stations;
    if (_framedNearby || _touched || !_mapReady) return;
    if (lat == null || lng == null || stations == null || stations.isEmpty) {
      return;
    }
    _framedNearby = true;

    final target = CameraFit.coordinates(
      coordinates: nearbyFrame(LatLng(lat, lng), stations),
      // Folga para o logo do posto da borda e para o botão de recentrar.
      padding: const EdgeInsets.all(48),
      maxZoom: nearbyMaxZoom,
    ).fit(_map.camera);

    if (MediaQuery.of(context).disableAnimations) {
      _map.move(target.center, target.zoom);
      return;
    }
    _flyTo(target.center, target.zoom);
  }

  void _flyTo(LatLng center, double zoom) {
    final start = _map.camera;
    final flight = _flight = AnimationController(
      vsync: this,
      duration: nearbyFlight,
    );
    final t = CurvedAnimation(parent: flight, curve: Curves.easeInOutCubic);
    final lat = Tween(begin: start.center.latitude, end: center.latitude);
    final lng = Tween(begin: start.center.longitude, end: center.longitude);
    final z = Tween(begin: start.zoom, end: zoom);

    flight.addListener(
      () => _map.move(LatLng(lat.evaluate(t), lng.evaluate(t)), z.evaluate(t)),
    );
    flight.forward();
  }

  /// O primeiro gesto do motorista para a descida no meio e desliga as
  /// próximas. Os `move` da própria descida chegam aqui com `hasGesture`
  /// falso, e não contam.
  void _onCameraMoved(MapCamera camera, bool hasGesture) {
    if (!hasGesture || _touched) return;
    _touched = true;
    _flight?.stop();
  }

  /// Uma leitura para a lista inteira, em blocos de 30 — a mesma de "Postos da
  /// região". 227 postos são 8 consultas, cobradas pelo que existe.
  Future<void> _loadPrices(int generation, List<NearbyStation> stations) async {
    final load = widget.pricesLoader ?? StationController.pricesFor;
    final prices = await load([for (final s in stations) s.station.id]);
    if (!mounted || generation != _generation) return;

    setState(() {
      _prices = prices;
      _pricesState = prices == null ? PricesState.failed : PricesState.ready;
    });
  }

  // -------------------------------------------------------------- Ações

  void _retryLocation() {
    // Sem localização o mapa sai da árvore; o próximo avisa quando estiver
    // pronto.
    _mapReady = false;
    setState(() => _location = null);
    _locate();
  }

  void _retrySearch() {
    final location = _location;
    final lat = location?.lat;
    final lng = location?.lng;
    if (lat != null && lng != null) _search(lat, lng);
  }

  void _select(NearbyStation nearby) => setState(() => _selected = nearby);

  /// Volta a câmera para o motorista, no zoom em que ele está. Não pergunta ao
  /// GPS de novo nem refaz a busca: quem andou reabre a tela.
  void _recenter(LatLng me) => _map.move(me, _map.camera.zoom);

  /// Marca ou desmarca. A estrela muda na hora pelo próprio listener, que
  /// recebe a escrita local antes do servidor; se o servidor recusar, o
  /// listener a desfaz sozinho, e aqui só se avisa.
  Future<void> _toggleFavorite(FuelStation station, {required bool on}) async {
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

  Future<void> _directions(FuelStation station) async {
    final open =
        widget.openDirections ??
        (station, label) => openDirections(station, label: label);

    final opened = await open(station, stationTitle(station));
    if (opened) Telemetry.instance.log(UsageEvent.comoChegar);
    if (opened || !mounted) return;

    showNotification(
      context: context,
      type: 'error',
      msg: 'Não foi possível abrir um app de navegação.',
    );
  }

  // ----------------------------------------------------------------- UI

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Postos perto de você')),
      body: _body(),
    );
  }

  Widget _body() {
    final location = _location;
    if (location == null) return _locating();

    final failure = location.failure;
    final lat = location.lat;
    final lng = location.lng;
    // Sem posição não há mapa: um mapa de Fortaleza sem o motorista e sem
    // postos não responde à pergunta da tela.
    if (failure != null || lat == null || lng == null) {
      return _locationProblem(failure ?? LocationFailure.failed);
    }

    final me = LatLng(lat, lng);
    final strip = _strip();
    final selected = _selected;

    // O mapa vai até a borda de baixo da tela. Sem o recuo, o crédito ficava
    // embaixo da barra de início e cortado pelo canto arredondado do iPhone —
    // visto no simulador. Com o card aberto a borda de baixo é dele, que já
    // tem o próprio `SafeArea`.
    final bottomInset = selected == null
        ? MediaQuery.paddingOf(context).bottom
        : 0.0;

    return Column(
      children: [
        Expanded(
          child: Stack(
            children: [
              _mapOf(me),
              if (strip != null)
                Positioned(top: 12, left: 12, right: 12, child: strip),
              Positioned(
                right: 0,
                bottom: bottomInset,
                // Metade da largura no máximo: com fonte grande ele quebra a
                // linha em vez de atravessar o mapa.
                child: const _Attribution(),
              ),
              Positioned(
                right: 12,
                // Acima da atribuição, que não pode ficar coberta.
                bottom: 36 + bottomInset,
                child: FloatingActionButton.small(
                  key: const Key('map-recenter'),
                  heroTag: null,
                  tooltip: 'Voltar para onde estou',
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.blue.shade700,
                  onPressed: () => _recenter(me),
                  child: const Icon(Icons.my_location),
                ),
              ),
            ],
          ),
        ),
        // Fora do mapa, e não por cima: assim o card nunca cobre a
        // atribuição, que fica no rodapé do mapa.
        if (selected != null) _panel(selected),
      ],
    );
  }

  Widget _mapOf(LatLng me) {
    const distance = Distance();

    return FlutterMap(
      mapController: _map,
      options: MapOptions(
        // Enquadra o círculo inteiro: o raio é o que a tela promete.
        initialCameraFit: CameraFit.coordinates(
          coordinates: [
            for (final bearing in const [0, 90, 180, 270])
              distance.offset(me, mapRadiusMeters, bearing),
          ],
          padding: const EdgeInsets.all(24),
        ),
        minZoom: 9,
        maxZoom: 18,
        // O flutter_map chama `onMapReady` num post-frame registrado antes do
        // que aplica o `initialCameraFit`: aqui a câmera ainda é a padrão dele
        // (Kiev, zoom 13), e a descida partiria de lá. A microtask só roda
        // depois do quadro inteiro, com o círculo já enquadrado.
        onMapReady: () => scheduleMicrotask(() {
          if (!mounted) return;
          _mapReady = true;
          _frameNearby();
        }),
        onPositionChanged: _onCameraMoved,
        interactionOptions: const InteractionOptions(
          // Mapa girado é o mapa de outra cidade para quem olha de relance.
          flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
        ),
        onTap: (_, _) {
          if (_selected != null) setState(() => _selected = null);
        },
      ),
      children: [
        ?_tiles,
        CircleLayer(
          circles: [
            CircleMarker(
              point: me,
              radius: mapRadiusMeters,
              useRadiusInMeter: true,
              color: Colors.blue.withValues(alpha: 0.05),
              borderColor: Colors.blue.shade700.withValues(alpha: 0.5),
              borderStrokeWidth: 1.5,
            ),
          ],
        ),
        _ZoomedMarkers(dots: _dots, logos: _logos),
        MarkerLayer(
          markers: [
            Marker(
              point: me,
              width: 22,
              height: 22,
              child: const _Me(key: Key('map-me')),
            ),
          ],
        ),
      ],
    );
  }

  List<Marker> _markers(List<NearbyStation> stations, StationMarkerKind kind) {
    final dot = kind == StationMarkerKind.dot;
    // O ponto é pequeno para não cobrir o vizinho, mas o alvo do toque não:
    // 10 px na rua, com o celular na mão, é toque perdido.
    final size = dot ? 28.0 : 36.0;

    return [
      for (final nearby in stations)
        Marker(
          point: LatLng(nearby.station.lat, nearby.station.lng),
          width: size,
          height: size,
          child: GestureDetector(
            key: Key('map-station-${nearby.station.id}'),
            behavior: HitTestBehavior.opaque,
            onTap: () => _select(nearby),
            child: Center(
              child: dot
                  ? const _StationDot()
                  : StationLogo(flag: flagOf(nearby.station), size: 32),
            ),
          ),
        ),
    ];
  }

  /// A faixa de cima: o estado da busca, quando há algo a dizer.
  ///
  /// Cada situação tem a **sua** frase — a regra do `getWeather`: "não foi
  /// possível" sobre uma busca que deu certo e voltou vazia mandaria tentar de
  /// novo algo que não vai mudar.
  Widget? _strip() {
    if (_searching) {
      return const _Strip(
        key: Key('map-searching'),
        text: 'Buscando postos…',
        loading: true,
      );
    }

    final result = _result;
    if (result == null) return null;

    final stations = result.stations;
    if (stations == null) {
      return _Strip(
        key: const Key('map-error'),
        text: 'Não foi possível buscar os postos',
        icon: Icons.cloud_off_outlined,
        onRetry: _retrySearch,
      );
    }

    final staleFrom = result.staleFrom;
    if (staleFrom != null) {
      return _Strip(
        key: const Key('map-stale'),
        text: staleListNote(staleFrom),
        icon: Icons.history,
        onRetry: _retrySearch,
      );
    }

    if (stations.isEmpty) {
      return _Strip(
        key: const Key('map-empty'),
        text: 'Nenhum posto num raio de ${(mapRadiusMeters / 1000).round()} km',
        icon: Icons.local_gas_station_outlined,
      );
    }

    return null;
  }

  Widget _panel(NearbyStation selected) {
    final station = selected.station;
    final favoriteIds = _favoriteIds;
    final favorite = favoriteIds?.contains(station.id) ?? false;

    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black12,
            blurRadius: 12,
            offset: Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              StationCard(
                key: const Key('map-selected'),
                station: station,
                meters: selected.meters,
                pricesState: _pricesState,
                prices: _prices?[station.id],
                onHistory: () => openPriceHistory(
                  context,
                  uid: widget.uid,
                  station: station,
                ),
                trailing: IconButton(
                  key: const Key('map-selected-close'),
                  tooltip: 'Fechar',
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(() => _selected = null),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    // O azul da marca, como "Publicar" e "Marcar empresa": sem
                    // estilo, o `FilledButton` sai no roxo do tema, que
                    // nenhuma outra tela usa.
                    child: FilledButton.icon(
                      key: const Key('map-directions'),
                      onPressed: () => _directions(station),
                      style: FilledButton.styleFrom(
                        backgroundColor: GlassIndicator.accent,
                        minimumSize: const Size.fromHeight(46),
                      ),
                      icon: const Icon(Icons.directions),
                      label: const Text('Como chegar'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FavoriteStar(
                    key: const Key('map-favorite'),
                    framed: true,
                    favorite: favorite,
                    onPressed: favoriteIds == null
                        ? null
                        : () => _toggleFavorite(station, on: !favorite),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _locating() {
    return Center(
      key: const Key('map-locating'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(
            'Procurando sua localização…',
            style: TextStyle(fontSize: 14, color: Colors.grey.shade700),
          ),
        ],
      ),
    );
  }

  Widget _locationProblem(LocationFailure failure) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.location_off_outlined,
              size: 40,
              color: Colors.grey.shade500,
            ),
            const SizedBox(height: 12),
            Text(
              locationFailureMessage(failure),
              key: const Key('map-location-error'),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: Colors.grey.shade700),
            ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.center,
              children: [
                TextButton(
                  key: const Key('map-location-retry'),
                  onPressed: _retryLocation,
                  child: const Text('Tentar de novo'),
                ),
                // Só quando abrir os ajustes é de fato o que resolve —
                // oferecer isso a quem tocou em "agora não" é insistência.
                if (opensSettings(failure))
                  TextButton(
                    key: const Key('map-settings'),
                    onPressed: widget.onOpenSettings ?? openLocationSettings,
                    child: const Text('Abrir ajustes'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Os postos no desenho do zoom atual: ponto afastado, logo de perto.
///
/// Lê o zoom do próprio mapa (`MapCamera.of`), então reconstrói a cada quadro
/// do arrasto — e por isso só **escolhe** entre duas listas prontas.
class _ZoomedMarkers extends StatelessWidget {
  const _ZoomedMarkers({required this.dots, required this.logos});

  final List<Marker> dots;
  final List<Marker> logos;

  @override
  Widget build(BuildContext context) {
    final kind = markerKindFor(MapCamera.of(context).zoom);
    return MarkerLayer(markers: kind == StationMarkerKind.dot ? dots : logos);
  }
}

class _StationDot extends StatelessWidget {
  const _StationDot();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 12,
      height: 12,
      decoration: BoxDecoration(
        color: Colors.orange.shade800,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 1.5),
      ),
    );
  }
}

/// O motorista: o ponto azul que todo app de mapa usa para "você".
class _Me extends StatelessWidget {
  const _Me({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.blue.shade600,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
      ),
    );
  }
}

/// O crédito do OpenStreetMap, no canto inferior direito do mapa.
///
/// Ver `osmAttribution`: sempre visível, e quebrando a linha com fonte grande.
class _Attribution extends StatelessWidget {
  const _Attribution();

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width / 2,
      ),
      child: ColoredBox(
        color: Colors.white.withValues(alpha: 0.85),
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: Text(
            osmAttribution,
            key: Key('map-attribution'),
            textAlign: TextAlign.end,
            style: TextStyle(fontSize: 11, color: Colors.black87),
          ),
        ),
      ),
    );
  }
}

/// A faixa de estado por cima do mapa.
class _Strip extends StatelessWidget {
  const _Strip({
    super.key,
    required this.text,
    this.icon,
    this.loading = false,
    this.onRetry,
  });

  final String text;
  final IconData? icon;
  final bool loading;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final leading = icon;

    return Material(
      color: Colors.white,
      elevation: 2,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
        child: Row(
          children: [
            if (loading)
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else if (leading != null)
              Icon(leading, size: 18, color: Colors.grey.shade600),
            const SizedBox(width: 10),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(text, style: const TextStyle(fontSize: 13)),
              ),
            ),
            if (onRetry != null)
              TextButton(
                key: const Key('map-retry'),
                onPressed: onRetry,
                child: const Text('Tentar de novo'),
              ),
          ],
        ),
      ),
    );
  }
}
