import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:iter/Utils/adUnits.dart';
import 'package:iter/Utils/favoriteStations.dart';
import 'package:iter/Utils/stationAds.dart';
import 'package:iter/Utils/stationFilter.dart';
import 'package:iter/Utils/stationsMap.dart';
import 'package:iter/Utils/usageEvent.dart';
import 'package:iter/controller/favoriteStationController.dart';
import 'package:iter/controller/stationController.dart';
import 'package:iter/model/stationPrices.dart';
import 'package:iter/model/supply.dart';
import 'package:iter/services/feedBanners.dart';
import 'package:iter/services/geocoding.dart';
import 'package:iter/services/location.dart';
import 'package:iter/services/overpass.dart';
import 'package:iter/services/stationsCache.dart';
import 'package:iter/screens/priceHistoryScreen.dart';
import 'package:iter/services/telemetry.dart';
import 'package:iter/widget/favoriteStar.dart';
import 'package:iter/widget/feedBannerSlot.dart';
import 'package:iter/widget/placeSearch.dart';
import 'package:iter/widget/stationCard.dart';

/// Resultado da busca por postos em volta do aparelho: a lista, ou o
/// motivo de não ter dado.
///
/// `failure` é **só** problema de localização. Localização certa com a
/// Overpass fora do ar volta com `failure: null` e `stations: null` — mandar
/// "não foi possível obter sua localização" a quem tem GPS funcionando o faria
/// mexer no lugar errado.
///
/// `staleFrom` só vem preenchido quando a lista é a do arquivo da região
/// **vencido**, usado porque a atualização falhou: é a data do download, e a
/// tela a mostra. Ver `StationsCache`.
typedef StationsSnapshot = ({
  List<NearbyStation>? stations,
  double? lat,
  double? lng,
  LocationFailure? failure,
  DateTime? staleFrom,
});

/// O que "Postos da região" devolve ao formulário.
///
/// [nearMe] diz se a lista estava em volta do GPS. Em "Outra localização" e em
/// "Favoritos" a posição do aparelho pode ser a casa de quem registra, não o
/// lugar do abastecimento, e o formulário deixa `Supply.lat/lng` nulos.
class StationChoice {
  const StationChoice.picked(FuelStation this.station, {required this.nearMe})
    : typedName = null;

  const StationChoice.typed(String this.typedName, {required this.nearMe})
    : station = null;

  /// Posto da lista, com o id do OSM.
  final FuelStation? station;

  /// "Outro / não listado": só o nome, que nunca vai para `gastop`.
  final String? typedName;

  final bool nearMe;
}

/// De onde vem a lista da tela.
enum _Source {
  /// Em volta do GPS — "Minha localização".
  gps,

  /// Em volta de um lugar buscado — "Outra localização".
  place,

  /// Os postos favoritos, sem centro nenhum: aparecem sem GPS e sem Overpass.
  favorites,
}

/// "Postos da região": a lista de postos com logo, bairro, distância e preços.
///
/// Existe por causa de quem registra **depois**: em casa, a lista em volta do
/// GPS é a lista em volta de casa, e o posto do abastecimento não estava
/// nela. "Outra localização" recentra a busca num bairro ou endereço, e
/// "Favoritos" mostra os postos de sempre sem busca nenhuma. Ver
/// `docs/specs/postos-da-regiao.md` e `docs/specs/postos-favoritos.md`.
///
/// Os carregadores são opcionais pelo mesmo motivo de `AddSupply`: em produção
/// ficam `null` e a tela usa os serviços de verdade; no teste, ela inteira roda
/// sem GPS, sem rede e sem Firestore.
class StationsScreen extends StatefulWidget {
  const StationsScreen({
    super.key,
    required this.uid,
    required this.nearby,
    required this.locate,
    this.current,
    this.fuel,
    this.stationsAround,
    this.pricesLoader,
    this.placeSearch,
    this.onOpenSettings,
    this.favorites,
    this.addFavorite,
    this.removeFavorite,
    this.banners,
  });

  /// De quem são os favoritos.
  final String uid;

  /// A busca em volta do GPS **já iniciada** pelo formulário: começa quando
  /// ele abre, e ao chegar aqui a lista costuma estar pronta.
  final Future<StationsSnapshot> nearby;

