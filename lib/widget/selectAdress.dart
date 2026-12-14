import 'package:flutter/material.dart';
import 'package:iter/Utils/bairros.dart';
import 'package:iter/Utils/text.dart';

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

void showBairrosMultiSelect(
  BuildContext context,
  List<String> bairros,
  List<String> selectedBairros,
  TextEditingController searchBairroController,
  StateSetter setState,
) {
  // Copia os bairros para podermos filtrar na busca interna do modal
  List<String> filteredBairros = List.from(bairros);
  searchBairroController.clear();

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (context) {
      return StatefulBuilder(
        // Necessário para atualizar o estado interno do modal
        builder: (BuildContext context, StateSetter setModalState) {
          return Container(
            height: MediaQuery.of(context).size.height * 0.7,
            padding: const EdgeInsets.all(16.0),
            child: Column(
              children: [
                const Text(
                  'Selecione os Bairros',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                // Campo de Busca
                TextField(
                  controller: searchBairroController,
                  decoration: InputDecoration(
                    hintText: 'Buscar bairro...',
                    prefixIcon: const Icon(Icons.search),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onChanged: (value) {
                    final key = normalizeKey(value);
                    setModalState(() {
                      filteredBairros = bairros
                          .where((bairro) => bairroMatchesSearch(bairro, key))
                          .toList();
                    });
                  },
                ),
                const SizedBox(height: 10),
                // Lista de Bairros com Checkbox
                Expanded(
                  child: ListView.builder(
                    itemCount: filteredBairros.length,
                    itemBuilder: (context, index) {
                      final bairro = filteredBairros[index];
                      final isSelected = selectedBairros.contains(bairro);
                      return CheckboxListTile(
                        title: Text(bairro),
                        value: isSelected,
                        activeColor: Colors.green,
                        onChanged: (bool? checked) {
                          // Atualiza dentro do modal
                          setModalState(() {
                            if (checked == true) {
                              selectedBairros.add(bairro);
                            } else {
                              selectedBairros.remove(bairro);
                            }
                          });
                          // Atualiza a tela principal (para desenhar as tags)
                          setState(() {});
                        },
                      );
                    },
                  ),
                ),
                // Botão de fechar
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blue,
                    ),
                    child: const Text(
                      'Confirmar',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );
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
