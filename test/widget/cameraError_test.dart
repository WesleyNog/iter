import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/packageStyle.dart';
import 'package:iter/widget/cameraError.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// Contraste WCAG de [foreground] sobre [background], com a transparência do
/// primeiro já misturada no segundo — `computeLuminance` ignora o alfa.
double _contrast(Color foreground, Color background) {
  final front = Color.alphaBlend(foreground, background).computeLuminance();
  final back = background.computeLuminance();
  final light = front > back ? front : back;
  final dark = front > back ? back : front;
  return (light + 0.05) / (dark + 0.05);
}

/// Quantas vezes cada botão chamou quem montou a tela.
class _Calls {
  int settings = 0;
  int retry = 0;
  int back = 0;
}

/// A tela sobre o preto da câmera, como o leitor a monta, no sistema
/// [platform].
Future<_Calls> _pump(
  WidgetTester tester,
  CameraProblem problem, {
  TargetPlatform platform = TargetPlatform.android,
  double scale = 1,
  Size size = const Size(390, 560),
}) async {
  final calls = _Calls();
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(platform: platform),
      home: MediaQuery(
        data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
        child: Scaffold(
          backgroundColor: ReaderTone.background,
          body: Center(
            child: SizedBox.fromSize(
              size: size,
              child: CameraErrorView(
                problem: problem,
                onOpenSettings: () => calls.settings++,
                onRetry: () => calls.retry++,
                onBack: () => calls.back++,
              ),
            ),
          ),
        ),
      ),
    ),
  );
  // O `MaterialApp` anima a troca de tema, e a plataforma só muda na metade
  // da animação: sem esperar, a segunda montagem ainda diria "Android".
  await tester.pumpAndSettle();
  return calls;
}

/// Todo texto desenhado na tela, botões incluídos.
List<String> _texts(WidgetTester tester) => tester
    .widgetList<RichText>(find.byType(RichText))
    .map((text) => text.text.toPlainText())
    .toList();

