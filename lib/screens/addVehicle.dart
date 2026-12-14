import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_easyloading/flutter_easyloading.dart';
import 'package:image_picker/image_picker.dart';
import 'package:iter/Utils/carImage.dart';
import 'package:iter/Utils/currencyFormat.dart';
import 'package:iter/Utils/vehicleCost.dart';
import 'package:iter/controller/vehicleController.dart';
import 'package:iter/model/vehicle.dart';
import 'package:iter/services/fipe.dart';
import 'package:iter/services/imagin.dart';
import 'package:iter/widget/chartCard.dart';
import 'package:iter/widget/fipePicker.dart';
import 'package:iter/widget/formParts.dart';
import 'package:iter/widget/partsEditor.dart';
import 'package:iter/widget/notificationPush.dart';
import 'package:iter/widget/segmentedSelector.dart';
import 'package:iter/widget/vehicleThumb.dart' show decodePhoto;
import 'package:uuid/uuid.dart';

/// Cadastro e edição de veículo — os dois na mesma tela, como `AddIter` faz.
///
/// Passar um [vehicle] preenche os campos e salva com o **mesmo id**, então o
/// `set` do controller substitui o documento em vez de criar outro.
class AddVehicle extends StatefulWidget {
  const AddVehicle({
    super.key,
    required this.uid,
    this.vehicle,
    this.modelsLoader,
    this.yearsLoader,
    this.imageChecker,
    this.saver,
  });

  final String uid;

  /// Veículo existente = modo edição. `null` = cadastro novo.
  final Vehicle? vehicle;

  /// Os modelos de uma marca. `null` é a FIPE (`FipeService.models`); os
  /// testes passam uma lista.
  final Future<List<FipeItem>?> Function(VehicleType type, String brandCode)?
  modelsLoader;

  /// Os anos de um modelo. `null` é a FIPE (`FipeService.years`); os testes
  /// passam uma lista.
  final Future<List<FipeItem>?> Function(
    VehicleType type,
    String brandCode,
    String modelCode,
  )?
  yearsLoader;

  /// Se a CDN tem imagem para a URL. `null` é `imaginHasImage`.
  final Future<bool?> Function(String url)? imageChecker;

  /// Grava o veículo. `null` é o Firestore, com o `ensureActive` do primeiro
  /// veículo ([_AddVehicleState._persist]).
  final Future<void> Function(String uid, Vehicle vehicle)? saver;

  bool get isEditing => vehicle != null;

  @override
  State<AddVehicle> createState() => _AddVehicleState();
}

class _AddVehicleState extends State<AddVehicle> {
  final _formKey = GlobalKey<FormState>();

  final _nickname = TextEditingController();
  final _fuelPrice = TextEditingController();
  final _consumption = TextEditingController();

  VehicleType _type = VehicleType.carro;
  FuelType _fuel = FuelType.flex;

  FipeItem? _brand;
  FipeItem? _model;
  FipeItem? _year;

  /// Imagem já valendo — o que vai para o documento.
  String? _imageUrl;
  String? _photoBase64;

  /// Render que a CDN devolveu e o usuário **ainda não confirmou**.
  ///
  /// Fica separado de [_imageUrl] de propósito: enquanto ninguém disse que é
  /// esse o carro, nada é gravado. A CDN responde "achei" até quando entrega o
  /// veículo errado, então a confirmação é o único filtro que sobra.
  String? _pendingImageUrl;

  bool _checkingImage = false;
  bool _saving = false;

  /// O Tipo veio do código do ano escolhido agora, e não da mão do motorista:
  /// é o que mostra "Pela tabela FIPE". Derivado na tela, nunca gravado.
  bool _fuelFromFipe = false;

  /// Uma troca entre líquido e elétrico apagou preço e consumo: a linha do
  /// consumo diz por que eles sumiram.
  bool _unitCleared = false;

  late List<MaintenancePart> _parts;

