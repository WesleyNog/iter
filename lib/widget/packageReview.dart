import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:iter/Utils/bairros.dart';
import 'package:iter/Utils/cepTable.dart';
import 'package:iter/Utils/packageLabel.dart';
import 'package:iter/Utils/packageSession.dart';
import 'package:iter/Utils/packageStyle.dart';
import 'package:iter/widget/packageList.dart';
import 'package:iter/widget/selectAdress.dart';

/// O que o entregador mudou na revisão — e só isso —, para sobreviver à ida
/// até a lista.
///
/// Corrigir um pacote em "A conferir" fecha a revisão: uma folha sobre a
/// outra deixaria o entregador sem saber qual fechar, e a revisão aberta por
/// baixo mostraria o total de antes da correção. A revisão nova parte da
/// sessão, que a lista acabou de mudar, e aplica por cima o que ele já tinha
/// feito aqui. Sem isso, um bairro tirado em Editar voltaria em silêncio para
/// `adress`.
///
/// Guarda a diferença, não a revisão inteira: a sessão é a fonte, e o que a
/// lista mudou nela tem de aparecer.
class ReviewDraft {
  const ReviewDraft({
    this.removed = const {},
    this.added = const [],
    this.packages,
    this.stops,
    required this.sessionTotal,
    required this.sessionStops,
  });

  /// Bairros que a sessão mediu e ele tirou em Editar.
  final Set<String> removed;

  /// Bairros que ele pôs em Editar e a sessão não mediu, na ordem em que pôs.
  final List<String> added;

  /// O número digitado em Pacotes, ou `null` se o campo estava com o da
  /// sessão.
  final int? packages;

  /// O número digitado em Paradas, ou `null` se o campo estava com o da
  /// sessão.
  final int? stops;

  /// O total e as paradas da sessão quando o rascunho foi feito. É o que diz
  /// se o número digitado ainda vale: ele foi digitado contra estes.
  final int sessionTotal;
  final int sessionStops;

  /// Os bairros da revisão nova: os que a sessão mede agora, sem os que ele
  /// tirou, e os que ele pôs, no fim — a ordem que o seletor deixou.
  ///
  /// Um bairro tirado continua tirado enquanto a sessão o tiver; se a lista
  /// tirou o último pacote dele, não há mais o que tirar, e o próximo
  /// rascunho já não o lembra.
  List<String> bairrosOver(List<String> measured) => [
    for (final bairro in measured)
      if (!removed.contains(bairro)) bairro,
    for (final bairro in added)
      if (!measured.contains(bairro)) bairro,
  ];
}

/// O número com que um campo reabre, e o que ele era quando não pôde voltar.
///
/// O digitado volta se a sessão não mudou desde o rascunho. Se mudou — a
/// lista tirou um pacote —, ele foi digitado contra outra carga, e o campo
/// mostra o da sessão; [was] diz o que ele tinha digitado, para ele decidir,
/// em vez de o número sumir sem aviso.
({int value, int? was}) _reopened({
  required int now,
  required int? typed,
  required int? before,
}) {
  if (typed == null) return (value: now, was: null);
  if (before == now) return (value: typed, was: null);
  return (value: now, was: typed);
}

/// A conferência antes de gravar: R, C e A no topo, o que a leitura não
/// resolveu sozinha logo abaixo, pacotes e paradas editáveis, e os bairros
/// pelo mesmo seletor do formulário.
///
/// Os números saem da sessão, mas quem assina é o entregador. A câmera conta o
/// que viu; ele sabe que tirou duas caixas da agência fechada sem ler de novo.
///
/// O que a leitura não resolveu aparece aqui, por razão e com a contagem, em
/// vez de sumir: "40 pacotes sem bairro" é o único sinal de que a etiqueta
/// mudou de leiaute — o parser degrada sem erro nenhum. Salvar com conflito
/// pendente é permitido: o pacote só fica sem bairro, que é o "nunca
/// resolvido sozinho".
///
/// Tocar numa razão pede a lista já filtrada por [onOpenList], com o
/// [ReviewDraft] do que ele mudou aqui; quem monta a revisão de novo, com
/// [initialDraft], é a tela. Sem [onOpenList], as linhas só informam.
class PackageReview extends StatefulWidget {
  const PackageReview({
    super.key,
    required this.session,
    required this.previousBairros,
    required this.onSave,
    required this.onBack,
    this.onOpenList,
    this.initialDraft,
  });

