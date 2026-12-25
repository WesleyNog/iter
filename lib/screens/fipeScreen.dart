import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:iter/Utils/adUnits.dart';
import 'package:iter/Utils/usageEvent.dart';
import 'package:iter/model/vehicle.dart';
import 'package:iter/services/feedBanners.dart';
import 'package:iter/services/fipe.dart';
import 'package:iter/services/telemetry.dart';
import 'package:iter/widget/feedBannerSlot.dart';
import 'package:iter/widget/fipePicker.dart';
import 'package:iter/widget/formParts.dart';
import 'package:iter/widget/glassTabs.dart';
import 'package:iter/widget/segmentedSelector.dart';

/// "Tabela FIPE", do menu da conta: quanto vale um carro ou uma moto.
///
/// Consulta avulsa. Nada é gravado, e o valor não entra em custo, provisão ou
/// lucro. Ver `docs/specs/consulta-fipe.md`.
class FipeScreen extends StatefulWidget {
  const FipeScreen({
    super.key,
    this.brandsLoader,
    this.modelsLoader,
    this.yearsLoader,
    this.priceLoader,
    this.banners,
  });

  /// As quatro leituras. `null` é a FIPE (`FipeService`); os testes passam as
  /// suas.
  final Future<List<FipeItem>?> Function(VehicleType type)? brandsLoader;
  final Future<List<FipeItem>?> Function(VehicleType type, String brandCode)?
  modelsLoader;
  final Future<List<FipeItem>?> Function(
    VehicleType type,
    String brandCode,
    String modelCode,
  )?
  yearsLoader;
  final Future<FipePriceResult?> Function(
    VehicleType type,
    String brandCode,
    String modelCode,
    String yearCode,
  )?
  priceLoader;

  /// O banner do rodapé. `null` é o de verdade, criado e liberado pela tela;
  /// os testes passam o seu.
  final FeedBanners? banners;

  @override
  State<FipeScreen> createState() => _FipeScreenState();
}

class _FipeScreenState extends State<FipeScreen> {
  /// Um banner por abertura da tela. Consultar outro carro não pede de novo:
  /// pedido sem impressão é o que derruba a taxa de preenchimento.
  late final FeedBanners _banners =
      widget.banners ??
      FeedBanners(unitId: fipeBannerUnit(defaultTargetPlatform));

  /// O que a consulta respondeu, para a tela rolar até lá.
  final _outcomeKey = GlobalKey();

  VehicleType _type = VehicleType.carro;
  FipeItem? _brand;
  FipeItem? _model;
  FipeItem? _year;

  bool _loading = false;
  bool _failed = false;
  FipePriceResult? _result;

  /// Cresce a cada consulta e a cada troca de escolha: a resposta que chega com
  /// um número velho é de outro carro, e é descartada.
  int _request = 0;

  @override
  void dispose() {
    if (widget.banners == null) _banners.dispose();
    super.dispose();
  }

  /// Um preço velho embaixo de um modelo novo é um preço errado.
  void _clearResult() {
    _request++;
    _loading = false;
    _failed = false;
    _result = null;
  }

  Future<void> _pickBrand() async {
    final chosen = await showFipePicker(
      context,
      title: 'Qual é a marca?',
      hint: 'Buscar marca',
      current: _brand,
      allowManual: false,
      load: () => (widget.brandsLoader ?? FipeService.brands)(_type),
    );
    if (chosen == null || !mounted) return;

    setState(() {
      _brand = chosen;
      _model = null;
      _year = null;
      _clearResult();
    });
  }

  Future<void> _pickModel() async {
    final brand = _brand;
    if (brand == null) return;

    final chosen = await showFipePicker(
      context,
      title: 'Qual é o modelo?',
      hint: 'Buscar modelo',
      current: _model,
      allowManual: false,
      load: () =>
          (widget.modelsLoader ?? FipeService.models)(_type, brand.code),
    );
    if (chosen == null || !mounted) return;

    setState(() {
      _model = chosen;
      _year = null;
      _clearResult();
    });
  }

