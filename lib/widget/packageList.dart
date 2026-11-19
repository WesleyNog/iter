import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:iter/Utils/cepTable.dart';
import 'package:iter/Utils/packageLabel.dart';
import 'package:iter/Utils/packageSession.dart';
import 'package:iter/Utils/packageStyle.dart';
import 'package:iter/widget/packageCounterBar.dart';
import 'package:iter/widget/segmentedSelector.dart';
import 'package:iter/widget/selectAdress.dart';

/// Qual recorte da carga a lista mostra.
///
/// Existe por causa do A: numa carga de 100 pacotes, achar as cinco agências
/// para tirar a que está fechada não pode exigir rolar a lista inteira. Tocar
/// no chip do A na barra abre a lista já filtrada.
///
/// [aConferir] junta o que a leitura não resolveu sozinha — sem bairro,
/// conflito, pelo CEP sem confirmação, cidade que não bate e "?"
/// ([PackageEntry.needsCheck]): é a lista do que o entregador corrige com o
/// pacote na mão.
enum PackageListFilter {
  todos,
  aConferir,
  agencia,
  comercial,
  residencial,
  semLetra,
}

/// A regra de cada filtro, num lugar só: a linha que aparece e o número do
/// chip saem daqui, e por isso nunca discordam.
bool _passes(PackageListFilter filter, PackageEntry entry) {
  switch (filter) {
    case PackageListFilter.todos:
      return true;
    case PackageListFilter.aConferir:
      return entry.needsCheck;
    case PackageListFilter.agencia:
      return entry.type == PackageType.agencia;
    case PackageListFilter.comercial:
      return entry.type == PackageType.comercial;
    case PackageListFilter.residencial:
      return entry.type == PackageType.residencial;
    case PackageListFilter.semLetra:
      return entry.type == null;
  }
}

String _filterLabel(PackageListFilter filter) {
  switch (filter) {
    case PackageListFilter.todos:
      return 'Todos';
    case PackageListFilter.aConferir:
      return 'A conferir';
    case PackageListFilter.agencia:
      return 'A';
    case PackageListFilter.comercial:
      return 'C';
    case PackageListFilter.residencial:
      return 'R';
    case PackageListFilter.semLetra:
      return '?';
  }
}

/// Os pacotes lidos nesta sessão: tocar numa linha a abre para corrigir a
/// letra e o bairro; deslizar tira da carga.
///
/// Recebe a **mesma** [PackageSession] da tela da câmera e só pede a mudança
/// — [onRemove], [onRestore], [onSetType], [onSetBairro]. Quem muda a sessão é
/// a tela, que também redesenha a barra. A lista se redesenha sozinha depois
/// de pedir, porque ela vive numa folha por cima, fora da árvore da tela.
///
/// Tirar da carga tem "Desfazer", numa barra **dentro** da folha: um
/// `SnackBar` sairia no `Scaffold` da tela, por baixo dela. A lista guarda o
/// pacote antes de pedir a remoção, porque depois a sessão já não o tem, e o
/// devolve por [onRestore] — com a letra e o bairro corrigidos, no mesmo
/// lugar.
class PackageList extends StatefulWidget {
  const PackageList({
    super.key,
    required this.session,
    required this.onRemove,
    required this.onSetType,
    required this.onSetBairro,
    required this.onRestore,
    this.initialFilter = PackageListFilter.todos,
  });

  final PackageSession session;
  final void Function(String shipmentId) onRemove;
  final void Function(String shipmentId, PackageType type) onSetType;

  /// Só com um nome de `bairrosDaRegiao` — o seletor só oferece esses.
  final void Function(String shipmentId, String bairro) onSetBairro;

  /// O "Desfazer" de [onRemove], com o pacote como ele estava.
  final void Function(PackageEntry entry) onRestore;

  final PackageListFilter initialFilter;

  @override
  State<PackageList> createState() => _PackageListState();
}

class _PackageListState extends State<PackageList> {
  late PackageListFilter _filter = widget.initialFilter;

