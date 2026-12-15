import 'package:flutter/material.dart';
import 'package:iter/Utils/bairros.dart';
import 'package:iter/Utils/text.dart';
import 'package:iter/widget/formParts.dart';

/// A regra das duas buscas de bairro — a de vários, do formulário da rota e
/// da revisão do leitor, e a de um só, do leitor: sem acento, sem caixa e sem
/// espaço, então "jose walter" acha "José Walter" e "maracanau" acha
/// "Maracanaú". [key] já passou por [normalizeKey]; vazia mostra tudo.
///
/// Uma função para as duas porque a de vários comparava letra por letra,
/// enquanto a de um só já ignorava acento — escrita duas vezes, uma ficou para
/// trás.
bool bairroMatchesSearch(String bairro, String key) =>
    key.isEmpty || normalizeKey(bairro).contains(key);

/// A folha de vários bairros: a do formulário da rota e a da revisão do
/// leitor.
///
/// No padrão das folhas dos formulários redesenhados (a do status da rota, a
/// do item da manutenção): branca, com a alça, o título como pergunta e o azul
/// do formulário — nunca o roxo do tema nem o verde de antes.
///
/// A marcação vale **na hora**: [selectedBairros] é alterada no lugar e
/// [setState], o da tela que chamou, redesenha a linha atrás. Por isso o botão
/// é "Pronto", que só fecha, como na folha da peça do veículo — "Confirmar"
/// prometia uma confirmação que não existe, e arrastar para baixo já fechava
/// com tudo marcado.
void showBairrosMultiSelect(
  BuildContext context,
  List<String> bairros,
  List<String> selectedBairros,
  TextEditingController searchBairroController,
  StateSetter setState,
) {
  searchBairroController.clear();

  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    // Com o teclado aberto a folha sobe, e sem isto o topo dela entraria
    // debaixo da barra de status.
    useSafeArea: true,
    backgroundColor: Colors.white,
    builder: (_) => _BairrosSheet(
      bairros: bairros,
      selected: selectedBairros,
      search: searchBairroController,
      onChanged: () => setState(() {}),
    ),
  );
}

class _BairrosSheet extends StatefulWidget {
  const _BairrosSheet({
    required this.bairros,
    required this.selected,
    required this.search,
    required this.onChanged,
  });

  final List<String> bairros;
  final List<String> selected;
  final TextEditingController search;
  final VoidCallback onChanged;

  @override
  State<_BairrosSheet> createState() => _BairrosSheetState();
}

class _BairrosSheetState extends State<_BairrosSheet> {
  /// A busca, já por [normalizeKey]: "jose walter" acha "José Walter".
  String _key = '';