  Future<void> _pickYear() async {
    final brand = _brand;
    final model = _model;
    if (brand == null || model == null) return;

    final chosen = await showFipePicker(
      context,
      title: 'Qual é o ano?',
      hint: 'Buscar ano',
      current: _year,
      allowManual: false,
      load: () async {
        final years = await (widget.yearsLoader ?? FipeService.years)(
          _type,
          brand.code,
          model.code,
        );
        // O rótulo troca antes do seletor, para a busca achar "zero km".
        return years
            ?.map((y) => FipeItem(code: y.code, name: fipeYearLabel(y.name)))
            .toList();
      },
    );
    if (chosen == null || !mounted) return;

    setState(() => _year = chosen);
    await _lookUp();
  }

  Future<void> _lookUp() async {
    final brand = _brand;
    final model = _model;
    final year = _year;
    if (brand == null || model == null || year == null) return;

    setState(() {
      _clearResult();
      _loading = true;
    });
    final request = _request;

    final result = await (widget.priceLoader ?? FipeService.price)(
      _type,
      brand.code,
      model.code,
      year.code,
    );
    if (!mounted || request != _request) return;

    Telemetry.instance.log(
      UsageEvent.fipeConsultada(
        type: _type,
        outcome: switch (result) {
          null => FipeOutcome.falha,
          FipePriceResult(price: null) => FipeOutcome.semPreco,
          _ => FipeOutcome.preco,
        },
      ),
    );

    setState(() {
      _loading = false;
      _failed = result == null;
      _result = result;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _showOutcome());
  }

  /// Com o anúncio fixo embaixo, num celular baixo a resposta nasceria escondida
  /// e a consulta pareceria não ter feito nada. Já visível, não rola.
  void _showOutcome() {
    final outcome = _outcomeKey.currentContext;
    if (!mounted || outcome == null) return;
    unawaited(
      Scrollable.ensureVisible(
        outcome,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Tabela FIPE')),
      // O teclado daqui é o da busca da folha: sem isto ele empurraria o banner
      // para cima, atrás dela.
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _typeSelector(),
                    const SizedBox(height: 14),
                    _choices(),
                    const SizedBox(height: 18),
                    ..._outcome(),
                  ],
                ),
              ),
            ),
            // Fora da rolagem: fica no rodapé com ou sem consulta feita, e o
            // preço rola acima dele, nunca por baixo. Sem anúncio, some.
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: FeedBannerSlot(
                key: const Key('fipe-ad'),
                anchorId: 'fipe-ad',
                banners: _banners,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// As abas de vidro do período dos Gráficos e do Resumo.
  Widget _typeSelector() => GlassTabs<VehicleType>(
    key: const Key('fipe-type'),
    keyPrefix: 'fipe-type',
    tabs: const [
      SegmentOption(
        value: VehicleType.carro,
        label: 'Carro',
        keySuffix: 'carro',
      ),
      SegmentOption(value: VehicleType.moto, label: 'Moto', keySuffix: 'moto'),
    ],
    selected: _type,
    onChanged: (type) {
      if (type == _type) return;
      setState(() {
        _type = type;
        // Carro e moto são coleções diferentes na FIPE.
        _brand = null;
        _model = null;
        _year = null;
        _clearResult();
      });
    },
  );

  /// Modelo sem marca e ano sem modelo não têm toque, e dizem por quê, como no
  /// cadastro de veículo.
  Widget _choices() => FormDetailCard(
    rows: [
      FormDetailRow(
        key: const Key('fipe-brand'),
        icon: Icons.sell_outlined,
        label: 'Marca',
        value: _brand == null ? 'Escolher' : Vehicle.brandLabel(_brand!.name),
        muted: _brand == null,
        onTap: () => unawaited(_pickBrand()),
      ),
      FormDetailRow(
        key: const Key('fipe-model'),
        icon: _type == VehicleType.moto
            ? Icons.two_wheeler_outlined
            : Icons.directions_car_outlined,
        label: 'Modelo',
        value:
            _model?.name ??
            (_brand == null ? 'Escolha a marca primeiro' : 'Escolher'),
        muted: _model == null,
        onTap: _brand == null ? null : () => unawaited(_pickModel()),
      ),
      FormDetailRow(
        key: const Key('fipe-year'),
        icon: Icons.calendar_month_outlined,
        label: 'Ano',
        value:
            _year?.name ??
            (_model == null ? 'Escolha o modelo primeiro' : 'Escolher'),
        muted: _year == null,
        onTap: _model == null ? null : () => unawaited(_pickYear()),
      ),
    ],
  );

  /// Antes do ano não há card nenhum: um "R$ 0,00" ali seria lido como preço.
  List<Widget> _outcome() {
    if (_loading) {
      return const [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 40),
          child: Center(
            child: CircularProgressIndicator(key: Key('fipe-loading')),
          ),
        ),
      ];
    }

