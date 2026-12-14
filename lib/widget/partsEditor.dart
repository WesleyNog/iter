import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:iter/Utils/currencyFormat.dart';
import 'package:iter/Utils/vehicleCost.dart';
import 'package:iter/model/vehicle.dart';
import 'package:iter/widget/formParts.dart';

/// A tabela de peças do cadastro de veículo — o bloco `V8:Z15` da planilha.
///
/// Cada peça é **preço real ÷ quilômetros que ela dura**. A lista mostra a taxa
/// de cada uma e, embaixo, de onde ela vem ("R$ 500,00 · dura 50.000 km · 4 por
/// troca"), para dar de conferir com a planilha sem abrir nada. O toque abre a
/// folha com os campos. Ver `docs/specs/redesenho-cadastro-veiculo.md`.
///
/// A quantidade é o que faz "pneu de R$ 500" ser verdade na tela e certo na
/// conta: são quatro por troca, e é o `*4` que a planilha esconde dentro da
/// fórmula.
class PartsEditor extends StatefulWidget {
  const PartsEditor({super.key, required this.parts, required this.onChanged});

  final List<MaintenancePart> parts;
  final ValueChanged<List<MaintenancePart>> onChanged;

  @override
  State<PartsEditor> createState() => _PartsEditorState();
}

class _PartsEditorState extends State<PartsEditor> {
  late List<_PartRow> _rows;

  /// Linhas que saíram da lista. Os controllers só são descartados quando o
  /// editor sai: a folha de uma peça removida ainda está animando a saída com
  /// os campos dela montados.
  final _retired = <_PartRow>[];

  /// A última lista que o editor mandou à tela pelo `onChanged`.
  List<MaintenancePart>? _emitted;

  @override
  void initState() {
    super.initState();
    _rows = widget.parts.map(_PartRow.new).toList();
  }

  /// A tela troca as peças inteiras em dois casos: Carro ↔ Moto e o elétrico
  /// novo sem o Óleo. Sem isto, a lista continuava mostrando as peças de antes,
  /// e a próxima edição devolvia essas peças velhas à tela, por cima das novas.
  ///
  /// A comparação é por **identidade**, não por valor: a lista é a mesma de
  /// antes, ou a que o próprio editor acabou de mandar ([_emitted]), e então
  /// nada se refaz e os campos não perdem o que se digita. Por valor, uma
  /// peça salva que não volta idêntica dos campos (um nome com espaço no fim,
  /// um preço com três casas) refaria as linhas a cada rebuild da tela.
  @override
  void didUpdateWidget(PartsEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(widget.parts, oldWidget.parts) ||
        identical(widget.parts, _emitted)) {
      return;
    }

