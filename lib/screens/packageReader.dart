import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:iter/Utils/cepTable.dart';
import 'package:iter/Utils/packageLabel.dart';
import 'package:iter/Utils/packageSession.dart';
import 'package:iter/model/newRouteModal.dart';
import 'package:iter/services/textReader.dart';
import 'package:iter/widget/packageCounterBar.dart';
import 'package:iter/widget/packageList.dart';
import 'package:iter/widget/packageReview.dart';
import 'package:iter/widget/scanFrame.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// O quadro vai para um arquivo porque o OCR lê de arquivo; o prefixo é o que
/// deixa apagar sobra de uma sessão que morreu no meio.
const _tempPrefix = 'iter_etiqueta_';

/// O leitor de pacotes: a câmera lê cada etiqueta do Mercado Livre, a barra
/// conta, e ao finalizar devolve a [PackageLoad] conferida — ou nada, se o
/// entregador desistiu.
///
/// **Fina de propósito**, como `ScanFriend`: o que a etiqueta diz é
/// `readLabel`, o que conta é `PackageSession`, e os dois são puros e têm
/// teste. Aqui sobra o que teste de widget não alcança — câmera, OCR, arquivo
/// temporário, vibração. Gravar é de quem abriu a tela. Ver
/// `docs/specs/leitor-de-pacotes.md`.
///
/// A etiqueta tem nome, rua e CEP de terceiros. O quadro existe só pelo tempo
/// do OCR e é apagado num `finally`; nenhum texto lido vai para log —
/// `debugPrint` também imprime em release.
class PackageReader extends StatefulWidget {
  const PackageReader({super.key, required this.route});

  /// A rota agendada que a leitura vai iniciar. Daqui só sai `adress`, para a
  /// revisão dizer o que a leitura substitui.
  final NewRouteModal route;

  @override
  State<PackageReader> createState() => _PackageReaderState();
}

