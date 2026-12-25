import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iter/model/vehicle.dart';
import 'package:iter/screens/fipeScreen.dart';
import 'package:iter/services/feedBanners.dart';
import 'package:iter/services/fipe.dart';
import 'package:iter/widget/fipePicker.dart';

import '../support/fakeUsageSink.dart';

const _price = FipePrice(
  value: r'R$ 78.450,00',
  brand: 'VW - VolksWagen',
  model: 'Polo Track 1.0 Flex 12V 5p',
  year: '2024',
  fuel: 'Flex',
  fipeCode: '005540-9',
  referenceMonth: 'dezembro de 2026',
);

class _FakeBanner implements LoadedBanner {
  @override
  Widget get view => const ColoredBox(key: Key('banner'), color: Colors.orange);

  @override
  double get height => 90;

  @override
  void dispose() {}
}

/// Banners falsos, criados dentro do teste. [requests] guarda as larguras
/// pedidas; [filled] falso é o pedido que volta sem anúncio.
FeedBanners _fakeBanners({List<int>? requests, bool filled = true}) {
  final banners = FeedBanners(
    unitId: 'teste',
    load: ({required unitId, required width, required maxHeight}) async {
      requests?.add(width);
      return filled ? _FakeBanner() : null;
    },
  );
  addTearDown(banners.dispose);
  return banners;
}

typedef _PriceLoader =
    Future<FipePriceResult?> Function(VehicleType, String, String, String);

Future<void> _pump(
  WidgetTester tester, {
  _PriceLoader? price,
  double textScale = 1,
  FeedBanners? banners,
}) => tester.pumpWidget(
  MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(textScale)),
      child: child!,
    ),
    home: FipeScreen(
      banners: banners ?? _fakeBanners(),
      brandsLoader: (type) async => type == VehicleType.moto
          ? const [FipeItem(code: '80', name: 'HONDA')]
          : const [
              FipeItem(code: '59', name: 'VW - VolksWagen'),
              FipeItem(code: '21', name: 'Fiat'),
            ],
      modelsLoader: (_, _) async => const [
        FipeItem(code: '10176', name: 'Polo Track'),
        FipeItem(code: '1', name: 'Gol'),
      ],
      yearsLoader: (_, _, _) async => const [
        FipeItem(code: '2024-5', name: '2024 Flex'),
        FipeItem(code: '32000-5', name: '32000 Flex'),
      ],
      priceLoader: price ?? (_, _, _, _) async => const FipePriceResult(_price),
    ),
  ),
);

