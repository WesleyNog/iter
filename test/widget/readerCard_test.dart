import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/packageLabel.dart';
import 'package:iter/Utils/packageSession.dart';
import 'package:iter/widget/glassSurface.dart';
import 'package:iter/widget/packageCounterBar.dart';
import 'package:iter/widget/readerCard.dart';

/// Um envio inventado: nenhum dado de etiqueta.
const _id = '40000000001';

/// Uma leitura com a evidência pedida. Só nomes da lista.
LabelRead _read({
  PackageType? type = PackageType.residencial,
  String? bairro,
  String? raw,
  String? otherCity,
  String? cepBairro,
  bool confirmed = false,
}) => LabelRead(
  shipmentId: _id,
  type: type,
  bairro: bairro,
  rawBairro: raw ?? otherCity ?? bairro,
  otherCityBairro: otherCity,
  cepBairro: cepBairro,
  streetConfirmed: confirmed,
);

PackageEntry _entry({
  PackageType? type = PackageType.residencial,
  String? bairro,
  String? raw,
  String? otherCity,
  String? cepBairro,
  bool confirmed = false,
}) => PackageEntry.fromRead(
  _read(
    type: type,
    bairro: bairro,
    raw: raw,
    otherCity: otherCity,
    cepBairro: cepBairro,
    confirmed: confirmed,
  ),
);

/// O bairro que o entregador escolheu, por cima do lido.
PackageEntry _manual() {
  final session = PackageSession()..add(_read(bairro: 'Papicu'));
  expect(session.setBairro(_id, 'Pici'), isTrue);
  return session[_id]!;
}

Future<List<String>> _pump(
  WidgetTester tester,
  ReaderCardData data, {
  double scale = 1,
  double width = 366,
}) async {
  final countedAgain = <String>[];
  await tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: const Size(390, 844),
          textScaler: TextScaler.linear(scale),
        ),
        child: Scaffold(
          body: Center(
            // Por padrão, a largura da tela de 390 menos a margem do cartão.
            child: SizedBox(
              width: width,
              child: ReaderCard(data: data, onCountAgain: countedAgain.add),
            ),
          ),
        ),
      ),
    ),
  );
  return countedAgain;
}

Finder _inCard(Finder matching) => find.descendant(
  of: find.byKey(const ValueKey('cartao')),
  matching: matching,
);

/// Os seis estados, e o "lido" nas três ênfases — o A cheio, com "AGÊNCIA", e
/// o C com a linha de alerta, que é a mais longa.
final _states = <String, ReaderCardData Function()>{
  'idle': () => const ReaderCardData.idle(),
  'reading': () => const ReaderCardData.reading(_id),
  'read R': () => ReaderCardData.read(_entry(bairro: 'Papicu')),
  'read A': () =>
      ReaderCardData.read(_entry(type: PackageType.agencia, bairro: 'Papicu')),
  'read C em conflito': () => ReaderCardData.read(
    _entry(type: PackageType.comercial, bairro: 'Papicu', cepBairro: 'Pici'),
  ),
  'repeated': () => ReaderCardData.repeated(_entry(bairro: 'Papicu')),
  'removed': () => const ReaderCardData.removed(_id),
  'rejected': () => const ReaderCardData.rejected(),
};

