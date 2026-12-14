import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_easyloading/flutter_easyloading.dart';
import 'package:iter/Utils/currencyFormat.dart';
import 'package:iter/Utils/dated.dart';
import 'package:iter/Utils/expenseRules.dart';
import 'package:iter/Utils/fuelEconomy.dart';
import 'package:iter/controller/stationController.dart';
import 'package:iter/controller/supplyController.dart';
import 'package:iter/controller/vehicleController.dart';
import 'package:iter/model/supply.dart';
import 'package:iter/model/vehicle.dart';
import 'package:iter/services/location.dart';
import 'package:iter/services/stationsCache.dart';
import 'package:iter/widget/dataPicker.dart';
import 'package:iter/screens/stationsScreen.dart';
import 'package:iter/widget/formParts.dart';
import 'package:iter/widget/notificationPush.dart';
import 'package:iter/widget/segmentedSelector.dart';
import 'package:iter/widget/stationField.dart';
import 'package:iter/widget/vehicleThumb.dart';
import 'package:uuid/uuid.dart';

/// Registro de abastecimento.
///
/// Os parâmetros opcionais existem para o teste montar a tela sem Firestore,
/// sem GPS e sem rede. Em produção ficam `null` e a tela usa os serviços de
/// verdade — a injeção não muda o caminho real, só o abre para inspeção.
class AddSupply extends StatefulWidget {
  const AddSupply({
    super.key,
    required this.uid,
    this.vehiclesLoader,
    this.stationsLoader,
    this.stationPicker,
    this.suppliesLoader,
    this.saver,
    this.supply,
    this.updater,
  });

  final String uid;

  final Future<VehiclesSnapshot> Function()? vehiclesLoader;
  final Future<StationsSnapshot> Function()? stationsLoader;

  /// Abre "Postos da região" e devolve a escolha. Em produção, a tela de
  /// verdade; no teste, uma escolha pronta — a tela tem os testes dela.
  final Future<StationChoice?> Function(
    BuildContext context,
    StationChoice? current,
  )?
  stationPicker;

  /// Abastecimentos já gravados, para medir o consumo depois de salvar.
  final Future<List<Supply>> Function()? suppliesLoader;

  /// Grava o abastecimento. Em produção, `SupplyController.save` seguido do
  /// relato em `gastop`; no teste, captura o que seria gravado.
  final Future<void> Function(String uid, Supply supply)? saver;

  /// O abastecimento a corrigir. `null` é cadastro novo.
  ///
  /// Editar reabre os campos e salva com o **mesmo** `id`, substituindo o
  /// documento — o modelo do `AddIter`. Duas coisas do cadastro **não** se
  /// repetem:
  ///
  /// - o relato de preço ao posto. Relato em `gastop` é imutável nas regras
  ///   (só `create`), então o original fica; um segundo só contaria o mesmo
  ///   abastecimento duas vezes na mediana do posto;
  /// - o GPS de agora como lugar do abastecimento. Quem corrige está em casa,
  ///   não na bomba — a mesma razão de "Outra localização" gravar `lat/lng`
  ///   nulos. Posto mantido mantém a posição gravada; posto trocado fica sem
  ///   ela, e o posto carrega as próprias coordenadas.
  ///
  /// Ver `docs/specs/editar-gastos.md`.
  final Supply? supply;

  /// Grava a edição. Em produção, `SupplyController.save` **e mais nada** —
  /// editar nunca relata preço; no teste, captura o que seria gravado.
  final Future<void> Function(String uid, Supply supply)? updater;

  bool get isEditing => supply != null;

  @override
  State<AddSupply> createState() => _AddSupplyState();
}

class _AddSupplyState extends State<AddSupply> {
  final _formKey = GlobalKey<FormState>();

  final _value = TextEditingController();
  final _liters = TextEditingController();
  final _odometer = TextEditingController();

  /// Tocar em qualquer ponto da coluna dos litros põe o foco no campo, que
  /// tem só a largura do texto (ver [_litersField]).
  final _litersFocus = FocusNode();

  List<Vehicle> _vehicles = const [];
  Vehicle? _vehicle;
  SupplyFuel _fuel = SupplyFuel.gasolina;

  /// O dia do abastecimento. Começa em hoje; quem registra no dia seguinte
  /// volta um dia — e é só o dia, ver [expenseDateFor].
  DateTime _date = DateTime.now();