Future<void> _pick(WidgetTester tester, String row, String option) async {
  await tester.ensureVisible(find.byKey(Key(row)));
  // Sem `pumpAndSettle`: com o preço pendente, o progresso gira para sempre,
  // inclusive atrás do seletor aberto.
  await tester.tap(find.byKey(Key(row)));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.tap(find.widgetWithText(ListTile, option));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

Future<void> _pickAll(WidgetTester tester, {String year = '2024 Flex'}) async {
  await _pick(tester, 'fipe-brand', 'VW - VolksWagen');
  await _pick(tester, 'fipe-model', 'Polo Track');
  await _pick(tester, 'fipe-year', year);
}

void main() {
  testWidgets('escolher o ano consulta uma vez, com os códigos escolhidos', (
    tester,
  ) async {
    final uso = await fakeTelemetry(tester);
    final calls = <String>[];
    await _pump(
      tester,
      price: (type, brand, model, year) async {
        calls.add('${type.name}/$brand/$model/$year');
        return const FipePriceResult(_price);
      },
    );
    expect(find.byKey(const Key('fipe-value')), findsNothing);
    expect(find.textContaining(r'R$'), findsNothing);

    await _pickAll(tester);

    expect(calls, ['carro/59/10176/2024-5']);
    expect(uso.events.single.$1, 'fipe_consultada');
    expect(uso.events.single.$2, {'tipo': 'carro', 'resultado': 'preco'});
    expect(find.text(r'R$ 78.450,00'), findsOneWidget);
    expect(find.text('2024 · Flex'), findsOneWidget);
    expect(find.text('Código 005540-9 · dezembro de 2026'), findsOneWidget);
  });

  testWidgets('o ano 32000 aparece como zero km e consulta o código dele', (
    tester,
  ) async {
    String? asked;
    await _pump(
      tester,
      price: (_, _, _, year) async {
        asked = year;
        return const FipePriceResult(_price);
      },
    );
    await _pickAll(tester, year: 'Zero km Flex');

    expect(asked, '32000-5');
    expect(find.textContaining('32000'), findsNothing);
  });

  testWidgets('trocar o modelo limpa o ano e o preço', (tester) async {
    await _pump(tester);
    await _pickAll(tester);
    await _pick(tester, 'fipe-model', 'Gol');

    expect(find.byKey(const Key('fipe-value')), findsNothing);
    expect(find.text('2024 Flex'), findsNothing);
  });

  testWidgets('trocar a marca limpa o modelo e o preço', (tester) async {
    await _pump(tester);
    await _pickAll(tester);
    await _pick(tester, 'fipe-brand', 'Fiat');

    expect(find.byKey(const Key('fipe-value')), findsNothing);
    expect(find.text('Polo Track'), findsNothing);
    expect(find.text('Escolha o modelo primeiro'), findsOneWidget);
  });

  testWidgets('trocar para moto limpa tudo e lista as motos', (tester) async {
    await _pump(tester);
    await _pickAll(tester);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Moto'));
    await tester.tap(find.text('Moto'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('fipe-value')), findsNothing);
    expect(find.text('Escolha a marca primeiro'), findsOneWidget);

    await tester.tap(find.byKey(const Key('fipe-brand')));
    await tester.pumpAndSettle();
    expect(find.text('HONDA'), findsOneWidget);
    expect(find.text('Fiat'), findsNothing);
  });

  testWidgets('a resposta de um carro que já não é o escolhido não aparece', (
    tester,
  ) async {
    final slow = Completer<FipePriceResult?>();
    await _pump(tester, price: (_, _, _, _) => slow.future);
    await _pickAll(tester);
    expect(find.byKey(const Key('fipe-loading')), findsOneWidget);

    await _pick(tester, 'fipe-model', 'Gol');
    slow.complete(const FipePriceResult(_price));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('fipe-value')), findsNothing);
    expect(find.byKey(const Key('fipe-loading')), findsNothing);
  });

  testWidgets('falha oferece tentar de novo, e a nova resposta vale', (
    tester,
  ) async {
    var calls = 0;
    await _pump(
      tester,
      price: (_, _, _, _) async =>
          ++calls == 1 ? null : const FipePriceResult(_price),
    );
    await _pickAll(tester);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('fipe-failed')), findsOneWidget);
    expect(find.byKey(const Key('fipe-no-price')), findsNothing);

    await tester.tap(find.byKey(const Key('fipe-price-retry')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('fipe-value')), findsOneWidget);
  });

  testWidgets('sem preço na FIPE não é falha, e não manda tentar de novo', (
    tester,
  ) async {
    final uso = await fakeTelemetry(tester);
    await _pump(
      tester,
      price: (_, _, _, _) async => const FipePriceResult(null),
    );
    await _pickAll(tester);
    expect(uso.events.single.$2['resultado'], 'sem_preco');

    expect(find.byKey(const Key('fipe-no-price')), findsOneWidget);
    expect(find.byKey(const Key('fipe-price-retry')), findsNothing);
  });

  testWidgets('aqui não se digita o veículo; no cadastro, sim', (tester) async {
    await _pump(tester);
    await tester.tap(find.byKey(const Key('fipe-brand')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('fipe-search')), findsOneWidget);
    expect(find.byKey(const Key('fipe-manual')), findsNothing);

    // O padrão do seletor, que é o que o cadastro usa.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showFipePicker(
              context,
              title: 'Marca',
              hint: 'Buscar',
              load: () async => const [],
            ),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('fipe-manual')), findsOneWidget);
  });

  testWidgets('a busca ignora acento, e o toque escolhe e fecha', (
    tester,
  ) async {
    FipeItem? chosen;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => chosen = await showFipePicker(
              context,
              title: 'Qual é a marca?',
              hint: 'Buscar marca',
              current: const FipeItem(code: '13', name: 'Citroën'),
              load: () async => const [
                FipeItem(code: '13', name: 'Citroën'),
                FipeItem(code: '21', name: 'Fiat'),
              ],
            ),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();

    // Só o que está valendo vem marcado, e sem caixa de marcar.
    ListTile row(String name) =>
        tester.widget<ListTile>(find.widgetWithText(ListTile, name));
    expect(row('Citroën').selected, isTrue);
    expect(row('Fiat').selected, isFalse);
    expect(find.byType(Checkbox), findsNothing);

    await tester.enterText(find.byKey(const Key('fipe-search')), 'citroen');
    await tester.pumpAndSettle();
    expect(find.text('Fiat'), findsNothing);

    await tester.tap(find.widgetWithText(ListTile, 'Citroën'));
    await tester.pumpAndSettle();
    expect(chosen?.code, '13');
    expect(find.byKey(const Key('fipe-search')), findsNothing);
  });

  testWidgets('o anúncio fica no rodapé, com ou sem consulta, num pedido só', (
    tester,
  ) async {
    final requests = <int>[];
    await _pump(tester, banners: _fakeBanners(requests: requests));
    await tester.pumpAndSettle();

    final before = tester.getRect(find.byKey(const Key('banner')));
    expect(find.text('PUBLICIDADE'), findsOneWidget);

    await _pickAll(tester);
    await tester.pumpAndSettle();
    await _pick(tester, 'fipe-year', 'Zero km Flex');
    await tester.pumpAndSettle();

    expect(tester.getRect(find.byKey(const Key('banner'))), before);
    // A tela do teste tem 800 de largura: menos as margens e a borda.
    expect(requests, [800 - 32 - 2]);
  });

  testWidgets('num celular baixo, a tela rola até o preço, acima do anúncio', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await _pump(tester);
    await _pickAll(tester);
    await tester.pumpAndSettle();

    final value = tester.getRect(find.byKey(const Key('fipe-value')));
    final reference = tester.getRect(find.byKey(const Key('fipe-reference')));
    final ad = tester.getRect(find.byKey(const Key('fipe-ad')));
    expect(value.top, greaterThan(kToolbarHeight));
    expect(reference.bottom, lessThan(ad.top));
  });

  testWidgets('sem anúncio, o rodapé some inteiro', (tester) async {
    await _pump(tester, banners: _fakeBanners(filled: false));
    await tester.pumpAndSettle();

    expect(find.text('PUBLICIDADE'), findsNothing);
    expect(tester.getSize(find.byKey(const Key('fipe-ad'))).height, 0);
  });

  testWidgets('com a fonte do sistema a 2x nada transborda', (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await _pump(tester, textScale: 2);
    await _pickAll(tester);

    expect(find.byKey(const Key('fipe-value')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