    _retired.addAll(_rows);
    _rows = widget.parts.map(_PartRow.new).toList();
  }

  @override
  void dispose() {
    for (final row in [..._rows, ..._retired]) {
      row.dispose();
    }
    super.dispose();
  }

  List<MaintenancePart> get _current => _rows.map((r) => r.toPart()).toList();

  void _emit() {
    final parts = _current;
    _emitted = parts;
    widget.onChanged(parts);
  }

  void _notify() {
    setState(() {});
    _emit();
  }

  Future<void> _add() async {
    final row = _PartRow(const MaintenancePart(name: ''));
    setState(() => _rows.add(row));
    _emit();

    await _open(row);

    // Uma peça nova que fecha vazia nunca existiu: uma linha sem nada na
    // lista seria uma peça fora da conta que ninguém pediu.
    if (mounted && _rows.contains(row) && row.isEmpty) _remove(row);
  }

  void _remove(_PartRow row) {
    setState(() {
      _rows.remove(row);
      _retired.add(row);
    });
    _emit();
  }

  /// A folha de uma peça. A edição vale na hora, como valia nos campos da
  /// lista: "Pronto" só fecha, e arrastar para baixo também fecha sem desfazer
  /// nada.
  Future<void> _open(_PartRow row) async {
    final remove = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (context) => Padding(
        // A folha sobe com o teclado, em vez de ficar atrás dele.
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: _PartSheet(
              index: _rows.indexOf(row),
              row: row,
              onChanged: _notify,
            ),
          ),
        ),
      ),
    );

    if (remove == true && mounted) _remove(row);
  }

  @override
  Widget build(BuildContext context) {
    return FormDetailCard(
      key: const Key('parts-card'),
      rows: [
        for (var i = 0; i < _rows.length; i++) _partRow(i),
        FormDetailRow(
          key: const Key('parts-add'),
          icon: Icons.add,
          onTap: _add,
          child: Text(
            'Adicionar peça',
            style: FormDetailRow.valueStyle.copyWith(
              color: Colors.blue.shade700,
            ),
          ),
        ),
      ],
    );
  }

  Widget _partRow(int index) {
    final row = _rows[index];
    final part = row.toPart();
    final rate = partRatePerKm(part);

    return FormDetailRow(
      key: Key('part-row-$index'),
      icon: _iconFor(part.name),
      hint: _detailOf(part, row.isFixed),
      onTap: () => _open(row),
      // Nome e taxa dividem a linha quando cabem. Com a fonte grande, a taxa
      // desce para a linha de baixo, em vez de partir o nome ("Bater / ia").
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Text(
              part.name.isEmpty ? 'Peça sem nome' : part.name,
              style: part.name.isEmpty
                  ? FormDetailRow.valueStyle.copyWith(
                      color: Colors.grey.shade500,
                    )
                  : FormDetailRow.valueStyle,
            ),
            Text(
              // `—` e nunca `R$ 0,00`: "não dá para calcular" e "não custa
              // nada" são coisas diferentes, e a segunda não existe em peça.
              key: Key('part-rate-$index'),
              rate == null ? '—' : '${formatRate(rate)}/km',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: rate == null ? Colors.grey : Colors.blue.shade700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static IconData _iconFor(String name) => switch (name) {
    'Óleo' => Icons.water_drop_outlined,
    'Pneu' => Icons.tire_repair,
    'Bateria' => Icons.battery_charging_full,
    'Freio' => Icons.album_outlined,
    _ => Icons.handyman_outlined,
  };

  /// "R$ 500,00 · dura 50.000 km · 4 por troca". O que falta é dito, para o
  /// `—` da taxa ter explicação na própria linha.
  static String _detailOf(MaintenancePart part, bool isFixed) {
    if (isFixed) return 'Taxa direta, sem preço nem duração';

    final price = part.price;
    final life = part.lifeKm;
    return [
      price == null ? 'sem preço' : CurrencyFormatterHelper.formatMoney(price),
      life == null ? 'sem duração' : 'dura ${formatNumber(life)} km',
      if (part.quantity > 1) '${part.quantity} por troca',
    ].join(' · ');
  }
}

/// O conteúdo da folha: os campos da peça, a conta escrita, "Remover peça" e
/// "Pronto". Os campos usam os controllers da linha, então a lista e a cabeça
/// azul mudam enquanto se digita.
class _PartSheet extends StatelessWidget {
  const _PartSheet({
    required this.index,
    required this.row,
    required this.onChanged,
  });

  final int index;
  final _PartRow row;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final red = Colors.red.shade600;
    // Com a fonte grande, três campos lado a lado cortam o rótulo e o preço:
    // o preço ganha a linha dele.
    final stacked = MediaQuery.textScalerOf(context).scale(10) > 13;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: Key('part-name-$index'),
          controller: row.name,
          autofocus: row.isEmpty,
          textCapitalization: TextCapitalization.sentences,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          decoration: const InputDecoration(
            labelText: 'Peça',
            border: OutlineInputBorder(),
          ),
          onChanged: (_) => onChanged(),
        ),
        const SizedBox(height: 12),
        if (row.isFixed)
          _fixedRateField()
        else if (stacked) ...[
          _priceField(),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(flex: 3, child: _lifeField()),
              const SizedBox(width: 8),
              Expanded(flex: 2, child: _quantityField()),
            ],
          ),
        ] else
          Row(
            children: [
              Expanded(flex: 4, child: _priceField()),
              const SizedBox(width: 8),
              Expanded(flex: 4, child: _lifeField()),
              const SizedBox(width: 8),
              Expanded(flex: 2, child: _quantityField()),
            ],
          ),
        const SizedBox(height: 12),
        ListenableBuilder(
          listenable: row.listenable,
          builder: (context, _) => Text(
            row.formula,
            key: const Key('part-formula'),
            textAlign: TextAlign.right,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: partRatePerKm(row.toPart()) == null
                  ? Colors.grey.shade600
                  : Colors.blue.shade700,
            ),
          ),
        ),
        const SizedBox(height: 18),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            TextButton.icon(
              key: Key('part-remove-$index'),
              onPressed: () => Navigator.pop(context, true),
              icon: Icon(Icons.delete_outline, color: red),
              label: Text('Remover peça', style: TextStyle(color: red)),
            ),
            // Pelo menos 140, e mais quando a fonte grande pede: com largura
            // fixa, o "PRONTO" cortava em "PRONT".
            IntrinsicWidth(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 140),
                child: FormPrimaryButton(
                  key: const Key('part-done'),
                  label: 'PRONTO',
                  onPressed: () => Navigator.pop(context),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// A "P. Geral" da planilha: taxa digitada direto, sem preço nem vida útil.
  Widget _fixedRateField() {
    return TextField(
      key: Key('part-fixed-$index'),
      controller: row.fixedRate,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
      decoration: const InputDecoration(
        labelText: 'Taxa direta (R\$/km)',
        border: OutlineInputBorder(),
      ),
      onChanged: (_) => onChanged(),
    );
  }

  Widget _priceField() {
    return TextField(
      key: Key('part-price-$index'),
      controller: row.price,
      keyboardType: TextInputType.number,
      inputFormatters: CurrencyFormatterHelper.getCurrencyFormatter(),
      decoration: const InputDecoration(
        labelText: 'Preço',
        border: OutlineInputBorder(),
      ),
      onChanged: (_) => onChanged(),
    );
  }

  Widget _lifeField() {
    return TextField(
      key: Key('part-life-$index'),
      controller: row.lifeKm,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
      decoration: const InputDecoration(
        labelText: 'Dura (km)',
        border: OutlineInputBorder(),
      ),
      onChanged: (_) => onChanged(),
    );
  }

  Widget _quantityField() {
    return TextField(
      key: Key('part-qty-$index'),
      controller: row.quantity,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      decoration: const InputDecoration(
        labelText: 'Qtd',
        border: OutlineInputBorder(),
      ),
      onChanged: (_) => onChanged(),
    );
  }
}

