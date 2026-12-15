import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/cepTable.dart';
import 'package:iter/model/newRouteModal.dart';
import 'package:iter/screens/packageReader.dart';
import 'package:iter/services/textReader.dart';
import 'package:iter/widget/packageReview.dart';
import 'package:iter/widget/scanFrame.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

// A tela montada, com a câmera de mentira. Nada aqui vem de etiqueta: os
// envios, o endereço e o JPEG são inventados.

/// Um iPhone de 390×844, com a barra de status e a de início.
const _view = Size(390, 844);
const _statusBar = 47.0;
const _homeBar = 34.0;

/// O quadro em pé que a câmera de mentira devolve.
const _frame = Size(1080, 1920);

/// Quatro bytes de JPEG vazio: o leitor só os escreve no arquivo temporário,
/// e o OCR é o canal simulado.
final _jpeg = Uint8List.fromList(const [0xFF, 0xD8, 0xFF, 0xD9]);

const _a = '40000000001';
const _b = '40000000002';
const _c = '40000000003';
const _d = '40000000004';

/// A câmera de mentira, **estendida** como no teste do próprio
/// `mobile_scanner` 7.4.0: conta os `start` e os `stop`, pode falhar ao
/// ligar, e entrega as capturas que o teste mandar.
class _FakeScanner extends MobileScannerPlatform {
  final _captures = StreamController<BarcodeCapture?>.broadcast();

  int starts = 0;
  int stops = 0;

  /// O que o próximo `start` lança — a permissão negada, ou outra falha.
  MobileScannerException? failure;

  void show(BarcodeCapture capture) => _captures.add(capture);

  @override
  Stream<BarcodeCapture?> get barcodesStream => _captures.stream;

  @override
  Stream<TorchState> get torchStateStream => const Stream.empty();

  @override
  Stream<double> get zoomScaleStateStream => const Stream.empty();

  @override
  Future<MobileScannerViewAttributes> start(StartOptions startOptions) async {
    starts++;
    if (failure case final failure?) throw failure;
    return const MobileScannerViewAttributes(
      cameraDirection: CameraFacing.back,
      currentTorchMode: TorchState.off,
      size: _frame,
      numberOfCameras: 1,
    );
  }

  @override
  Future<void> stop() async => stops++;

  @override
  Future<void> toggleTorch() async {}

  @override
  Future<void> updateScanWindow(Rect? window) async {}

  @override
  Widget buildCameraView() => const ColoredBox(color: Colors.black);

  @override
  Future<void> dispose() async {}
}

MobileScannerException _error(MobileScannerErrorCode code) =>
    MobileScannerException(errorCode: code);

final _route = NewRouteModal(
  id: 'rota',
  company: Company.mercadolivre,
  dateRoute: '19/11/2026',
  weekday: DateTime.thursday,
  status: StatusRoute.agendado,
  value: 100,
  startAt: DateTime(2026, 11, 19, 8),
  createdAt: '2026-11-19T07:00:00.000',
);

/// O canal `iter/ocr` simulado: [lines] é o que a próxima leitura do quadro
/// devolve, e o recorte da tarja não acha nada.
class _Ocr {
  List<Map<String, Object?>> lines = const [];
  int reads = 0;

  Future<Object?> handle(MethodCall call) async {
    if (call.method != 'read') return const <Object?>[];
    reads++;
    return lines;
  }
}

Map<String, Object?> _line(String text, Rect box) => {
  'text': text,
  'left': box.left,
  'top': box.top,
  'right': box.right,
  'bottom': box.bottom,
  'elements': const <Object?>[],
};

/// Uma etiqueta inteira, com o QR centrado em [qr]: a letra R logo abaixo
/// dele e o endereço, inventado, acima. Lida, ela fica completa — com letra e
/// bairro, sem nada que peça outra olhada.
List<Map<String, Object?>> _completeLabel(Offset qr) => [
  _line(
    'Endereço: Rua Exemplo 100, Papicu',
    Rect.fromLTWH(qr.dx - 300, qr.dy - 400, 600, 30),
  ),
  _line(
    'R',
    Rect.fromCenter(center: qr + const Offset(0, 90), width: 20, height: 20),
  ),
];

