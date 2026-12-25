import 'package:flutter/material.dart';
import 'package:iter/Utils/appScreen.dart';
import 'package:iter/Utils/priceHistory.dart';
import 'package:iter/controller/stationController.dart';
import 'package:iter/controller/supplyController.dart';
import 'package:iter/controller/vehicleController.dart';
import 'package:iter/model/priceReport.dart';
import 'package:iter/model/supply.dart';
import 'package:iter/services/appRoute.dart';
import 'package:iter/widget/priceHistoryChart.dart';
import 'package:iter/widget/segmentedSelector.dart';
import 'package:iter/widget/stationCard.dart';

/// Abre o histórico de [station]. Um lugar só para os cards que o oferecem: o
/// do mapa, o de "Postos favoritos" e os de "Postos da região".
///
/// [fuel] é o combustível que quem abre já sabe (o do formulário de
/// abastecimento); sem ele, a tela decide pelo veículo ativo.
Future<void> openPriceHistory(
  BuildContext context, {
  required String uid,
  required FuelStation station,
  SupplyFuel? fuel,
}) => Navigator.of(context).push<void>(
  appRoute(
    AppScreen.historicoPrecos,
    (_) => PriceHistoryScreen(uid: uid, station: station, fuel: fuel),
  ),
);

/// "Histórico de preços": dois gráficos do mesmo posto e do mesmo combustível,
/// os relatos de todos e os abastecimentos do motorista, na mesma escala. Ver
/// `docs/specs/historico-de-precos.md`.
///
/// Só lê. Os três carregadores são injetáveis, como o `saver` dos formulários,
/// para os testes trocarem o Firestore.
class PriceHistoryScreen extends StatefulWidget {
  const PriceHistoryScreen({
    super.key,
    required this.uid,
    required this.station,
    this.fuel,
    this.reportsLoader,
    this.suppliesLoader,
    this.vehicleFuelLoader,
    this.clock,
  });

  final String uid;
  final FuelStation station;

  /// O combustível que quem abriu já sabe — o do formulário de abastecimento.
  /// Com ele, o veículo nem é lido.
  final SupplyFuel? fuel;

  final Future<HistoryRead<PriceReport>?> Function(
    String stationId,
    DateTime since,
  )?
  reportsLoader;

  final Future<HistoryRead<Supply>?> Function(String uid, String stationId)?
  suppliesLoader;

  /// O combustível que o veículo ativo obriga; `null` para flex, elétrico,
  /// sem veículo ou leitura que falhou.
  final Future<SupplyFuel?> Function(String uid)? vehicleFuelLoader;

  final DateTime Function()? clock;

  @override
  State<PriceHistoryScreen> createState() => _PriceHistoryScreenState();
}

class _PriceHistoryScreenState extends State<PriceHistoryScreen> {
  late final DateTime _now = (widget.clock ?? DateTime.now)();

  bool _reportsDone = false;
  HistoryRead<PriceReport>? _reports;

  bool _suppliesDone = false;
  HistoryRead<Supply>? _supplies;

  bool _vehicleDone = false;
  SupplyFuel? _vehicleFuel;

  /// O que o motorista escolheu no seletor. `null` até o primeiro toque: aí
  /// vale o combustível inicial (`initialFuel`).
  SupplyFuel? _picked;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// As três leituras em paralelo, cada uma marcando a sua chegada.
  void _load() {
    final stationId = widget.station.id;

    (widget.reportsLoader ?? StationController.reportsSince)(
      stationId,
      historySince(_now),
    ).then((read) {
      if (mounted) {
        setState(() {
          _reports = read;
          _reportsDone = true;
        });
      }
    });

    (widget.suppliesLoader ?? SupplyController.forStation)(
      widget.uid,
      stationId,
    ).then((read) {
      if (mounted) {
        setState(() {
          _supplies = read;
          _suppliesDone = true;
        });
      }
    });

    if (widget.fuel != null) {
      _vehicleDone = true;
    } else {
      (widget.vehicleFuelLoader ?? _activeVehicleFuel)(widget.uid).then((fuel) {
        if (mounted) {
          setState(() {
            _vehicleFuel = fuel;
            _vehicleDone = true;
          });
        }
      });
    }
  }