  final PackageSession session;

  /// Os bairros que a rota tinha antes, para dizer o que a leitura substitui.
  final List<String> previousBairros;

  final ValueChanged<PackageLoad> onSave;
  final VoidCallback onBack;

  /// Abrir a lista em [PackageListFilter.aConferir] para corrigir, levando o
  /// que foi mudado aqui. `null` deixa as linhas de "A conferir" sem toque.
  final void Function(PackageListFilter filter, ReviewDraft draft)? onOpenList;

  /// O que o entregador tinha mudado na revisão anterior a esta.
  final ReviewDraft? initialDraft;

  @override
  State<PackageReview> createState() => _PackageReviewState();
}

class _PackageReviewState extends State<PackageReview> {
  /// O total e as paradas da sessão quando a revisão abriu — aquilo contra o
  /// que um número digitado aqui foi digitado.
  late final int _sessionTotal = widget.session.total;
  late final int _sessionStops = widget.session.stops;

  late final _packagesAt = _reopened(
    now: _sessionTotal,
    typed: widget.initialDraft?.packages,
    before: widget.initialDraft?.sessionTotal,
  );
  late final _stopsAt = _reopened(
    now: _sessionStops,
    typed: widget.initialDraft?.stops,
    before: widget.initialDraft?.sessionStops,
  );

  late final _packages = TextEditingController(
    text: _packagesAt.value.toString(),
  );
  late final _stops = TextEditingController(text: _stopsAt.value.toString());
  final _search = TextEditingController();

  /// Começa na ordem da sessão (mais pacotes primeiro), com o rascunho por
  /// cima; o seletor acrescenta no fim e tira no lugar, e é essa ordem que
  /// vai para `adress`.
  late final List<String> _bairros =
      widget.initialDraft?.bairrosOver(widget.session.bairros) ??
      [...widget.session.bairros];

  @override
  void dispose() {
    _packages.dispose();
    _stops.dispose();
    _search.dispose();
    super.dispose();
  }

  int? get _packageCount => int.tryParse(_packages.text);
  int? get _stopCount => int.tryParse(_stops.text);

  /// O que impede salvar, ou `null`. Parada é um endereço com ao menos um
  /// pacote: mais paradas que pacotes é digitação errada, não carga.
  String? get _problem {
    final packages = _packageCount;
    final stops = _stopCount;
    if (packages == null || packages <= 0) return 'Informe quantos pacotes.';
    if (stops == null || stops <= 0) return 'Informe quantas paradas.';
    if (stops > packages) return 'Mais paradas que pacotes.';
    return null;
  }

  /// O que ele mudou aqui, contra a sessão de agora.
  ReviewDraft get _draft {
    final measured = widget.session.bairros;
    final packages = _packageCount;
    final stops = _stopCount;
    return ReviewDraft(
      removed: {
        for (final bairro in measured)
          if (!_bairros.contains(bairro)) bairro,
      },
      added: [
        for (final bairro in _bairros)
          if (!measured.contains(bairro)) bairro,
      ],
      packages: packages == _sessionTotal ? null : packages,
      stops: stops == _sessionStops ? null : stops,
      sessionTotal: _sessionTotal,
      sessionStops: _sessionStops,
    );
  }

