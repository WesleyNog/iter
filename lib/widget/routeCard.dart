import 'package:flutter/material.dart';
import 'package:iter/Utils/currencyFormat.dart';
import 'package:iter/Utils/routePace.dart';
import 'package:iter/Utils/routeStyle.dart';
import 'package:iter/Utils/routeTime.dart';
import 'package:iter/Utils/weather.dart';
import 'package:iter/model/newRouteModal.dart';
import 'package:iter/services/openWeather.dart';
import 'package:iter/widget/sectionCard.dart';

/// Container de uma rota na lista.
///
/// A expansão é controlada de fora ([isExpanded] + [onTap]) para a tela poder
/// manter só um card aberto por vez.
///
/// A superfície é a do `SectionCard` — branca, raio 20, sombra azulada —, a
/// mesma do Ranking e do Feed. A de antes era o `Card` do Material 3, que o
/// tema lilás tinge de cinza, com borda cinza, logo sobre cinza e ícones
/// cinza: a lista inteira num tom só, e cada rota igual à vizinha.
class RouteCard extends StatelessWidget {
  const RouteCard({
    super.key,
    required this.route,
    this.isExpanded = false,
    this.onTap,
  });

  final NewRouteModal route;
  final bool isExpanded;
  final VoidCallback? onTap;

  static const _ink = Color(0xFF1B1B1F);

  /// O fundo dos painéis de dentro do card — os números e a conta. É o azul do
  /// app quase branco: cinza aqui seria o card de antes por dentro.
  static const _panel = Color(0xFFF2F6FC);

  static const _hairline = Color(0xFFEEE9F2);

  static const _tabular = [FontFeature.tabularFigures()];

  /// `formatDoubleToMoney` devolve string vazia para zero — aqui zero é um
  /// valor legítimo e precisa aparecer.
  String get _formattedValue => route.value == 0
      ? 'R\$ 0,00'
      : CurrencyFormatterHelper.formatDoubleToMoney(route.value);

  double? get _totalKm {
    final initial = route.kmInitial;
    final complete = route.kmFinal;
    if (initial == null || complete == null) return null;
    final total = complete - initial;
    return total > 0 ? total : null;
  }

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(SectionCard.radius);