  /// A mesma resolução da AppBar e da provisão (`VehicleController.activeFrom`,
  /// dentro de `fetchActive`). Falhar aqui só tira um palpite do combustível
  /// inicial, então vira `null`.
  static Future<SupplyFuel?> _activeVehicleFuel(String uid) async {
    try {
      return SupplyFuel.fromVehicle(
        (await VehicleController.fetchActive(uid))?.fuel,
      );
    } catch (e) {
      debugPrint('Histórico: veículo ativo não lido: $e');
      return null;
    }
  }

  /// O combustível decide o que os **dois** gráficos mostram, e ele depende
  /// das duas leituras (quais combustíveis têm dado, qual foi o seu último
  /// abastecimento ali). Por isso os gráficos aparecem juntos; o estado de
  /// cada um — falha, vazio, pronto — continua sendo só dele.
  bool get _loading => !_reportsDone || !_suppliesDone || !_vehicleDone;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Histórico de preços')),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // O cabeçalho do próprio card, sem faixa, sem toque e sem botão:
              // o mesmo logo e o mesmo título que o motorista acabou de tocar.
              StationCard(station: widget.station),
              const SizedBox(height: 16),
              ..._body(),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _body() {
    if (_loading) {
      return [
        _chart(title: 'Todos os motoristas', state: PriceChartState.loading),
        const SizedBox(height: 16),
        _chart(title: 'Seus abastecimentos', state: PriceChartState.loading),
      ];
    }

    final reportsSource = sourceOf(_reports);
    final suppliesSource = sourceOf(_supplies);
    final reports = reportsSource == HistorySource.failed
        ? null
        : _reports!.items;
    final supplies = suppliesSource == HistorySource.failed
        ? null
        : _supplies!.items;

    final history = stationHistory(
      stationId: widget.station.id,
      now: _now,
      reports: reports,
      supplies: supplies,
    );

    if (history.isEmpty) return _withoutHistory(reportsSource, suppliesSource);

    final fuel = _fuelOf(history, supplies);
    final h = history[fuel]!;
    final scale = sharedScale(h.all, h.mine, now: _now);
    final fuelName = fuel.label.toLowerCase();

    return [
      _fuelRail(history.keys.toList(), fuel),
      const SizedBox(height: 16),
      _chart(
        title: 'Todos os motoristas',
        state: _stateOf(reportsSource, h.all),
        points: h.all,
        scale: scale,
        eyebrow: h.all.isEmpty
            ? null
            : 'Mediana por dia · ${_count(h.reportCount, 'relato', 'relatos')}',
        emptyMessage:
            'Ninguém relatou o preço ${_ofFuel(fuel)} aqui nos últimos 12 meses.',
        failedMessage: 'Não foi possível carregar os preços deste posto.',
        notes: [
          if (h.droppedAll > 0) _outliers(h.droppedAll),
          if (reportsSource == HistorySource.cacheOnly) _cacheNote,
        ],
        countLabel: (n) => _count(n, 'relato', 'relatos'),
      ),
      const SizedBox(height: 16),
      _chart(
        title: 'Seus abastecimentos',
        state: _stateOf(suppliesSource, h.mine),
        points: h.mine,
        scale: scale,
        eyebrow: h.mine.isEmpty
            ? null
            : _count(h.supplyCount, 'abastecimento', 'abastecimentos'),
        emptyMessage:
            'Você não abasteceu com $fuelName aqui nos últimos 12 meses.',
        failedMessage: 'Não foi possível carregar seus abastecimentos.',
        notes: [
          if (h.withoutLiters > 0)
            '${_count(h.withoutLiters, 'abastecimento', 'abastecimentos')} '
                'sem litros ${_leftOut(h.withoutLiters)}',
          if (h.droppedMine > 0) _outliers(h.droppedMine),
          if (suppliesSource == HistorySource.cacheOnly) _cacheNote,
        ],
        countLabel: (n) => _count(n, 'abastecimento', 'abastecimentos'),
      ),
      const SizedBox(height: 12),
      _footnote('Últimos 12 meses'),
    ];
  }