  void _save() {
    if (_problem != null) return;
    widget.onSave(
      loadOf(
        widget.session,
        packages: _packageCount!,
        stops: _stopCount!,
        bairros: _bairros,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final theme = Theme.of(context);
    final measured = session.pacotesPorBairro;
    final replaced = widget.previousBairros
        .where((bairro) => !_bairros.contains(bairro))
        .toList();
    final problem = _problem;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Conferir a carga', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          _typeTotals(session),
          if (session.toCheck > 0) ...[
            const SizedBox(height: 12),
            _toCheck(session, theme),
          ],
          const SizedBox(height: 16),
          // Lado a lado e com a largura dividida: dois números curtos não
          // precisam de uma linha cada.
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _number(
                  'Pacotes',
                  _packages,
                  'campo-pacotes',
                  was: _packagesAt.was,
                  current: _packageCount,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _number(
                  'Paradas',
                  _stops,
                  'campo-paradas',
                  was: _stopsAt.was,
                  current: _stopCount,
                ),
              ),
            ],
          ),
          if (problem != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                problem,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: Text('Bairros', style: theme.textTheme.titleMedium),
              ),
              TextButton.icon(
                key: const ValueKey('editar-bairros'),
                onPressed: () => showBairrosMultiSelect(
                  context,
                  bairrosDaRegiao,
                  _bairros,
                  _search,
                  setState,
                ),
                icon: const Icon(Icons.edit_location_alt_outlined),
                label: const Text('Editar'),
              ),
            ],
          ),
          if (_bairros.isEmpty)
            const Text('Nenhum bairro reconhecido.')
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final bairro in _bairros)
                  Chip(
                    label: Text(
                      measured[bairro] == null
                          ? bairro
                          : '$bairro · ${measured[bairro]}',
                    ),
                  ),
              ],
            ),
          if (replaced.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Substitui o que estava marcado no agendamento: '
                '${replaced.join(', ')}.',
                key: const ValueKey('substitui'),
                style: theme.textTheme.bodySmall,
              ),
            ),
          // O crédito que a ODbL pede onde o dado aparece, como o do
          // OpenStreetMap no mapa: uma linha à vista, nunca atrás de um botão
          // nem numa página de licenças que o app não mostra. Só quando a
          // tabela deu bairro a algum pacote desta carga. A frase é a do
          // cabeçalho do asset ([cepAbertoNotice]), para os dois nunca
          // dizerem coisas diferentes. O site é onde está a cópia da tabela,
          // a oferta que a ODbL pede.
          if (session.usedCepTable)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Bairros pelo CEP: '
                '${cepAbertoNotice[0].toLowerCase()}'
                '${cepAbertoNotice.substring(1)} '
                'A tabela está em $iterSite.',
                key: const ValueKey('atribuicao-cep'),
                style: theme.textTheme.bodySmall,
              ),
            ),
          const SizedBox(height: 24),
          FilledButton(
            key: const ValueKey('salvar-carga'),
            onPressed: problem == null ? _save : null,
            child: const Text('Salvar e iniciar a rota'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            key: const ValueKey('voltar-a-ler'),
            onPressed: widget.onBack,
            child: const Text('Voltar a ler'),
          ),
        ],
      ),
    );
  }

  /// [was] é o número que ele tinha digitado e não pôde voltar, porque a
  /// sessão mudou — some quando o campo volta a ele.
  Widget _number(
    String label,
    TextEditingController controller,
    String key, {
    required int? was,
    required int? current,
  }) {
    return TextField(
      key: ValueKey(key),
      controller: controller,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        labelText: label,
        helperText: was == null || was == current ? null : 'era $was',
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  /// R, C e A, os três números que ele digita no app do Mercado Livre: a
  /// mesma largura e o mesmo tamanho, e só a cor da ênfase muda entre eles.
  /// O "?" não tem número aqui — está em "A conferir", como "sem letra".
  Widget _typeTotals(PackageSession session) => Row(
    children: [
      for (final (i, type) in PackageType.values.indexed) ...[
        if (i > 0) const SizedBox(width: 8),
        Expanded(
          child: _TypeTotal(type: type, count: session.count(type)),
        ),
      ],
    ],
  );

  /// O que a leitura não resolveu sozinha, uma linha por razão que tem
  /// pacote. Um pacote com duas razões aparece nas duas, e o título conta
  /// cada um uma vez ([PackageSession.toCheck]), como o painel da câmera.
  Widget _toCheck(PackageSession session, ThemeData theme) {
    return Material(
      key: const ValueKey('a-conferir'),
      // O véu âmbar do "pede atenção"; o `Material` é para o toque de cada
      // linha ter onde desenhar.
      color: ReaderTone.toCheckVeil,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    color: ReaderTone.alerta,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'A conferir ${session.toCheck}',
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                ],
              ),
            ),
            for (final reason in CheckReason.values)
              if (session.countReason(reason) > 0)
                _group(session, reason, theme),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
              child: Text(
                'Eles contam no total. Se o bairro deles faltar em Bairros, '
                'ponha em Editar.',
                style: theme.textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Uma razão: quantos pacotes, e, no "sem bairro", o que foi lido e não
  /// casou — quando o leiaute da etiqueta mudar, é esta linha que avisa.
  Widget _group(PackageSession session, CheckReason reason, ThemeData theme) {
    final open = widget.onOpenList;
    final details = reason == CheckReason.semBairro
        ? _unmatchedLines(session)
        : const <String>[];

    return InkWell(
      key: ValueKey('grupo-${reason.name}'),
      onTap: open == null
          ? null
          : () => open(PackageListFilter.aConferir, _draft),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(checkReasonLabel(reason, session.countReason(reason))),
                  for (final line in details)
                    Text(line, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
            if (open != null) const Icon(Icons.chevron_right, size: 20),
          ],
        ),
      ),
    );
  }

  /// '2 em "Água Fria", que não está na lista' para cada nome lido fora da
  /// lista, e quantos não tinham endereço legível.
  List<String> _unmatchedLines(PackageSession session) {
    final unmatched = session.unmatchedBairros;
    final unread =
        session.countReason(CheckReason.semBairro) -
        unmatched.values.fold<int>(0, (total, n) => total + n);
    return [
      for (final entry in unmatched.entries)
        '${entry.value} em "${entry.key}", que não está na lista',
      if (unread > 0)
        unread == 1 ? '1 sem endereço legível' : '$unread sem endereço legível',
    ];
  }
}