    // Sem margem: o espaçamento entre cards é da lista. Aqui dentro, ele
    // entraria na área do Slidable e deixaria as ações mais altas que o card.
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: shape,
        boxShadow: SectionCard.decoration.boxShadow,
      ),
      // O branco é um `Material`, e não a cor da decoração, pelo motivo do
      // `SectionCard`: o `InkWell` pinta no `Material` mais próximo, e com o
      // branco numa decoração esse seria o do `Scaffold`, embaixo do card.
      child: Material(
        color: Colors.white,
        borderRadius: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          // Sem a onda: o raio dela é calculado no toque, com o tamanho do
          // card **fechado**, e o card cresce logo em seguida — o círculo
          // cinza ficava solto no meio do card aberto, sem cobrir nem a
          // metade. O que responde ao toque é o próprio card abrindo; o
          // realce, que acompanha o tamanho a cada quadro, fica num azul
          // quase branco em vez do cinza do tema.
          splashFactory: NoSplash.splashFactory,
          highlightColor: const Color(0xFF1976D2).withValues(alpha: 0.06),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _header(),
                // AnimatedSize e não AnimatedCrossFade: este mantém os dois
                // filhos na árvore, então cada card fechado da lista montaria
                // os detalhes à toa.
                AnimatedSize(
                  duration: const Duration(milliseconds: 180),
                  alignment: Alignment.topCenter,
                  child: isExpanded
                      ? _details()
                      : const SizedBox(width: double.infinity),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _header() {
    final weekday = weekdayLabel(route.weekday);
    final profit = route.profit;

    // Tudo pelo topo: o valor na linha da data, com ou sem o lucro embaixo.
    // Centralizado, ele descia meia linha nos cards sem lucro e a coluna da
    // direita ficava em zigue-zague ao rolar.
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _logo(),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Uma linha só, encolhendo se preciso: com a fonte grande do
              // sistema e o lucro do lado, "Seg," ia para uma linha e a data
              // para outra.
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  weekday.isEmpty
                      ? route.dateRoute
                      : '$weekday, ${route.dateRoute}',
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    color: _ink,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              _statusChip(),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _formattedValue,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.2,
                color: _ink,
                fontFeatures: _tabular,
              ),
            ),
            if (profit != null) ...[
              const SizedBox(height: 6),
              _headerProfit(profit),
            ],
          ],
        ),
      ],
    );
  }

  /// O logo sobre a cor da empresa, e não sobre cinza: numa lista que mistura
  /// as três, a cor diz de quem é a rota antes de o olho chegar no desenho.
  Widget _logo() {
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: companyTint(route.company),
        borderRadius: BorderRadius.circular(14),
      ),
      padding: const EdgeInsets.all(8),
      child: Image.asset(
        companyLogo(route.company),
        fit: BoxFit.contain,
        // Logo ausente não pode quebrar a linha inteira.
        errorBuilder: (_, _, _) =>
            Icon(Icons.local_shipping_outlined, color: Colors.grey.shade500),
      ),
    );
  }

  Widget _statusChip() {
    final color = statusColor(route.status);
    // O texto um tom abaixo do fundo: o `shade400` sobre ele mesmo a 14% de
    // opacidade fica perto de 2,5:1, e o selo é a coisa que se lê de longe.
    final ink = Color.lerp(color, Colors.black, 0.25)!;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(statusIcon(route.status), size: 13, color: ink),
          const SizedBox(width: 5),
          Text(
            statusLabel(route.status),
            style: TextStyle(
              fontSize: 12,
              color: ink,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  /// O lucro já no card fechado, embaixo do valor.
  ///
  /// O valor é o que a empresa pagou; o lucro é o que sobrou, e é a pergunta
  /// que o app existe para responder — antes ela exigia abrir rota por rota.
  /// Só aparece quando há provisão gravada: sem ela não há número honesto, e a
  /// dica de "Informe o KM" fica no card aberto, onde cabe uma frase.
  ///
  /// Sem a palavra "lucro": a pílula verde embaixo do valor já se lê assim, e
  /// quem duvidar abre o card e encontra "Lucro" ao lado do mesmo número, no
  /// fim da conta. O rótulo só ocupava a coluna da direita.
  Widget _headerProfit(double profit) {
    final loss = profit < 0;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: loss ? Colors.red.shade50 : Colors.green.shade50,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        CurrencyFormatterHelper.formatMoney(profit),
        key: const Key('route-header-profit'),
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          color: loss ? Colors.red.shade700 : Colors.green.shade800,
          fontFeatures: _tabular,
        ),
      ),
    );
  }

  Widget _details() {
    final km = _totalKm;
    final packages = route.packages;
    final stops = route.stops;
    final pace = paceOf(route);
    final bairros = route.adress ?? const <String>[];
    final payment = route.noRoutePayment;

    final metrics = <Widget>[
      if (km != null)
        _metric('route-km', '${km.toStringAsFixed(1).replaceAll('.', ',')} km'),
      if (packages != null)
        _metric('route-packages', _count(packages, 'pacote', 'pacotes')),
      if (stops != null)
        _metric('route-stops', _count(stops, 'parada', 'paradas')),
      // Depois do horário, e não no lugar da duração: "4h05" responde quanto
      // durou, o ritmo responde se foi rápido. Uma rota de 4h com 28 paradas e
      // outra de 4h com 5 mostram a mesma duração e não foram o mesmo dia de
      // trabalho — é a comparação que o Ranking passou a ordenar.
      if (pace != null) _metric('route-pace', formatPace(pace)),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 14),
        const Divider(color: _hairline, height: 1, thickness: 1),
        const SizedBox(height: 12),
        // O horário sempre existe (startAt é obrigatório), então não há mais o
        // caso de detalhe nenhum.
        _timeLine(),
        if (metrics.isNotEmpty) ...[
          const SizedBox(height: 12),
          _metricsPanel(metrics),
        ],
        // De onde saiu o valor desta rota. Só a Sem Rota tem essa pergunta: nas
        // outras, o que aparece no cabeçalho é o que a empresa pagou, e ponto.
        if (payment != null)
          _info(
            icon: Icons.do_not_disturb_on_outlined,
            tint: Colors.blueGrey.shade400,
            label: 'Pagamento',
            value: _infoText(
              '${payment.percent}% de '
              '${CurrencyFormatterHelper.formatMoney(payment.grossValue)}',
            ),
          ),
        if (bairros.isNotEmpty)
          _info(
            icon: Icons.location_on_outlined,
            tint: Colors.blue.shade600,
            label: bairros.length == 1 ? 'Bairro' : 'Bairros',
            value: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [for (final bairro in bairros) _bairroChip(bairro)],
            ),
          ),
        if (route.isInsucesso == true)
          _info(
            icon: Icons.report_gmailerrorred_outlined,
            tint: Colors.red.shade400,
            label: 'Insucessos',
            value: _infoText(_insucessoLabel()),
          ),
        _profitBlock(),
      ],
    );
  }

  /// Quando foi e quanto durou, com o céu do dia na mesma linha.
  ///
  /// O clima mostra o **nome** do tempo ao lado do desenho. "Clima no dia" ao
  /// lado de um sol só repetia a pergunta; "Sol" a responde.
  Widget _timeLine() {
    final start = RouteTime.formatTime(route.startAt);
    final end = route.endAt;
    final duration = RouteTime.formatDuration(route.startAt, end);
    final weather = route.weather;
    final sky = weather == null || weather.isEmpty
        ? null
        : WeatherType.fromString(weather);

    return Row(
      children: [
        Icon(Icons.schedule_rounded, size: 18, color: Colors.blue.shade700),
        const SizedBox(width: 8),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: end == null
                      ? 'Início às $start'
                      : '$start às ${RouteTime.formatTime(end)}',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: _ink,
                  ),
                ),
                if (end != null && duration != null)
                  TextSpan(
                    text: ' · $duration',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: Colors.grey.shade600,
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (sky != null) ...[
          const SizedBox(width: 8),
          Image.asset(
            getWeatherIcon(sky),
            width: 20,
            height: 20,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
          const SizedBox(width: 6),
          Text(
            weatherLabel(sky),
            key: const Key('route-weather'),
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: Colors.grey.shade700,
            ),
          ),
        ],
      ],
    );
  }

  /// Cada número ocupa um quarto da linha, tenha o card quantos tiver, e o
  /// painel encolhe até eles.
  ///
  /// Esticados para caber, um número só virava uma faixa da largura do card
  /// com "22,0 km" perdido no meio — a ida ao CD, que só tem KM, parecia um
  /// aviso. Na mesma coluna, também, o KM de um card fica embaixo do KM do
  /// outro.
  Widget _metricsPanel(List<Widget> metrics) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final column = constraints.maxWidth / 4;

        return Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: _panel,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final metric in metrics)
                SizedBox(width: column, child: metric),
            ],
          ),
        );
      },
    );
  }

  /// Um número do painel: `32,5` grande, `km` pequeno embaixo.
  ///
  /// As duas partes saem de **um** texto cortado no primeiro espaço, como no
  /// `RankTile`: o ritmo continua vindo inteiro de `formatPace`, e uma segunda
  /// formatação seria a divergência que `routePace.dart` existe para impedir.
  /// `FittedBox` nas duas linhas porque quatro colunas dividem 330 dp, e a
  /// fonte grande do sistema não pode empurrar "min/parada" para fora.
  Widget _metric(String key, String text) {
    final cut = text.indexOf(' ');
    final number = cut < 0 ? text : text.substring(0, cut);
    final unit = cut < 0 ? '' : text.substring(cut + 1);

    return Column(
      key: Key(key),
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            number,
            maxLines: 1,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: Color(0xFF0D47A1),
              fontFeatures: _tabular,
            ),
          ),
        ),
        const SizedBox(height: 1),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            unit,
            maxLines: 1,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: Colors.grey.shade600,
            ),
          ),
        ),
      ],
    );
  }

  /// `1 pacote`, `2 pacotes` — "1 pacotes" embaixo de um número grande salta
  /// aos olhos justamente por estar em destaque.
  String _count(int value, String one, String many) =>
      '$value ${value == 1 ? one : many}';

  /// Uma linha de informação: o ícone num quadrado da cor do assunto, o rótulo
  /// pequeno em cima e o valor embaixo.
  Widget _info({
    required IconData icon,
    required Color tint,
    required String label,
    required Widget value,
  }) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: tint.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, size: 17, color: tint),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: Colors.grey.shade600,
                  ),
                ),
                const SizedBox(height: 3),
                value,
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoText(String text) => Text(
    text,
    style: const TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      color: _ink,
    ),
  );

  Widget _bairroChip(String bairro) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        bairro,
        style: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
          color: Color(0xFF1F3A5F),
        ),
      ),
    );
  }

  /// Valor, gasolina, provisão e lucro — as colunas F, L e O da planilha, com
  /// o valor em cima para a subtração se ler inteira, de cima para baixo.
  ///
  /// Só aparece quando há provisão gravada. Rota concluída sem KM ganha a dica
  /// do que falta, em vez de um "Lucro R$ 0,00" que seria falso: sem KM o app
  /// não sabe o custo, e não saber é diferente de não ter custo.
  Widget _profitBlock() {
    final provision = route.provision;

    if (provision == null) {
      if (!route.hasRun || _totalKm != null) return const SizedBox.shrink();

      return Container(
        margin: const EdgeInsets.only(top: 14),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.amber.shade50,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(Icons.info_outline, size: 16, color: Colors.amber.shade900),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Informe o KM para calcular o lucro.',
                key: const Key('route-profit-hint'),
                style: TextStyle(fontSize: 12.5, color: Colors.brown.shade700),
              ),
            ),
          ],
        ),
      );
    }

    final profit = route.profit;

    return Container(
      margin: const EdgeInsets.only(top: 14),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(14),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            child: Column(
              children: [
                _moneyRow('Valor', route.value, key: 'route-value'),
                _moneyRow(
                  'Gasolina',
                  provision.fuel,
                  key: 'route-fuel',
                  minus: true,
                ),
                // A gasolina fica fora da provisão, como na planilha: `Total
                // P.` é `=SUM(G3:K3)` e o lucro subtrai as duas separadamente.
                _moneyRow(
                  'Provisão',
                  provision.totalParts,
                  key: 'route-provision',
                  minus: true,
                ),
              ],
            ),
          ),
          if (profit != null) _profitRow(profit),
        ],
      ),
    );
  }

  /// O sinal de menos fica num `Text` à parte: o valor continua sendo o
  /// dinheiro formatado, igual ao de qualquer outra tela.
  Widget _moneyRow(
    String label,
    double value, {
    required String key,
    bool minus = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
            ),
          ),
          if (minus)
            Text(
              '− ',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Colors.grey.shade600,
              ),
            ),
          Text(
            CurrencyFormatterHelper.formatMoney(value),
            key: Key(key),
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: _ink,
              fontFeatures: _tabular,
            ),
          ),
        ],
      ),
    );
  }

  /// O resultado da conta numa faixa da cor dele, colada no fundo do painel.
  Widget _profitRow(double profit) {
    final loss = profit < 0;
    final color = loss ? Colors.red.shade600 : Colors.green.shade700;

    return Container(
      color: loss ? Colors.red.shade50 : Colors.green.shade50,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Lucro',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
          Text(
            CurrencyFormatterHelper.formatMoney(profit),
            key: const Key('route-profit'),
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: color,
              fontFeatures: _tabular,
            ),
          ),
        ],
      ),
    );
  }

  /// `3` quando não se sabe onde foram, `3 (Aldeota 2, Centro 1)` quando sabe.
  ///
  /// Mostra a distribuição parcial como está: o que ficou de fora aparece na
  /// diferença entre o total e a soma dos parênteses, e é o que o gráfico
  /// rateia.
  String _insucessoLabel() {
    final total = route.insucessoQnt ?? 1;
    final distribution = route.insucessoPorBairro;
    if (distribution.isEmpty) return '$total';

    final detail = distribution.entries
        .map((entry) => '${entry.key} ${entry.value}')
        .join(', ');

    return '$total ($detail)';
  }
}