  /// Nenhum combustível com ponto em nenhum dos dois.
  ///
  /// Só é "nenhum preço registrado" quando **as duas** leituras responderam.
  /// Com uma falha, não dá para afirmar que o posto não tem preço: os gráficos
  /// aparecem, cada um com o seu estado, e o vazio fala sem combustível.
  List<Widget> _withoutHistory(HistorySource reports, HistorySource supplies) {
    final bothAnswered =
        reports != HistorySource.failed && supplies != HistorySource.failed;
    if (bothAnswered) {
      return [
        Padding(
          key: const Key('price-history-none'),
          padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 8),
          child: Text(
            'Nenhum preço registrado neste posto nos últimos 12 meses.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 15, color: Colors.grey.shade700),
          ),
        ),
      ];
    }

    return [
      _chart(
        title: 'Todos os motoristas',
        state: _stateOf(reports, const []),
        emptyMessage: 'Ninguém relatou preço aqui nos últimos 12 meses.',
        failedMessage: 'Não foi possível carregar os preços deste posto.',
      ),
      const SizedBox(height: 16),
      _chart(
        title: 'Seus abastecimentos',
        state: _stateOf(supplies, const []),
        emptyMessage: 'Você não abasteceu aqui nos últimos 12 meses.',
        failedMessage: 'Não foi possível carregar seus abastecimentos.',
      ),
    ];
  }

  SupplyFuel _fuelOf(
    Map<SupplyFuel, FuelHistory> history,
    List<Supply>? supplies,
  ) {
    final picked = _picked;
    if (picked != null && history.containsKey(picked)) return picked;

    return initialFuel(
      asked: widget.fuel,
      vehicle: _vehicleFuel,
      lastOwn: lastOwnFuel(supplies ?? const [], widget.station.id),
      available: history.keys,
    )!;
  }

  /// O estado de um gráfico a partir da sua leitura e da sua série.
  ///
  /// Vindo só do cache, uma série vazia é falha mesmo com o cache tendo outros
  /// combustíveis: sobre **este**, o cache não sabe nada.
  static PriceChartState _stateOf(
    HistorySource source,
    List<PricePoint> points,
  ) {
    if (source == HistorySource.failed) return PriceChartState.failed;
    if (points.isNotEmpty) return PriceChartState.ready;
    return source == HistorySource.cacheOnly
        ? PriceChartState.failed
        : PriceChartState.empty;
  }

  /// O seletor com dois ou mais; com um só, o nome dele, para o motorista
  /// saber de que combustível são os gráficos.
  Widget _fuelRail(List<SupplyFuel> fuels, SupplyFuel selected) {
    if (fuels.length < 2) {
      return Center(
        child: Text(
          selected.label,
          key: const Key('price-history-fuel-only'),
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      );
    }

    return SegmentedSelector<SupplyFuel>(
      keyPrefix: 'price-history-fuel',
      segments: [
        for (final fuel in fuels)
          SegmentOption(value: fuel, label: fuel.label, keySuffix: fuel.name),
      ],
      selected: selected,
      onChanged: (fuel) => setState(() => _picked = fuel),
    );
  }

  Widget _chart({
    required String title,
    required PriceChartState state,
    List<PricePoint> points = const [],
    HistoryScale? scale,
    String? eyebrow,
    String emptyMessage = '',
    String failedMessage = '',
    List<String> notes = const [],
    String Function(int count)? countLabel,
  }) {
    return PriceHistoryChart(
      title: title,
      state: state,
      points: points,
      scale: scale,
      eyebrow: eyebrow,
      emptyMessage: emptyMessage,
      failedMessage: failedMessage,
      notes: notes,
      countLabel: countLabel,
    );
  }

  Widget _footnote(String text) => Text(
    text,
    textAlign: TextAlign.center,
    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
  );

  static const _cacheNote = 'Sem conexão: pode faltar registro recente.';

  static String _outliers(int n) =>
      '${_count(n, 'preço', 'preços')} fora da curva ${_leftOut(n)}';

  static String _leftOut(int n) => n == 1 ? 'ficou de fora' : 'ficaram de fora';

  static String _count(int n, String one, String many) =>
      '$n ${n == 1 ? one : many}';

  /// "o preço da gasolina", "do etanol", "do diesel".
  static String _ofFuel(SupplyFuel fuel) => switch (fuel) {
    SupplyFuel.gasolina => 'da gasolina',
    SupplyFuel.etanol => 'do etanol',
    SupplyFuel.diesel => 'do diesel',
    SupplyFuel.eletrico => 'da recarga',
  };
}