  /// Busca em volta do GPS de novo — o "tentar de novo".
  final Future<StationsSnapshot> Function() locate;

  /// O que já estava escolhido, para marcar o card e preencher o nome digitado.
  final StationChoice? current;

  /// O combustível do formulário, para o histórico de preços abrir nele.
  final SupplyFuel? fuel;

  /// `null` = o arquivo da região (`StationsCache`) com o raio da lista.
  final Future<MapStations> Function(double lat, double lng)? stationsAround;
  final Future<Map<String, StationPrices>?> Function(List<String> ids)?
  pricesLoader;
  final PlaceSearcher? placeSearch;
  final VoidCallback? onOpenSettings;

  /// Uma função, e não o stream pronto: "Tentar de novo" depois de uma falha
  /// precisa de um listener novo. `null` = `FavoriteStationController`.
  final Stream<List<FuelStation>> Function()? favorites;
  final Future<void> Function(FuelStation station)? addFavorite;
  final Future<void> Function(String stationId)? removeFavorite;

  /// Os banners da lista. `null` = os de verdade, criados e liberados pela
  /// própria tela; o teste passa os seus, com um carregador falso, e os libera.
  final FeedBanners? banners;

  @override
  State<StationsScreen> createState() => _StationsScreenState();
}

class _StationsScreenState extends State<StationsScreen> {
  final _filter = TextEditingController();
  final _typed = TextEditingController();

  _Source _source = _Source.gps;

  /// O lugar de "Outra localização", quando é ela a fonte da lista.
  Place? _place;

  /// O último resultado do GPS. Guardado para voltar a "Minha localização"
  /// sem perguntar ao GPS e à Overpass de novo.
  StationsSnapshot? _gps;

  bool _loading = true;
  List<NearbyStation>? _stations;

  /// A data da lista quando ela é a do arquivo vencido. Ver [StationsSnapshot].
  DateTime? _staleFrom;
  LocationFailure? _locationFailure;

  Map<String, StationPrices>? _prices;
  PricesState _pricesState = PricesState.loading;

  /// Os ids cujos preços já foram pedidos para a lista da vez — em
  /// "Favoritos", cada evento do listener só pede de novo se trouxer um posto
  /// que ainda não tem.
  Set<String> _pricedIds = const {};

  bool _typing = false;

  /// Cada busca ganha um número. Resposta de uma busca que não é mais a da
  /// tela — o lugar mudou no meio — é descartada, senão a lista de casa
  /// poderia chegar por cima da lista da Maraponga.
  int _generation = 0;

  /// Os favoritos, do listener. `null` enquanto ele não respondeu — e então as
  /// estrelas ficam desativadas: "ainda não sei" não pode parecer "não é".
  List<FuelStation>? _favorites;
  bool _favoritesFailed = false;
  StreamSubscription<List<FuelStation>>? _favoritesSub;

  /// Desmarcados nesta visita a "Favoritos". Continuam na lista, com a
  /// estrela apagada, até ele sair do modo: outro toque desfaz o engano, sem
  /// diálogo de confirmação.
  final _lingering = <String, FuelStation>{};

  /// Os banners entre os cards, um por número de ordem (`stationAdAfter`).
  /// Vivem enquanto a tela vive, como os do feed vivem com a aba: trocar de
  /// "Minha localização" para "Favoritos" e voltar não pede anúncio de novo.
  late final FeedBanners _banners =
      widget.banners ??
      FeedBanners(unitId: stationsBannerUnit(defaultTargetPlatform));

  @override
  void initState() {
    super.initState();
    _typed.text = widget.current?.typedName ?? '';
    _typing = widget.current?.typedName != null;
    _listenFavorites();
    // Sempre abre em "Minha localização": o caso comum é a bomba, e a busca
    // do GPS já veio pronta do formulário.
    _showGps(widget.nearby);
  }

  @override
  void dispose() {
    _favoritesSub?.cancel();
    _filter.dispose();
    _typed.dispose();
    // Só os que a tela criou. Os do teste são dele.
    if (widget.banners == null) _banners.dispose();
    super.dispose();
  }

  bool get _nearMe => _source == _Source.gps;

