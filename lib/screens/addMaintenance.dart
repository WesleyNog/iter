import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_easyloading/flutter_easyloading.dart';
import 'package:iter/Utils/currencyFormat.dart';
import 'package:iter/Utils/dated.dart';
import 'package:iter/Utils/expenseRules.dart';
import 'package:iter/Utils/usageEvent.dart';
import 'package:iter/controller/maintenanceController.dart';
import 'package:iter/controller/vehicleController.dart';
import 'package:iter/model/maintenance.dart';
import 'package:iter/model/vehicle.dart';
import 'package:iter/services/telemetry.dart';
import 'package:iter/widget/dataPicker.dart';
import 'package:iter/widget/formParts.dart';
import 'package:iter/widget/notificationPush.dart';
import 'package:iter/widget/segmentedSelector.dart';
import 'package:uuid/uuid.dart';

/// Registro de manutenção.
///
/// Sem API e sem coleção global, ao contrário do abastecimento: tudo é entrada
/// manual e nada sai do documento do usuário.
///
/// O desenho é o do abastecimento: a cabeça azul com o que se escolhe e se
/// paga, e as peças de `formParts.dart`. Ver
/// `docs/specs/redesenho-manutencao.md`.
///
/// O carregador de veículos é injetável para o teste montar a tela sem
/// Firestore — mesma costura de `AddSupply`.
class AddMaintenance extends StatefulWidget {
  const AddMaintenance({
    super.key,
    required this.uid,
    this.vehiclesLoader,
    this.maintenance,
    this.saver,
  });

  final String uid;
  final Future<VehiclesSnapshot> Function()? vehiclesLoader;

  /// A manutenção a corrigir. `null` é cadastro novo.
  ///
  /// Editar reabre os campos e salva com o **mesmo** `id`, substituindo o
  /// documento — o modelo do `AddIter`. A data reabre no dia da manutenção, e
  /// sem mudar o dia a data gravada fica, hora incluída: salvar de novo com a
  /// de agora moveria a troca de pneu de agosto para hoje. Ver
  /// `docs/specs/editar-gastos.md`.
  final Maintenance? maintenance;

  /// Grava. Em produção, `MaintenanceController.save`; no teste, captura o que
  /// seria gravado.
  final Future<void> Function(String uid, Maintenance maintenance)? saver;

  bool get isEditing => maintenance != null;

  @override
  State<AddMaintenance> createState() => _AddMaintenanceState();
}

class _AddMaintenanceState extends State<AddMaintenance> {
  final _formKey = GlobalKey<FormState>();

  final _value = TextEditingController();
  final _workshop = TextEditingController();
  final _description = TextEditingController();
  final _odometer = TextEditingController();

  List<Vehicle> _vehicles = const [];
  Vehicle? _vehicle;

  MaintenanceItem _item = MaintenanceItem.pneu;
  MaintenanceAction _action = MaintenanceAction.substituicao;

  /// O dia da manutenção. Só o dia importa: a hora que falta é decidida por
  /// [expenseDateFor].
  DateTime _date = DateTime.now();