/// Só o endereço, inventado, com o QR centrado em [qr]: lida, a etiqueta
/// conta com o [bairro] e sem letra — o "?" que a revisão manda conferir.
List<Map<String, Object?>> _labelWithoutLetter(Offset qr, String bairro) => [
  _line(
    'Endereço: Rua Exemplo 200, $bairro',
    Rect.fromLTWH(qr.dx - 300, qr.dy - 400, 600, 30),
  ),
];

/// Um CEP fictício de Fortaleza, e a tabela de uma linha que o põe em Papicu.
const _cep = '60999001';
const _tsv = '$_cep\tFortaleza\tPapicu\tRua Exemplo\n';

/// A etiqueta de [_completeLabel] com a linha do CEP logo abaixo do endereço:
/// com a tabela, o bairro lido e o do CEP se confirmam.
List<Map<String, Object?>> _labelWithCep(Offset qr) => [
  ..._completeLabel(qr),
  _line('CEP: $_cep', Rect.fromLTWH(qr.dx - 300, qr.dy - 360, 300, 30)),
];

const _qrSide = 120.0;

List<Offset> _square(Offset center) => [
  center + const Offset(-_qrSide / 2, -_qrSide / 2),
  center + const Offset(_qrSide / 2, -_qrSide / 2),
  center + const Offset(_qrSide / 2, _qrSide / 2),
  center + const Offset(-_qrSide / 2, _qrSide / 2),
];

/// No canto de cima do quadro: na tela, fora dela e acima do cartão — fora
/// da mira.
const _outside = Offset(80, 80);

/// O meio da mira desenhada, levado ao quadro pela mesma conta do leitor.
Offset _inside(WidgetTester tester) => coverToFrame(
  tester.getRect(find.byKey(const ValueKey('mira'))),
  frame: _frame,
  view: _view,
).center;

Barcode _qr(String id, Offset center) => Barcode(
  rawValue: '{"id":"$id","t":"lm"}',
  format: BarcodeFormat.qrCode,
  corners: _square(center),
);

BarcodeCapture _capture(List<Barcode> codes, {bool image = false}) =>
    BarcodeCapture(barcodes: codes, size: _frame, image: image ? _jpeg : null);

Finder _key(String key) => find.byKey(ValueKey(key));

Finder _inCard(Finder finder) =>
    find.descendant(of: _key('cartao'), matching: finder);

Finder _inPanel(Finder finder) =>
    find.descendant(of: _key('painel'), matching: finder);

/// Dentro da revisão: o painel, por baixo da folha, tem o seu "A conferir".
Finder _inReview(Finder finder) =>
    find.descendant(of: find.byType(PackageReview), matching: finder);

/// Sem a tabela de CEPs, a não ser que o teste dê uma. Nunca o carregador de
/// verdade: com o asset, ele faria `Isolate.run`, que não termina no
/// `FakeAsync`.
Future<CepTable?> _noTable() async => null;

Future<_FakeScanner> _pump(
  WidgetTester tester, {
  MobileScannerException? failure,
  VoidCallback? onOpenSettings,
  _Ocr? ocr,
  Future<CepTable?> Function() cepTableLoader = _noTable,
}) async {
  tester.view.physicalSize = _view * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(
    top: _statusBar * 3,
    bottom: _homeBar * 3,
  );
  tester.view.viewPadding = const FakeViewPadding(
    top: _statusBar * 3,
    bottom: _homeBar * 3,
  );
  addTearDown(tester.view.reset);

  final scanner = _FakeScanner()..failure = failure;
  MobileScannerPlatform.instance = scanner;

  if (ocr != null) {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      TextReader.channel,
      ocr.handle,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        TextReader.channel,
        null,
      ),
    );
  }

  await tester.pumpWidget(
    MaterialApp(
      home: PackageReader(
        route: _route,
        onOpenSettings: onOpenSettings,
        cepTableLoader: cepTableLoader,
      ),
    ),
  );
  // O `start` que a tela pede depois do primeiro quadro (`autoStart: false`).
  await tester.pump();
  return scanner;
}

/// Uma captura entregue, e o quadro em que ela chega à tela.
///
/// Dois `pump`: a captura atravessa os streams do plugin em microtarefas, e
/// um `pump` sem quadro agendado só as esvazia — o `setState` que elas
/// fazem pede o quadro que o segundo desenha.
Future<void> _show(
  WidgetTester tester,
  _FakeScanner scanner,
  BarcodeCapture capture,
) async {
  scanner.show(capture);
  await tester.pump();
  await tester.pump();
}