/// Controllers de uma peça. Ficam fora do `State` para a folha usar os mesmos
/// e para o descarte de cada linha removida ser explícito.
class _PartRow {
  _PartRow(MaintenancePart part)
    : isFixed = part.fixedRate != null,
      name = TextEditingController(text: part.name),
      price = TextEditingController(
        text: part.price == null
            ? ''
            : CurrencyFormatterHelper.formatDoubleToMoney(part.price!),
      ),
      lifeKm = TextEditingController(text: _plain(part.lifeKm)),
      quantity = TextEditingController(text: part.quantity.toString()),
      fixedRate = TextEditingController(text: _plain(part.fixedRate));

  /// Linha de taxa direta não vira linha de preço no meio da edição: mudar de
  /// forma enquanto se digita embaralharia o que já foi preenchido.
  final bool isFixed;

  final TextEditingController name;
  final TextEditingController price;
  final TextEditingController lifeKm;
  final TextEditingController quantity;
  final TextEditingController fixedRate;

  /// Todos os campos, para a conta da folha se refazer a cada tecla.
  Listenable get listenable =>
      Listenable.merge([name, price, lifeKm, quantity, fixedRate]);

  /// Sem nome, preço, duração nem taxa. A quantidade não conta: ela nasce 1.
  bool get isEmpty {
    final part = toPart();
    return part.name.isEmpty &&
        part.price == null &&
        part.lifeKm == null &&
        part.fixedRate == null;
  }

  /// A conta escrita: "R$ 500,00 × 4 ÷ 50.000 km = R$ 0,0400/km". Quando não
  /// dá para fazê-la, diz o que falta.
  String get formula {
    final part = toPart();
    final rate = partRatePerKm(part);

    if (isFixed) {
      return rate == null ? 'Falta a taxa' : '${formatRate(rate)}/km';
    }

    final price = part.price;
    final life = part.lifeKm;
    if (price == null && life == null) return 'Faltam o preço e a duração';
    if (price == null) return 'Falta o preço';
    if (life == null) return 'Falta a duração';

    final times = part.quantity > 1 ? ' × ${part.quantity}' : '';
    final result = rate == null ? '—' : '${formatRate(rate)}/km';
    return '${CurrencyFormatterHelper.formatMoney(price)}$times ÷ '
        '${formatNumber(life)} km = $result';
  }

  MaintenancePart toPart() {
    return MaintenancePart(
      name: name.text.trim(),
      price: isFixed
          ? null
          : _positiveOrNull(
              CurrencyFormatterHelper.parseMoneyToDouble(price.text),
            ),
      lifeKm: isFixed ? null : parseKm(lifeKm.text),
      quantity: int.tryParse(quantity.text) ?? 1,
      fixedRate: isFixed ? parseRate(fixedRate.text) : null,
    );
  }

  void dispose() {
    name.dispose();
    price.dispose();
    lifeKm.dispose();
    quantity.dispose();
    fixedRate.dispose();
  }

  static double? _positiveOrNull(double value) => value > 0 ? value : null;

  static String _plain(double? value) {
    if (value == null) return '';
    // 50000.0 vira "50000", 0.03 continua "0,03".
    final text = value == value.roundToDouble()
        ? value.toStringAsFixed(0)
        : value.toString();
    return text.replaceAll('.', ',');
  }
}