  /// Tem a nota ou o cupom.
  bool _hasInvoice = false;

  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final original = widget.maintenance;
    if (original != null) _fillFrom(original);
    _loadVehicles();
  }

  /// Os campos como estavam, no formato em que se digitam.
  void _fillFrom(Maintenance maintenance) {
    _value.text = CurrencyFormatterHelper.formatDoubleToMoney(
      maintenance.value,
    );
    _workshop.text = maintenance.workshop ?? '';
    _description.text = maintenance.description ?? '';
    final odometer = maintenance.odometer;
    if (odometer != null) _odometer.text = formatNumber(odometer);
    _item = maintenance.item;
    _action = maintenance.action;
    _hasInvoice = maintenance.hasInvoice;
    _date = DateTime.tryParse(maintenance.date)?.toLocal() ?? _date;
  }

  @override
  void dispose() {
    _value.dispose();
    _workshop.dispose();
    _description.dispose();
    _odometer.dispose();
    super.dispose();
  }

  Future<void> _loadVehicles() async {
    final loader = widget.vehiclesLoader ?? _realVehicles;

    try {
      final snapshot = await loader();
      if (!mounted) return;

      setState(() {
        _vehicles = snapshot.all;
        final original = widget.maintenance;
        // Na edição, o veículo **da manutenção**, nunca o ativo.
        _vehicle = original == null
            ? snapshot.active
            : snapshot.all
                  .where((vehicle) => vehicle.id == original.vehicleId)
                  .firstOrNull;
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

  double? get _valueOf {
    final parsed = CurrencyFormatterHelper.parseMoneyToDouble(_value.text);
    return parsed > 0 ? parsed : null;
  }

  Maintenance _draft() {
    final clock = DateTime.now();
    final now = clock.toIso8601String();
    final original = widget.maintenance;
    String? trimmed(TextEditingController c) =>
        c.text.trim().isEmpty ? null : c.text.trim();

    return Maintenance(
      id: original?.id ?? const Uuid().v4(),
      vehicleId: _vehicle?.id,
      item: _item,
      action: _action,
      value: _valueOf ?? 0,
      workshop: trimmed(_workshop),
      description: trimmed(_description),
      odometer: parseKm(_odometer.text),
      hasInvoice: _hasInvoice,
      // O dia escolhido, e não o do registro: a troca de pneu da semana
      // passada é da semana passada no cartão de gastos. Mesmo dia na edição
      // mantém a data gravada, hora incluída.
      date: original != null && storedOnDay(original.date, _date)
          ? original.date
          : expenseDateFor(_date, now: clock),
      createdAt: original?.createdAt ?? now,
    );
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final maintenance = _draft();

    setState(() => _saving = true);
    EasyLoading.show(status: 'Salvando manutenção...').ignore();

    try {
      await (widget.saver ?? MaintenanceController.save)(
        widget.uid,
        maintenance,
      );
      Telemetry.instance.log(
        UsageEvent.manutencaoSalva(
          mode: SaveMode.of(isEditing: widget.isEditing),
          action: maintenance.action,
        ),
      );

      if (!mounted) return;
      EasyLoading.dismiss().ignore();

      await _offerPartUpdate(maintenance);

      if (!mounted) return;
      showNotification(
        context: context,
        type: 'success',
        msg: widget.isEditing
            ? 'Manutenção atualizada!'
            : 'Manutenção registrada!',
      );
      // Devolve o que foi gravado: o extrato troca a linha sem reler o banco.
      Navigator.of(context).pop(maintenance);
    } catch (e) {
      debugPrint('Erro ao salvar a manutenção: $e');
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

  /// Pergunta — nunca decide — se o preço da peça no cadastro deve virar o que
  /// ele acabou de pagar.
  ///
  /// A divisão aparece por extenso porque a conta assume que ele trocou o jogo
  /// inteiro. Quem trocou dois dos quatro pneus vê `÷ 4` e recusa.
  Future<void> _offerPartUpdate(Maintenance maintenance) async {
    final vehicle = _vehicle;
    if (!shouldOfferPartUpdate(vehicle, maintenance)) return;

    final unit = unitPriceFor(vehicle!, maintenance)!;
    final part = matchingPart(vehicle, maintenance.item)!;
    final current = part.price;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('${maintenance.item.label} — '
            '${CurrencyFormatterHelper.formatMoney(maintenance.value)}'),
        content: Text(
          [
            if (part.quantity > 1)
              '${CurrencyFormatterHelper.formatMoney(maintenance.value)} ÷ '
                  '${part.quantity} = '
                  '${CurrencyFormatterHelper.formatMoney(unit)} cada',
            if (current == null)
              'A peça "${part.name}" do ${vehicle.displayName} está sem preço. '
                  'Usar este?'
            else
              'A peça "${part.name}" do ${vehicle.displayName} está com '
                  '${CurrencyFormatterHelper.formatMoney(current)}. Atualizar?',
            'Isso muda o custo por km das próximas rotas.',
          ].join('\n\n'),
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
        withPartPrice(vehicle, maintenance.item, unit).copyWith(
          updatedAt: DateTime.now().toIso8601String(),
        ),
      );
    } catch (e) {
      debugPrint('Não foi possível atualizar o preço da peça: $e');
    }
  }

  // ------------------------------------------------------------------ UI

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isEditing ? 'Editar manutenção' : 'Manutenção'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            _head(),
            const SizedBox(height: 16),
            FormDetailCard(
              key: const Key('maintenance-details'),
              rows: [
                _dateRow(),
                _workshopRow(),
                _descriptionRow(),
                _odometerRow(),
                FormInvoiceRow(
                  key: const Key('maintenance-invoice'),
                  value: _hasInvoice,
                  onChanged: (has) => setState(() => _hasInvoice = has),
                ),
              ],
            ),
            const SizedBox(height: 24),
            FormPrimaryButton(
              key: const Key('maintenance-save'),
              label: widget.isEditing
                  ? 'SALVAR ALTERAÇÕES'
                  : 'REGISTRAR MANUTENÇÃO',
              onPressed: _saving ? null : _save,
            ),
          ],
        ),
      ),
    );
  }

  /// A cabeça azul: o veículo, o que passou pela manutenção, o que foi feito
  /// com ele e quanto custou.
  Widget _head() {
    final note = _offerNote;

    return FormHeadCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Sem veículo cadastrado a linha não existe, como antes não existia
          // o dropdown.
          if (_vehicles.isNotEmpty) ...[
            FormVehicleRow(
              vehicles: _vehicles,
              selected: _vehicle,
              emptyLine: 'Escolha o veículo da manutenção',
              keyPrefix: 'maintenance-vehicle',
              onPicked: (vehicle) => setState(() => _vehicle = vehicle),
            ),
            const SizedBox(height: 16),
          ],
          const FormHeadLabel('O que passou pela manutenção'),
          const SizedBox(height: 6),
          _itemStrip(),
          const SizedBox(height: 12),
          _actionSelector(),
          if (note != null) ...[
            const SizedBox(height: 8),
            Text(
              note,
              key: const Key('maintenance-offer-note'),
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.8),
                fontSize: 11.5,
              ),
            ),
          ],
          const SizedBox(height: 16),
          const FormHeadLabel('Valor'),
          const SizedBox(height: 2),
          FormHeadMoneyField(
            fieldKey: const Key('maintenance-value'),
            controller: _value,
            validator: (_) => _valueOf == null ? 'Informe o valor' : null,
          ),
        ],
      ),
    );
  }

  /// O que acontece ao salvar, dito **antes** de salvar.
  ///
  /// O trilho Reparo | Substituição existe para decidir se o preço da peça no
  /// cadastro pode mudar, e até aqui isso só aparecia depois do botão. "Pode",
  /// e não "vai": com o preço igual ao do cadastro a pergunta não vem
  /// ([shouldOfferPartUpdate]).
  ///
  /// Só quando **este** veículo tem a peça do item ([matchingPart]): um
  /// elétrico sem Óleo não promete nada no "Óleo do motor". A peça vai entre
  /// aspas, como no diálogo, porque "o preço do Bateria" não é português.
  String? get _offerNote {
    final vehicle = _vehicle;
    if (vehicle == null) return null;
    final part = matchingPart(vehicle, _item);
    if (part == null) return null;

    return switch (_action) {
      MaintenanceAction.substituicao =>
        'Substituição pode atualizar o preço da peça "${part.name}" no '
            'cadastro do ${vehicle.displayName}.',
      MaintenanceAction.reparo =>
        'Conserto não muda o preço da peça no cadastro.',
    };
  }

  /// O item escolhido, numa faixa que abre a folha dos treze.
  Widget _itemStrip() {
    final radius = BorderRadius.circular(14);

    return Material(
      color: Colors.white.withValues(alpha: 0.16),
      borderRadius: radius,
      child: InkWell(
        key: const Key('maintenance-item'),
        borderRadius: radius,
        onTap: _pickItem,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
          child: Row(
            children: [
              Icon(_iconOf(_item), color: Colors.white, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _item.label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const Icon(Icons.expand_more, color: Colors.white),
            ],
          ),
        ),
      ),
    );
  }

  /// A folha com os treze itens, o atual marcado.
  ///
  /// Até 85% da tela e rolável: os treze cabem num iPhone, mas não com a
  /// fonte do sistema aumentada.
  Future<void> _pickItem() async {
    final blue = Colors.blue.shade700;
    final vehicle = _vehicle;

    final chosen = await showModalBottomSheet<MaintenanceItem>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      builder: (sheetContext) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.85,
        ),
        child: SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.only(bottom: 8),
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                  'O que passou pela manutenção?',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
              ),
              for (final item in MaintenanceItem.values)
                ListTile(
                  key: Key('maintenance-item-${item.name}'),
                  visualDensity: VisualDensity.compact,
                  leading: Icon(_iconOf(item)),
                  title: Text(item.label),
                  subtitle: _partLine(vehicle, item),
                  trailing: item == _item
                      ? Icon(Icons.check, color: blue)
                      : null,
                  selected: item == _item,
                  // O azul do formulário, e não o roxo do tema.
                  selectedColor: blue,
                  onTap: () => Navigator.pop(sheetContext, item),
                ),
            ],
          ),
        ),
      ),
    );
    if (chosen == null || !mounted) return;

    setState(() => _item = chosen);
  }

  /// `Peça "Óleo" do cadastro`: o item que pode corrigir o preço de uma peça
  /// deste veículo — a mesma conta de [_offerNote].
  static Widget? _partLine(Vehicle? vehicle, MaintenanceItem item) {
    if (vehicle == null) return null;
    final part = matchingPart(vehicle, item);
    return part == null ? null : Text('Peça "${part.name}" do cadastro');
  }

  /// O trilho ocupa a linha inteira.
  ///
  /// `Reparo | Substituição` é a distinção que decide se o app pode corrigir o
  /// preço da peça no cadastro — precisa ser lida sem esforço. A primeira
  /// versão punha o toggle ao lado do valor, e num iPhone "Substituição"
  /// **quebrou linha**: não estourou, quebrou, que é pior de detectar, porque
  /// nenhum overflow aparece e o teste passa.
  Widget _actionSelector() {
    return SegmentedSelector<MaintenanceAction>(
      key: const Key('maintenance-action'),
      keyPrefix: 'maintenance-action',
      tone: SegmentedTone.onBlue,
      segments: [
        for (final action in MaintenanceAction.values)
          SegmentOption(
            value: action,
            label: action.label,
            keySuffix: action.name,
          ),
      ],
      selected: _action,
      onChanged: (action) => setState(() => _action = action),
    );
  }

  /// O dia, nunca no futuro.
  ///
  /// Só o dia: quem registra depois lembra do dia, raramente da hora — e a
  /// hora que falta é decidida por [expenseDateFor]. A regra é a do
  /// abastecimento.
  Widget _dateRow() {
    return FormDetailRow(
      key: const Key('maintenance-date'),
      icon: Icons.event,
      label: 'Data',
      value: expenseDayLabel(_date, now: DateTime.now()),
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
    );
  }

  Widget _workshopRow() {
    return FormDetailRow(
      icon: Icons.storefront_outlined,
      label: 'Oficina',
      child: TextFormField(
        key: const Key('maintenance-workshop'),
        controller: _workshop,
        textCapitalization: TextCapitalization.words,
        style: FormDetailRow.valueStyle,
        decoration: FormDetailRow.inputDecoration('Opcional'),
      ),
    );
  }

  /// Cresce até três linhas: "Furo no pneu dianteiro, trocado o bico" não
  /// cabe numa, e uma caixa alta vazia empurraria o botão para baixo à toa.
  Widget _descriptionRow() {
    return FormDetailRow(
      icon: Icons.notes,
      label: 'Descrição',
      child: TextFormField(
        key: const Key('maintenance-description'),
        controller: _description,
        textCapitalization: TextCapitalization.sentences,
        minLines: 1,
        maxLines: 3,
        style: FormDetailRow.valueStyle,
        decoration: FormDetailRow.inputDecoration('Opcional'),
      ),
    );
  }

  /// O KM do painel, **sem** prometer o lembrete da próxima troca: nada no
  /// app lê este número ainda. Ele fica gravado para quando o lembrete vier.
  Widget _odometerRow() {
    return FormDetailRow(
      icon: Icons.speed,
      label: 'KM do painel',
      child: TextFormField(
        key: const Key('maintenance-odometer'),
        controller: _odometer,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
        style: FormDetailRow.valueStyle,
        decoration: FormDetailRow.inputDecoration('Opcional'),
      ),
    );
  }
}

/// O ícone de cada item, na faixa e na folha.
IconData _iconOf(MaintenanceItem item) => switch (item) {
  MaintenanceItem.pneu => Icons.tire_repair,
  MaintenanceItem.motor => Icons.settings_suggest_outlined,
  MaintenanceItem.oleoMotor => Icons.water_drop_outlined,
  MaintenanceItem.oleoFreio => Icons.opacity,
  MaintenanceItem.pastilhaFreio => Icons.album_outlined,
  MaintenanceItem.bateria => Icons.battery_charging_full,
  MaintenanceItem.amortecedor => Icons.compress,
  MaintenanceItem.embreagem => Icons.settings_outlined,
  MaintenanceItem.correia => Icons.sync,
  MaintenanceItem.filtros => Icons.filter_alt_outlined,
  MaintenanceItem.revisao => Icons.fact_check_outlined,
  MaintenanceItem.funilaria => Icons.car_repair,
  MaintenanceItem.outros => Icons.handyman_outlined,
};