  Set<String>? get _favoriteIds {
    final favorites = _favorites;
    return favorites == null ? null : {for (final s in favorites) s.id};
  }

  // ----------------------------------------------------------- Carregar

  /// Põe a tela em "carregando" para [place] e devolve o número da busca.
  int _begin(Place? place) {
    setState(() {
      _source = place == null ? _Source.gps : _Source.place;
      _place = place;
      _loading = true;
      _locationFailure = null;
    });
    return ++_generation;
  }

  Future<void> _showGps(Future<StationsSnapshot> search) async {
    final generation = _begin(null);

    final snapshot = await search;
    if (!mounted || generation != _generation) return;

    _gps = snapshot;
    _show(
      generation,
      snapshot.stations,
      failure: snapshot.failure,
      staleFrom: snapshot.staleFrom,
    );
  }

  Future<void> _showAround(Place place) async {
    final generation = _begin(place);

    // O arquivo da região, como "Minha localização": dentro dela o lugar
    // buscado também não espera a Overpass, e fora dela a consulta vai só
    // àquele ponto.
    final load =
        widget.stationsAround ??
        (lat, lng) =>
            StationsCache().around(lat, lng, radius: listRadiusMeters);
    final result = await load(place.lat, place.lng);
    if (!mounted || generation != _generation) return;

    _show(generation, result.stations, staleFrom: result.staleFrom);
  }

  void _show(
    int generation,
    List<NearbyStation>? stations, {
    LocationFailure? failure,
    DateTime? staleFrom,
  }) {
    setState(() {
      _loading = false;
      _stations = stations;
      _staleFrom = staleFrom;
      _locationFailure = failure;
      _prices = null;
      _pricesState = PricesState.loading;
      _pricedIds = const {};
    });

    if (stations != null && stations.isNotEmpty) {
      _loadPrices(generation, [for (final s in stations) s.station.id]);
    }
  }

  /// Abre o listener dos favoritos — no início, e de novo no "Tentar de novo"
  /// depois de uma falha.
  void _listenFavorites() {
    _favoritesSub?.cancel();
    _favoritesFailed = false;

    final watch =
        widget.favorites ?? () => FavoriteStationController.watch(widget.uid);
    _favoritesSub = watch().listen(
      (stations) {
        setState(() {
          _favorites = stations;
          _favoritesFailed = false;
        });
        if (_source == _Source.favorites) _loadFavoritePrices();
      },
      onError: (Object e) {
        debugPrint('Favoritos: não foi possível ler: $e');
        if (mounted) setState(() => _favoritesFailed = true);
      },
    );
  }

  void _showFavorites() {
    ++_generation;
    setState(() {
      _source = _Source.favorites;
      _place = null;
      _loading = false;
      _locationFailure = null;
      _lingering.clear();
      _prices = null;
      _pricesState = PricesState.loading;
      _pricedIds = const {};
    });
    _loadFavoritePrices();
  }

  /// Os preços dos favoritos — uma leitura para a lista inteira, como nos
  /// outros modos, e de novo só quando chega um favorito que não tinha.
  void _loadFavoritePrices() {
    final ids = {
      for (final s in _favorites ?? const <FuelStation>[]) s.id,
      ..._lingering.keys,
    };
    if (ids.isEmpty || _pricedIds.containsAll(ids)) return;

    _loadPrices(_generation, ids.toList());
  }

  Future<void> _loadPrices(int generation, List<String> ids) async {
    _pricedIds = ids.toSet();

    final load = widget.pricesLoader ?? StationController.pricesFor;
    final prices = await load(ids);
    if (!mounted || generation != _generation) return;

    setState(() {
      _prices = prices;
      _pricesState = prices == null ? PricesState.failed : PricesState.ready;
    });
  }

  // -------------------------------------------------------------- Ações

  void _tapNearMe() {
    final gps = _gps;
    // Já tem resultado bom do GPS: volta a ele sem perguntar de novo. Falhou?
    // Tocar é tentar de novo.
    if (gps != null && gps.failure == null && gps.stations != null) {
      _showGps(Future.value(gps));
    } else {
      _showGps(widget.locate());
    }
  }

