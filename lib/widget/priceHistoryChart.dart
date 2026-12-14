import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:iter/Utils/currencyFormat.dart';
import 'package:iter/Utils/priceHistory.dart';
import 'package:iter/widget/chartCard.dart';

/// O que um dos dois gráficos do histórico sabe.
///
/// Quatro estados que não se confundem — a regra do `getWeather`: carregando
/// não diz nada, falha diz que não sabe, vazio diz que não há.
enum PriceChartState { loading, failed, empty, ready }

/// A altura do desenho. Fixa, porque a tela rola e os dois gráficos ficam um
/// embaixo do outro: com alturas diferentes, a mesma escala pareceria outra.
const kPriceChartHeight = 180.0;

/// Um gráfico do histórico de preços: preço por dia, numa escala que vem de
/// fora. Ver `docs/specs/historico-de-precos.md`.
///
/// Não é o `LineChartCard`: aquele recebe uma série de inteiros seguidos (dia
/// da semana, hora), e preço tem dias sem relato. Aqui o X é o número de dias
/// desde [HistoryScale.first], e a escala é recebida, e nunca calculada,
/// porque é ela que os dois gráficos da tela compartilham.
class PriceHistoryChart extends StatelessWidget {
  const PriceHistoryChart({
    super.key,
    required this.title,
    required this.state,
    required this.points,
    required this.scale,
    required this.emptyMessage,
    required this.failedMessage,
    this.eyebrow,
    this.notes = const [],
    this.countLabel,
  });

  final String title;
  final PriceChartState state;
  final List<PricePoint> points;

  /// Os limites comuns aos dois gráficos. `null` só quando nenhum dos dois tem
  /// ponto, e aí este não está [PriceChartState.ready].
  final HistoryScale? scale;

  final String emptyMessage;
  final String failedMessage;
  final String? eyebrow;

  /// Linhas miúdas no rodapé: o que ficou de fora e o aviso de "só cache".
  final List<String> notes;

  /// O sufixo do tooltip para um dia com mais de um preço ("3 relatos").
  /// `null` não mostra contagem.
  final String Function(int count)? countLabel;

  @override
  Widget build(BuildContext context) {
    final ready = state == PriceChartState.ready && scale != null;

    return ChartCard(
      title: title,
      eyebrow: eyebrow,
      fillHeight: false,
      stats: ready ? _stats() : const [],
      footnote: notes.isEmpty ? null : notes.join('\n'),
      child: SizedBox(
        height: kPriceChartHeight,
        child: switch (state) {
          // O espaço, e nenhuma frase: "ninguém relatou" antes de saber seria
          // afirmar o que não se sabe.
          PriceChartState.loading => const SizedBox.expand(
            key: Key('price-chart-loading'),
          ),
          PriceChartState.failed => ChartEmpty(failedMessage),
          PriceChartState.empty => ChartEmpty(emptyMessage),
          PriceChartState.ready when !ready => ChartEmpty(emptyMessage),
          PriceChartState.ready => Padding(
            padding: const EdgeInsets.only(top: 8, right: 12),
            child: LineChart(
              _data(scale!),
              duration: ChartMotion.draw,
              curve: ChartMotion.curve,
            ),
          ),
        },
      ),
    );
  }

  List<ChartStat> _stats() {
    var low = points.first.price;
    var high = points.first.price;
    for (final p in points) {
      if (p.price < low) low = p.price;
      if (p.price > high) high = p.price;
    }
    return [
      ChartStat(
        'Último',
        CurrencyFormatterHelper.formatMoney(points.last.price),
      ),
      ChartStat('Menor', CurrencyFormatterHelper.formatMoney(low)),
      ChartStat('Maior', CurrencyFormatterHelper.formatMoney(high)),
    ];
  }