  /// A busca em volta do GPS, iniciada quando o formulário abre: ao tocar em
  /// "Escolher posto" a lista costuma já estar pronta.
  late Future<StationsSnapshot> _nearby;

  /// Onde o aparelho estava, quando o GPS respondeu.
  double? _gpsLat;
  double? _gpsLng;

  StationChoice? _choice;

  /// Na edição: o posto foi trocado, e a posição gravada deixou de valer.
  bool _stationChanged = false;

  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final original = widget.supply;
    if (original != null) _fillFrom(original);
    _loadVehicles();
    _locate();
  }

  /// Os campos como estavam, no formato em que se digitam.
  void _fillFrom(Supply supply) {
    _value.text = CurrencyFormatterHelper.formatDoubleToMoney(supply.value);
    final liters = supply.liters;
    if (liters != null) _liters.text = _litersText(liters);
    final odometer = supply.odometer;
    if (odometer != null) _odometer.text = formatNumber(odometer);
    _fuel = supply.fuel;
    _date = DateTime.tryParse(supply.date)?.toLocal() ?? _date;

    final station = supply.station;
    if (station != null) {
      // Sem `lat/lng` é que veio de "Outra localização" — ver [_draft].
      final nearMe = supply.lat != null;
      _choice = station.id.isEmpty
          ? StationChoice.typed(station.name, nearMe: nearMe)
          : StationChoice.picked(station, nearMe: nearMe);
    }
  }

  /// `39,75` e não `39,750`: o campo reabre como alguém digitaria.
  static String _litersText(double liters) {
    final fixed = formatNumber(liters, decimals: 3);
    return fixed.contains(',')
        ? fixed.replaceAll(RegExp(r',?0+$'), '')
        : fixed;
  }

  @override
  void dispose() {
    _value.dispose();
    _liters.dispose();
    _odometer.dispose();
    _litersFocus.dispose();
    super.dispose();
  }

  Future<void> _loadVehicles() async {
    final loader = widget.vehiclesLoader ?? _realVehicles;

    try {
      final snapshot = await loader();
      if (!mounted) return;

      setState(() {
        _vehicles = snapshot.all;
        final original = widget.supply;
        if (original != null) {
          // O veículo **do abastecimento**, nunca o ativo: corrigir o valor de
          // ontem não pode mudar de carro quem rodou com ele. E o combustível
          // gravado fica — foi o que entrou no tanque.
          _vehicle = snapshot.all
              .where((vehicle) => vehicle.id == original.vehicleId)
              .firstOrNull;
          return;
        }
        _vehicle = snapshot.active;
        // Veículo de combustível único decide sozinho; flex devolve `null` e
        // o seletor aparece.
        _fuel = SupplyFuel.fromVehicle(snapshot.active?.fuel) ?? _fuel;
      });
    } catch (e) {
      debugPrint('Não foi possível ler os veículos: $e');
    }
  }

  Future<VehiclesSnapshot> _realVehicles() async {
    final all = await VehicleController.fetchAll(widget.uid);
    final active = await VehicleController.fetchActive(widget.uid);
    return (all: all, active: active);
  }

  /// Começa (ou recomeça) a busca em volta do GPS.
  ///
  /// Devolve a busca para "Postos da região" usar no "tentar de novo", e a
  /// guarda aqui para a próxima abertura da tela já vir com o resultado novo.
  Future<StationsSnapshot> _locate() {
    final loader = widget.stationsLoader ?? _realStations;
    final search = loader();
    _nearby = search;

    search.then((snapshot) {
      if (!mounted || _nearby != search) return;
      _gpsLat = snapshot.lat;
      _gpsLng = snapshot.lng;
    }).ignore();

    return search;
  }

  Future<StationsSnapshot> _realStations() async {
    final position = await currentLocation();
    final lat = position.lat;
    final lng = position.lng;

    if (lat == null || lng == null) {
      return (
        stations: null,
        lat: null,
        lng: null,
        failure: position.failure ?? LocationFailure.failed,
        staleFrom: null,
      );
    }

    // O arquivo da região, e não a Overpass direto: ela levou ~30 s nas
    // medições, e os 20 s de espera de antes faziam a busca falhar — o relato
    // dos testadores. Com o arquivo da semana, a lista vem na hora.
    final result = await StationsCache().around(
      lat,
      lng,
      radius: listRadiusMeters,
    );
    return (
      stations: result.stations,
      lat: lat,
      lng: lng,
      // Overpass fora do ar **não** é falha de localização: o GPS respondeu.
      // `stations: null` com `failure: null` faz a tela dizer "não foi possível
      // buscar os postos" em vez de mandá-lo mexer no GPS que está certo.
      failure: null,
      staleFrom: result.staleFrom,
    );
  }

  // ------------------------------------------------------------- Números

  double? get _valueOf {
    final parsed = CurrencyFormatterHelper.parseMoneyToDouble(_value.text);
    return parsed > 0 ? parsed : null;
  }

  /// Litros aceita `39,750` e `39.750`: são valores abaixo de cem, então um
  /// ponto ali é decimal, nunca separador de milhar.
  double? get _litersOf {
    final parsed = parseRate(_liters.text);
    return (parsed != null && parsed > 0) ? parsed : null;
  }

  double? get _pricePerLiter {
    final value = _valueOf;
    final liters = _litersOf;
    if (value == null || liters == null) return null;

    return value / liters;
  }

  bool get _askFuel => _vehicle == null
      ? false
      : SupplyFuel.fromVehicle(_vehicle!.fuel) == null;

  // -------------------------------------------------------------- Salvar

  Supply _draft() {
    final clock = DateTime.now();
    final now = clock.toIso8601String();

    // Em "Outra localização" o GPS é a casa de quem registra, não o lugar do
    // abastecimento — e o posto escolhido já carrega as próprias coordenadas.
    final nearMe = _choice?.nearMe ?? true;
    final original = widget.supply;
    final keepPlace = original != null && !_stationChanged;
    // Na edição, o GPS de agora nunca é o lugar do abastecimento — ver
    // [AddSupply.supply].
    final lat = keepPlace
        ? original.lat
        : (nearMe && original == null ? _gpsLat : null);
    final lng = keepPlace
        ? original.lng
        : (nearMe && original == null ? _gpsLng : null);
    final typed = _choice?.typedName;

    return Supply(
      id: original?.id ?? const Uuid().v4(),
      vehicleId: _vehicle?.id,
      value: _valueOf ?? 0,
      liters: _litersOf,
      fuel: _fuel,
      odometer: parseKm(_odometer.text),
      // Posto digitado à mão fica sem id, e é isso que impede
      // `StationController` de sujar a coleção global com ele.
      station: keepPlace
          ? original.station
          : _choice?.station ??
                (typed == null
                    ? null
                    : FuelStation(
                        id: '',
                        name: typed,
                        lat: lat ?? 0,
                        lng: lng ?? 0,
                      )),
      lat: lat,
      lng: lng,
      // O dia escolhido, não o do registro: o gasto de ontem é de ontem no
      // card de gastos, e o relato de preço leva a idade verdadeira.
      // Mesmo dia na edição mantém a data gravada, hora incluída: refazê-la
      // trocaria "registrado às 14:32" por meio-dia sem ninguém pedir.
      date: original != null && _sameDay(_date, original.date)
          ? original.date
          : expenseDateFor(_date, now: clock),
      createdAt: original?.createdAt ?? now,
    );
  }

  static bool _sameDay(DateTime picked, String stored) {
    final day = DateTime.tryParse(stored)?.toLocal();
    return day != null &&
        day.year == picked.year &&
        day.month == picked.month &&
        day.day == picked.day;
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final supply = _draft();

    setState(() => _saving = true);
    EasyLoading.show(status: 'Salvando abastecimento...').ignore();

    try {
      // Editar grava e **só**: o relato de preço ao posto é do cadastro.
      final persist = widget.isEditing
          ? (widget.updater ?? SupplyController.save)
          : (widget.saver ?? _persist);
      await persist(widget.uid, supply);

      if (!mounted) return;
      EasyLoading.dismiss().ignore();

      await _offerVehicleUpdate(supply);

      if (!mounted) return;
      showNotification(
        context: context,
        type: 'success',
        msg: widget.isEditing
            ? 'Abastecimento atualizado!'
            : 'Abastecimento registrado!',
      );
      // Devolve o que foi gravado: o extrato troca a linha sem reler o banco.
      Navigator.of(context).pop(supply);
    } catch (e) {
      debugPrint('Erro ao salvar o abastecimento: $e');
      EasyLoading.dismiss().ignore();
      if (!mounted) return;
      showNotification(
        context: context,
        type: 'error',
        msg: 'Não foi possível salvar. Tente novamente.',
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  static Future<void> _persist(String uid, Supply supply) async {
    await SupplyController.save(uid, supply);
    // Guardado dentro do controller: só relata com posto da fonte, litros e
    // data legível — e o de outro dia não apaga um preço mais novo.
    await StationController.report(supply, uid);
  }

  /// O consumo medido deste veículo com este combustível, depois de salvar.
  Future<EconomyResult?> _economyFor(Vehicle vehicle, SupplyFuel fuel) async {
    try {
      final loader = widget.suppliesLoader ??
          () => SupplyController.fetchAll(widget.uid);

      return measuredEconomy(await loader(), vehicleId: vehicle.id)[fuel];
    } catch (e) {
      debugPrint('Não foi possível medir o consumo: $e');
      return null;
    }
  }

  /// Pergunta — nunca decide — se o cadastro do veículo deve receber os
  /// números medidos.
  ///
  /// **Um diálogo para os dois.** Preço do litro e consumo saem do mesmo
  /// abastecimento e respondem a mesma coisa — "o cadastro está desatualizado?"
  /// —, e dois modais empilhados depois de salvar é atrito onde deveria haver
  /// alívio.
  Future<void> _offerVehicleUpdate(Supply supply) async {
    final vehicle = _vehicle;
    if (vehicle == null) return;

    final price = shouldOfferPriceUpdate(vehicle, supply)
        ? supply.pricePerLiter
        : null;

    final result = await _economyFor(vehicle, supply.fuel);
    final economy = result?.economy;
    final consumption =
        (economy != null && shouldOfferConsumptionUpdate(vehicle, economy))
        ? economy.kmPerLiter
        : null;

    if (!mounted) return;

    // Sem nada a corrigir, o consumo medido ainda é notícia boa: aparece como
    // aviso em vez de sumir.
    if (price == null && consumption == null) {
      _reportEconomy(supply, result);
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Atualizar o cadastro?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (price != null)
              _updateLine(
                'Preço do litro',
                '${formatRate(price)}/L',
                vehicle.fuelPrice == null
                    ? null
                    : '${CurrencyFormatterHelper.formatMoney(vehicle.fuelPrice!)}/L',
              ),
            if (consumption != null)
              _updateLine(
                'Consumo (${supply.fuel.label})',
                formatEconomy(consumption),
                vehicle.consumption == null
                    ? null
                    : formatEconomy(vehicle.consumption!),
              ),
            const SizedBox(height: 12),
            Text(
              'Isso muda o custo por km das próximas rotas. '
              'As já concluídas não mudam.',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Agora não'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Atualizar'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await VehicleController.save(
        widget.uid,
        vehicle.copyWith(
          // `??` mantém o que já estava: aceitar não pode apagar o campo que
          // não foi oferecido.
          fuelPrice: price ?? vehicle.fuelPrice,
          consumption: consumption ?? vehicle.consumption,
          updatedAt: DateTime.now().toIso8601String(),
        ),
      );
    } catch (e) {
      debugPrint('Não foi possível atualizar o veículo: $e');
    }
  }

  Widget _updateLine(String label, String medido, String? atual) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
          Text(
            atual == null ? medido : '$atual  →  $medido',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  /// Consumo medido, ou o que falta para medir.
  ///
  /// A dica do que falta só aparece quando ele **informou o KM** desta vez: quem
  /// não usa o campo não precisa ser cobrado a cada abastecimento.
  void _reportEconomy(Supply supply, EconomyResult? result) {
    if (result == null) return;

    final economy = result.economy;
    if (economy != null) {
      showNotification(
        context: context,
        type: 'info',
        msg: 'Consumo medido: ${formatEconomy(economy.kmPerLiter)} '
            '(${supply.fuel.label}).',
      );
      return;
    }

    final gap = result.gap;
    if (gap == null || supply.odometer == null) return;

    showNotification(
      context: context,
      type: 'info',
      msg: economyGapMessage(gap, result.missing),
    );
  }

  // ------------------------------------------------------------------ UI

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isEditing ? 'Editar abastecimento' : 'Abastecimento'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            _head(),
            const SizedBox(height: 16),
            _dateField(),
            const SizedBox(height: 16),
            _odometerField(),
            const SizedBox(height: 24),
            _sectionTitle('Posto'),
            StationField(choice: _choice, onTap: _pickStation),
            const SizedBox(height: 28),
            SizedBox(
              height: 50,
              child: FilledButton(
                key: const Key('supply-save'),
                onPressed: _saving ? null : _save,
                child: Text(
                  widget.isEditing
                      ? 'SALVAR ALTERAÇÕES'
                      : 'REGISTRAR ABASTECIMENTO',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickStation() async {
    final pick = widget.stationPicker ?? _openStations;
    final choice = await pick(context, _choice);

    // Voltar sem escolher mantém o que estava.
    if (choice == null || !mounted) return;
    setState(() {
      _choice = choice;
      _stationChanged = true;
    });
  }

  Future<StationChoice?> _openStations(
    BuildContext context,
    StationChoice? current,
  ) {
    return Navigator.of(context).push<StationChoice>(
      MaterialPageRoute(
        builder: (_) => StationsScreen(
          uid: widget.uid,
          nearby: _nearby,
          locate: _locate,
          current: current,
          fuel: _fuel,
        ),
      ),
    );
  }

  Widget _sectionTitle(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
    ),
  );

  /// A cabeça azul: o que se digita e se confere com a bomba — veículo,
  /// combustível, valor, litros e o preço do litro. Ver
  /// `docs/specs/redesenho-abastecimento.md`.
  Widget _head() {
    return FormHeadCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Sem veículo cadastrado a linha não existe, como antes não existia
          // o dropdown.
          if (_vehicles.isNotEmpty) ...[
            _vehicleRow(),
            const SizedBox(height: 14),
          ],
          if (_askFuel) ...[_fuelSelector(), const SizedBox(height: 18)],
          const FormHeadLabel('Valor'),
          const SizedBox(height: 2),
          _valueField(),
          const SizedBox(height: 14),
          Container(height: 1, color: Colors.white24),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _litersField()),
              Container(
                width: 1,
                height: 44,
                margin: const EdgeInsets.only(right: 16),
                color: Colors.white24,
              ),
              Expanded(child: _priceText()),
            ],
          ),
        ],
      ),
    );
  }

  /// `Honda Fit EXL 1.5 · Flex`: o modelo e o combustível **do cadastro**, que
  /// é o que diz se o trilho do combustível aparece.
  static String _vehicleLine(Vehicle vehicle) {
    final brand = Vehicle.brandLabel(vehicle.brandName);
    final model = brand.isEmpty
        ? vehicle.modelName
        : '$brand ${vehicle.modelName}';
    return '$model · ${vehicle.fuel.label}';
  }

  /// O veículo do abastecimento, com "Trocar" quando há outro para escolher.
  ///
  /// Na edição de um abastecimento cujo veículo foi excluído (ou de antes de
  /// os veículos existirem), não há veículo: a linha diz isso e oferece
  /// "Escolher" mesmo com um só, porque o dropdown de antes deixava escolher.
  Widget _vehicleRow() {
    final vehicle = _vehicle;
    final canPick = vehicle == null || _vehicles.length > 1;

    return Row(
      children: [
        VehicleThumb(
          vehicle: vehicle,
          size: 44,
          radius: 12,
          background: Colors.white,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                vehicle?.displayName ?? 'Nenhum veículo',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              // Duas linhas, e não reticências: num veículo que não é flex o
              // combustível só aparece aqui, e ele vem no fim da linha.
              Text(
                vehicle == null
                    ? 'Escolha com qual veículo abasteceu'
                    : _vehicleLine(vehicle),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white70, fontSize: 12.5),
              ),
            ],
          ),
        ),
        if (canPick) ...[
          const SizedBox(width: 8),
          _switchVehicleButton(vehicle == null ? 'Escolher' : 'Trocar'),
        ],
      ],
    );
  }

  Widget _switchVehicleButton(String label) {
    final radius = BorderRadius.circular(20);

    return Material(
      color: Colors.white.withValues(alpha: 0.18),
      borderRadius: radius,
      child: InkWell(
        key: const Key('supply-vehicle'),
        borderRadius: radius,
        onTap: _pickVehicle,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 7, 6, 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Icon(Icons.expand_more, color: Colors.white, size: 18),
            ],
          ),
        ),
      ),
    );
  }

  /// A folha com os veículos. Escolher faz o que o dropdown fazia, inclusive
  /// trocar o combustível pelo do cadastro.
  Future<void> _pickVehicle() async {
    final picked = await showModalBottomSheet<Vehicle>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.only(bottom: 12),
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                'Com qual veículo?',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
            ),
            for (final vehicle in _vehicles)
              ListTile(
                key: ValueKey('supply-vehicle-${vehicle.id}'),
                leading: VehicleThumb(vehicle: vehicle, size: 44, radius: 12),
                title: Text(
                  vehicle.displayName,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  _vehicleLine(vehicle),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: vehicle.id == _vehicle?.id
                    ? Icon(Icons.check_circle, color: Colors.blue.shade700)
                    : null,
                onTap: () => Navigator.of(sheetContext).pop(vehicle),
              ),
          ],
        ),
      ),
    );

    if (picked == null || !mounted) return;
    setState(() {
      _vehicle = picked;
      _fuel = SupplyFuel.fromVehicle(picked.fuel) ?? _fuel;
    });
  }

  /// O dia, nunca no futuro.
  ///
  /// Só o dia: quem registra depois lembra do dia, raramente da hora — e a
  /// hora que falta é decidida por [expenseDateFor].
  Widget _dateField() {
    return InkWell(
      key: const Key('supply-date'),
      borderRadius: BorderRadius.circular(4),
      onTap: () {
        final now = DateTime.now();
        showCupertinoDatePicker(
          context,
          _date,
          (picked) => setState(() => _date = picked),
          // Hoje, até o último instante: com `now` cru, escolher hoje depois
          // de girar a roleta poderia cair um segundo depois do máximo.
          maximumDate: DateTime(now.year, now.month, now.day, 23, 59, 59),
        );
      },
      child: InputDecorator(
        decoration: const InputDecoration(
          labelText: 'Data',
          border: OutlineInputBorder(),
          suffixIcon: Icon(Icons.calendar_today_outlined),
        ),
        child: Text(_dateLabel(_date, DateTime.now())),
      ),
    );
  }

  /// `06/10/2026 (hoje)`, `05/10/2026 (ontem)` ou só a data.
  static String _dateLabel(DateTime date, DateTime now) {
    final day = DateTime(date.year, date.month, date.day);
    final today = DateTime(now.year, now.month, now.day);
    final text =
        '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/${date.year}';

    if (day == today) return '$text (hoje)';
    if (day == DateTime(now.year, now.month, now.day - 1)) return '$text (ontem)';
    return text;
  }

  static const _valueFontSize = 38.0;
  static const _valueHint = 'R\$ 0,00';

  /// O valor, grande e branco, sem caixa em volta.
  ///
  /// **Encolhe antes de cortar.** Um `FittedBox` não envolve campo de texto
  /// (o campo precisa de largura limitada, e o `FittedBox` a tira), então o
  /// tamanho da fonte sai da medida do próprio texto, com a escala da fonte do
  /// sistema: com ela aumentada, `R$ 1.250,00` a 38 px passa da largura da
  /// cabeça.
  Widget _valueField() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final style = _headNumberStyle(
          _fittingSize(
            context,
            _value.text.isEmpty ? _valueHint : _value.text,
            maxWidth: constraints.maxWidth,
          ),
        );

        return TextFormField(
          key: const Key('supply-value'),
          controller: _value,
          keyboardType: TextInputType.number,
          inputFormatters: CurrencyFormatterHelper.getCurrencyFormatter(),
          cursorColor: Colors.white,
          style: style,
          decoration: _headDecoration(hint: _valueHint, hintStyle: style),
          // O vermelho do Material sobre o azul tem contraste perto de 1:1.
          errorBuilder: (context, message) => _HeadError(message),
          onChanged: (_) => setState(() {}),
          validator: (_) => _valueOf == null ? 'Informe o valor' : null,
        );
      },
    );
  }

  /// O maior tamanho, até [_valueFontSize], em que [text] cabe em [maxWidth].
  static double _fittingSize(
    BuildContext context,
    String text, {
    required double maxWidth,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: _headNumberStyle(_valueFontSize)),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    // A folga do cursor: sem ela, o último dígito cabe medido e corta digitado.
    final available = maxWidth - 8;
    final width = painter.width;
    painter.dispose();

    if (width <= available) return _valueFontSize;
    return (_valueFontSize * available / width).floorToDouble().clamp(
      16.0,
      _valueFontSize,
    );
  }

  static TextStyle _headNumberStyle(double size) => TextStyle(
    color: Colors.white,
    fontSize: size,
    fontWeight: FontWeight.w800,
    letterSpacing: size > 30 ? -0.5 : 0,
  );

  /// Campo da cabeça: sem borda, sem preenchimento, colado no rótulo.
  static InputDecoration _headDecoration({
    required String hint,
    required TextStyle hintStyle,
    String? suffix,
  }) => InputDecoration(
    border: InputBorder.none,
    isDense: true,
    contentPadding: EdgeInsets.zero,
    hintText: hint,
    hintStyle: hintStyle.copyWith(color: Colors.white.withValues(alpha: 0.45)),
    suffixText: suffix,
    suffixStyle: _unitStyle,
  );

  static const _unitStyle = TextStyle(
    color: Colors.white70,
    fontSize: 12,
    fontWeight: FontWeight.w600,
  );

  /// Os litros, com o "L" logo depois do número.
  ///
  /// O sufixo de um campo é desenhado no **fim do campo**, e não depois do
  /// texto: com o campo na largura da coluna, o "L" ficava colado na borda,
  /// longe do número. Por isso o campo tem a largura do próprio texto
  /// (`IntrinsicWidth`), e a coluna inteira recebe o toque, para o alvo não
  /// encolher junto.
  Widget _litersField() {
    final style = _headNumberStyle(22);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _litersFocus.requestFocus,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const FormHeadLabel('Litros'),
          const SizedBox(height: 4),
          IntrinsicWidth(
            child: TextFormField(
              key: const Key('supply-liters'),
              controller: _liters,
              focusNode: _litersFocus,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              cursorColor: Colors.white,
              style: style,
              decoration: _headDecoration(
                hint: 'opcional',
                hintStyle: style.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
                suffix: 'L',
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
        ],
      ),
    );
  }

  /// O número que ele confere com o painel da bomba.
  ///
  /// Texto, nunca campo: quem calcula é o app. Deixar digitável convidaria a
  /// corrigir o resultado em vez de conferir a conta — e aí o campo deixaria de
  /// servir para o que existe. Quatro casas, porque a bomba mostra três.
  Widget _priceText() {
    final price = _pricePerLiter;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const FormHeadLabel('Preço do litro'),
        const SizedBox(height: 4),
        // Texto, e por isso cabe num `FittedBox`: com a fonte do sistema
        // aumentada, encolhe numa linha em vez de quebrar "R$" de "6,2578".
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text.rich(
            key: const Key('supply-price'),
            TextSpan(
              children: [
                // `—` sem litros: o app não sabe, e não vai fingir que é zero.
                TextSpan(
                  text: price == null ? '—' : formatRate(price),
                  style: _headNumberStyle(22),
                ),
                if (price != null)
                  const TextSpan(text: '/L', style: _unitStyle),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _fuelSelector() {
    // Só aparece em veículo flex: nos outros o combustível vem do cadastro, e
    // perguntar seria pedir para errar.
    return SegmentedSelector<SupplyFuel>(
      key: const Key('supply-fuel'),
      keyPrefix: 'supply-fuel',
      tone: SegmentedTone.onBlue,
      segments: const [
        SegmentOption(
          value: SupplyFuel.gasolina,
          label: 'Gasolina',
          keySuffix: 'gasolina',
        ),
        SegmentOption(
          value: SupplyFuel.etanol,
          label: 'Etanol',
          keySuffix: 'etanol',
        ),
      ],
      selected: _fuel,
      onChanged: (fuel) => setState(() => _fuel = fuel),
    );
  }

  Widget _odometerField() {
    return TextFormField(
      key: const Key('supply-odometer'),
      controller: _odometer,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
      decoration: const InputDecoration(
        labelText: 'KM do painel (opcional)',
        helperText: 'Com dois abastecimentos seguidos, sai o consumo real',
        border: OutlineInputBorder(),
      ),
    );
  }
}

/// "Informe o valor" na cabeça azul: branco, peso 700, com ícone, sobre um
/// fundo branco a 18%. O vermelho do erro do Material, ali, some no azul.
class _HeadError extends StatelessWidget {
  const _HeadError(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: Colors.white, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
