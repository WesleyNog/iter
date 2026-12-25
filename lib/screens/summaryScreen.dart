import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:iter/Utils/appScreen.dart';
import 'package:iter/Utils/companySummary.dart';
import 'package:iter/Utils/dated.dart';
import 'package:iter/Utils/expenseSummary.dart';
import 'package:iter/Utils/fuelEconomy.dart';
import 'package:iter/Utils/periodSelection.dart';
import 'package:iter/Utils/routeStats.dart';
import 'package:iter/Utils/routeStyle.dart';
import 'package:iter/controller/routeController.dart';
import 'package:iter/controller/maintenanceController.dart';
import 'package:iter/controller/supplyController.dart';
import 'package:iter/model/newRouteModal.dart';
import 'package:iter/model/maintenance.dart';
import 'package:iter/model/supply.dart';
import 'package:iter/screens/expensesScreen.dart';
import 'package:iter/services/appRoute.dart';
import 'package:iter/widget/companySummaryCard.dart';
import 'package:iter/widget/expenseCard.dart';
import 'package:iter/widget/periodFilter.dart';
import 'package:iter/widget/periodNavigator.dart';

/// `AGOSTO 2026` quando o filtro cobre um mês inteiro, as duas datas quando
/// não.
///
/// Vale a distinção: o card de total é o número que se leva na cabeça, e
/// "AGOSTO" diz o que ele cobre sem obrigar a reler o filtro lá em cima.
///
/// A comparação é por **dia**, não por `DateTime`: as roletas de data devolvem
/// o horário junto, e `==` entre `DateTime` faria 01/08 às 00:00 e 01/08 às
/// 14:30 serem meses diferentes.
String periodLabel(DateTime start, DateTime end) {
  final month = PeriodFilter.currentMonth(start);

  if (_sameDay(start, month.start) && _sameDay(end, month.end)) {
    return '${monthLabel(start.month).toUpperCase()} ${start.year}';
  }

  return '${PeriodFilter.formatDate(start)} a ${PeriodFilter.formatDate(end)}';
}

/// Os gastos de um período, com a soma que o card mostra.
typedef _PeriodExpenses = ({
  List<Supply> supplies,
  List<Maintenance> maintenances,
  ExpenseSummary summary,
});

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// A aba Resumo: quanto entrou, quanto sobrou, quanto rodei e onde.
///
/// É a primeira tela a somar `NewRouteModal.provision` — sem ela, o lucro de
/// cada rota ficava gravado e ninguém via o total. Ver
/// `docs/specs/resumo-por-empresa.md`.
class SummaryScreen extends StatefulWidget {
  const SummaryScreen({
    super.key,
    required this.user,
    this.routes,
    this.supplies,
    this.maintenances,
  });

  final User user;

  /// Para testes. Sem eles, os do Firestore do próprio usuário.
  final Stream<List<NewRouteModal>>? routes;
  final Stream<List<Supply>>? supplies;
  final Stream<List<Maintenance>>? maintenances;

  @override
  State<SummaryScreen> createState() => _SummaryScreenState();
}

class _SummaryScreenState extends State<SummaryScreen> {
  /// Criado uma única vez: montar o stream dentro do build reinscreveria no
  /// Firestore a cada rebuild.
  late final Stream<List<NewRouteModal>> _routes =
      widget.routes ?? RouteController.watchAll(widget.user.uid);
  late final Stream<List<Supply>> _supplies =
      widget.supplies ?? SupplyController.watchAll(widget.user.uid);
  late final Stream<List<Maintenance>> _maintenances =
      widget.maintenances ?? MaintenanceController.watchAll(widget.user.uid);

  /// O recorte da tela: mês atual ao abrir, como sempre foi. `PeriodSelection`
  /// guarda a aba, o passo e as datas juntos — não existem duas cópias do
  /// recorte para divergirem.
  PeriodSelection _period = PeriodSelection.month(0);

  DateTime get _start => _period.range.start;
  DateTime get _end => _period.range.end;