  final _search = TextEditingController();

  /// Os dígitos da busca. A linha passa se o número do envio os **contém**,
  /// não se termina com eles: com `endsWith`, a linha sumiria enquanto se
  /// digitam os últimos dígitos, e voltaria só no último.
  String _query = '';

  /// A linha aberta para corrigir. Uma por vez: duas abertas empurrariam a
  /// do dedo para fora da tela.
  String? _open;

  /// Corrigidos desde que este filtro foi escolhido. Ficam na lista mesmo
  /// que não passem mais nele — esmaecidos e com "conferido" —, até trocar
  /// o filtro ou fechar a folha. Sumir debaixo do dedo tiraria a chance de
  /// desfazer um toque errado tocando de novo, como nos favoritos.
  final _corrected = <String>{};

  /// Os candidatos que a linha mostrava quando o conflito foi corrigido, pelo
  /// tempo em que ela está em [_corrected]. A escolha tira o conflito da
  /// sessão — os candidatos somem com ele ([PackageSession.setBairro]) —, e
  /// sem estes a linha trocaria os dois botões por "Trocar bairro…" debaixo
  /// do dedo: um toque errado no Papicu só se desfaria procurando o Meireles
  /// no seletor. Quem lembra é a lista; a sessão guarda só a escolha.
  final _conflicts = <String, List<ConflictCandidate>>{};

  /// O último pacote tirado da carga, para o "Desfazer".
  PackageEntry? _undo;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _select(PackageListFilter filter) {
    if (filter == _filter) return;
    setState(() {
      _filter = filter;
      _corrected.clear();
      _conflicts.clear();
    });
  }

  void _setType(String id, PackageType type) {
    widget.onSetType(id, type);
    setState(() => _corrected.add(id));
  }

  void _setBairro(String id, String bairro) {
    // Antes de pedir: depois de `onSetBairro`, o conflito já não existe. Na
    // segunda escolha ele já não existia, e ficam os da primeira.
    final shown = widget.session[id]?.conflictCandidates ?? const [];
    widget.onSetBairro(id, bairro);
    setState(() {
      _corrected.add(id);
      if (shown.isNotEmpty) _conflicts[id] = shown;
    });
  }

  /// O seletor oferece primeiro os bairros da cidade do CEP do pacote: é
  /// onde o bairro certo quase sempre está.
  Future<void> _pickBairro(PackageEntry entry) async {
    final chosen = await showBairroPicker(
      context,
      current: entry.bairro,
      city: cityOfCep(entry.cep),
    );
    if (chosen == null || !mounted) return;
    _setBairro(entry.shipmentId, chosen);
  }

  void _remove(String id) {
    // Antes de pedir: depois de `onRemove`, a sessão já não o tem.
    final entry = widget.session[id];
    widget.onRemove(id);
    setState(() {
      _undo = entry;
      if (_open == id) _open = null;
    });
  }

  void _restore() {
    final entry = _undo;
    if (entry == null) return;
    widget.onRestore(entry);
    setState(() => _undo = null);
  }