  @override
  void initState() {
    super.initState();

    final existing = widget.vehicle;
    if (existing != null) {
      _fillFrom(existing);
    } else {
      // Abre com os números da planilha: cadastrar sem tocar em nada já
      // reproduz o que ele usa hoje.
      _parts = Vehicle.defaultParts(VehicleType.carro);
      _fuelPrice.text = CurrencyFormatterHelper.formatDoubleToMoney(7.0);
      _consumption.text = '10';
    }
  }

  void _fillFrom(Vehicle v) {
    _type = v.type;
    _fuel = v.fuel;
    _brand = FipeItem(code: v.brandCode, name: v.brandName);
    _model = FipeItem(code: v.modelCode, name: v.modelName);
    _year = v.yearCode == null
        ? null
        : FipeItem(code: v.yearCode!, name: v.year?.toString() ?? v.yearCode!);
    _nickname.text = v.nickname ?? '';
    _fuelPrice.text = v.fuelPrice == null
        ? ''
        : CurrencyFormatterHelper.formatDoubleToMoney(v.fuelPrice!);
    _consumption.text = v.consumption?.toString().replaceAll('.', ',') ?? '';
    // Editando, a imagem já foi confirmada uma vez: não perguntar de novo.
    _imageUrl = v.imageUrl;
    _photoBase64 = v.photoBase64;
    _parts = v.parts;
  }