/// Um dos três números do topo: a letra e quantos.
///
/// As cores são as de [chipColors], as do painel da câmera: o A cheio, o C
/// com véu, o R sem cor. É a hierarquia que o entregador acabou de ver no
/// painel. As cores do vidro claro foram medidas contra o branco
/// ([ReaderTone]), e a folha da revisão é branca.
class _TypeTotal extends StatelessWidget {
  const _TypeTotal({required this.type, required this.count});

  final PackageType type;
  final int count;

  @override
  Widget build(BuildContext context) {
    final letter = packageTypeLetter(type);
    final colors = chipColors(emphasisOf(type), surface: ReaderSurface.glass);
    final numberStyle = TextStyle(
      color: colors.text,
      fontSize: 28,
      fontWeight: FontWeight.bold,
    );

    // A altura da linha do número, medida com a fonte do sistema: fixa, como
    // a do chip do painel. Um "100" que encolhe para caber ficaria mais baixo
    // que um "5", e o tamanho passaria a depender do número.
    final painter = TextPainter(
      text: TextSpan(
        text: '0',
        style: DefaultTextStyle.of(context).style.merge(numberStyle),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final numberHeight = painter.height;
    painter.dispose();

    return Container(
      key: ValueKey('total-$letter'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: colors.fill,
        border: Border.all(color: colors.border, width: 1.5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            letter,
            maxLines: 1,
            style: TextStyle(
              color: colors.text,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          // A largura é um terço da folha; com a fonte do sistema grande, o
          // número encolhe para caber em vez de quebrar, dentro da altura
          // medida acima.
          SizedBox(
            height: numberHeight,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '$count',
                maxLines: 1,
                softWrap: false,
                style: numberStyle,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
