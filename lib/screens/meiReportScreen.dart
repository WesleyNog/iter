import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:iter/Utils/appScreen.dart';
import 'package:iter/Utils/collectionRead.dart';
import 'package:iter/Utils/meiReport.dart';
import 'package:iter/Utils/routeStyle.dart' show companyLabel, monthLabel;
import 'package:iter/Utils/usageEvent.dart';
import 'package:iter/controller/maintenanceController.dart';
import 'package:iter/controller/routeController.dart';
import 'package:iter/controller/supplyController.dart';
import 'package:iter/model/maintenance.dart';
import 'package:iter/model/newRouteModal.dart';
import 'package:iter/model/supply.dart';
import 'package:iter/screens/expensesScreen.dart';
import 'package:iter/services/appRoute.dart';
import 'package:iter/services/meiReportPdf.dart';
import 'package:iter/services/sharePdf.dart';
import 'package:iter/services/telemetry.dart';
import 'package:iter/widget/chartCard.dart';
import 'package:iter/widget/formParts.dart';
import 'package:iter/widget/notificationPush.dart';

/// O que as três leituras trouxeram, junto: o relatório é das três ou de
/// nenhuma.
typedef _Records = ({
  List<NewRouteModal> routes,
  List<Supply> supplies,
  List<Maintenance> maintenances,
  int ignored,
});

/// "Relatório do MEI", aberta pelo menu da conta: o faturamento de um ano para a
/// DASN e os gastos para o Imposto de Renda. Ver `docs/specs/relatorio-mei.md`.
///
/// **A DASN vem sozinha no azul**, e os gastos noutra seção: o número dela é o
/// faturamento bruto, e ninguém pode sair daqui digitando um já descontado.
///
/// Não calcula nada: as contas e os textos são de `meiReport.dart`, os mesmos do
/// PDF.
///
/// Os carregadores são opcionais pelo mesmo motivo de `StationsScreen`: em
/// produção valem os controllers; no teste a tela roda sem Firestore.
class MeiReportScreen extends StatefulWidget {
  const MeiReportScreen({
    super.key,
    required this.uid,
    required this.driverName,
    this.routesLoader,
    this.suppliesLoader,
    this.maintenancesLoader,
    this.expensesOpener,
    this.pdfSharer,
    this.clock,
  });

  final String uid;

  /// Vai no PDF, que sai do app: lá ninguém sabe de quem são os números.
  final String driverName;

  final Future<CollectionRead<NewRouteModal>?> Function(String uid)?
  routesLoader;
  final Future<CollectionRead<Supply>?> Function(String uid)? suppliesLoader;
  final Future<CollectionRead<Maintenance>?> Function(String uid)?
  maintenancesLoader;

  /// Abre os gastos sem nota do relatório, e completa quando a lista fecha.
  final Future<void> Function(BuildContext context, MeiReport report)?
  expensesOpener;

  /// Abre a folha de envio com o PDF pronto. Em produção, [sharePdf].
  final Future<void> Function(
    Uint8List bytes,
    String fileName, {
    required Rect? origin,
  })?
  pdfSharer;

  final DateTime Function()? clock;

  @override
  State<MeiReportScreen> createState() => _MeiReportScreenState();
}

class _MeiReportScreenState extends State<MeiReportScreen> {
  /// `null` enquanto não há leitura que valha: carregando ou falhou.
  _Records? _records;
  bool _failed = false;
  bool _cacheOnly = false;

  /// Lendo de novo com o relatório na tela, na volta da lista de gastos.
  bool _reloading = false;

  /// Gerando ou enviando o PDF: o segundo toque abriria duas folhas.
  bool _sharing = false;

  /// Escolhido na primeira leitura, e depois só pelas setas.
  int? _year;
  bool _monthsOpen = false;

  DateTime get _today => (widget.clock ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final (routes, supplies, maintenances) = await (
      (widget.routesLoader ?? RouteController.readAll)(widget.uid),
      (widget.suppliesLoader ?? SupplyController.readAll)(widget.uid),
      (widget.maintenancesLoader ?? MaintenanceController.readAll)(widget.uid),
    ).wait;
    if (!mounted) return;

    final source = meiSourceOf([routes, supplies, maintenances]);
    setState(() {
      _reloading = false;
      _failed = source == MeiSource.failed;
      _cacheOnly = source == MeiSource.cacheOnly;
      if (_failed) {
        _records = null;
        return;
      }

      _records = (
        routes: routes!.items,
        supplies: supplies!.items,
        maintenances: maintenances!.items,
        ignored: routes.ignored + supplies.ignored + maintenances.ignored,
      );

      // Presa entre as pontas: excluir o único gasto de um ano, na lista que
      // esta tela abre, pode tirar aquele ano das setas.
      final first = _firstYear(_records!);
      _year = (_year ?? initialMeiYear(_today, firstYear: first)).clamp(
        first,
        _today.year,
      );
    });
  }