  Future<void> _tapOtherPlace() async {
    final place = await showPlaceSearch(
      context,
      // Puxa os resultados para perto da posição do aparelho; sem GPS, o
      // serviço cai em Fortaleza.
      lat: _gps?.lat,
      lng: _gps?.lng,
      search: widget.placeSearch,
    );
    if (place == null || !mounted) return;

    _showAround(place);
  }

  void _retry() {
    switch (_source) {
      case _Source.gps:
        _showGps(widget.locate());
      case _Source.place:
        _showAround(_place!);
      case _Source.favorites:
        setState(_listenFavorites);
    }
  }

  void _pick(FuelStation station) {
    Telemetry.instance.log(
      UsageEvent.postoEscolhido(switch (_source) {
        _Source.gps => StationOrigin.perto,
        _Source.place => StationOrigin.outroLocal,
        _Source.favorites => StationOrigin.favoritos,
      }),
    );
    Navigator.of(context).pop(StationChoice.picked(station, nearMe: _nearMe));
  }

  /// Consultar não é escolher: o histórico abre por cima da lista, e voltar
  /// dele devolve a lista como estava, com o posto ainda por escolher.
  void _openHistory(FuelStation station) => openPriceHistory(
    context,
    uid: widget.uid,
    station: station,
    fuel: widget.fuel,
  );

  void _useTyped() {
    final name = _typed.text.trim();
    if (name.isEmpty) return;

    Navigator.of(context).pop(StationChoice.typed(name, nearMe: _nearMe));
  }