  LineChartData _data(HistoryScale scale) {
    final span = dayIndex(scale.first, scale.last);
    // Um dia só daria um eixo de largura zero: abre um dia para cada lado.
    final minX = span == 0 ? -1.0 : 0.0;
    final maxX = span == 0 ? 1.0 : span.toDouble();

    // Degraus de R$ 0,10 inteiros: um rótulo "R$ 5,95" no meio do eixo lê
    // como preço relatado.
    final yInterval = ((scale.maxY - scale.minY) / 4 * 10).ceil() / 10;
    final xInterval = span <= 3 ? 1.0 : (span / 3).ceilToDouble();
    final axisStyle = TextStyle(
      color: Colors.white.withValues(alpha: 0.7),
      fontSize: 10,
    );

    return LineChartData(
      minX: minX,
      maxX: maxX,
      minY: scale.minY,
      maxY: scale.maxY,
      gridData: FlGridData(
        show: true,
        drawVerticalLine: false,
        horizontalInterval: yInterval,
        getDrawingHorizontalLine: (_) =>
            FlLine(color: Colors.white.withValues(alpha: 0.12), strokeWidth: 1),
      ),
      borderData: FlBorderData(
        show: true,
        border: Border(
          bottom: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
          left: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
        ),
      ),
      titlesData: FlTitlesData(
        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        rightTitles: const AxisTitles(
          sideTitles: SideTitles(showTitles: false),
        ),
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            interval: xInterval,
            reservedSize: 24,
            getTitlesWidget: (value, meta) {
              final index = value.round();
              // Fora do intervalo dos dados (o dia de folga do eixo de um dia
              // só) não há data a mostrar.
              if (index < 0 || index > span) return const SizedBox.shrink();
              return SideTitleWidget(
                meta: meta,
                child: Text(
                  _dayMonth(_dayAt(scale.first, index)),
                  style: axisStyle,
                ),
              );
            },
          ),
        ),
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            interval: yInterval,
            reservedSize: 56,
            getTitlesWidget: (value, meta) => SideTitleWidget(
              meta: meta,
              child: Text(
                CurrencyFormatterHelper.formatMoney(value),
                style: axisStyle,
              ),
            ),
          ),
        ),
      ),
      lineBarsData: [
        LineChartBarData(
          spots: [
            for (final p in points)
              FlSpot(dayIndex(scale.first, p.day).toDouble(), p.price),
          ],
          // Reta, e não curva: entre dois relatos ninguém pagou nada, e a
          // curva desenharia preços intermediários que não existiram.
          isCurved: false,
          color: ChartPalette.azul.bars.first,
          barWidth: 3,
          isStrokeCapRound: true,
          dotData: FlDotData(
            // Com um ano de relatos diários os pontos viram uma faixa; a
            // linha sozinha diz o mesmo.
            show: points.length <= 60,
            getDotPainter: (_, _, _, _) => FlDotCirclePainter(
              radius: 4,
              color: Colors.white,
              strokeWidth: 2,
              strokeColor: ChartPalette.azul.bars.first,
            ),
          ),
        ),
      ],
      lineTouchData: LineTouchData(
        enabled: true,
        touchTooltipData: LineTouchTooltipData(
          getTooltipColor: (_) => Colors.white.withValues(alpha: 0.92),
          getTooltipItems: (spots) => [
            for (final spot in spots) _tooltip(spot),
          ],
        ),
      ),
    );
  }

  LineTooltipItem _tooltip(LineBarSpot spot) {
    final point = points[spot.spotIndex];
    final day = point.day;
    final date = '${_dayMonth(day)}/${day.year}';
    final count = countLabel != null && point.count > 1
        ? ' · ${countLabel!(point.count)}'
        : '';

    return LineTooltipItem(
      '$date\n${CurrencyFormatterHelper.formatMoney(point.price)}$count',
      const TextStyle(
        color: Colors.black87,
        fontWeight: FontWeight.bold,
        fontSize: 12,
      ),
    );
  }
}

/// O dia [index] dias depois de [first], pelo construtor.
DateTime _dayAt(DateTime first, int index) =>
    DateTime(first.year, first.month, first.day + index);

String _dayMonth(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