  void _retry() {
    setState(() {
      _failed = false;
      _records = null;
    });
    unawaited(_load());
  }

  int _firstYear(_Records records) => firstMeiYear(
    routes: records.routes,
    supplies: records.supplies,
    maintenances: records.maintenances,
    today: _today,
  );

  MeiReport _reportOf(_Records records) => meiReport(
    year: _year!,
    routes: records.routes,
    supplies: records.supplies,
    maintenances: records.maintenances,
    today: _today,
    ignored: records.ignored,
  );

  /// A lista Gastos só com os sem nota, do ano inteiro. Na volta lê de novo: lá
  /// se marca, se edita e se exclui.
  Future<void> _openPending(MeiReport report) async {
    await (widget.expensesOpener ?? _openExpenses)(context, report);
    if (!mounted) return;
    setState(() => _reloading = true);
    await _load();
  }

  Future<void> _sharePdf(MeiReport report) async {
    // A folha do iPad é um popover, e sem âncora derruba o app: ver
    // `HomeScreen._shareProfile`.
    final box = context.findRenderObject() as RenderBox?;
    final origin = box == null || !box.hasSize
        ? null
        : box.localToGlobal(Offset.zero) & box.size;

    setState(() => _sharing = true);
    try {
      final bytes = await meiReportPdf(
        report,
        driverName: widget.driverName,
        generatedAt: _today,
      );
      Telemetry.instance.log(UsageEvent.meiPdf);
      await (widget.pdfSharer ?? sharePdf)(
        bytes,
        meiPdfFileName(report),
        origin: origin,
      );
    } catch (e) {
      // Só o tipo: a mensagem de um erro de arquivo ou de fonte pode levar o
      // texto do documento, e `debugPrint` imprime em release também.
      debugPrint('Relatório do MEI: o PDF falhou: ${e.runtimeType}');
      if (!mounted) return;
      showNotification(
        context: context,
        type: 'error',
        msg: 'Não foi possível gerar o PDF. Tente novamente.',
      );
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  Future<void> _openExpenses(BuildContext context, MeiReport report) =>
      Navigator.of(context).push(
        appRoute(
          AppScreen.gastos,
          (_) => ExpensesScreen(
            uid: widget.uid,
            supplies: report.pendingSupplies,
            maintenances: report.pendingMaintenances,
            start: DateTime(report.year),
            end: DateTime(report.year, 12, 31),
            periodLabel: 'Sem nota marcada em ${report.year}',
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Relatório do MEI')),
      body: SafeArea(child: _body()),
    );
  }

  Widget _body() {
    if (_failed) return _Failure(onRetry: _retry);

    final records = _records;
    if (records == null) return const _Loading();

    final report = _reportOf(records);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _YearStepper(
            year: report.year,
            onBack: report.year > _firstYear(records)
                ? () => setState(() => _year = report.year - 1)
                : null,
            onForward: report.year < _today.year
                ? () => setState(() => _year = report.year + 1)
                : null,
          ),
          const SizedBox(height: 8),
          if (_cacheOnly) _offline(),
          if (report.isEmpty) ..._empty(report) else ..._report(report),
        ],
      ),
    );
  }