  /// Marca ou desmarca. A estrela muda na hora pelo próprio listener, que
  /// recebe a escrita local antes do servidor; se o servidor recusar, o
  /// listener a desfaz sozinho, e aqui só se avisa.
  Future<void> _toggleFavorite(FuelStation station, {required bool on}) async {
    if (!on && _source == _Source.favorites) {
      setState(() => _lingering[station.id] = station);
    }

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

  // ----------------------------------------------------------------- UI

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Postos da região')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          _filterField(),
          const SizedBox(height: 12),
          _locationButtons(),
          const SizedBox(height: 16),
          ...(_source == _Source.favorites ? _favoritesBody() : _body()),
          const SizedBox(height: 12),
          _otherTile(),
        ],
      ),
    );
  }

  Widget _filterField() {
    return TextField(
      key: const Key('stations-filter'),
      controller: _filter,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: 'Buscar por nome, bairro ou bandeira',
        suffixIcon: const Icon(Icons.search),
        filled: true,
        fillColor: Colors.grey.shade100,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(28),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 14,
        ),
      ),
      onChanged: (_) => setState(() {}),
    );
  }

  Widget _locationButtons() {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _LocationButton(
                key: const Key('stations-near-me'),
                label: 'Minha localização',
                icon: Icons.my_location,
                active: _source == _Source.gps,
                onTap: _tapNearMe,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _LocationButton(
                key: const Key('stations-other'),
                // O lugar escolhido no próprio botão: é dali que as distâncias
                // estão sendo medidas.
                label: _place?.title ?? 'Outra localização',
                icon: Icons.chevron_right,
                active: _source == _Source.place,
                onTap: _tapOtherPlace,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        // Numa linha própria: três botões numa só dariam ~117 pt a cada um
        // num iPhone, e "Minha localização" sozinho pede ~120 pt de texto.
        _LocationButton(
          key: const Key('stations-favorites'),
          label: 'Favoritos',
          icon: Icons.star_rounded,
          active: _source == _Source.favorites,
          onTap: _showFavorites,
        ),
      ],
    );
  }

  List<Widget> _body() {
    if (_loading) {
      return [
        _loadingRow(
          _nearMe
              ? 'Procurando postos por perto...'
              : 'Procurando postos em ${_place!.title}...',
        ),
      ];
    }

    final failure = _locationFailure;
    if (failure != null) {
      return [
        _problem(
          locationFailureMessage(failure),
          icon: Icons.location_off_outlined,
          // Só quando abrir os ajustes é de fato o que resolve — oferecer
          // isso a quem tocou em "agora não" é insistência.
          settings: opensSettings(failure),
          // "Outra localização" e "Favoritos" não dependem do GPS: quem negou
          // a permissão ainda escolhe da lista.
          hint: 'Você ainda pode buscar os postos em outra localização.',
        ),
      ];
    }

    final stations = _stations;
    if (stations == null) {
      return [
        _problem(
          'Não foi possível buscar os postos agora.',
          icon: Icons.cloud_off_outlined,
        ),
      ];
    }

    if (stations.isEmpty) {
      // Zona rural existe: "nenhum posto no raio" é resposta, não falha.
      return [
        _note(
          'Nenhum posto encontrado por aqui.',
          key: const Key('stations-empty'),
        ),
      ];
    }

    final visible = filterStations(stations, _filter.text);
    final staleFrom = _staleFrom;
    // A lista vencida continua escolhível — o posto não sumiu porque a
    // Overpass caiu —, mas diz a idade, e oferece tentar de novo.
    final stale = staleFrom == null ? null : _staleRow(staleFrom);
    if (visible.isEmpty) return [?stale, ..._filterEmpty()];

    final selectedId = widget.current?.station?.id;

    return [
      ?stale,
      ..._withAds(
        visible.length,
        (i) => StationCard(
          key: Key('station-item-$i'),
          station: visible[i].station,
          meters: visible[i].meters,
          selected: visible[i].station.id == selectedId,
          pricesState: _pricesState,
          prices: _prices?[visible[i].station.id],
          trailing: _star(visible[i].station),
          onTap: () => _pick(visible[i].station),
          onHistory: () => _openHistory(visible[i].station),
        ),
      ),
    ];
  }

  /// "Favoritos": a lista do listener, sem GPS e sem Overpass.
  ///
  /// Carregando, falha e vazio têm frases diferentes — a regra do
  /// `getWeather`: dizer "nenhum favorito" antes de saber seria mentir.
  List<Widget> _favoritesBody() {
    if (_favoritesFailed) {
      return [
        _problem(
          'Não foi possível carregar os favoritos.',
          icon: Icons.cloud_off_outlined,
        ),
      ];
    }

    final favorites = _favorites;
    if (favorites == null) return [_loadingRow('Carregando favoritos...')];

    final ids = {for (final s in favorites) s.id};
    final all = [
      ...favorites,
      for (final s in _lingering.values)
        if (!ids.contains(s.id)) s,
    ];

    if (all.isEmpty) {
      return [
        _note(
          'Você ainda não tem postos favoritos. Toque na estrela de um posto '
          'para ele aparecer aqui.',
          key: const Key('stations-favorites-empty'),
        ),
      ];
    }

    // Com GPS, o mais perto primeiro: na bomba, o favorito onde ele está.
    // Sem, pelo título — em casa a distância não diz nada.
    final entries = orderFavorites(
      all,
      lat: _gps?.lat,
      lng: _gps?.lng,
      titleOf: stationTitle,
    );
    final visible = filterByStation(entries, _filter.text, (e) => e.station);
    if (visible.isEmpty) return _filterEmpty();

    final selectedId = widget.current?.station?.id;

    return _withAds(
      visible.length,
      (i) => StationCard(
        key: Key('station-favorite-$i'),
        station: visible[i].station,
        meters: visible[i].meters,
        selected: visible[i].station.id == selectedId,
        pricesState: _pricesState,
        prices: _prices?[visible[i].station.id],
        trailing: _star(visible[i].station),
        onTap: () => _pick(visible[i].station),
        onHistory: () => _openHistory(visible[i].station),
      ),
    );
  }

  /// Os [count] cards de [card], com um anúncio a cada [kStationsAdEvery].
  ///
  /// Um lugar só para as duas listas — a da busca e a dos favoritos —, para a
  /// regra de onde entra anúncio não ser escrita duas vezes.
  ///
  /// O slot é o mesmo do feed, e a moldura também: rótulo "PUBLICIDADE",
  /// borda, cantos de 6 e 24 px de folga. O card de posto é branco, de cantos
  /// 18, e o card **inteiro** é um botão — a folga maior que os 12 px entre
  /// cards é o que afasta o anúncio do toque de quem escolhe um posto. A
  /// largura é a mesma dos cards (o banner é pedido com a largura medida do
  /// slot); a altura vai até `kFeedBannerMaxHeight`, abaixo da de um card com
  /// preços — maior seria o lado agressivo.
  List<Widget> _withAds(int count, Widget Function(int index) card) {
    return [
      for (var i = 0; i < count; i++) ...[
        Padding(padding: const EdgeInsets.only(bottom: 12), child: card(i)),
        if (stationAdAfter(i, count) case final ad?)
          FeedBannerSlot(
            key: ValueKey('stations-ad-$ad'),
            anchorId: 'stations-ad-$ad',
            banners: _banners,
          ),
      ],
    ];
  }

  /// A estrela de um card. Tocar nela **só** favorita: o toque não chega ao
  /// card, que é o gesto de escolher o posto.
  Widget _star(FuelStation station) {
    final ids = _favoriteIds;
    final favorite = ids?.contains(station.id) ?? false;

    return FavoriteStar(
      key: Key('station-star-${station.id}'),
      favorite: favorite,
      onPressed: ids == null
          ? null
          : () => _toggleFavorite(station, on: !favorite),
    );
  }

  Widget _loadingRow(String text) {
    return Row(
      key: const Key('stations-loading'),
      children: [
        const SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        const SizedBox(width: 10),
        Text(text, style: TextStyle(fontSize: 13, color: Colors.grey.shade600)),
      ],
    );
  }

  Widget _staleRow(DateTime staleFrom) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(Icons.history, size: 16, color: Colors.grey.shade500),
          const SizedBox(width: 8),
          Expanded(
            child: _note(
              staleListNote(staleFrom),
              key: const Key('stations-stale'),
            ),
          ),
          TextButton(
            key: const Key('stations-stale-retry'),
            onPressed: _retry,
            child: const Text('Tentar de novo'),
          ),
        ],
      ),
    );
  }

  Widget _note(String text, {required Key key}) {
    return Text(
      text,
      key: key,
      style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
    );
  }

  List<Widget> _filterEmpty() {
    return [
      _note(
        'Nenhum posto com "${_filter.text.trim()}" por aqui.',
        key: const Key('stations-filter-empty'),
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
          onPressed: () => setState(_filter.clear),
          child: const Text('Limpar busca'),
        ),
      ),
    ];
  }

  Widget _problem(
    String message, {
    required IconData icon,
    bool settings = false,
    String? hint,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 16, color: Colors.grey.shade500),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                key: const Key('stations-error'),
                style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
              ),
            ),
          ],
        ),
        if (hint != null && _nearMe)
          Padding(
            padding: const EdgeInsets.only(left: 24, top: 4),
            child: Text(
              hint,
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
          ),
        Wrap(
          children: [
            TextButton(
              key: const Key('stations-retry'),
              onPressed: _retry,
              child: const Text('Tentar de novo'),
            ),
            if (settings)
              TextButton(
                key: const Key('stations-settings'),
                onPressed: widget.onOpenSettings ?? openLocationSettings,
                child: const Text('Abrir ajustes'),
              ),
          ],
        ),
      ],
    );
  }

  /// "Outro / não listado" — em **todos** os estados.
  ///
  /// A Overpass pode responder certinho e não ter o posto do abastecimento. O
  /// nome digitado é gravado no abastecimento e nunca vai para `gastop`.
  Widget _otherTile() {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: Colors.grey.shade300),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            key: const Key('station-other'),
            leading: const Icon(Icons.edit_outlined),
            title: const Text('Outro / não listado'),
            onTap: () => setState(() => _typing = true),
          ),
          if (_typing)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('station-typed'),
                      controller: _typed,
                      autofocus: widget.current?.typedName == null,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        isDense: true,
                        labelText: 'Nome do posto',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (_) => setState(() {}),
                      onSubmitted: (_) => _useTyped(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    key: const Key('station-typed-confirm'),
                    onPressed: _typed.text.trim().isEmpty ? null : _useTyped,
                    child: const Text('Usar'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// "Minha localização" / "Outra localização" / "Favoritos": o ativo fica
/// destacado.
class _LocationButton extends StatelessWidget {
  const _LocationButton({
    super.key,
    required this.label,
    required this.icon,
    required this.active,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = active ? Colors.blue.shade800 : Colors.black87;

    return Material(
      color: active ? Colors.blue.shade50 : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: active ? Colors.blue.shade300 : Colors.grey.shade300,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Icon(icon, size: 18, color: color),
            ],
          ),
        ),
      ),
    );
  }
}