    if (_failed) {
      return [
        Column(
          key: _outcomeKey,
          children: [
            _message(
              'Não foi possível consultar.',
              key: const Key('fipe-failed'),
              icon: Icons.cloud_off_outlined,
            ),
            TextButton(
              key: const Key('fipe-price-retry'),
              onPressed: () => unawaited(_lookUp()),
              child: const Text('Tentar de novo'),
            ),
          ],
        ),
      ];
    }

    final result = _result;
    if (result == null) return const [];

    final price = result.price;
    if (price == null) {
      return [
        KeyedSubtree(
          key: _outcomeKey,
          child: _message(
            'A FIPE não tem preço para este ano.',
            key: const Key('fipe-no-price'),
            icon: Icons.search_off,
          ),
        ),
      ];
    }

    return [
      _PriceCard(key: _outcomeKey, price: price),
      Padding(
        padding: const EdgeInsets.fromLTRB(6, 12, 6, 0),
        child: Text(
          'Preço médio de referência. O valor de venda muda com o estado do '
          'veículo, os quilômetros e a região.',
          style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700),
        ),
      ),
    ];
  }

  Widget _message(String text, {required Key key, required IconData icon}) =>
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
        child: Column(
          children: [
            Icon(icon, size: 40, color: Colors.grey.shade500),
            const SizedBox(height: 12),
            Text(
              text,
              key: key,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, color: Colors.grey.shade800),
            ),
          ],
        ),
      );
}

class _PriceCard extends StatelessWidget {
  const _PriceCard({super.key, required this.price});

  final FipePrice price;

  @override
  Widget build(BuildContext context) {
    final brand = Vehicle.brandLabel(price.brand);
    const line = TextStyle(
      color: Colors.white,
      fontSize: 14,
      fontWeight: FontWeight.w600,
    );

    return FormHeadCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const FormHeadLabel('Valor na tabela FIPE'),
          const SizedBox(height: 4),
          // Encolhe antes de cortar, com a fonte do sistema aumentada.
          SizedBox(
            width: double.infinity,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                price.value,
                key: const Key('fipe-value'),
                style: FormHeadText.number(38),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text('$brand ${price.model}'.trim(), style: line),
          const SizedBox(height: 2),
          Text(
            [price.year, price.fuel].where((t) => t.isNotEmpty).join(' · '),
            key: const Key('fipe-price-year'),
            style: line,
          ),
          const SizedBox(height: 10),
          Text(
            [
              if (price.fipeCode.isNotEmpty) 'Código ${price.fipeCode}',
              price.referenceMonth,
            ].join(' · '),
            key: const Key('fipe-reference'),
            style: line.copyWith(
              fontSize: 12.5,
              color: Colors.white.withValues(alpha: 0.85),
            ),
          ),
        ],
      ),
    );
  }
}