  void _toggle(String bairro, bool checked) {
    setState(() {
      if (checked) {
        widget.selected.add(bairro);
      } else {
        widget.selected.remove(bairro);
      }
    });
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final blue = Colors.blue.shade700;
    final count = widget.selected.length;
    final names = [
      for (final bairro in widget.bairros)
        if (bairroMatchesSearch(bairro, _key)) bairro,
    ];

    // Altura fixa, e não a do conteúdo: filtrar encolheria a folha a cada
    // letra, e a busca pularia debaixo do dedo. Com o teclado aberto, ela
    // cabe no que sobra acima dele.
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                'Por onde passa a rota?',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 2, 20, 0),
              // Quantos, e não quais: a lista tem mais de duzentos nomes, e um
              // marcado fora da busca some da tela sem deixar de valer.
              child: Text(
                switch (count) {
                  0 => 'Nenhum escolhido',
                  1 => '1 escolhido',
                  _ => '$count escolhidos',
                },
                key: const ValueKey('bairros-escolhidos'),
                style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: TextField(
                key: const ValueKey('busca-bairros'),
                controller: widget.search,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: 'Buscar bairro',
                  prefixIcon: const Icon(Icons.search),
                  filled: true,
                  fillColor: Colors.grey.shade100,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
                onChanged: (value) =>
                    setState(() => _key = normalizeKey(value)),
              ),
            ),
            Expanded(
              child: names.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'Nenhum bairro da lista com esse nome.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.grey.shade600),
                      ),
                    )
                  : ListView.builder(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      itemCount: names.length,
                      itemBuilder: (context, index) {
                        final bairro = names[index];
                        final checked = widget.selected.contains(bairro);
                        return CheckboxListTile(
                          visualDensity: VisualDensity.compact,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 20,
                          ),
                          title: Text(
                            bairro,
                            style: TextStyle(
                              fontSize: 15.5,
                              // Marcado salta na lista, como na folha dos
                              // insucessos.
                              fontWeight: checked
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                            ),
                          ),
                          value: checked,
                          activeColor: blue,
                          side: BorderSide(
                            color: Colors.grey.shade400,
                            width: 1.5,
                          ),
                          checkboxShape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(5),
                          ),
                          onChanged: (value) => _toggle(bairro, value == true),
                        );
                      },
                    ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: FormPrimaryButton(
                  key: const ValueKey('bairros-pronto'),
                  label: 'PRONTO',
                  onPressed: () => Navigator.pop(context),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Escolha única de um bairro da lista — o irmão de [showBairrosMultiSelect]
/// para corrigir o bairro de um pacote no leitor.
///
/// Um **diálogo**, nunca uma folha: quem chama é a lista do leitor, que já é
/// uma folha, e uma folha sobre outra deixa o entregador sem saber qual
/// fechar.
///
/// [city] é a cidade do CEP do pacote. Os bairros dela vêm primeiro, porque é
/// ali que o certo quase sempre está; os das outras cidades vêm embaixo, e
/// não somem, porque o CEP pode ter vindo com o dígito da cidade errado.
/// [current] aparece marcado.
///
/// Devolve o nome escolhido exatamente como está em `bairrosDaRegiao` — é o
/// texto que a rota grava e os gráficos agrupam —, ou `null` se ele desistiu.
Future<String?> showBairroPicker(
  BuildContext context, {
  String? current,
  RegionCity? city,
}) => showDialog<String>(
  context: context,
  builder: (_) => _BairroPicker(current: current, city: city),
);

/// Um grupo do seletor: o nome da cidade (ou nenhum) e os bairros dele.
typedef _BairroSection = ({String? title, List<String> bairros});

/// Os grupos do seletor, cada um na ordem de `bairrosDaRegiao`.
List<_BairroSection> _sectionsFor(RegionCity? city) {
  if (city == null) return [(title: null, bairros: bairrosDaRegiao)];

  final own = city.bairros.toSet();
  return [
    (title: city.label, bairros: [...bairrosDaRegiao.where(own.contains)]),
    (
      title: 'Outras cidades',
      bairros: [...bairrosDaRegiao.where((b) => !own.contains(b))],
    ),
  ];
}

class _BairroPicker extends StatefulWidget {
  const _BairroPicker({this.current, this.city});

  final String? current;
  final RegionCity? city;

  @override
  State<_BairroPicker> createState() => _BairroPickerState();
}

class _BairroPickerState extends State<_BairroPicker> {
  late final _sections = _sectionsFor(widget.city);

  /// A busca, sem acento e sem caixa: "jose walter" acha "José Walter".
  String _key = '';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final current = widget.current;

    // Cabeçalhos e bairros numa lista só: `null` em `bairro` é cabeçalho.
    final rows = <({String? header, String? bairro})>[];
    for (final section in _sections) {
      final names = [
        for (final bairro in section.bairros)
          if (bairroMatchesSearch(bairro, _key)) bairro,
      ];
      if (names.isEmpty) continue;
      if (section.title case final title?) {
        rows.add((header: title, bairro: null));
      }
      rows.addAll([for (final name in names) (header: null, bairro: name)]);
    }

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420, maxHeight: 560),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
              child: Text(
                current == null ? 'Escolher bairro' : 'Trocar bairro',
                style: theme.textTheme.titleLarge,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                key: const ValueKey('busca-bairro'),
                decoration: const InputDecoration(
                  isDense: true,
                  hintText: 'Buscar bairro',
                  prefixIcon: Icon(Icons.search),
                  border: OutlineInputBorder(),
                ),
                onChanged: (value) =>
                    setState(() => _key = normalizeKey(value)),
              ),
            ),
            const SizedBox(height: 8),
            Flexible(
              child: rows.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Nenhum bairro da lista com esse nome.',
                        textAlign: TextAlign.center,
                      ),
                    )
                  : ListView.builder(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      itemCount: rows.length,
                      itemBuilder: (context, index) {
                        final row = rows[index];
                        final bairro = row.bairro;
                        if (bairro == null) {
                          return Padding(
                            padding: const EdgeInsets.fromLTRB(24, 12, 24, 4),
                            child: Text(
                              row.header!,
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: theme.colorScheme.primary,
                              ),
                            ),
                          );
                        }
                        final isCurrent = bairro == current;
                        return ListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 24,
                          ),
                          title: Text(bairro),
                          selected: isCurrent,
                          trailing: isCurrent ? const Icon(Icons.check) : null,
                          onTap: () => Navigator.of(context).pop(bairro),
                        );
                      },
                    ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancelar'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