  @override
  void dispose() {
    _nickname.dispose();
    _fuelPrice.dispose();
    _consumption.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------- FIPE

  Future<void> _pickBrand() async {
    final chosen = await showFipePicker(
      context,
      title: 'Marca',
      hint: 'Buscar marca...',
      load: () => FipeService.brands(_type),
    );
    if (chosen == null) return;

    setState(() {
      _brand = chosen;
      // Modelo e ano pertencem à marca anterior; manter seria oferecer um
      // Fiorino dentro de uma Honda.
      _model = null;
      _year = null;
      _clearSuggestedImage();
    });
  }

  Future<void> _pickModel() async {
    final brand = _brand;
    if (brand == null) return;

    final chosen = await showFipePicker(
      context,
      title: 'Modelo',
      hint: 'Buscar modelo...',
      // Marca digitada à mão não tem código: sem ele a FIPE não lista modelos,
      // e o picker cai direto no campo de texto livre.
      load: () => brand.code.isEmpty
          ? Future.value(null)
          : (widget.modelsLoader ?? FipeService.models)(_type, brand.code),
    );
    if (chosen == null) return;

    setState(() {
      _model = chosen;
      _year = null;
      // O render confirmado era do modelo anterior: trocar o Sandero pelo
      // Stepway deixava a miniatura no carro velho. A foto do dono fica.
      _clearSuggestedImage();
    });

    await _suggestImage();
  }

  Future<void> _pickYear() async {
    final brand = _brand;
    final model = _model;
    if (brand == null || model == null) return;

    final chosen = await showFipePicker(
      context,
      title: 'Ano',
      hint: 'Buscar ano...',
      load: () => brand.code.isEmpty || model.code.isEmpty
          ? Future.value(null)
          : (widget.yearsLoader ?? FipeService.years)(
              _type,
              brand.code,
              model.code,
            ),
    );
    if (chosen == null) return;

    setState(() {
      _year = chosen;
      // Regra 1: o final do código diz o combustível (`2025-4` é elétrico). Só
      // aqui, ao escolher o ano, e nunca ao reabrir um veículo salvo (regra 2).
      final fuel = fuelFromFipeYear(chosen.code);
      if (fuel != null) {
        _setFuel(fuel, fromFipe: true);
      } else {
        // A tabela não diz: o Tipo fica, e a dica de um ano anterior sai.
        _fuelFromFipe = false;
      }
    });
  }

  // ---------------------------------------------------------- Combustível

  /// Troca o Tipo. Ver `docs/specs/redesenho-cadastro-veiculo.md`, regras 1
  /// a 3.
  ///
  /// Entre líquido e elétrico, **preço e consumo se apagam**: R$ 7,00 o litro
  /// e 10 km/l não são o preço do kWh nem km/kWh, e herdá-los calado dava uma
  /// provisão errada a toda rota seguinte. A validação obriga a preencher de
  /// novo. Entre dois líquidos (Flex → Diesel) nada se apaga: litro continua
  /// litro.
  void _setFuel(FuelType next, {bool fromFipe = false}) {
    if (fromFipe) {
      _fuelFromFipe = true;
    } else if (next != _fuel) {
      // Trocar à mão é a decisão do motorista: a sugestão da tabela sai.
      _fuelFromFipe = false;
    }
    if (next == _fuel) return;

    if (next.isElectric != _fuel.isElectric) {
      _fuelPrice.clear();
      _consumption.clear();
      _unitCleared = true;

      // Regra 4: o elétrico novo começa sem o Óleo, e voltar ao líquido o
      // traz de volta. Só num cadastro novo, e só com as peças ainda
      // exatamente as padrão: o que o motorista digitou nunca some, e as
      // peças de um veículo salvo nunca mudam sozinhas.
      if (!widget.isEditing &&
          Vehicle.hasDefaultParts(_parts, _type, fuel: _fuel)) {
        _parts = Vehicle.defaultParts(_type, fuel: next);
      }
    }
    _fuel = next;
  }

  /// A folha dos cinco tipos, o atual marcado. Cinco não cabem num trilho a
  /// 390 dp.
  Future<void> _pickFuel() async {
    final blue = Colors.blue.shade700;
    final chosen = await showModalBottomSheet<FuelType>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                  'Combustível',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
              ),
              for (final fuel in FuelType.values)
                ListTile(
                  key: Key('vehicle-fuel-${fuel.name}'),
                  leading: Icon(_fuelIcon(fuel)),
                  title: Text(fuel.label),
                  trailing: fuel == _fuel
                      ? Icon(Icons.check, color: blue)
                      : null,
                  selected: fuel == _fuel,
                  // O azul do formulário, e não o roxo do tema.
                  selectedColor: blue,
                  onTap: () => Navigator.pop(context, fuel),
                ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
    if (chosen == null || !mounted) return;

    setState(() => _setFuel(chosen));
  }

  static IconData _fuelIcon(FuelType fuel) => fuel.isElectric
      ? Icons.ev_station_outlined
      : Icons.local_gas_station_outlined;

  // --------------------------------------------------------------- Imagem

  void _clearSuggestedImage() {
    _pendingImageUrl = null;
    if (_photoBase64 == null) _imageUrl = null;
  }

  /// Busca um render e **propõe** — nunca grava sozinho.
  Future<void> _suggestImage() async {
    // Foto do dono ganha do render: quem já escolheu a própria foto não quer
    // ser interrompido com um desenho genérico.
    if (_photoBase64 != null) return;

    final url = carImageUrl(
      type: _type,
      brandName: _brand?.name ?? '',
      modelName: _model?.name ?? '',
    );
    if (url == null) return; // moto, ou nome de onde não sai família

    setState(() => _checkingImage = true);
    final has = await (widget.imageChecker ?? imaginHasImage)(url);
    if (!mounted) return;

    setState(() {
      _checkingImage = false;
      // `true` só diz que existe **alguma** imagem. Se nem isso, não há o que
      // perguntar.
      _pendingImageUrl = has == true ? url : null;
    });
  }

  Future<void> _pickPhoto() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Tirar foto'),
              onTap: () => Navigator.of(context).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Escolher da galeria'),
              onTap: () => Navigator.of(context).pop(ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;

    try {
      // O próprio image_picker redimensiona: sem `maxWidth` uma foto de celular
      // moderno passa de 5 MB e não caberia no documento.
      final file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 800,
        imageQuality: 70,
      );
      if (file == null) return;

      final bytes = await file.readAsBytes();
      if (!mounted) return;

      // Limite do documento do Firestore é 1 MB e o veículo tem outros campos.
      if (bytes.lengthInBytes > 700 * 1024) {
        showNotification(
          context: context,
          type: 'error',
          msg: 'Foto muito grande. Tente outra.',
        );
        return;
      }

      setState(() {
        _photoBase64 = base64Encode(bytes);
        // A foto do dono vence: guardar as duas deixaria ambíguo o que mostrar.
        _imageUrl = null;
        _pendingImageUrl = null;
      });
    } catch (e) {
      debugPrint('Erro ao escolher a foto: $e');
      if (!mounted) return;
      showNotification(
        context: context,
        type: 'error',
        msg: 'Não foi possível abrir a foto.',
      );
    }
  }