  /// Respiro do fim da lista: a `GlassNavBar` flutua por cima do conteúdo.
  double get _bottomGap => 24 + MediaQuery.paddingOf(context).bottom;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          // Fora do StreamBuilder: o filtro continua visível mesmo enquanto a
          // lista carrega, está vazia ou deu erro.
          child: PeriodNavigator(
            selection: _period,
            onChanged: (period) => setState(() => _period = period),
          ),
        ),
        Expanded(child: _buildBody()),
      ],
    );
  }

  Widget _buildBody() {
    return StreamBuilder<List<NewRouteModal>>(
      stream: _routes,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          debugPrint('Erro ao ler as rotas: ${snapshot.error}');
          return _message(
            icon: Icons.error_outline,
            title: 'Não foi possível carregar seu resumo.',
            subtitle: kDebugMode ? '${snapshot.error}' : 'Tente novamente.',
          );
        }

        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final period = inPeriod(
          snapshot.data ?? const <NewRouteModal>[],
          start: _start,
          end: _end,
        );

        final total = companySummary(period);

        // Período sem rota realizada nenhuma: quatro cards repetindo "sem
        // rotas" é a mesma frase quatro vezes. Uma linha basta.
        if (total.isEmpty) return _withoutRoutes();

        final byCompany = summaryByCompany(period);

        return ListView(
          padding: EdgeInsets.fromLTRB(16, 16, 16, _bottomGap),
          children: [
            CompanySummaryCard(
              summary: total,
              totalLabel: periodLabel(_start, _end),
            ),
            const SizedBox(height: 12),
            // `Company.values` e não as chaves do mapa: a ordem do enum é
            // estável, e a posição de cada card não muda de um mês para o
            // outro.
            for (final company in Company.values) ...[
              CompanySummaryCard(
                summary: byCompany[company]!,
                company: company,
              ),
              const SizedBox(height: 12),
            ],
            // Stream próprio, e não o das rotas: os gastos vêm de outra
            // coleção, e um `StreamBuilder` só para este card mantém os cards
            // de empresa desenhados enquanto os abastecimentos carregam.
            _periodExpenses(
              (expenses) => expenses == null
                  ? const SizedBox.shrink()
                  : _expenseCard(expenses),
            ),
          ],
        );
      },
    );
  }

  /// O período sem rota realizada.
  ///
  /// Abastecer não depende de rota: na folga ele abastece, e o mês sem rota
  /// nenhuma também teve gasto. Com gasto, o card continua de pé, sob uma
  /// linha que diz por que os cards de empresa não estão ali. Sem gasto, ou
  /// sem conseguir ler os gastos, a mensagem de sempre.
  Widget _withoutRoutes() {
    final title =
        'Nenhuma rota entre '
        '${PeriodFilter.formatDate(_start)} e '
        '${PeriodFilter.formatDate(_end)}.';

    return _periodExpenses((expenses) {
      if (expenses == null || expenses.summary.isEmpty) {
        return _message(
          icon: Icons.calendar_today_outlined,
          title: title,
          subtitle: 'Troque o período ou cadastre uma rota.',
        );
      }

      return ListView(
        padding: EdgeInsets.fromLTRB(16, 16, 16, _bottomGap),
        children: [
          Row(
            children: [
              Icon(
                Icons.calendar_today_outlined,
                size: 18,
                color: Colors.grey.shade500,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _expenseCard(expenses),
        ],
      );
    });
  }

  /// Os gastos do período, lidos e somados **num lugar só**, para o período
  /// com rota e o sem rota desenharem a mesma soma.
  ///
  /// [builder] recebe `null` quando **qualquer** um dos dois falhou. Mostrar
  /// só a metade que carregou seria pior: o total apareceria menor do que é,
  /// com cara de número certo. Esconder é honesto.
  Widget _periodExpenses(Widget Function(_PeriodExpenses? expenses) builder) {
    return StreamBuilder<List<Supply>>(
      stream: _supplies,
      builder: (context, supplySnapshot) {
        return StreamBuilder<List<Maintenance>>(
          stream: _maintenances,
          builder: (context, maintenanceSnapshot) {
            if (supplySnapshot.hasError || maintenanceSnapshot.hasError) {
              debugPrint(
                'Erro ao ler os gastos: '
                '${supplySnapshot.error ?? maintenanceSnapshot.error}',
              );
              return builder(null);
            }

            final supplies = inPeriodByDate(
              supplySnapshot.data ?? const <Supply>[],
              start: _start,
              end: _end,
            );
            final maintenances = inPeriodByDate(
              maintenanceSnapshot.data ?? const <Maintenance>[],
              start: _start,
              end: _end,
            );

            return builder((
              supplies: supplies,
              maintenances: maintenances,
              summary: expenseSummary(supplies, maintenances),
            ));
          },
        );
      },
    );
  }

  /// O card de gastos.
  ///
  /// **Nada aqui altera o lucro dos cards acima.** Aquele lucro já desconta
  /// combustível como provisão; subtrair os abastecimentos contaria a gasolina
  /// duas vezes. O card é extrato, e diz isso em uma linha.
  Widget _expenseCard(_PeriodExpenses expenses) {
    final summary = expenses.summary;

    return ExpenseCard(
      summary: summary,
      // `periodEconomy` devolve `null` quando o período mistura
      // veículos — um km/l único não descreveria nenhum deles.
      economy: periodEconomy(expenses.supplies),
      onDetail: summary.isEmpty
          ? null
          : () => Navigator.of(context).push(
              appRoute(
                AppScreen.gastos,
                (_) => ExpensesScreen(
                  uid: widget.user.uid,
                  // As mesmas listas que o card somou: o detalhe não
                  // tem como discordar do total.
                  supplies: expenses.supplies,
                  maintenances: expenses.maintenances,
                  start: _start,
                  end: _end,
                  periodLabel: periodLabel(_start, _end),
                ),
              ),
            ),
    );
  }

  Widget _message({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Center(
      child: Padding(
        padding: EdgeInsets.fromLTRB(32, 0, 32, _bottomGap),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: Colors.grey.shade400),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
            ),
          ],
        ),
      ),
    );
  }
}