void main() {
  group('cameraProblemOf', () {
    test('a permissão negada é "denied"', () {
      expect(
        cameraProblemOf(MobileScannerErrorCode.permissionDenied),
        CameraProblem.denied,
      );
    });

    test('sem câmera que o leitor use é "unsupported"', () {
      expect(
        cameraProblemOf(MobileScannerErrorCode.unsupported),
        CameraProblem.unsupported,
      );
    });

    test('todo o resto é "failed"', () {
      final rest = MobileScannerErrorCode.values.where(
        (code) =>
            code != MobileScannerErrorCode.permissionDenied &&
            code != MobileScannerErrorCode.unsupported,
      );
      // O erro genérico e os do controller estão entre eles: um código que o
      // plugin acrescente cai aqui, com "Tentar de novo", e não numa tela
      // que mande abrir os ajustes à toa.
      expect(rest, contains(MobileScannerErrorCode.genericError));
      expect(rest, contains(MobileScannerErrorCode.controllerInitializing));
      for (final code in rest) {
        expect(cameraProblemOf(code), CameraProblem.failed, reason: code.name);
      }
    });
  });

  group('CameraErrorView', () {
    testWidgets('negada: "Sem acesso à câmera", Abrir ajustes e Voltar', (
      tester,
    ) async {
      final calls = await _pump(tester, CameraProblem.denied);

      expect(find.text('Sem acesso à câmera'), findsOneWidget);
      expect(find.byKey(const ValueKey('abrir-ajustes')), findsOneWidget);
      expect(find.byKey(const ValueKey('voltar')), findsOneWidget);
      // Tentar de novo sem mudar a permissão daria no mesmo erro.
      expect(find.byKey(const ValueKey('tentar-de-novo')), findsNothing);
      expect(find.text('Abrir ajustes'), findsOneWidget);
      expect(find.text('Voltar'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('abrir-ajustes')));
      await tester.tap(find.byKey(const ValueKey('voltar')));
      expect(calls.settings, 1);
      expect(calls.back, 1);
      expect(calls.retry, 0);
    });

    testWidgets('sem suporte: "Câmera indisponível" e só Voltar', (
      tester,
    ) async {
      final calls = await _pump(tester, CameraProblem.unsupported);

      expect(find.text('Câmera indisponível'), findsOneWidget);
      expect(find.byKey(const ValueKey('voltar')), findsOneWidget);
      // Nem os ajustes nem uma nova tentativa dão câmera a quem não tem.
      expect(find.byKey(const ValueKey('abrir-ajustes')), findsNothing);
      expect(find.byKey(const ValueKey('tentar-de-novo')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('voltar')));
      expect(calls.back, 1);
      expect(calls.settings + calls.retry, 0);
    });

    testWidgets('falha: "A câmera não abriu", Tentar de novo e Voltar', (
      tester,
    ) async {
      final calls = await _pump(tester, CameraProblem.failed);

      expect(find.text('A câmera não abriu'), findsOneWidget);
      expect(find.byKey(const ValueKey('tentar-de-novo')), findsOneWidget);
      expect(find.byKey(const ValueKey('voltar')), findsOneWidget);
      // A permissão está dada: os ajustes não têm o que resolver.
      expect(find.byKey(const ValueKey('abrir-ajustes')), findsNothing);
      expect(find.text('Tentar de novo'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('tentar-de-novo')));
      await tester.tap(find.byKey(const ValueKey('voltar')));
      expect(calls.retry, 1);
      expect(calls.back, 1);
      expect(calls.settings, 0);
    });

    testWidgets('a dica da câmera negada é a do sistema em que roda', (
      tester,
    ) async {
      final android = cameraDeniedMessage(TargetPlatform.android).hint!;
      final ios = cameraDeniedMessage(TargetPlatform.iOS).hint!;
      // O caminho nos ajustes não é o mesmo nos dois.
      expect(android, isNot(ios));

      await _pump(tester, CameraProblem.denied);
      expect(find.text(android), findsOneWidget);
      expect(find.text(ios), findsNothing);

      await _pump(tester, CameraProblem.denied, platform: TargetPlatform.iOS);
      expect(find.text(ios), findsOneWidget);
      expect(find.text(android), findsNothing);
    });

    testWidgets('nenhum texto com "permission", nem o erro do plugin', (
      tester,
    ) async {
      final pluginMessages = {
        for (final code in MobileScannerErrorCode.values) code.message,
      };
      for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
        for (final problem in CameraProblem.values) {
          await _pump(tester, problem, platform: platform);
          final texts = _texts(tester);
          final where = '${problem.name} em ${platform.name}';

          expect(texts, isNotEmpty, reason: where);
          for (final text in texts) {
            expect(
              text.toLowerCase(),
              isNot(contains('permission')),
              reason: where,
            );
            for (final message in pluginMessages) {
              expect(text, isNot(contains(message)), reason: where);
            }
          }
        }
      }
    });

    testWidgets('com a fonte no máximo e pouco espaço, rola em vez de '
        'estourar', (tester) async {
      for (final problem in CameraProblem.values) {
        await _pump(tester, problem, scale: 3, size: const Size(320, 300));

        expect(tester.takeException(), isNull, reason: problem.name);
        // A causa, e não a largura do texto: o "Voltar" mora dentro de algo
        // que rola, então o que não couber acima do painel ainda se alcança.
        expect(
          find.ancestor(
            of: find.byKey(const ValueKey('voltar')),
            matching: find.byType(Scrollable),
          ),
          findsOneWidget,
          reason: problem.name,
        );
      }
    });
  });

  test('a tinta da tela de erro se lê no preto da câmera', () {
    // Não é a do vidro claro: preto sobre o preto da câmera some.
    expect(ReaderTone.cameraInk, isNot(ReaderTone.ink));
    expect(
      _contrast(ReaderTone.cameraInk, ReaderTone.background),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      _contrast(ReaderTone.cameraInkSoft, ReaderTone.background),
      greaterThanOrEqualTo(4.5),
    );
  });
}