  // --------------------------------------------------------------- Salvar

  double? get _fuelPriceValue {
    final value = CurrencyFormatterHelper.parseMoneyToDouble(_fuelPrice.text);
    return value > 0 ? value : null;
  }

  double? get _consumptionValue => parseRate(_consumption.text);

  /// O veículo como está na tela agora — usado pelo rodapé e pelo salvamento,
  /// para os dois nunca discordarem.
  Vehicle get _draft => Vehicle(
    id: widget.vehicle?.id ?? '',
    type: _type,
    brandCode: _brand?.code ?? '',
    brandName: _brand?.name ?? '',
    modelCode: _model?.code ?? '',
    modelName: _model?.name ?? '',
    yearCode: _year?.code,
    year: int.tryParse(_year?.name.split(' ').first ?? ''),
    nickname: _nickname.text.trim().isEmpty ? null : _nickname.text.trim(),
    fuel: _fuel,
    fuelPrice: _fuelPriceValue,
    consumption: _consumptionValue,
    imageUrl: _imageUrl,
    photoBase64: _photoBase64,
    parts: _parts,
    createdAt: widget.vehicle?.createdAt ?? '',
  );

  /// Salvar com o render sugerido sem resposta: `true` grava, `false` salva
  /// sem ele, `null` (fechou o diálogo) não salva.
  Future<bool?> _askPendingImage(String url) => showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('É esse o seu carro?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 120,
            child: Image.network(
              url,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'A imagem sugerida ainda não foi confirmada. Ela só aparece na '
            'lista e no ícone do veículo se for o seu carro.',
          ),
        ],
      ),
      actions: [
        TextButton(
          key: const Key('vehicle-image-save-skip'),
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Salvar sem imagem'),
        ),
        TextButton(
          key: const Key('vehicle-image-save-confirm'),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Sim, é ele'),
        ),
      ],
    ),
  );

  /// O caminho real de [AddVehicle.saver].
  static Future<void> _persist(String uid, Vehicle vehicle) async {
    await VehicleController.save(uid, vehicle);
    // O primeiro veículo vira o ativo sozinho: pedir mais um toque para usar
    // o único carro que existe seria cerimônia.
    await VehicleController.ensureActive(uid);
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    if (_brand == null || _model == null) {
      showNotification(
        context: context,
        type: 'error',
        msg: 'Escolha a marca e o modelo do veículo.',
      );
      return;
    }

    // A sugestão sem resposta era descartada calada: o render aparecia no topo
    // e não na miniatura. Nada é gravado sem o "Sim", então pergunta aqui.
    final pending = _pendingImageUrl;
    if (pending != null) {
      final confirmed = await _askPendingImage(pending);
      if (!mounted || confirmed == null) return;
      setState(() {
        if (confirmed) _imageUrl = pending;
        _pendingImageUrl = null;
      });
    }

    final now = DateTime.now().toIso8601String();
    final vehicle = Vehicle(
      id: widget.vehicle?.id ?? const Uuid().v4(),
      type: _type,
      brandCode: _brand!.code,
      brandName: _brand!.name,
      modelCode: _model!.code,
      modelName: _model!.name,
      yearCode: _year?.code,
      year: int.tryParse(_year?.name.split(' ').first ?? ''),
      nickname: _nickname.text.trim().isEmpty ? null : _nickname.text.trim(),
      fuel: _fuel,
      fuelPrice: _fuelPriceValue,
      consumption: _consumptionValue,
      imageUrl: _imageUrl,
      photoBase64: _photoBase64,
      parts: _parts,
      createdAt: widget.vehicle?.createdAt ?? now,
      updatedAt: now,
    );

    setState(() => _saving = true);
    EasyLoading.show(status: 'Salvando veículo...').ignore();

    try {
      await (widget.saver ?? _persist)(widget.uid, vehicle);

      if (!mounted) return;
      showNotification(
        context: context,
        type: 'success',
        msg: widget.isEditing ? 'Veículo atualizado!' : 'Veículo cadastrado!',
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      debugPrint('Erro ao salvar o veículo: $e');
      if (!mounted) return;
      showNotification(
        context: context,
        type: 'error',
        msg: 'Não foi possível salvar. Tente novamente.',
      );
    } finally {
      EasyLoading.dismiss().ignore();
      if (mounted) setState(() => _saving = false);
    }
  }

  // ------------------------------------------------------------------ UI

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isEditing ? 'Editar veículo' : 'Novo veículo'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            _head(),
            const FormSectionLabel('Veículo'),
            _vehicleCard(),
            const FormSectionLabel('Combustível'),
            _fuelCard(),
            FormSectionLabel(
              'Provisão de peças',
              trailing: '${formatRate(partsRatePerKm(_draft))}/km',
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
              child: Text(
                'Preço da peça dividido pelos quilômetros que ela dura.',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
            ),
            PartsEditor(
              parts: _parts,
              onChanged: (parts) => setState(() => _parts = parts),
            ),
            const SizedBox(height: 24),
            FormPrimaryButton(
              key: const Key('vehicle-save'),
              label: widget.isEditing ? 'SALVAR ALTERAÇÕES' : 'SALVAR VEÍCULO',
              onPressed: _saving ? null : _save,
            ),
          ],
        ),
      ),
    );
  }

  /// Marca, modelo e ano da FIPE, e o apelido.
  ///
  /// Modelo sem marca e ano sem modelo não têm seta nem toque, e dizem por
  /// quê: a FIPE não teria o que listar, e um "Escolher" que não abre nada
  /// parece defeito.
  Widget _vehicleCard() {
    return FormDetailCard(
      key: const Key('vehicle-card'),
      rows: [
        FormDetailRow(
          key: const Key('vehicle-brand'),
          icon: Icons.sell_outlined,
          label: 'Marca',
          value: _brand?.name ?? 'Escolher',
          muted: _brand == null,
          onTap: _pickBrand,
        ),
        FormDetailRow(
          key: const Key('vehicle-model'),
          icon: _type == VehicleType.moto
              ? Icons.two_wheeler_outlined
              : Icons.directions_car_outlined,
          label: 'Modelo',
          value:
              _model?.name ??
              (_brand == null ? 'Escolha a marca primeiro' : 'Escolher'),
          muted: _model == null,
          onTap: _brand == null ? null : _pickModel,
        ),
        FormDetailRow(
          key: const Key('vehicle-year'),
          icon: Icons.calendar_month_outlined,
          label: 'Ano',
          value:
              _year?.name ??
              (_model == null ? 'Escolha o modelo primeiro' : 'Escolher'),
          muted: _year == null,
          onTap: _model == null ? null : _pickYear,
        ),
        FormDetailRow(
          icon: Icons.edit_outlined,
          label: 'Apelido',
          child: TextFormField(
            key: const Key('vehicle-nickname'),
            controller: _nickname,
            textCapitalization: TextCapitalization.sentences,
            style: FormDetailRow.valueStyle,
            decoration: _rowInput('Opcional'),
            onChanged: (_) => setState(() {}),
          ),
        ),
      ],
    );
  }

  /// Tipo, preço e consumo, com a taxa do combustível embaixo.
  Widget _fuelCard() {
    final rate = fuelRatePerKm(_draft);
    final fromFipe = _fuelFromFipe ? _year?.name : null;

    return FormDetailCard(
      key: const Key('fuel-card'),
      rows: [
        FormDetailRow(
          key: const Key('vehicle-fuel'),
          icon: _fuelIcon(_fuel),
          label: 'Tipo',
          value: _fuel.label,
          hint: fromFipe == null ? null : 'Pela tabela FIPE: $fromFipe',
          onTap: _pickFuel,
        ),
        FormDetailRow(
          icon: Icons.payments_outlined,
          label: _fuel.isElectric ? 'Preço do kWh' : 'Preço do litro',
          child: TextFormField(
            key: const Key('vehicle-fuel-price'),
            controller: _fuelPrice,
            keyboardType: TextInputType.number,
            inputFormatters: CurrencyFormatterHelper.getCurrencyFormatter(),
            style: FormDetailRow.valueStyle,
            decoration: _rowInput('R\$ 0,00'),
            onChanged: (_) => setState(() {}),
            validator: (_) =>
                _fuelPriceValue == null ? 'Informe o preço' : null,
          ),
        ),
        FormDetailRow(
          icon: Icons.speed,
          label: 'Consumo',
          hint: rate != null
              ? 'Combustível: ${formatRate(rate)}/km'
              : _unitClearedNote,
          hintKey: rate != null ? const Key('vehicle-fuel-rate') : null,
          child: _consumptionField(),
        ),
      ],
    );
  }

  /// Por que preço e consumo estão vazios, depois de uma troca de unidade.
  String? get _unitClearedNote {
    if (!_unitCleared) return null;
    return _fuel.isElectric
        ? 'Os números do litro não valem para o kWh'
        : 'Os números do kWh não valem para o litro';
  }

  /// O consumo com a unidade logo depois do número: "10,0 km/l".
  ///
  /// O sufixo de um campo é desenhado no **fim do campo**, longe do número. O
  /// abastecimento resolveu isso com `IntrinsicWidth`, mas aqui o campo tem
  /// validação, e o "Informe o consumo" ficaria espremido na largura do
  /// número. Então o campo ocupa a linha, e a unidade é desenhada depois do
  /// texto medido com o `textScaler` do sistema.
  ///
  /// A medida usa o estilo **que o campo desenha**: o `bodyLarge` do tema
  /// com o estilo do valor por cima, que traz a fonte e o espaçamento entre
  /// letras. Medido só com o estilo do valor, o texto media outra fonte, e a
  /// unidade ficava longe do número.
  Widget _consumptionField() {
    const hint = '0,0';
    final style = Theme.of(
      context,
    ).textTheme.bodyLarge!.merge(FormDetailRow.valueStyle);
    final shown = _consumption.text.isEmpty ? hint : _consumption.text;
    final painter = TextPainter(
      text: TextSpan(text: shown, style: style),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();

    return Stack(
      children: [
        TextFormField(
          key: const Key('vehicle-consumption'),
          controller: _consumption,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
          ],
          style: style,
          decoration: _rowInput(hint),
          onChanged: (_) => setState(() {}),
          validator: (_) {
            final value = _consumptionValue;
            // Zero não é consumo baixo, é divisão por zero — e sem este
            // número não existe provisão nenhuma.
            if (value == null || value <= 0) return 'Informe o consumo';
            return null;
          },
        ),
        Positioned(
          left: width + 6,
          top: 0,
          child: IgnorePointer(
            child: Text(
              _fuel.isElectric ? 'km/kWh' : 'km/l',
              style: style.copyWith(color: Colors.grey.shade600),
            ),
          ),
        ),
      ],
    );
  }

  /// Um campo dentro de uma linha: sem caixa, no estilo do valor das outras
  /// linhas, como o KM do painel no abastecimento.
  static InputDecoration _rowInput(String hint) => InputDecoration(
    border: InputBorder.none,
    isDense: true,
    contentPadding: EdgeInsets.zero,
    hintText: hint,
    hintStyle: FormDetailRow.valueStyle.copyWith(color: Colors.grey.shade500),
  );

  /// A cabeça azul: o carro e quanto ele custa por km, que é a pergunta da
  /// tela inteira. Ver `docs/specs/redesenho-cadastro-veiculo.md`.
  ///
  /// O total morava num card no fim da tela, num azul fora da paleta. Aqui ele
  /// fica no topo; quem edita as peças lá embaixo vê a taxa de cada uma.
  Widget _head() {
    final draft = _draft;
    final total = totalRatePerKm(draft);
    final missing = unpricedParts(draft);
    final pending = _pendingImageUrl;
    final soft = Colors.white.withValues(alpha: 0.8);

    return FormHeadCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _imagePanel(pending),
          if (pending != null) ...[
            const SizedBox(height: 10),
            const Text(
              'É esse o seu carro?',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 8),
            // A mesma altura nas duas, mesmo quando uma quebra em duas linhas.
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _HeadPill(
                      key: const Key('vehicle-image-confirm'),
                      label: 'Sim, é ele',
                      tone: _PillTone.white,
                      onTap: () => setState(() {
                        _imageUrl = pending;
                        _pendingImageUrl = null;
                      }),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _HeadPill(
                      key: const Key('vehicle-image-photo'),
                      label: 'Usar minha foto',
                      onTap: _pickPhoto,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          if (_model == null)
            Text(
              'Escolha a marca e o modelo',
              style: TextStyle(
                color: soft,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            )
          else ...[
            Text(
              draft.displayName,
              key: const Key('vehicle-head-name'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              draft.subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: soft, fontSize: 12.5),
            ),
          ],
          const SizedBox(height: 14),
          _typeSelector(),
          const SizedBox(height: 16),
          Container(height: 1, color: Colors.white24),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _costPair(
                  'Custo por km',
                  // Sem consumo o total é `null`, e mostrar só as peças diria
                  // R$ 0,119/km de um carro que gasta R$ 0,819.
                  total == null ? '—' : formatRate(total),
                  total == null ? '' : '/km',
                  key: const Key('vehicle-total-rate'),
                ),
              ),
              Container(width: 1, height: 40, color: Colors.white24),
              const SizedBox(width: 16),
              Expanded(
                child: _costPair(
                  'Rota de 50 km',
                  total == null
                      ? '—'
                      : CurrencyFormatterHelper.formatMoney(total * 50),
                  '',
                  key: const Key('vehicle-route-50'),
                ),
              ),
            ],
          ),
          if (missing.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      // Peça descartada em silêncio é custo que ele acha que
                      // provisionou e não provisionou.
                      'Fora da conta, faltam dados: ${missing.join(', ')}',
                      key: const Key('vehicle-missing-parts'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// A imagem num painel branco, com "Usar minha foto" no canto. Enquanto a
  /// pergunta do render está pendente, a pílula sai: as duas respostas ficam
  /// embaixo do painel.
  Widget _imagePanel(String? pending) {
    return Stack(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Container(
            height: 150,
            width: double.infinity,
            color: Colors.white,
            child: _imageContent(pending),
          ),
        ),
        if (pending == null)
          Positioned(
            right: 8,
            bottom: 8,
            child: _HeadPill(
              key: const Key('vehicle-photo'),
              icon: Icons.photo_camera_outlined,
              label: _photoBase64 == null ? 'Usar minha foto' : 'Trocar a foto',
              tone: _PillTone.blue,
              onTap: _pickPhoto,
            ),
          ),
      ],
    );
  }

  /// Rótulo pequeno e número grande, como "LITROS" e "PREÇO DO LITRO" no
  /// abastecimento. O número encolhe antes de cortar com a fonte grande.
  Widget _costPair(String caption, String number, String unit, {Key? key}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FormHeadLabel(caption),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text.rich(
            key: key,
            TextSpan(
              children: [
                TextSpan(
                  text: number,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (unit.isNotEmpty)
                  TextSpan(
                    text: unit,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.white70,
                    ),
                  ),
              ],
            ),
            style: const TextStyle(color: Colors.white),
          ),
        ),
      ],
    );
  }

  Widget _imageContent(String? pending) {
    if (_checkingImage) {
      return const Center(child: CircularProgressIndicator());
    }

    // `decodePhoto` e não `base64Decode` direto: editar um veículo cujo campo
    // esteja corrompido derrubaria a tela antes de qualquer errorBuilder.
    final photo = decodePhoto(_photoBase64);
    if (photo != null) {
      return Image.memory(
        photo,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _silhouette(),
      );
    }

    final url = pending ?? _imageUrl;
    if (url != null) {
      return Image.network(
        url,
        fit: BoxFit.contain,
        // Rede caindo no meio não pode deixar um quadrado quebrado na tela.
        errorBuilder: (_, _, _) => _silhouette(),
      );
    }

    return _silhouette();
  }

  Widget _silhouette() => Center(
    child: Icon(
      _type == VehicleType.moto
          ? Icons.two_wheeler_outlined
          : Icons.directions_car_outlined,
      size: 64,
      color: Colors.grey.shade400,
    ),
  );

  Widget _typeSelector() {
    return SegmentedSelector<VehicleType>(
      key: const Key('vehicle-type'),
      keyPrefix: 'vehicle-type',
      tone: SegmentedTone.onBlue,
      segments: const [
        SegmentOption(
          value: VehicleType.carro,
          label: 'Carro',
          keySuffix: 'carro',
        ),
        SegmentOption(
          value: VehicleType.moto,
          label: 'Moto',
          keySuffix: 'moto',
        ),
      ],
      selected: _type,
      onChanged: (type) {
        if (type == _type) return;

        setState(() {
          _type = type;
          // Marca e modelo vêm de coleções diferentes na FIPE: um Fiorino não
          // existe na lista de motos.
          _brand = null;
          _model = null;
          _year = null;
          _clearSuggestedImage();
          // Moto troca 2 pneus por vez, carro troca 4. E o elétrico vem sem
          // o Óleo.
          _parts = Vehicle.defaultParts(type, fuel: _fuel);
        });
      },
    );
  }
}

/// O tom de uma [_HeadPill]: branca com texto azul (a resposta principal),
/// branca translúcida (a outra), ou azul sobre o painel branco da imagem.
enum _PillTone { white, translucent, blue }

/// Uma pílula da cabeça azul: "Sim, é ele", "Usar minha foto".
class _HeadPill extends StatelessWidget {
  const _HeadPill({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.tone = _PillTone.translucent,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final _PillTone tone;

  @override
  Widget build(BuildContext context) {
    final azul = ChartPalette.azul.gradient.first;
    final (background, foreground) = switch (tone) {
      _PillTone.white => (Colors.white, azul),
      _PillTone.translucent => (
        Colors.white.withValues(alpha: 0.18),
        Colors.white,
      ),
      _PillTone.blue => (azul, Colors.white),
    };
    final radius = BorderRadius.circular(20);

    return Material(
      color: background,
      borderRadius: radius,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 16, color: foreground),
                const SizedBox(width: 6),
              ],
              Flexible(
                // Com a fonte grande, quebra em duas linhas em vez de cortar
                // "Usar minha foto" em "Usar min…".
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: foreground,
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