  Widget _offline() => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Notice(
          'Sem conexão: pode faltar registro. O PDF só sai com conexão.',
          key: Key('mei-offline'),
          icon: Icons.cloud_off_outlined,
        ),
        TextButton(
          key: const Key('mei-retry'),
          onPressed: _reloading ? null : _retry,
          child: const Text('Tentar de novo'),
        ),
      ],
    ),
  );

  /// O ilegível também aparece aqui: um ano vazio com registro que não deu para
  /// ler não é um ano vazio de verdade.
  List<Widget> _empty(MeiReport report) => [
    Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Text(
        'Nenhum registro em ${report.year}.',
        key: const Key('mei-empty'),
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 15, color: Colors.grey.shade700),
      ),
    ),
    if (report.unreadable > 0) _Notice(meiWarnings(report).last),
  ];

  List<Widget> _report(MeiReport report) => [
    _DasnHead(report: report),
    const SizedBox(height: 12),
    FormDetailCard(
      indent: 16,
      rows: [
        for (final company in Company.values)
          _MoneyRow(
            key: Key('mei-company-${company.name}'),
            label: companyLabel(company),
            cents: report.revenueOf(company),
          ),
        if (report.unpaid > 0)
          _MoneyRow(
            key: const Key('mei-unpaid'),
            label: 'Ainda não pagas',
            cents: report.unpaid,
            hint: 'Já estão no faturamento, pela data da rota.',
          ),
        _MonthsRow(
          open: _monthsOpen,
          onTap: () => setState(() => _monthsOpen = !_monthsOpen),
        ),
        if (_monthsOpen)
          for (final month in report.months)
            if (month.month <= report.lastMonth)
              _MoneyRow(
                key: Key('mei-month-${month.month}'),
                label: monthLabel(month.month),
                cents: month.revenue,
              ),
      ],
    ),
    _Note(
      'Confira com as notas que você emitiu. Entrega na mesma cidade vai em '
      'serviços; entre cidades, em comércio e indústria.',
    ),
    _Note(
      'Abriu o MEI em ${report.year}? O teto é de '
      '${centsInline(meiMonthlyLimitCents(report.year))} por mês de atividade.',
    ),
    if (meiLimitCaveat(report.year) case final caveat?) _Note(caveat),
    const FormSectionLabel('Para o Imposto de Renda'),
    FormDetailCard(
      indent: 16,
      rows: [
        _MoneyRow(
          key: const Key('mei-fuel'),
          label: 'Abastecimento',
          cents: report.fuel,
        ),
        _MoneyRow(
          key: const Key('mei-maintenance'),
          label: 'Manutenção',
          cents: report.maintenance,
        ),
        _MoneyRow(
          key: const Key('mei-with-invoice'),
          label: 'Com nota',
          cents: report.withInvoice,
        ),
        _MoneyRow(
          key: const Key('mei-without-invoice'),
          label: 'Sem nota marcada',
          cents: report.withoutInvoice,
          hint: report.withoutInvoice > 0
              ? 'Toque para marcar os que têm nota.'
              : null,
          onTap: report.withoutInvoice > 0 && !_reloading
              ? () => _openPending(report)
              : null,
        ),
        _MoneyRow(
          key: const Key('mei-difference'),
          label: 'Faturamento menos gastos com nota',
          cents: report.revenueMinusInvoiced,
          hint:
              'Não é o Lucro do Resumo: aquele desconta a provisão, que é uma '
              'estimativa por km e não tem nota.',
        ),
      ],
    ),
    const SizedBox(height: 16),
    for (final warning in meiWarnings(report)) _Notice(warning),
    for (final remark in meiRemarks) _Note(remark),
    const SizedBox(height: 20),
    FormPrimaryButton(
      key: const Key('mei-pdf'),
      label: 'GERAR PDF',
      // A tela explica o que falta; o PDF sai do app e vira documento. Por isso
      // ele espera a leitura do servidor.
      onPressed: _cacheOnly || _reloading || _sharing
          ? null
          : () => _sharePdf(report),
    ),
  ];
}

/// `‹ 2026 ›`, o mesmo desenho das setas de Gráficos e Resumo.
class _YearStepper extends StatelessWidget {
  const _YearStepper({
    required this.year,
    required this.onBack,
    required this.onForward,
  });

  final int year;

  /// `null` apaga a seta: antes do primeiro registro, ou no ano corrente.
  final VoidCallback? onBack;
  final VoidCallback? onForward;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          key: const Key('mei-year-back'),
          icon: const Icon(Icons.chevron_left),
          color: Colors.grey.shade800,
          disabledColor: Colors.grey.shade400,
          tooltip: 'Ano anterior',
          onPressed: onBack,
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 96),
          child: Text(
            '$year',
            key: const Key('mei-year'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: Colors.grey.shade900,
            ),
          ),
        ),
        IconButton(
          key: const Key('mei-year-forward'),
          icon: const Icon(Icons.chevron_right),
          color: Colors.grey.shade800,
          disabledColor: Colors.grey.shade400,
          tooltip: 'Ano seguinte',
          onPressed: onForward,
        ),
      ],
    );
  }
}

/// A cabeça azul: o número da DASN e o teto.
class _DasnHead extends StatelessWidget {
  const _DasnHead({required this.report});