/// Deixa a leitura em voo terminar. O arquivo temporário é escrito de
/// verdade, e isso só anda fora do `FakeAsync` (`runAsync`); o resto — o
/// canal simulado e o `setState` — anda no `pump`.
Future<void> _finishReading(WidgetTester tester) async {
  for (var i = 0; i < 200; i++) {
    if (find.text('lendo a etiqueta').evaluate().isEmpty) break;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump();
  }
  await tester.pump();
  expect(find.text('lendo a etiqueta'), findsNothing);
}

/// Mexe no ciclo de vida do app como o sistema faria.
Future<void> _lifecycle(WidgetTester tester, AppLifecycleState state) async {
  tester.binding.handleAppLifecycleStateChanged(state);
  await tester.pump();
}

/// Abre a lista pelo total, tira [id] deslizando, e fecha a folha — com
/// [undo], toca em Desfazer antes de fechar.
Future<void> _removeInList(
  WidgetTester tester,
  String id, {
  bool undo = false,
}) async {
  await tester.tap(_key('total'));
  await tester.pumpAndSettle();
  await tester.drag(_key('pacote-$id'), const Offset(-600, 0));
  await tester.pumpAndSettle();
  if (undo) {
    await tester.tap(find.text('Desfazer'));
    await tester.pumpAndSettle();
  }
  // Fora da folha, na faixa de cima: a barreira fecha a lista.
  await tester.tapAt(const Offset(195, 20));
  await tester.pumpAndSettle();
}

/// Fecha a folha de cima tocando fora dela, na faixa de cima: a barreira.
Future<void> _closeSheet(WidgetTester tester) async {
  await tester.tapAt(const Offset(195, 20));
  await tester.pumpAndSettle();
}

/// Os chips de bairro da revisão, pelo nome.
Finder _bairroChip(String bairro) => find.byWidgetPredicate(
  (widget) =>
      widget is Chip &&
      widget.label is Text &&
      (widget.label as Text).data!.startsWith(bairro),
);

/// Abre a linha de [id] na lista e toca na [letter].
Future<void> _setLetterInList(
  WidgetTester tester,
  String id,
  String letter,
) async {
  await tester.tap(_key('pacote-$id'));
  await tester.pumpAndSettle();
  await tester.tap(_key('letra-$id-$letter'));
  await tester.pumpAndSettle();
}