  @override
  Widget build(BuildContext context) {
    final all = widget.session.entries;
    final counts = {
      for (final filter in PackageListFilter.values)
        filter: all.where((entry) => _passes(filter, entry)).length,
    };
    final rows = [
      for (final entry in all)
        if ((_passes(_filter, entry) ||
                _corrected.contains(entry.shipmentId)) &&
            entry.shipmentId.contains(_query))
          entry,
    ];
    final undo = _undo;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text(
            _countLabel(widget.session.total),
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            'Toque num pacote para corrigir a letra e o bairro. Deslize para '
            'tirar da carga.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: TextField(
            key: const ValueKey('busca-pacote'),
            controller: _search,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              isDense: true,
              hintText: 'Dígitos do envio',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Limpar a busca',
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _search.clear();
                        setState(() => _query = '');
                      },
                    ),
              border: const OutlineInputBorder(),
            ),
            onChanged: (value) => setState(() => _query = value),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Row(
            children: [
              for (final filter in PackageListFilter.values)
                // O chip de zero some: um "C 0" fixo ensinaria a ignorar o
                // chip no dia em que ele importasse. O selecionado fica,
                // para a tela dizer qual recorte está vazio.
                if (counts[filter]! > 0 || filter == _filter)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      key: ValueKey('filtro-${filter.name}'),
                      label: Text('${_filterLabel(filter)} ${counts[filter]}'),
                      selected: _filter == filter,
                      onSelected: (_) => _select(filter),
                    ),
                  ),
            ],
          ),
        ),
        Expanded(
          child: rows.isEmpty
              ? Center(child: Text(_emptyLabel()))
              : ListView.builder(
                  // O teclado numérico do iPhone não tem tecla para fechar:
                  // rolar a lista o fecha.
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  itemCount: rows.length,
                  itemBuilder: (context, index) => _row(rows[index]),
                ),
        ),
        if (undo != null) _undoBar(undo),
      ],
    );
  }

  String _emptyLabel() {
    if (_query.isNotEmpty) return 'Nenhum pacote com "$_query" no número.';
    switch (_filter) {
      case PackageListFilter.todos:
        return 'Nenhum pacote lido ainda.';
      case PackageListFilter.aConferir:
        return 'Nada a conferir.';
      case PackageListFilter.agencia:
      case PackageListFilter.comercial:
      case PackageListFilter.residencial:
      case PackageListFilter.semLetra:
        return 'Nenhum pacote ${_filterLabel(_filter)} lido.';
    }
  }

  Widget _row(PackageEntry entry) {
    final id = entry.shipmentId;
    final open = _open == id;
    // Corrigido aqui e fora do filtro agora: fica até trocar o filtro.
    final settled = _corrected.contains(id) && !_passes(_filter, entry);
    final line = bairroSourceLine(entry);

    final Widget? subtitle;
    if (settled) {
      subtitle = const Row(
        children: [
          Icon(Icons.check, size: 16, color: ReaderTone.ok),
          SizedBox(width: 4),
          Text('conferido'),
        ],
      );
    } else if (open || !_quiet(entry)) {
      // De onde veio o bairro. Fechada, a linha só diz quando não é o
      // simples "lido na etiqueta" — em 87 pacotes, repetir isso em cada
      // linha só esconderia as que pedem atenção.
      subtitle = Text(
        line.text,
        style: line.warn ? const TextStyle(color: ReaderTone.alerta) : null,
      );
    } else {
      subtitle = null;
    }

    return Dismissible(
      key: ValueKey('pacote-$id'),
      direction: DismissDirection.endToStart,
      background: const ColoredBox(
        color: ReaderTone.remove,
        child: Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: EdgeInsets.only(right: 24),
            child: Icon(
              Icons.remove_circle_outline,
              color: ReaderTone.onFilled,
            ),
          ),
        ),
      ),
      onDismissed: (_) => _remove(id),
      // O `Opacity` fica sempre na árvore, mesmo em 1: entrar e sair dele
      // remontaria a linha aberta no meio da correção.
      child: Opacity(
        opacity: settled ? 0.5 : 1,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              onTap: () => setState(() => _open = open ? null : id),
              leading: PackageTypeBadge(type: entry.type),
              title: Text(_titleOf(entry)),
              subtitle: subtitle,
              // Os últimos dígitos do envio, impressos embaixo do código de
              // barras: é como achar na mão o pacote que a linha descreve.
              trailing: Text(
                shipmentTail(id),
                style: const TextStyle(
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
            if (open) _editor(entry),
          ],
        ),
      ),
    );
  }

  /// A linha aberta: a letra e o bairro.
  Widget _editor(PackageEntry entry) {
    final id = entry.shipmentId;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Tom claro: a folha é branca. Sem letra, nenhum segmento aceso —
          // o "?" não é uma quarta opção, é a falta de uma.
          SegmentedSelector<PackageType?>(
            keyPrefix: 'letra-$id',
            segments: [
              for (final type in PackageType.values)
                SegmentOption(
                  value: type,
                  label:
                      '${packageTypeLetter(type)} · ${packageTypeLabel(type)}',
                  keySuffix: packageTypeLetter(type),
                ),
            ],
            selected: entry.type,
            onChanged: (type) {
              if (type != null) _setType(id, type);
            },
          ),
          const SizedBox(height: 8),
          ..._bairroActions(entry),
        ],
      ),
    );
  }

  /// O que se pode fazer com o bairro, conforme a decisão.
  ///
  /// Num conflito, os dois candidatos com o mesmo botão e a mesma largura:
  /// nenhum é o padrão, porque o conflito nunca é resolvido sozinho — nem
  /// pelo desenho de um botão mais forte que o outro. Depois da escolha, os
  /// mesmos dois continuam enquanto a linha está "conferido" ([_conflicts]):
  /// tocar no outro troca a escolha.
  List<Widget> _bairroActions(PackageEntry entry) {
    final id = entry.shipmentId;
    final bairro = entry.bairro;
    final candidates = entry.bairroSource == BairroSource.conflict
        ? entry.conflictCandidates
        : _conflicts[id];

    if (candidates != null) {
      return [
        for (final (i, candidate) in candidates.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: OutlinedButton(
              key: ValueKey('candidato-$id-$i'),
              onPressed: () => _setBairro(id, candidate.bairro),
              child: Text(
                '${candidate.bairro} · '
                '${candidateOriginLabel(candidate.origin)}',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        _pickButton(entry, 'Outro bairro…'),
      ];
    }

    if (entry.bairroSource == BairroSource.cepOnly && bairro != null) {
      return [
        FilledButton(
          key: ValueKey('confirmar-$id'),
          onPressed: () => _setBairro(id, bairro),
          child: Text('Confirmar $bairro', textAlign: TextAlign.center),
        ),
        // O CEP pode ter vindo com um dígito errado: confirmar não pode ser
        // a única saída.
        _pickButton(entry, 'Trocar bairro…'),
      ];
    }

    // Sem bairro, ou com um nome de outra cidade: o que foi lido já está na
    // linha de cima ('lido "X"'), para conferir na etiqueta.
    if (bairro == null) return [_pickButton(entry, 'Escolher bairro…')];

    return [_pickButton(entry, 'Trocar bairro…')];
  }

  Widget _pickButton(PackageEntry entry, String label) => TextButton.icon(
    key: ValueKey('escolher-bairro-${entry.shipmentId}'),
    onPressed: () => _pickBairro(entry),
    icon: const Icon(Icons.edit_location_alt_outlined),
    label: Text(label),
  );

  /// A barra do "Desfazer", inteira um botão.
  Widget _undoBar(PackageEntry entry) {
    final radius = BorderRadius.circular(12);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
        child: Material(
          key: const ValueKey('desfazer'),
          color: ReaderTone.neutral,
          borderRadius: radius,
          child: Semantics(
            button: true,
            child: InkWell(
              onTap: _restore,
              borderRadius: radius,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Pacote ${shipmentTail(entry.shipmentId)} '
                          'tirado da carga',
                          style: const TextStyle(color: ReaderTone.onFilled),
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Text(
                        'Desfazer',
                        style: TextStyle(
                          color: ReaderTone.onFilled,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Lido na etiqueta, sozinho ou com o CEP concordando: a linha fechada não
/// precisa dizer de onde veio.
bool _quiet(PackageEntry entry) =>
    entry.bairroSource == BairroSource.label ||
    entry.bairroSource == BairroSource.both;

/// O bairro do título: o decidido, os dois de um conflito como pergunta, ou
/// "Sem bairro" — a mesma pergunta do cartão do topo.
String _titleOf(PackageEntry entry) {
  final candidates = entry.candidates;
  if (candidates.isNotEmpty) return '${candidates.join(' ou ')}?';
  return entry.bairro ?? 'Sem bairro';
}

String _countLabel(int total) =>
    total == 1 ? '1 pacote lido' : '$total pacotes lidos';