  final MeiReport report;

  @override
  Widget build(BuildContext context) {
    final over = report.limitStatus != MeiLimitStatus.within;

    return FormHeadCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const FormHeadLabel('Para a DASN'),
          const SizedBox(height: 10),
          Text(
            'Faturamento bruto',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.9),
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          // Encolhe antes de cortar: é o número que se digita na declaração.
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              centsLabel(report.revenue),
              key: const Key('mei-revenue'),
              style: FormHeadText.number(34),
            ),
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            // A barra anda e o número troca na hora: ver `ChartMotion`.
            child: TweenAnimationBuilder<double>(
              tween: Tween(
                begin: 0,
                end: (report.revenue / report.limit).clamp(0.0, 1.0),
              ),
              duration: ChartMotion.draw,
              curve: ChartMotion.curve,
              builder: (_, value, _) => LinearProgressIndicator(
                value: value,
                minHeight: 8,
                color: Colors.white,
                backgroundColor: Colors.white.withValues(alpha: 0.25),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${meiLimitPercent(report)}% do teto',
            key: const Key('mei-limit-percent'),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (over)
            FormHeadError(
              meiLimitLabel(report),
              textKey: const Key('mei-limit'),
            )
          else
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                meiLimitLabel(report),
                key: const Key('mei-limit'),
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.9),
                  fontSize: 13,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Um nome e um valor em reais.
///
/// Com a fonte do sistema grande o valor desce para a linha de baixo: lado a
/// lado, ele espremeria o nome até quebrar no meio da palavra.
class _MoneyRow extends StatelessWidget {
  const _MoneyRow({
    super.key,
    required this.label,
    required this.cents,
    this.hint,
    this.onTap,
  });

  final String label;
  final int cents;
  final String? hint;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final stacked = MediaQuery.textScalerOf(context).scale(10) > 14;
    final name = Text(
      label,
      style: TextStyle(fontSize: 14.5, color: Colors.grey.shade800),
    );
    final value = Text(centsLabel(cents), style: FormDetailRow.valueStyle);

    final content = Padding(
      padding: const EdgeInsets.fromLTRB(16, 13, 12, 13),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (stacked) ...[
                  name,
                  const SizedBox(height: 2),
                  value,
                ] else
                  Row(
                    children: [
                      Expanded(child: name),
                      const SizedBox(width: 12),
                      value,
                    ],
                  ),
                if (hint != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    hint!,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (onTap != null)
            Icon(Icons.chevron_right, color: Colors.grey.shade400),
        ],
      ),
    );

    if (onTap == null) return content;
    return InkWell(onTap: onTap, child: content);
  }
}

/// "Por mês", que abre os meses do faturamento no próprio cartão.
class _MonthsRow extends StatelessWidget {
  const _MonthsRow({required this.open, required this.onTap});

  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      expanded: open,
      child: InkWell(
        key: const Key('mei-months'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 13, 12, 13),
          child: Row(
            children: [
              const Expanded(
                child: Text('Por mês', style: FormDetailRow.valueStyle),
              ),
              Icon(
                open ? Icons.expand_less : Icons.expand_more,
                color: Colors.grey.shade600,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Algo que pode faltar no relatório.
class _Notice extends StatelessWidget {
  const _Notice(
    this.text, {
    super.key,
    this.icon = Icons.warning_amber_rounded,
  });

  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: Colors.amber.shade900),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Colors.grey.shade800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Explicação em cinza, fora dos cartões.
class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 8, 6, 0),
      child: Text(
        text,
        style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700),
      ),
    );
  }
}

/// Lendo: nenhum número na tela. Um "R$ 0,00" aqui seria lido como o
/// faturamento.
class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) {
    return Center(
      key: const Key('mei-loading'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(
            'Lendo seus registros…',
            style: TextStyle(color: Colors.grey.shade700),
          ),
        ],
      ),
    );
  }
}

class _Failure extends StatelessWidget {
  const _Failure({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_outlined,
              size: 40,
              color: Colors.grey.shade500,
            ),
            const SizedBox(height: 12),
            Text(
              'Não foi possível carregar seus registros.',
              key: const Key('mei-failed'),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, color: Colors.grey.shade800),
            ),
            const SizedBox(height: 12),
            TextButton(
              key: const Key('mei-retry'),
              onPressed: onRetry,
              child: const Text('Tentar de novo'),
            ),
          ],
        ),
      ),
    );
  }
}
