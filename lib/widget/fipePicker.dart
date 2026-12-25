import 'package:flutter/material.dart';
import 'package:iter/Utils/text.dart';
import 'package:iter/services/fipe.dart';

/// Sheet de escolha de marca, modelo ou ano da FIPE.
///
/// Existe para o entregador **escolher** o carro em vez de digitar o nome dele.
/// A lista de modelos de uma marca grande passa de 500 itens, então busca não é
/// enfeite: é o que torna a tela usável.
///
/// No padrão da folha de bairros da Nova rota (`showBairrosMultiSelect`):
/// branca, com a alça, o título como pergunta e a busca cinza sem borda. Aqui
/// se escolhe **um**, então o toque na linha já escolhe e fecha, sem caixa de
/// marcar nem "Pronto". [current] é o que está valendo, em azul e negrito.
///
/// Devolve `null` quando o usuário fecha sem escolher.
///
/// [allowManual] é o "Não encontrou? Digite" do cadastro. A tela Tabela FIPE o
/// desliga: veículo digitado não tem código, e sem código não há preço.
Future<FipeItem?> showFipePicker(
  BuildContext context, {
  required String title,
  required String hint,
  required Future<List<FipeItem>?> Function() load,
  FipeItem? current,
  bool allowManual = true,
}) {
  return showModalBottomSheet<FipeItem>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    // Com o teclado aberto a folha sobe, e sem isto o topo dela entraria
    // debaixo da barra de status.
    useSafeArea: true,
    backgroundColor: Colors.white,
    builder: (context) => _FipePickerSheet(
      title: title,
      hint: hint,
      load: load,
      current: current,
      allowManual: allowManual,
    ),
  );
}

class _FipePickerSheet extends StatefulWidget {
  const _FipePickerSheet({
    required this.title,
    required this.hint,
    required this.load,
    required this.current,
    required this.allowManual,
  });

  final String title;
  final String hint;
  final Future<List<FipeItem>?> Function() load;
  final FipeItem? current;
  final bool allowManual;

  @override
  State<_FipePickerSheet> createState() => _FipePickerSheetState();
}

class _FipePickerSheetState extends State<_FipePickerSheet> {
  /// A busca, já por [normalizeKey]: "citroen" acha "Citroën".
  String _key = '';
  final _manual = TextEditingController();

  /// `null` enquanto carrega **e** quando falhou — [_failed] separa os dois.
  List<FipeItem>? _items;
  bool _failed = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _manual.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });

    final result = await widget.load();
    if (!mounted) return;

    setState(() {
      _loading = false;
      // `null` do serviço é "não deu para saber", não "não tem nada".
      _failed = result == null;
      _items = result;
    });
  }

  List<FipeItem> get _filtered {
    final all = _items ?? const <FipeItem>[];
    if (_key.isEmpty) return all;

    return all.where((i) => normalizeKey(i.name).contains(_key)).toList();
  }

  /// Escapa para o texto livre: a FIPE fora do ar — ou um veículo que ela não
  /// lista — não pode impedir alguém de cadastrar o próprio carro.
  void _useTyped() {
    final typed = _manual.text.trim();
    if (typed.isEmpty) return;

    Navigator.of(context).pop(FipeItem(code: '', name: typed));
  }

  @override
  Widget build(BuildContext context) {
    // Altura fixa, e não a do conteúdo: filtrar encolheria a folha a cada
    // letra. Com o teclado aberto, ela cabe no que sobra acima dele.
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                widget.title,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            if (!_failed)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: TextField(
                  key: const Key('fipe-search'),
                  decoration: _fieldDecoration(
                    widget.hint,
                    icon: const Icon(Icons.search),
                  ),
                  onChanged: (value) =>
                      setState(() => _key = normalizeKey(value)),
                ),
              ),
            Expanded(child: _body()),
            if (widget.allowManual) _manualEntry(),
          ],
        ),
      ),
    );
  }

  /// O campo cinza sem borda das folhas redesenhadas.
  InputDecoration _fieldDecoration(String hint, {Widget? icon}) =>
      InputDecoration(
        isDense: true,
        hintText: hint,
        prefixIcon: icon,
        filled: true,
        fillColor: Colors.grey.shade100,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      );

  Widget _body() {
    final blue = Colors.blue.shade700;

    if (_loading) {
      return Center(child: CircularProgressIndicator(color: blue));
    }

    if (_failed) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.cloud_off, size: 40, color: Colors.grey.shade500),
              const SizedBox(height: 12),
              const Text(
                'Não foi possível carregar a lista.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                key: const Key('fipe-retry'),
                style: OutlinedButton.styleFrom(foregroundColor: blue),
                onPressed: _load,
                icon: const Icon(Icons.refresh),
                label: const Text('Tentar de novo'),
              ),
            ],
          ),
        ),
      );
    }

    final items = _filtered;
    if (items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          'Nada encontrado.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.grey.shade600),
        ),
      );
    }

    // `builder` e não uma Column: são centenas de itens.
    return ListView.builder(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.only(
        bottom: widget.allowManual ? 0 : MediaQuery.paddingOf(context).bottom,
      ),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        // Pelo código, e não pelo nome: o ano reabre no cadastro sem o
        // combustível no rótulo.
        final isCurrent =
            item.code.isNotEmpty && item.code == widget.current?.code;
        return ListTile(
          visualDensity: VisualDensity.compact,
          contentPadding: const EdgeInsets.symmetric(horizontal: 20),
          selected: isCurrent,
          selectedColor: blue,
          title: Text(
            item.name,
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
          onTap: () => Navigator.of(context).pop(item),
        );
      },
    );
  }

  Widget _manualEntry() {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                key: const Key('fipe-manual'),
                controller: _manual,
                decoration: _fieldDecoration('Não encontrou? Digite'),
                onSubmitted: (_) => _useTyped(),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              key: const Key('fipe-manual-use'),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.blue.shade700,
                foregroundColor: Colors.white,
              ),
              onPressed: _useTyped,
              child: const Text('Usar'),
            ),
          ],
        ),
      ),
    );
  }
}