class _PackageReaderState extends State<PackageReader>
    with WidgetsBindingObserver {
  final _controller = MobileScannerController(
    // O QR e o código de barras de cima (Code 128), que carrega o mesmo
    // número do envio e conta o pacote quando o QR desbotou — e nada além:
    // Codabar, ITF e Code 39 não têm dígito verificador obrigatório. Ver
    // [identityFrom].
    formats: const [BarcodeFormat.qrCode, BarcodeFormat.code128],
    // O quadro vem junto com o código: é nele que o OCR lê bairro e letra, e
    // é no mesmo espaço dele que o plugin dá os cantos — nas duas
    // plataformas o JPEG devolvido é a imagem já em pé sobre a qual os cantos
    // foram calculados. Para o QR isso foi conferido no aparelho; para o
    // código de cima, é o que o desenho de depuração confere.
    returnImage: true,
    detectionSpeed: DetectionSpeed.normal,
    // Com `returnImage`, cada quadro com um código vira um JPEG — com o Code
    // 128, até um quadro só com a chave da DANFE. 300 ms limita isso a ~3
    // por segundo, que é mais do que alguém troca de pacote.
    detectionTimeoutMs: 300,
    // A documentação diz que o Android cai em 640×480 sem isto, e o código
    // usa 1920×1080. Endereço em letra miúda precisa dos pixels: declarado,
    // para não depender de qual dos dois está certo.
    cameraResolution: const Size(1920, 1080),
  );

  final _session = PackageSession();

  /// Quando um pacote já lido ganha outra olhada: a rajada logo depois da
  /// leitura e, enquanto faltar algo, uma por segundo — o entregador que
  /// ajusta a etiqueta para outro ângulo está pedindo outra leitura.
  final _looks = LookBudget();

  /// Tirados da carga pela lista. Não voltam sozinhos: a etiqueta da agência
  /// fechada continua na frente da câmera logo depois de ser tirada.
  final _removed = <String>{};

  /// O OCR em andamento — um por vez.
  Future<void>? _inFlight;

  /// Lista ou revisão por cima: a câmera não conta nada por baixo.
  bool _sheetOpen = false;

  /// A revisão desligou a câmera; voltar do segundo plano não pode religar.
  bool _reviewing = false;

  /// O último pacote visto, para o cartão do topo.
  _Flash? _flash;

  /// O último QR recusado, para a mensagem não piscar a cada quadro.
  String? _rejected;

  /// O ✓ ou ✗ do meio da tela, e o número que o faz aparecer de novo.
  ScanMarkKind? _mark;
  int _markSerial = 0;

  /// O tamanho do corpo da tela, onde a câmera e a mira são desenhadas.
  /// Guardado pelo `LayoutBuilder` do corpo, **sem** `setState`: só
  /// [_onDetect] o lê, para levar a mira ao quadro, e nada na tela depende
  /// dele. `null` até o primeiro layout — e aí nenhum código de cima conta.
  Size? _viewSize;

  // Só em debug: o que o OCR e os códigos viram, desenhado sobre a câmera.
  bool _debug = false;
  _DebugFrame? _debugFrame;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _purgeTempFiles();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_controller.dispose());
    _purgeTempFiles();
    super.dispose();
  }

  /// O controller é nosso (a lanterna precisa dele), então pausar e retomar
  /// com o app é nosso também — e o `MobileScanner` vai com
  /// `useAppLifecycleState: false`, para não haver duas mãos no mesmo botão.
  ///
  /// É o caso comum no CD: abrir o app do Mercado Livre para comparar a
  /// contagem e voltar.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_controller.value.hasCameraPermission) return;

    switch (state) {
      case AppLifecycleState.resumed:
        if (!_reviewing) unawaited(_controller.start());
      case AppLifecycleState.inactive:
        unawaited(_controller.stop());
      case AppLifecycleState.detached:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        return;
    }
  }

  // -------------------------------------------------------------------------
  // Leitura

  void _onDetect(BarcodeCapture capture) {
    if (!mounted || _sheetOpen || _inFlight != null) return;

    final codes = [
      for (final barcode in capture.barcodes)
        if (_kindOf(barcode.format) case final kind?)
          if (barcode.rawValue case final raw? when raw.isNotEmpty)
            ScannedCode(raw, kind, corners: barcode.corners),
    ];
    final window = _windowInFrame(capture.size);
    // Quais etiquetas a captura mostra: o QR vence sempre, e o código de
    // cima só conta sem QR e dentro da mira. A chave da DANFE e os outros
    // códigos 1D somem aqui, em silêncio.
    final identity = identityFrom(codes, window: window);

    final rejected = identity.rejected;
    if (rejected != null && rejected != _rejected) {
      setState(() => _rejected = rejected);
    }
    if (identity.labels.isEmpty) {
      _showUncountedCodes(capture.size, codes);
      return;
    }

    // Pacote novo primeiro; outra olhada num já lido só na rajada ou na
    // etiqueta apresentada, sozinha na mira — ver [pickLabel].
    final pick = pickLabel(
      identity.labels,
      session: _session,
      removed: _removed,
      budget: _looks,
      window: window,
      now: DateTime.now(),
      codes: codes,
      cardId: _flash?.shipmentId,
    );
    final label = pick.read;
    if (label == null) {
      if (pick.removed case final id?) {
        _show(_Flash(id, _FlashKind.removed));
      } else if (pick.repeated case final id?) {
        _show(_Flash(id, _FlashKind.repeated));
      }
      return;
    }

    final image = capture.image;
    if (image == null) {
      // Não acontece com `returnImage`; se acontecer, o código basta para
      // contar, e a letra fica "?".
      _record(
        LabelRead(shipmentId: label.shipmentId),
        presented: pick.presented,
      );
      return;
    }

    _inFlight = _read(
      label,
      presented: pick.presented,
      window: window,
      frameSize: capture.size,
      jpeg: image,
      linearCorners: _linearCornersOf(codes),
      sameIdOnBoth: identity.sameIdOnBoth,
    ).whenComplete(() => _inFlight = null);
  }

  /// A mira desenhada ([ScanFrame.windowFor]), levada ao quadro da câmera —
  /// o espaço dos cantos dos códigos e das linhas do OCR.
  ///
  /// `null` enquanto a tela ou o quadro não têm tamanho: aí nenhum código de
  /// cima conta e o CEP sem a âncora fica desligado, que é o lado que não
  /// conta a etiqueta vizinha.
  Rect? _windowInFrame(Size frame) {
    final view = _viewSize;
    if (view == null || view.isEmpty || frame.isEmpty) return null;
    return coverToFrame(
      ScanFrame.windowFor(view, _frameInsets(context)),
      frame: frame,
      view: view,
    );
  }

  /// Em depuração, um código de cima que **não** contou ainda aparece: é o
  /// que diz, no aparelho, se ele ficou fora da mira de verdade ou se os
  /// cantos dele não estão no espaço de `capture.size` — nesse caso, um
  /// código dentro da mira seria julgado fora, e nada mais na tela mostraria.
  void _showUncountedCodes(Size frame, List<ScannedCode> codes) {
    if (!_debug) return;
    final linear = _linearCornersOf(codes);
    if (linear.isEmpty) return;
    setState(
      () => _debugFrame = _DebugFrame(frame, const [], linear, const []),
    );
  }

  /// Lê a etiqueta [label] no quadro [jpeg].
  ///
  /// A letra se ancora nos cantos do **QR** ([LabelIdentity.qrCorners]). Num
  /// pacote contado pelo código de cima eles vêm vazios: `readLabel` não acha
  /// janela para a letra e [_lookAtStripe] volta `null` sozinho, sem OCR
  /// nenhum — logo abaixo do código de cima ficam as caixas pretas, e a
  /// janela leria letra onde não há. O pacote entra com "?".
  ///
  /// A mira ([window]) liga o CEP sem a âncora "Endereço:", só com o centro
  /// dentro dela — e só vai para `readLabel` quando a etiqueta está nela
  /// ([windowForRead]): um código de cima, que só conta dentro dela, ou um QR
  /// com os quatro cantos dentro. O QR legível da vizinha, fora da mira, lê
  /// como antes dela; senão levaria o CEP da etiqueta gasta que está na mira.
  ///
  /// [linearCorners] e [sameIdOnBoth] só servem à depuração.
  Future<void> _read(
    LabelIdentity label, {
    required bool presented,
    required Rect? window,
    required Size frameSize,
    required Uint8List jpeg,
    required List<List<Offset>> linearCorners,
    required bool? sameIdOnBoth,
  }) async {
    final id = label.shipmentId;
    final corners = label.qrCorners;
    final cepWindow = windowForRead(label, window);
    var read = LabelRead(shipmentId: id);
    final watch = Stopwatch()..start();
    final file = File(
      '${Directory.systemTemp.path}/$_tempPrefix'
      '${DateTime.now().microsecondsSinceEpoch}.jpg',
    );

    try {
      await file.writeAsBytes(jpeg, flush: true);
      final lines = await TextReader.read(file.path);
      read = readLabel(
        shipmentId: id,
        qrCorners: corners,
        lines: lines,
        window: cepWindow,
      );
      var fromStripe = false;
      if (read.type == null) {
        read = read.withType(await _lookAtStripe(file.path, corners));
        fromStripe = read.type != null;
      }
      if (_debug) {
        _debugFrame = _DebugFrame(frameSize, corners, linearCorners, lines);
      }
      // Em debug, o que a leitura conseguiu — sim ou não, e o tempo. Nenhum
      // texto, nenhum número de envio e nenhum CEP: é o que mede, no
      // aparelho, o critério de 1 s e as taxas de letra, bairro e código de
      // cima, sem pôr o endereço de ninguém no log.
      if (kDebugMode) {
        final summary = _summary(
          read,
          lines,
          watch,
          fromQr: label.fromQr,
          sameIdOnBoth: sameIdOnBoth,
        );
        debugPrint('Leitura: $summary${fromStripe ? ' (letra da tarja)' : ''}');
        // A mira que o `readLabel` recebeu: "sem mira" com o QR fora dela
        // diz por que o CEP sem a âncora ficou desligado.
        final diagnostics = labelDiagnostics(
          qrCorners: corners,
          lines: lines,
          window: cepWindow,
        );
        debugPrint(
          'Diagnóstico: quadro ${frameSize.width.round()}x'
          '${frameSize.height.round()}; $diagnostics',
        );
      }
    } catch (e) {
      // OCR falhou neste quadro: o pacote conta pelo código, e a próxima olhada
      // tenta de novo. Em debug, só o **código** do erro — a mensagem de um
      // motor de OCR pode carregar o texto da etiqueta. É o que diz, no
      // primeiro teste no aparelho, se o canal nativo nem foi registrado.
      if (kDebugMode) {
        debugPrint(
          'OCR falhou: ${e is PlatformException ? e.code : e.runtimeType}',
        );
      }
    } finally {
      try {
        if (file.existsSync()) file.deleteSync();
      } catch (_) {}
    }

    if (mounted) _record(read, presented: presented);
  }

  /// A segunda olhada: só a tarja abaixo do QR, recortada e ampliada.
  ///
  /// Na imagem inteira a letra tem ~12 px e o OCR nem a devolve — medido no
  /// aparelho. Nenhuma preparação sozinha lê as três letras: a janela larga
  /// invertida leu R e C no aparelho; a faixa justa binarizada foi a única que
  /// leu o A da foto borrada; e o modo rápido do Vision é o que lê um "C"
  /// sozinho. Então tenta em ordem e para na primeira letra — no pior caso,
  /// quatro leituras de uma imagem pequena, e só quando a letra faltou.
  Future<PackageType?> _lookAtStripe(String path, List<Offset> corners) async {
    final window = letterWindow(corners);
    final stripe = letterWindow(corners, reach: stripeReach);
    if (window == null || stripe == null) return null;

    final attempts = <Future<List<OcrLine>> Function()>[
      () => TextReader.readRegion(path, stripe, invert: false, binarize: true),
      () => TextReader.readRegion(path, window),
      () => TextReader.readRegion(
        path,
        stripe,
        invert: false,
        binarize: true,
        fast: true,
      ),
      () => TextReader.readRegion(path, window, invert: false, fast: true),
    ];
    for (final attempt in attempts) {
      final letter = letterIn(await attempt());
      if (letter != null) return letter;
    }
    return null;
  }

  /// [presented]: a etiqueta lida era a apresentada, sozinha na mira — a que
  /// está na mão ([pickLabel]).
  void _record(LabelRead read, {required bool presented}) {
    final id = read.shipmentId;
    final before = _session[id]?.type;
    final outcome = _session.add(read);
    _looks.spend(id, DateTime.now());

    // Uma olhada a mais só mexe no cartão — e na vibração, e nos botões R/C/A
    // que respondem pelo pacote do cartão — quando é o pacote na mão: o
    // apresentado, ou o que o cartão já mostra (a rajada logo depois da
    // leitura). A olhada de outro pacote, que a rajada ainda permite fora da
    // mira, completa a sessão em silêncio; tomar o cartão poria a letra
    // tocada no pacote errado.
    final ownsCard =
        outcome == ReadOutcome.added || presented || _flash?.shipmentId == id;
    if (!ownsCard) {
      // O cartão fica, mas a barra ("?", "A conferir") lê a sessão no build.
      if (outcome == ReadOutcome.completed) setState(() {});
      return;
    }

    // Uma olhada que não trouxe nada novo: do pacote que o cartão já mostra,
    // o cartão continua o mesmo — [_show] não troca o cartão do mesmo
    // pacote. Do apresentado, com outro no cartão, diz "Já lido".
    if (outcome == ReadOutcome.repeated) {
      _show(_Flash(id, _FlashKind.repeated));
      return;
    }

    final entry = _session[id]!;
    _vibrate(
      outcome,
      becameAgency: entry.type == PackageType.agencia && before == null,
    );
    setState(() {
      _rejected = null;
      _flash = _Flash(id, _FlashKind.read);
      // O ✓ só no pacote **novo**: a letra que chega numa segunda olhada é o
      // mesmo pacote, e um segundo ✓ diria que contou duas vezes.
      if (outcome == ReadOutcome.added) {
        _mark = ScanMarkKind.counted;
        _markSerial++;
      }
    });
  }

  /// O A vibra forte, duas vezes: é o pacote que pode sair da rota, e o
  /// momento de olhar se a agência está aberta é este, com ele na mão.
  void _vibrate(ReadOutcome outcome, {required bool becameAgency}) {
    if (becameAgency) {
      HapticFeedback.heavyImpact();
      Future.delayed(
        const Duration(milliseconds: 160),
        HapticFeedback.heavyImpact,
      );
    } else if (outcome == ReadOutcome.added) {
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.selectionClick();
    }
  }

  /// Troca o cartão sem piscar: o mesmo pacote continua enquadrado por vários
  /// quadros, e só um pacote **diferente** muda o que está escrito.
  ///
  /// Também apaga o "não é uma etiqueta": quem acabou de apontar para uma
  /// etiqueta de verdade, mesmo já lida, não está mais olhando para o código
  /// recusado.
  void _show(_Flash flash) {
    if (_flash?.shipmentId == flash.shipmentId && _rejected == null) return;
    setState(() {
      // O ✗ só quando o pacote **muda**: o mesmo continua enquadrado por
      // vários quadros, e piscar ✗ sobre o ✓ que acabou de aparecer diria o
      // contrário do que aconteceu.
      if (_flash?.shipmentId != flash.shipmentId &&
          flash.kind != _FlashKind.read) {
        _mark = ScanMarkKind.notCounted;
        _markSerial++;
      }
      _flash = flash;
      _rejected = null;
    });
  }

  // -------------------------------------------------------------------------
  // Correções

  /// O pacote cujo tipo o painel pede: o do cartão, e só ele — lido agora
  /// ([_FlashKind.read]) e sem letra. O pacote já conta, e o entregador
  /// responde com ele na mão; ler o próximo sem responder deixa este como
  /// "?".
  ///
  /// Outro pacote lido, um repetido ou um removido tiram os botões. "O
  /// último lido sem letra" poria a agência num pacote que já saiu da mão:
  /// um palpite de letra por outra via.
  String? get _askLetterFor {
    final flash = _flash;
    if (flash == null || flash.kind != _FlashKind.read) return null;
    final entry = _session[flash.shipmentId];
    if (entry == null || entry.type != null) return null;
    return entry.shipmentId;
  }

  void _setType(String id, PackageType type) =>
      setState(() => _session.setType(id, type));

  void _setBairro(String id, String bairro) =>
      setState(() => _session.setBairro(id, bairro));

  void _remove(String id) => setState(() {
    _session.remove(id);
    _looks.forget(id);
    _removed.add(id);
    if (_flash?.shipmentId == id) _flash = null;
  });

  /// O "Desfazer" da lista. Tira o pacote de [_removed] no mesmo
  /// `setState`: [_onDetect] olha [_removed] antes da sessão, e o pacote que
  /// voltou mostraria "Tirado da carga" sempre que a câmera o visse.
  void _restore(PackageEntry entry) => setState(() {
    _session.restore(entry);
    _removed.remove(entry.shipmentId);
  });

  void _countAgain(String id) => setState(() {
    _removed.remove(id);
    _flash = null;
  });

  // -------------------------------------------------------------------------
  // Folhas

  Future<void> _openList(PackageListFilter filter) async {
    setState(() => _sheetOpen = true);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) {
        final media = MediaQuery.of(sheet);
        final keyboard = media.viewInsets.bottom;
        // A busca abre o teclado numérico: sem descontá-lo, ele cobriria as
        // linhas que a busca acabou de achar.
        final height = media.size.height * 0.75 - keyboard;

        return Padding(
          padding: EdgeInsets.only(bottom: keyboard),
          child: SizedBox(
            height: height < 240 ? 240 : height,
            child: PackageList(
              session: _session,
              initialFilter: filter,
              onRemove: _remove,
              onRestore: _restore,
              onSetType: _setType,
              onSetBairro: _setBairro,
            ),
          ),
        );
      },
    );

    if (mounted) setState(() => _sheetOpen = false);
  }

  Future<void> _openReview() async {
    setState(() => _sheetOpen = true);
    // A leitura que estava no meio entra antes da conferência; senão o
    // pacote contaria na sessão e não no número que o entregador confirmou.
    await _inFlight;
    if (!mounted) return;

    _reviewing = true;
    unawaited(_controller.stop());

    final load = await showModalBottomSheet<PackageLoad>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) {
        final media = MediaQuery.of(sheet);
        final keyboard = media.viewInsets.bottom;
        // A altura desconta o teclado: corrigir Pacotes abre o teclado, e
        // 85% da tela mais o teclado embaixo passaria da tela.
        final height = media.size.height * 0.85 - keyboard;

        return Padding(
          padding: EdgeInsets.only(bottom: keyboard),
          child: SizedBox(
            height: height < 240 ? 240 : height,
            child: PackageReview(
              session: _session,
              previousBairros: widget.route.adress ?? const [],
              onSave: (load) => Navigator.of(sheet).pop(load),
              onBack: () => Navigator.of(sheet).pop(),
            ),
          ),
        );
      },
    );
    if (!mounted) return;

    if (load != null) {
      Navigator.of(context).pop(load);
      return;
    }

    _reviewing = false;
    unawaited(_controller.start());
    setState(() => _sheetOpen = false);
  }

  Future<void> _confirmDiscard() async {
    final total = _session.total;
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(
          total == 1
              ? 'Descartar 1 pacote lido?'
              : 'Descartar $total pacotes lidos?',
        ),
        content: const Text(
          'A leitura não foi salva. A rota continua agendada.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: const Text('Continuar lendo'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(true),
            child: const Text('Descartar'),
          ),
        ],
      ),
    );

    if (discard == true && mounted) Navigator.of(context).pop();
  }

  // -------------------------------------------------------------------------
  // Tela

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // `Navigator.pop` direto (salvar, descartar) não passa por aqui; só o
      // gesto de voltar e a seta da AppBar.
      canPop: _session.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmDiscard();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          title: const Text('Ler pacotes'),
          // A lanterna foi para o painel de baixo, ao lado do Finalizar: na
          // zona do polegar, e não no canto oposto ao dele.
          actions: [
            if (kDebugMode)
              IconButton(
                tooltip: 'Depurar leitura',
                onPressed: () => setState(() => _debug = !_debug),
                icon: Icon(
                  _debug ? Icons.bug_report : Icons.bug_report_outlined,
                ),
              ),
          ],
        ),
        // O tamanho do corpo é o espaço da câmera e da mira; [_onDetect] o
        // usa para levar a mira ao quadro. Guardado sem `setState`: nada
        // desenhado depende dele.
        body: LayoutBuilder(
          builder: (context, constraints) {
            _viewSize = constraints.biggest;
            return Stack(
              children: [
                Positioned.fill(
                  child: MobileScanner(
                    controller: _controller,
                    onDetect: _onDetect,
                    useAppLifecycleState: false,
                  ),
                ),
                if (_debug && _debugFrame != null)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: CustomPaint(painter: _DebugPainter(_debugFrame!)),
                    ),
                  ),
                // A janela tem o formato da etiqueta e o maior tamanho que cabe
                // entre o cartão de cima e a barra de baixo — ver [ScanFrame].
                Positioned.fill(
                  child: ScanFrame(insets: _frameInsets(context)),
                ),
                if (_mark != null)
                  Positioned.fill(
                    child: LayoutBuilder(
                      builder: (context, constraints) => Stack(
                        children: [
                          Positioned.fromRect(
                            rect: ScanFrame.windowFor(
                              constraints.biggest,
                              _frameInsets(context),
                            ),
                            child: Center(
                              child: ScanMark(
                                kind: _mark!,
                                serial: _markSerial,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                Positioned(top: 12, left: 12, right: 12, child: _flashCard()),
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 12 + MediaQuery.of(context).padding.bottom,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_rejected != null)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 8),
                          child: Text(
                            'Esse código não é uma etiqueta do Mercado Livre.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white,
                              shadows: [Shadow(blurRadius: 6)],
                            ),
                          ),
                        ),
                      // O estado da câmera chega pelo controller: é dele que
                      // a lanterna sabe se está acesa — e se já dá para
                      // mexer nela.
                      ValueListenableBuilder<MobileScannerState>(
                        valueListenable: _controller,
                        builder: (context, state, _) => PackageCounterBar(
                          session: _session,
                          torchOn: _torchOf(state),
                          onTorch: () => unawaited(_controller.toggleTorch()),
                          askLetterFor: _askLetterFor,
                          onPickType: _setType,
                          onOpenList: _openList,
                          onFinish: _openReview,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// O que o cartão de cima e o painel de baixo cobrem, para a mira desenhada
  /// — e a que decide, levada ao quadro — não passar por trás deles.
  ///
  /// O cartão de uma linha tem ~76 pt, medido no iPhone. O painel de vidro
  /// foi medido em teste, numa tela de 390: 221 com a fonte normal e 237 com
  /// a do sistema em 1,5×. As linhas dele têm altura fixa, ou a do tema, e
  /// não a da fonte: o aparelho deve dar o mesmo, mesmo com a fonte de teste
  /// quadrada. Com os 12 que o separam da borda, 250 deixa
  /// a mira acima dele até 1,5×; acima disso, a borda de baixo da mira entra
  /// sob ele.
  ///
  /// Provisório: a tarefa 16 de `docs/specs/leitor-de-pacotes-2.md` troca
  /// estes números pela mira medida no espaço que sobra.
  EdgeInsets _frameInsets(BuildContext context) => EdgeInsets.fromLTRB(
    24,
    100,
    24,
    250 + MediaQuery.of(context).padding.bottom,
  );

  Widget _flashCard() {
    final flash = _flash;
    if (flash == null) {
      return _card(
        color: Colors.black.withValues(alpha: 0.7),
        child: const Text(
          'Enquadre o endereço e o QR da etiqueta.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white, fontSize: 16),
        ),
      );
    }

    if (flash.kind == _FlashKind.removed) {
      return _card(
        color: Colors.blueGrey.shade700,
        child: Row(
          children: [
            const Expanded(
              child: Text(
                'Este pacote foi tirado da carga.',
                style: TextStyle(color: Colors.white, fontSize: 16),
              ),
            ),
            TextButton(
              onPressed: () => _countAgain(flash.shipmentId),
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              child: const Text('Contar de novo'),
            ),
          ],
        ),
      );
    }

    final entry = _session[flash.shipmentId];
    if (entry == null) return const SizedBox.shrink();

    final type = entry.type;
    final bairro = entry.bairro ?? 'Sem bairro';
    final repeated = flash.kind == _FlashKind.repeated;

    final Color color;
    final String title;
    if (repeated) {
      color = Colors.grey.shade800;
      title = 'Já lido · $bairro';
    } else if (type == PackageType.agencia) {
      // Por extenso e em caixa alta: é a leitura que pede ação.
      color = Colors.deepOrange.shade600;
      title = 'AGÊNCIA · $bairro';
    } else if (type == PackageType.comercial) {
      color = Colors.amber.shade800;
      title = 'Comercial · $bairro';
    } else if (type == PackageType.residencial) {
      color = Colors.green.shade700;
      title = 'Residencial · $bairro';
    } else {
      color = Colors.grey.shade700;
      title = 'Sem letra · $bairro';
    }

    // Sem letra, os botões R/C/A ficam no painel de baixo
    // ([_askLetterFor]), na zona do polegar.
    return _card(
      color: color,
      child: Row(
        children: [
          PackageTypeBadge(type: type),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _card({required Color color, required Widget child}) => Material(
    color: color,
    borderRadius: BorderRadius.circular(16),
    child: Padding(padding: const EdgeInsets.all(14), child: child),
  );
}

/// A lanterna como o painel a mostra: acesa, apagada, ou `null` enquanto não
/// dá para mexer nela — a câmera ainda não roda (`toggleTorch` lança
/// `controllerUninitialized` antes de ela iniciar) ou o aparelho não tem
/// lanterna.
bool? _torchOf(MobileScannerState state) {
  if (!state.isInitialized || !state.isRunning) return null;
  return switch (state.torchState) {
    TorchState.unavailable => null,
    TorchState.on => true,
    TorchState.off || TorchState.auto => false,
  };
}

/// O formato do plugin no tipo do parser. Só os dois que o controller pede
/// chegam aqui; outro qualquer não conta.
CodeKind? _kindOf(BarcodeFormat format) => switch (format) {
  BarcodeFormat.qrCode => CodeKind.qr,
  BarcodeFormat.code128 => CodeKind.linear,
  _ => null,
};

/// Os cantos de cada código 1D da captura — só para o desenho de depuração.
List<List<Offset>> _linearCornersOf(List<ScannedCode> codes) => [
  for (final code in codes)
    if (code.kind == CodeKind.linear && code.corners.isNotEmpty) code.corners,
];

/// O que a leitura conseguiu, para o log de depuração: só sim/não, a letra,
/// a origem do bairro (o nome do [BairroSource]) e o tempo.
///
/// **Nunca** o texto lido, o número do envio nem o CEP — `debugPrint` imprime
/// em release também, e o que a etiqueta diz é o endereço de outra pessoa.
///
/// - `pelo QR`/`pelo código de cima`: de onde veio o número do envio.
/// - `CEP`: o CEP do destinatário foi lido — com a âncora, ou sem ela e
///   dentro da mira, com a etiqueta na mira ([windowForRead]). É o "CEP não"
///   do teste com a etiqueta vizinha.
/// - `cidade`: o CEP cai numa das três faixas da região ([cityOfCep]).
/// - `1D=QR`: o código de cima é o número de algum QR da mesma captura. `-`
///   quando os dois não vieram juntos — nunca "não", que diria que eles
///   discordam ([identityFrom]).
String _summary(
  LabelRead read,
  List<OcrLine> lines,
  Stopwatch watch, {
  required bool fromQr,
  required bool? sameIdOnBoth,
}) {
  String yesNo(bool value) => value ? 'sim' : 'não';

  final bairro = read.bairro != null
      ? 'sim'
      : read.otherCityBairro != null
      ? 'cidade não bate'
      : read.rawBairro != null
      ? 'fora da lista'
      : 'não';
  return [
    '${watch.elapsedMilliseconds} ms',
    '${lines.length} linhas',
    fromQr ? 'pelo QR' : 'pelo código de cima',
    'letra ${read.type == null ? 'não' : packageTypeLetter(read.type!)}',
    'bairro $bairro',
    'origem ${read.bairroSource?.name ?? '-'}',
    'CEP ${yesNo(read.cep != null)}',
    'cidade ${yesNo(cityOfCep(read.cep) != null)}',
    'parada ${yesNo(read.stopKey != null)}',
    '1D=QR ${sameIdOnBoth == null ? '-' : yesNo(sameIdOnBoth)}',
  ].join(', ');
}

/// Apaga quadros que sobraram — de uma sessão que o sistema matou no meio do
/// OCR, por exemplo. Roda ao abrir e ao fechar a tela.
void _purgeTempFiles() {
  try {
    for (final entity in Directory.systemTemp.listSync()) {
      final name = entity.uri.pathSegments.lastWhere(
        (segment) => segment.isNotEmpty,
        orElse: () => '',
      );
      if (entity is File && name.startsWith(_tempPrefix)) {
        entity.deleteSync();
      }
    }
  } catch (_) {}
}

enum _FlashKind { read, repeated, removed }

class _Flash {
  const _Flash(this.shipmentId, this.kind);

  final String shipmentId;
  final _FlashKind kind;
}

class _DebugFrame {
  const _DebugFrame(this.size, this.corners, this.linearCorners, this.lines);

  final Size size;

  /// Os cantos do QR que ancoram a letra; vazio num pacote do código de cima.
  final List<Offset> corners;

  /// Os cantos de cada código 1D da captura, dentro ou fora da mira.
  final List<List<Offset>> linearCorners;

  final List<OcrLine> lines;
}

/// Desenha os cantos do QR (verde), os dos códigos de barras (rosa) e as
/// caixas do OCR (amarelo) sobre a câmera.
///
/// É o teste de que tudo está no mesmo espaço de coordenadas. Se a tarja da
/// letra não cair dentro de uma caixa amarela logo abaixo do verde, a janela
/// da letra está no lugar errado. Se o rosa não cair em cima do código de
/// barras, `capture.size` não é o espaço dos cantos do 1D naquela plataforma,
/// e a mira julga o código de cima no lugar errado — a correção é em
/// [coverToFrame]. Só existe em debug, e não escreve texto nenhum — só
/// retângulos.
class _DebugPainter extends CustomPainter {
  const _DebugPainter(this.frame);

  final _DebugFrame frame;

  @override
  void paint(Canvas canvas, Size size) {
    if (frame.size.isEmpty || size.isEmpty) return;

    // A mesma conta que leva a mira ao quadro, na outra direção.
    Offset map(Offset point) =>
        coverToView(point, frame: frame.size, view: size);

    final ocr = Paint()
      ..color = Colors.yellowAccent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final line in frame.lines) {
      canvas.drawRect(
        Rect.fromPoints(map(line.box.topLeft), map(line.box.bottomRight)),
        ocr,
      );
    }

    if (frame.corners.length >= 3) {
      final qr = Paint()
        ..color = Colors.greenAccent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3;
      canvas.drawPath(
        Path()..addPolygon(frame.corners.map(map).toList(), true),
        qr,
      );
    }

    final linear = Paint()
      ..color = Colors.pinkAccent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    for (final corners in frame.linearCorners) {
      if (corners.length < 2) continue;
      canvas.drawPath(
        Path()..addPolygon(corners.map(map).toList(), true),
        linear,
      );
    }
  }

  @override
  bool shouldRepaint(_DebugPainter old) => old.frame != frame;
}