void main() {
  group('lendo', () {
    testWidgets('"lendo" e o final do envio aparecem', (tester) async {
      await _pump(tester, const ReaderCardData.reading(_id));

      expect(_inCard(find.text('…00001')), findsOneWidget);
      expect(_inCard(find.text('lendo a etiqueta')), findsOneWidget);
    });

    testWidgets('o badge é a ampulheta, parada', (tester) async {
      await _pump(tester, const ReaderCardData.reading(_id));

      final badge = tester.widget<PackageTypeBadge>(
        _inCard(find.byType(PackageTypeBadge)),
      );
      expect(badge.pending, isTrue);
      expect(badge.type, isNull);
      // Um spinner prenderia o `pumpAndSettle` da tela inteira, enquanto o
      // OCR estivesse em voo.
      expect(find.byType(ProgressIndicator), findsNothing);
      await tester.pumpAndSettle();
    });
  });

  group('lido', () {
    testWidgets('a letra, o bairro, o final do envio e a origem', (
      tester,
    ) async {
      await _pump(tester, ReaderCardData.read(_entry(bairro: 'Papicu')));

      final badge = tester.widget<PackageTypeBadge>(
        _inCard(find.byType(PackageTypeBadge)),
      );
      expect(badge.type, PackageType.residencial);
      expect(badge.pending, isFalse);
      expect(_inCard(find.text('Papicu')), findsOneWidget);
      expect(_inCard(find.text('…00001')), findsOneWidget);
      expect(_inCard(find.text('lido na etiqueta')), findsOneWidget);
    });

    testWidgets('sem bairro diz "Sem bairro"', (tester) async {
      await _pump(tester, ReaderCardData.read(_entry(raw: 'Água Fria')));

      expect(_inCard(find.text('Sem bairro')), findsOneWidget);
    });

    testWidgets('num conflito, os dois nomes como pergunta', (tester) async {
      await _pump(
        tester,
        ReaderCardData.read(_entry(bairro: 'Papicu', cepBairro: 'Pici')),
      );

      expect(_inCard(find.text('Papicu ou Pici?')), findsOneWidget);
    });

    testWidgets('o A diz AGÊNCIA, em caixa alta', (tester) async {
      await _pump(
        tester,
        ReaderCardData.read(
          _entry(type: PackageType.agencia, bairro: 'Papicu'),
        ),
      );

      expect(_inCard(find.text('AGÊNCIA · Papicu')), findsOneWidget);
    });

    group('cada linha de origem aparece', () {
      final cases = <String, (PackageEntry Function(), String)>{
        'lido na etiqueta': (
          () => _entry(bairro: 'Papicu'),
          'lido na etiqueta',
        ),
        'etiqueta e CEP iguais': (
          () => _entry(bairro: 'Papicu', cepBairro: 'Papicu'),
          'etiqueta e CEP · confirmado',
        ),
        'pelo CEP, com a rua': (
          () => _entry(cepBairro: 'Pici', confirmed: true),
          'pelo CEP · confirmado pela rua',
        ),
        'pelo CEP, sem a rua': (
          () => _entry(cepBairro: 'Pici'),
          'pelo CEP · sem confirmação',
        ),
        'etiqueta e CEP diferentes': (
          () => _entry(bairro: 'Papicu', cepBairro: 'Pici'),
          'etiqueta e CEP discordam',
        ),
        'escolhido à mão': (_manual, 'escolhido por você'),
        'lido fora da lista': (
          () => _entry(raw: 'Água Fria'),
          'lido "Água Fria", fora da lista',
        ),
        'lido de outra cidade': (
          () => _entry(otherCity: 'Cocó'),
          'lido "Cocó", de outra cidade',
        ),
        'nada lido': (() => _entry(), 'endereço ilegível'),
      };

      for (final MapEntry(key: name, value: (build, line)) in cases.entries) {
        testWidgets(name, (tester) async {
          await _pump(tester, ReaderCardData.read(build()));

          expect(_inCard(find.text(line)), findsOneWidget);
        });
      }
    });
  });

  testWidgets('já lido diz "Já lido" com o bairro', (tester) async {
    await _pump(tester, ReaderCardData.repeated(_entry(bairro: 'Papicu')));

    expect(_inCard(find.text('Já lido · Papicu')), findsOneWidget);
    expect(_inCard(find.text('…00001')), findsOneWidget);
  });

  testWidgets('tirado da carga oferece "Contar de novo", com o envio', (
    tester,
  ) async {
    final countedAgain = await _pump(tester, const ReaderCardData.removed(_id));

    expect(_inCard(find.text('Tirado da carga · …00001')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('contar-de-novo')));

    expect(countedAgain, [_id]);
  });

  testWidgets('código recusado diz que não é etiqueta do Mercado Livre', (
    tester,
  ) async {
    await _pump(tester, const ReaderCardData.rejected());

    expect(
      _inCard(find.text('Não é etiqueta do Mercado Livre')),
      findsOneWidget,
    );
  });

  group('a superfície segue a ênfase', () {
    /// O véu sobre o vidro: a causa de "cheio", "véu" e "nada", pelo que o
    /// widget declara — nunca pela cor do pixel.
    Color layer(WidgetTester tester, ChipEmphasis emphasis) => tester
        .widget<ColoredBox>(
          _inCard(find.byKey(ValueKey('cartao-${emphasis.name}'))),
        )
        .color;

    testWidgets('o A é cheio', (tester) async {
      final data = ReaderCardData.read(
        _entry(type: PackageType.agencia, bairro: 'Papicu'),
      );
      await _pump(tester, data);

      expect(data.emphasis, ChipEmphasis.forte);
      expect(layer(tester, ChipEmphasis.forte).a, 1);
    });

    testWidgets('o C tem véu', (tester) async {
      final data = ReaderCardData.read(
        _entry(type: PackageType.comercial, bairro: 'Papicu'),
      );
      await _pump(tester, data);

      expect(data.emphasis, ChipEmphasis.alerta);
      expect(layer(tester, ChipEmphasis.alerta).a, inExclusiveRange(0, 0.5));
    });

    final plain = <String, ReaderCardData Function()>{
      'R': () => ReaderCardData.read(_entry(bairro: 'Papicu')),
      '?': () => ReaderCardData.read(_entry(type: null, bairro: 'Papicu')),
      // O "Já lido" não repete o alarme do A: não é uma leitura nova.
      'Já lido de um A': () => ReaderCardData.repeated(
        _entry(type: PackageType.agencia, bairro: 'Papicu'),
      ),
      'idle': () => const ReaderCardData.idle(),
      'lendo': () => const ReaderCardData.reading(_id),
      'tirado': () => const ReaderCardData.removed(_id),
      'recusado': () => const ReaderCardData.rejected(),
    };

    for (final MapEntry(key: name, value: build) in plain.entries) {
      testWidgets('$name fica no vidro, sem cor', (tester) async {
        final data = build();
        await _pump(tester, data);

        expect(data.emphasis, ChipEmphasis.normal);
        expect(layer(tester, ChipEmphasis.normal).a, 0);
      });
    }

    testWidgets('todo estado é vidro sem segundo desfoque', (tester) async {
      // Sobre o fosco da mira, um segundo filtro reamostraria a câmera a
      // cada quadro.
      for (final build in _states.values) {
        await _pump(tester, build());

        final glass = tester.widget<GlassSurface>(
          find.descendant(
            of: find.byType(ReaderCard),
            matching: find.byType(GlassSurface),
          ),
        );
        expect(glass.blur, 0);
        expect(_inCard(find.byType(BackdropFilter)), findsNothing);
      }
    });
  });

  group('altura fixa', () {
    testWidgets('título e subtítulo em uma linha cada, em todo estado', (
      tester,
    ) async {
      // A causa da altura fixa, que vale com qualquer fonte: nenhum texto do
      // cartão quebra linha.
      for (final MapEntry(key: name, value: build) in _states.entries) {
        await _pump(tester, build());

        final texts = tester.widgetList<Text>(_inCard(find.byType(Text)));
        expect(texts.length, greaterThanOrEqualTo(2), reason: name);
        for (final text in texts) {
          expect(text.maxLines, 1, reason: '$name: "${text.data}"');
        }
      }
    });

    for (final scale in [1.0, 2.0, 3.0]) {
      testWidgets('a mesma nos seis estados, com fonte $scale×', (
        tester,
      ) async {
        // Se a altura mudasse com o que o cartão diz, a mira pularia
        // enquanto o entregador mira.
        final heights = <String, double>{};
        for (final MapEntry(key: name, value: build) in _states.entries) {
          await _pump(tester, build(), scale: scale);
          expect(tester.takeException(), isNull, reason: name);
          heights[name] = tester
              .getSize(find.byKey(const ValueKey('cartao')))
              .height;
        }

        expect(heights.values.toSet(), hasLength(1), reason: '$heights');
        expect(heights.values.first, greaterThanOrEqualTo(48));
      });
    }
  });

  group('fonte grande numa tela estreita', () {
    /// Uma tela de 360 de largura — a de um Android comum — menos a margem
    /// do cartão.
    const narrow = 336.0;

    testWidgets('com a fonte 3×, numa largura de 336, nenhum estado estoura', (
      tester,
    ) async {
      for (final MapEntry(key: name, value: build) in _states.entries) {
        await _pump(tester, build(), scale: 3, width: narrow);

        expect(tester.takeException(), isNull, reason: name);
      }
    });

    testWidgets('o final do envio tem largura máxima e encolhe dentro dela, '
        'como o "Contar de novo"', (tester) async {
      // A causa, que vale com qualquer fonte: o item da direita nunca pede
      // mais que a largura dele, e o texto encolhe em vez de empurrar o
      // título para fora do cartão.
      await _pump(
        tester,
        ReaderCardData.read(_entry(bairro: 'Papicu')),
        scale: 3,
        width: narrow,
      );

      final tail = find.byKey(const ValueKey('final-do-envio'));
      final box = tester.widget<ConstrainedBox>(tail);
      expect(box.constraints.maxWidth, lessThan(double.infinity));

      final fitted = find.descendant(
        of: tail,
        matching: find.byType(FittedBox),
      );
      expect(tester.widget<FittedBox>(fitted).fit, BoxFit.scaleDown);
      expect(
        find.descendant(of: fitted, matching: find.text('…00001')),
        findsOneWidget,
      );
    });
  });

  testWidgets('o vidro é o de superfície com texto', (tester) async {
    // Mais branco que o de ícone, para a letra se ler sobre a câmera: o
    // ~0,75 que o próprio GlassSurface recomenda. A decisão final do vidro é
    // no aparelho (checkpoint C).
    await _pump(tester, const ReaderCardData.idle());

    final glass = tester.widget<GlassSurface>(
      find.descendant(
        of: find.byType(ReaderCard),
        matching: find.byType(GlassSurface),
      ),
    );
    expect(glass.opacity, 0.75);
    expect(glass.opacity, greaterThan(GlassSurface.defaultOpacity));
  });
}