void main() {
  late MobileScannerPlatform original;

  setUpAll(() => original = MobileScannerPlatform.instance);

  tearDown(() {
    MobileScannerPlatform.instance = original;
    MobileScannerController.resetPlatformSessionOwner();
  });

  group('a câmera', () {
    testWidgets('negada: a tela diz em pt-BR, sem cartão e sem mira', (
      tester,
    ) async {
      await _pump(
        tester,
        failure: _error(MobileScannerErrorCode.permissionDenied),
      );

      expect(find.text('Sem acesso à câmera'), findsOneWidget);
      expect(_key('abrir-ajustes'), findsOneWidget);
      expect(_key('cartao'), findsNothing);
      expect(_key('mira'), findsNothing);
      // Nada lido: sem câmera, o painel não tem o que finalizar.
      expect(_key('painel'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('depois de "Abrir ajustes", a volta ao app religa a câmera', (
      tester,
    ) async {
      var opened = 0;
      final scanner = await _pump(
        tester,
        failure: _error(MobileScannerErrorCode.permissionDenied),
        onOpenSettings: () => opened++,
      );
      expect(scanner.starts, 1);

      await tester.tap(_key('abrir-ajustes'));
      await tester.pump();
      expect(opened, 1);

      await _lifecycle(tester, AppLifecycleState.paused);
      await _lifecycle(tester, AppLifecycleState.resumed);

      expect(scanner.starts, 2);

      // Ainda negada: o toque valeu por uma volta só. O diálogo do Android
      // que essa tentativa abre não a repete.
      await _lifecycle(tester, AppLifecycleState.inactive);
      await _lifecycle(tester, AppLifecycleState.resumed);

      expect(scanner.starts, 2);
    });

    testWidgets('sem o toque em "Abrir ajustes", a volta ao app não religa', (
      tester,
    ) async {
      // O diálogo de permissão do Android causa `inactive` → `resumed`:
      // religar a cada volta o mostraria em laço.
      final scanner = await _pump(
        tester,
        failure: _error(MobileScannerErrorCode.permissionDenied),
      );

      await _lifecycle(tester, AppLifecycleState.paused);
      await _lifecycle(tester, AppLifecycleState.resumed);
      await _lifecycle(tester, AppLifecycleState.inactive);
      await _lifecycle(tester, AppLifecycleState.resumed);

      expect(scanner.starts, 1);
    });

    testWidgets('rodando: sair para o app do ML para a câmera, e voltar a '
        'religa', (tester) async {
      final scanner = await _pump(tester);

      await _lifecycle(tester, AppLifecycleState.inactive);
      await _lifecycle(tester, AppLifecycleState.resumed);

      expect(scanner.stops, 1);
      expect(scanner.starts, 2);
      expect(tester.takeException(), isNull);
    });

    testWidgets('durante a revisão, voltar ao app não religa a câmera', (
      tester,
    ) async {
      final scanner = await _pump(tester);
      await _show(tester, scanner, _capture([_qr(_a, _inside(tester))]));

      await tester.tap(_key('finalizar'));
      await tester.pumpAndSettle();
      expect(scanner.stops, 1);

      await _lifecycle(tester, AppLifecycleState.inactive);
      await _lifecycle(tester, AppLifecycleState.resumed);

      expect(scanner.starts, 1);
    });

    testWidgets('com pacotes lidos, a câmera que não religa deixa o painel: '
        'Finalizar continua, e Voltar pergunta antes de descartar', (
      tester,
    ) async {
      final scanner = await _pump(tester);
      await _show(tester, scanner, _capture([_qr(_a, _inside(tester))]));

      // A volta do app do Mercado Livre, com a câmera falhando ao religar.
      await _lifecycle(tester, AppLifecycleState.inactive);
      scanner.failure = _error(MobileScannerErrorCode.genericError);
      await _lifecycle(tester, AppLifecycleState.resumed);

      expect(find.text('A câmera não abriu'), findsOneWidget);
      expect(_inPanel(_key('finalizar')), findsOneWidget);
      expect(
        tester.widget<FilledButton>(_key('finalizar')).onPressed,
        isNotNull,
      );
      expect(_key('mira'), findsNothing);

      // "Tentar de novo" pede a câmera outra vez.
      await tester.tap(_key('tentar-de-novo'));
      await tester.pump();
      expect(scanner.starts, 3);

      await tester.tap(_key('voltar'));
      await tester.pumpAndSettle();
      expect(find.text('Descartar 1 pacote lido?'), findsOneWidget);
    });

    testWidgets('a câmera que volta do erro não repete o ✓ do último pacote', (
      tester,
    ) async {
      // O ✓ aparece e some sozinho. Com a câmera em erro ele sai da tela; se
      // voltasse com ela, tocaria de novo — um "contou" sem pacote novo.
      bool markVisible() {
        final mark = _key('marca-contou');
        if (mark.evaluate().isEmpty) return false;
        final opacity = tester.widget<Opacity>(
          find.ancestor(of: mark, matching: find.byType(Opacity)).first,
        );
        return opacity.opacity > 0;
      }

      final scanner = await _pump(tester);
      await _show(tester, scanner, _capture([_qr(_a, _inside(tester))]));
      await tester.pump(const Duration(milliseconds: 100));
      expect(markVisible(), isTrue);
      await tester.pump(ScanMark.duration);
      expect(markVisible(), isFalse);

      await _lifecycle(tester, AppLifecycleState.inactive);
      scanner.failure = _error(MobileScannerErrorCode.genericError);
      await _lifecycle(tester, AppLifecycleState.resumed);
      expect(find.text('A câmera não abriu'), findsOneWidget);

      scanner.failure = null;
      await tester.tap(_key('tentar-de-novo'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(_key('mira'), findsOneWidget);
      expect(markVisible(), isFalse);
    });

    testWidgets('a lanterna fica no painel de baixo', (tester) async {
      await _pump(tester);

      expect(_inPanel(_key('lanterna')), findsOneWidget);
    });

    testWidgets('com a fonte do sistema em 3×, a mira fica entre o cartão e '
        'o painel', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final scanner = await _pump(tester);
      await _show(tester, scanner, _capture([_qr(_a, _inside(tester))]));

      final card = tester.getRect(_key('cartao'));
      final panel = tester.getRect(_key('painel'));
      final mira = tester.getRect(_key('mira'));
      expect(mira.top, greaterThanOrEqualTo(card.bottom));
      expect(mira.bottom, lessThanOrEqualTo(panel.top));
      expect(mira.height, greaterThanOrEqualTo(120));
      expect(tester.takeException(), isNull);
    });

    testWidgets('sem AppBar, o voltar de cima passa pelo descarte', (
      tester,
    ) async {
      final scanner = await _pump(tester);
      await _show(tester, scanner, _capture([_qr(_a, _inside(tester))]));

      expect(find.byType(AppBar), findsNothing);
      await tester.tap(_key('voltar'));
      await tester.pumpAndSettle();

      expect(find.text('Descartar 1 pacote lido?'), findsOneWidget);
    });
  });

  group('a leitura', () {
    testWidgets('uma captura sem imagem conta na hora', (tester) async {
      final scanner = await _pump(tester);

      await _show(tester, scanner, _capture([_qr(_a, _inside(tester))]));

      expect(_key('marca-contou'), findsOneWidget);
      expect(_inPanel(find.textContaining('1 pacote')), findsOneWidget);
      expect(_inCard(find.text('…00001')), findsOneWidget);
    });

    testWidgets('o pacote novo aparece "lendo" na hora, sem piscar ✗', (
      tester,
    ) async {
      final scanner = await _pump(tester);

      // Nunca `pumpAndSettle` com a leitura em voo: a escrita do arquivo
      // temporário não termina no `FakeAsync`, e é isso que a segura aqui
      // sem simular o OCR.
      await _show(
        tester,
        scanner,
        _capture([_qr(_a, _inside(tester))], image: true),
      );

      expect(_inCard(find.text('…00001')), findsOneWidget);
      expect(_inCard(find.text('lendo a etiqueta')), findsOneWidget);
      expect(_key('marca-nao-contou'), findsNothing);
      // Ainda não contou: o ✓ e o total esperam a leitura.
      expect(_key('marca-contou'), findsNothing);
      expect(_inPanel(find.textContaining('0 pacotes')), findsOneWidget);
    });

    testWidgets('a outra olhada num pacote já contado não mostra "lendo": o '
        'cartão e os botões de letra ficam', (tester) async {
      final scanner = await _pump(tester);
      // Contado sem imagem: sem letra nem bairro, pede outra olhada.
      await _show(tester, scanner, _capture([_qr(_a, _inside(tester))]));
      expect(_key('escolher-A'), findsOneWidget);

      // A mesma etiqueta, apresentada, agora com imagem: a releitura fica em
      // voo — como no teste acima, sem `pumpAndSettle`.
      await _show(
        tester,
        scanner,
        _capture([_qr(_a, _inside(tester))], image: true),
      );

      expect(find.text('lendo a etiqueta'), findsNothing);
      expect(_inCard(find.text('…00001')), findsOneWidget);
      expect(_key('escolher-A'), findsOneWidget);
      expect(_inPanel(find.textContaining('1 pacote')), findsOneWidget);
    });

    testWidgets('pacote novo ao lado de um incompleto é lido primeiro', (
      tester,
    ) async {
      final scanner = await _pump(tester);
      // A conta sem letra nem bairro: incompleto, apresentado na mira.
      await _show(tester, scanner, _capture([_qr(_a, _inside(tester))]));

      await _show(
        tester,
        scanner,
        _capture([_qr(_a, _inside(tester)), _qr(_b, _outside)], image: true),
      );

      expect(_inCard(find.text('…00002')), findsOneWidget);
      expect(_inCard(find.text('lendo a etiqueta')), findsOneWidget);
    });

    testWidgets('o tirado da carga ainda à vista não toma o cartão do pacote '
        'na mão', (tester) async {
      final scanner = await _pump(tester);
      await _show(tester, scanner, _capture([_qr(_c, _inside(tester))]));
      await _show(tester, scanner, _capture([_qr(_d, _inside(tester))]));
      await _removeInList(tester, _c);

      await _show(
        tester,
        scanner,
        _capture([_qr(_c, _outside), _qr(_d, _inside(tester))]),
      );

      expect(_inCard(find.text('…00004')), findsOneWidget);
      expect(find.textContaining('Tirado da carga'), findsNothing);
      expect(_key('contar-de-novo'), findsNothing);
    });
  });

  group('os botões de letra respondem só pelo pacote do cartão', () {
    testWidgets('A sem letra, depois B com R: os botões saem, e a olhada '
        'em A fora da mira não os traz de volta', (tester) async {
      final ocr = _Ocr();
      final scanner = await _pump(tester, ocr: ocr);
      final inside = _inside(tester);

      await _show(tester, scanner, _capture([_qr(_a, inside)], image: true));
      await _finishReading(tester);
      expect(_key('escolher-A'), findsOneWidget);
      expect(find.text('Letra de …00001'), findsOneWidget);

      ocr.lines = _completeLabel(inside);
      await _show(tester, scanner, _capture([_qr(_b, inside)], image: true));
      // Já no "lendo": o cartão é de B, e a letra pedida era de A.
      expect(_key('escolher-A'), findsNothing);
      await _finishReading(tester);

      expect(_inCard(find.text('Papicu')), findsOneWidget);
      expect(_inCard(find.text('…00002')), findsOneWidget);
      expect(_key('escolher-A'), findsNothing);

      // A, sem letra, foi para a pilha com o QR no canto; B está na mão.
      // Uma olhada em A fora da mira levaria o endereço de B, e tomar o
      // cartão poria a letra tocada no pacote errado.
      final reads = ocr.reads;
      await _show(
        tester,
        scanner,
        _capture([_qr(_a, _outside), _qr(_b, inside)], image: true),
      );
      await tester.pump();

      expect(ocr.reads, reads);
      expect(_inCard(find.text('…00002')), findsOneWidget);
      expect(_key('escolher-A'), findsNothing);
      expect(_inPanel(_key('chip-?')), findsOneWidget);
    });

    testWidgets('A sem letra, depois B já lido: os botões saem', (
      tester,
    ) async {
      final ocr = _Ocr();
      final scanner = await _pump(tester, ocr: ocr);
      final inside = _inside(tester);

      ocr.lines = _completeLabel(inside);
      await _show(tester, scanner, _capture([_qr(_b, inside)], image: true));
      await _finishReading(tester);

      ocr.lines = const [];
      await _show(tester, scanner, _capture([_qr(_a, inside)], image: true));
      await _finishReading(tester);
      expect(_key('escolher-A'), findsOneWidget);

      await _show(tester, scanner, _capture([_qr(_b, inside)], image: true));

      expect(_inCard(find.text('Já lido · Papicu')), findsOneWidget);
      expect(_key('escolher-A'), findsNothing);
    });
  });

  testWidgets('tirar pela lista e Desfazer: a mesma etiqueta é "Já lido", não '
      '"Tirado da carga"', (tester) async {
    final ocr = _Ocr();
    final scanner = await _pump(tester, ocr: ocr);
    final inside = _inside(tester);

    // Completo: um pacote incompleto que volta pelo Desfazer ganharia outra
    // olhada, e o cartão não diria "Já lido".
    ocr.lines = _completeLabel(inside);
    await _show(tester, scanner, _capture([_qr(_a, inside)], image: true));
    await _finishReading(tester);
    expect(_inCard(find.text('Papicu')), findsOneWidget);

    await _removeInList(tester, _a, undo: true);

    await _show(tester, scanner, _capture([_qr(_a, inside)], image: true));

    expect(_inCard(find.text('Já lido · Papicu')), findsOneWidget);
    expect(find.textContaining('Tirado da carga'), findsNothing);
  });

  group('a revisão leva à lista filtrada e volta', () {
    testWidgets('Finalizar, "sem letra", a lista em "A conferir", corrigir e '
        'fechar: a revisão volta com um grupo a menos, e a câmera não religa '
        'no meio', (tester) async {
      final scanner = await _pump(tester);
      // Contado sem imagem: sem letra e sem bairro, duas razões.
      await _show(tester, scanner, _capture([_qr(_a, _inside(tester))]));

      await tester.tap(_key('finalizar'));
      await tester.pumpAndSettle();
      expect(_key('grupo-semBairro'), findsOneWidget);
      expect(_key('grupo-semLetra'), findsOneWidget);

      await tester.tap(_key('grupo-semLetra'));
      await tester.pumpAndSettle();

      // A revisão fechou, e a lista abriu já filtrada: uma folha por vez.
      expect(_key('salvar-carga'), findsNothing);
      expect(
        tester.widget<ChoiceChip>(_key('filtro-aConferir')).selected,
        isTrue,
      );

      await _setLetterInList(tester, _a, 'R');
      await _closeSheet(tester);

      // Uma revisão nova, montada da sessão que a lista mudou.
      expect(_key('salvar-carga'), findsOneWidget);
      expect(_key('grupo-semLetra'), findsNothing);
      expect(_key('grupo-semBairro'), findsOneWidget);
      // A câmera parou na revisão e continua parada: a lista é parte dela.
      expect(scanner.stops, 1);
      expect(scanner.starts, 1);

      // Pacote que chega à câmera parada não conta por baixo das folhas.
      await _show(tester, scanner, _capture([_qr(_b, _inside(tester))]));
      expect(_inPanel(find.textContaining('1 pacote')), findsOneWidget);
    });

    testWidgets('Editar tira Meireles, a lista corrige, e a revisão nova '
        'continua sem Meireles', (tester) async {
      final ocr = _Ocr();
      final scanner = await _pump(tester, ocr: ocr);
      final inside = _inside(tester);

      ocr.lines = _completeLabel(inside);
      await _show(tester, scanner, _capture([_qr(_a, inside)], image: true));
      await _finishReading(tester);
      ocr.lines = _labelWithoutLetter(inside, 'Meireles');
      await _show(tester, scanner, _capture([_qr(_b, inside)], image: true));
      await _finishReading(tester);

      await tester.tap(_key('finalizar'));
      await tester.pumpAndSettle();
      expect(_bairroChip('Papicu'), findsOneWidget);
      expect(_bairroChip('Meireles'), findsOneWidget);

      await tester.tap(_key('editar-bairros'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('busca-bairros')),
        'Meireles',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(CheckboxListTile, 'Meireles'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('bairros-pronto')));
      await tester.pumpAndSettle();
      expect(_bairroChip('Meireles'), findsNothing);

      await tester.tap(_key('grupo-semLetra'));
      await tester.pumpAndSettle();
      await _setLetterInList(tester, _b, 'C');
      await _closeSheet(tester);

      // Sem nada a conferir, e com o que foi tirado em Editar ainda fora: o
      // pacote de Meireles continua na sessão, mas não volta em silêncio
      // para os bairros da rota.
      expect(_key('salvar-carga'), findsOneWidget);
      expect(_inReview(_key('a-conferir')), findsNothing);
      expect(_bairroChip('Papicu'), findsOneWidget);
      expect(_bairroChip('Meireles'), findsNothing);
      expect(scanner.starts, 1);
    });

    testWidgets('tirar o único pacote na lista da revisão: nenhuma revisão de '
        'zero pacotes, e a câmera volta a ler', (tester) async {
      final scanner = await _pump(tester);
      // Contado sem imagem: sem letra, vai para "A conferir".
      await _show(tester, scanner, _capture([_qr(_a, _inside(tester))]));

      await tester.tap(_key('finalizar'));
      await tester.pumpAndSettle();
      expect(scanner.stops, 1);

      await tester.tap(_key('grupo-semLetra'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<ChoiceChip>(_key('filtro-aConferir')).selected,
        isTrue,
      );

      await tester.drag(_key('pacote-$_a'), const Offset(-600, 0));
      await tester.pumpAndSettle();
      await _closeSheet(tester);

      // Uma revisão de zero pacotes só teria "Voltar a ler": o laço sai por
      // ele, e a câmera religa uma vez.
      expect(find.byType(PackageReview), findsNothing);
      expect(scanner.starts, 2);
      expect(_inCard(find.text('Enquadre a etiqueta')), findsOneWidget);

      // As folhas fecharam de verdade: a câmera conta de novo.
      await _show(tester, scanner, _capture([_qr(_b, _inside(tester))]));
      expect(_inPanel(find.textContaining('1 pacote')), findsOneWidget);
      expect(_inCard(find.text('…00002')), findsOneWidget);
    });

    testWidgets('tirar um de dois na lista da revisão: a revisão volta, com '
        'o pacote que ficou', (tester) async {
      final scanner = await _pump(tester);
      await _show(tester, scanner, _capture([_qr(_a, _inside(tester))]));
      await _show(tester, scanner, _capture([_qr(_b, _inside(tester))]));

      await tester.tap(_key('finalizar'));
      await tester.pumpAndSettle();
      await tester.tap(_key('grupo-semLetra'));
      await tester.pumpAndSettle();

      await tester.drag(_key('pacote-$_a'), const Offset(-600, 0));
      await tester.pumpAndSettle();
      await _closeSheet(tester);

      expect(_key('salvar-carga'), findsOneWidget);
      expect(_inReview(_key('grupo-semLetra')), findsOneWidget);
      expect(scanner.starts, 1);
    });

    // A sessão esvaziada sai pelo mesmo caminho: estes fixam o caminho.
    testWidgets('"Voltar a ler" fecha a revisão, e a câmera religa uma vez e '
        'conta de novo', (tester) async {
      final scanner = await _pump(tester);
      await _show(tester, scanner, _capture([_qr(_a, _inside(tester))]));

      await tester.tap(_key('finalizar'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(_key('voltar-a-ler'));
      await tester.pumpAndSettle();
      await tester.tap(_key('voltar-a-ler'));
      await tester.pumpAndSettle();

      expect(find.byType(PackageReview), findsNothing);
      expect(scanner.starts, 2);

      await _show(tester, scanner, _capture([_qr(_b, _inside(tester))]));
      expect(_inPanel(find.textContaining('2 pacotes')), findsOneWidget);
    });

    testWidgets('tocar fora da revisão é o mesmo "Voltar a ler"', (
      tester,
    ) async {
      final scanner = await _pump(tester);
      await _show(tester, scanner, _capture([_qr(_a, _inside(tester))]));

      await tester.tap(_key('finalizar'));
      await tester.pumpAndSettle();
      await _closeSheet(tester);

      expect(find.byType(PackageReview), findsNothing);
      expect(scanner.starts, 2);

      await _show(tester, scanner, _capture([_qr(_b, _inside(tester))]));
      expect(_inPanel(find.textContaining('2 pacotes')), findsOneWidget);
    });
  });

  group('a tabela de CEPs', () {
    testWidgets('é pedida uma vez por tela, ao abrir, e não a cada leitura', (
      tester,
    ) async {
      var calls = 0;
      final ocr = _Ocr();
      final scanner = await _pump(
        tester,
        ocr: ocr,
        cepTableLoader: () async {
          calls++;
          return null;
        },
      );
      // Já ao abrir, antes de qualquer leitura: o parse corre enquanto o OCR
      // aquece.
      expect(calls, 1);

      final inside = _inside(tester);
      ocr.lines = _labelWithCep(inside);
      await _show(tester, scanner, _capture([_qr(_a, inside)], image: true));
      await _finishReading(tester);
      // Sem a tabela, a leitura é a de antes dela, mesmo com o CEP lido.
      expect(_inCard(find.text('lido na etiqueta')), findsOneWidget);

      await _show(tester, scanner, _capture([_qr(_b, inside)], image: true));
      await _finishReading(tester);
      // A volta do app do Mercado Livre religa a câmera, não a tela.
      await _lifecycle(tester, AppLifecycleState.inactive);
      await _lifecycle(tester, AppLifecycleState.resumed);

      expect(_inPanel(find.textContaining('2 pacotes')), findsOneWidget);
      expect(calls, 1);
    });

    testWidgets('a leitura espera a tabela que ainda carrega, e a consulta', (
      tester,
    ) async {
      final table = Completer<CepTable?>();
      final ocr = _Ocr();
      final scanner = await _pump(
        tester,
        ocr: ocr,
        cepTableLoader: () => table.future,
      );
      final inside = _inside(tester);

      ocr.lines = _labelWithCep(inside);
      await _show(tester, scanner, _capture([_qr(_a, inside)], image: true));
      // O OCR não espera a tabela: lê, e o pacote fica "lendo" até ela
      // chegar.
      for (var i = 0; i < 200 && ocr.reads == 0; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump();
      }
      await tester.pump();
      expect(ocr.reads, 1);
      expect(_inCard(find.text('lendo a etiqueta')), findsOneWidget);
      expect(_inPanel(find.textContaining('0 pacotes')), findsOneWidget);

      table.complete(CepTable.parse(_tsv));
      await _finishReading(tester);

      expect(_inCard(find.text('Papicu')), findsOneWidget);
      expect(_inCard(find.text('etiqueta e CEP · confirmado')), findsOneWidget);
    });
  });
}
