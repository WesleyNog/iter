import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:iter/Utils/cepTable.dart';
import 'package:iter/Utils/packageLabel.dart';
import 'package:iter/Utils/packageSession.dart';
import 'package:iter/Utils/packageStyle.dart';
import 'package:iter/model/newRouteModal.dart';
import 'package:iter/services/appSettings.dart';
import 'package:iter/services/cepTableAsset.dart';
import 'package:iter/services/textReader.dart';
import 'package:iter/widget/cameraError.dart';
import 'package:iter/widget/glassNavBar.dart';
import 'package:iter/widget/packageCounterBar.dart';
import 'package:iter/widget/packageList.dart';
import 'package:iter/widget/packageReview.dart';
import 'package:iter/widget/readerCard.dart';
import 'package:iter/widget/readerLayout.dart';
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
  const PackageReader({
    super.key,
    required this.route,
    this.onOpenSettings,
    this.cepTableLoader,
  });

  /// A rota agendada que a leitura vai iniciar. Daqui só sai `adress`, para a
  /// revisão dizer o que a leitura substitui.
  final NewRouteModal route;

  /// "Abrir ajustes", na câmera negada. `null` = [openAppSettings]; o teste
  /// troca para não abrir os ajustes do aparelho.
  final VoidCallback? onOpenSettings;

  /// A tabela de CEPs. `null` = [loadCepTableAsset], o asset num isolate; o
  /// teste dá a dele, porque o `Isolate.run` não termina no `FakeAsync`. Como
  /// o carregador de verdade, nunca falha: `null` é "não deu para saber", e a
  /// leitura segue sem a tabela.
  final Future<CepTable?> Function()? cepTableLoader;

  @override
  State<PackageReader> createState() => _PackageReaderState();
}

class _PackageReaderState extends State<PackageReader>
    with WidgetsBindingObserver {
  final _controller = MobileScannerController(
    // Quem liga a câmera é a tela ([_startCamera]), depois do primeiro
    // quadro, e não o `initState` do `MobileScanner`: ligada ali, a primeira
    // mudança de estado do controller sairia **durante** o build, e o
    // `ValueListenableBuilder` que a ouve, acima da câmera, seria marcado
    // sujo no meio dele — um erro do Flutter.
    autoStart: false,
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

  /// O último QR recusado, para a mensagem não piscar a cada quadro. Enquanto
  /// existe, o cartão diz "Não é etiqueta do Mercado Livre".
  String? _rejected;

  /// O ✓ ou ✗ do meio da tela, e o número que o faz aparecer de novo.
  ScanMarkKind? _mark;
  int _markSerial = 0;

  /// Onde a mira ficou, medida pelo [ReaderLayout] no espaço que o cartão e
  /// o painel deixam. Quem escreve é o layout; aqui, só [_onDetect] a lê, na
  /// hora da captura, para levar a mira ao quadro — a desenhada e a que
  /// decide são a mesma conta. Vazia até o primeiro layout, e com a câmera
  /// em erro: aí nenhum código de cima conta.
  final _geometry = ValueNotifier<ScanGeometry>((
    view: Size.zero,
    window: Rect.zero,
  ));

  /// O toque em "Abrir ajustes", que a volta do app consome — ver
  /// [didChangeAppLifecycleState].
  bool _settingsOpened = false;

  /// A câmera, montada **uma vez**: o `ValueListenableBuilder` do `build` a
  /// recebe como `child`, e o [ReaderLayout] a põe sempre no mesmo lugar.
  /// Remontá-la deixaria a câmera preta: em debug, o `initState` do
  /// `MobileScanner` força a plataforma a parar, com o controller ainda
  /// achando que ela roda.
  late final Widget _camera = MobileScanner(
    controller: _controller,
    onDetect: _onDetect,
    useAppLifecycleState: false,
    // O que houve é dito em pt-BR pela [CameraErrorView], no espaço acima do
    // painel; o plugin só desenha o fundo. O texto dele é inglês e técnico.
    errorBuilder: (context, error) =>
        const ColoredBox(color: ReaderTone.background),
  );

  /// A tabela de CEPs, pedida uma vez, no [initState]: o parse corre num
  /// isolate enquanto a câmera liga e o OCR aquece, e [_read] só espera por
  /// ela depois do OCR. Pedida no `build`, seria um parse por reconstrução.
  late final Future<CepTable?> _cepTable;

  // Só em debug: o que o OCR e os códigos viram, desenhado sobre a câmera.
  bool _debug = false;
  _DebugFrame? _debugFrame;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _purgeTempFiles();
    _cepTable = (widget.cepTableLoader ?? loadCepTableAsset)();
    // O `MobileScanner` já está montado e preso ao controller — ver
    // `autoStart` em [_controller].
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_startCamera());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_controller.dispose());
    _geometry.dispose();
    _purgeTempFiles();
    super.dispose();
  }

  /// O controller é nosso (a lanterna precisa dele), então pausar e retomar
  /// com o app é nosso também — e o `MobileScanner` vai com
  /// `useAppLifecycleState: false`, para não haver duas mãos no mesmo botão.
  ///
  /// É o caso comum no CD: abrir o app do Mercado Livre para comparar a
  /// contagem e voltar.
  ///
  /// Com a câmera **negada**, só a volta depois do toque em "Abrir ajustes"
  /// religa, e uma vez. Religar a cada `resumed` mostraria o diálogo de
  /// permissão do Android em laço: o próprio diálogo causa `inactive` →
  /// `resumed`. No iPhone, mudar a permissão nos Ajustes encerra o app, e o
  /// leitor é aberto de novo.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final camera = _controller.value;
    if (camera.error?.errorCode == MobileScannerErrorCode.permissionDenied) {
      if (state == AppLifecycleState.resumed && _settingsOpened) {
        _settingsOpened = false;
        if (!_reviewing) unawaited(_startCamera());
      }
      return;
    }
    if (!camera.hasCameraPermission) return;

    switch (state) {
      case AppLifecycleState.resumed:
        if (!_reviewing) unawaited(_startCamera());
      case AppLifecycleState.inactive:
        unawaited(_controller.stop());
      case AppLifecycleState.detached:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        return;
    }
  }

  /// Liga a câmera, se ela não está rodando nem ligando.
  ///
  /// Os erros da câmera — negada, sem suporte, falha — o controller guarda no
  /// estado dele, e a tela os mostra. O que `start` **lança** é outra coisa:
  /// `controllerInitializing` quando um `start` já está em curso (a volta do
  /// app chegando durante o primeiro, por exemplo), ou o controller já
  /// descartado com a tela saindo. Nenhum dos dois é erro para o
  /// entregador, e sem este `catch` ninguém o pegaria.
  Future<void> _startCamera() async {
    final camera = _controller.value;
    if (camera.isRunning || camera.isStarting) return;
    // Voltando de um erro: o ✓ ou ✗ da última leitura saiu da tela com a
    // câmera, e montado de novo tocaria outra vez — um "contou" sem pacote
    // novo.
    if (camera.error != null && _mark != null && mounted) {
      setState(() => _mark = null);
    }
    try {
      await _controller.start();
    } on MobileScannerException {
      return;
    }
  }

  /// "Abrir ajustes": a volta do app religa a câmera uma vez — ver
  /// [didChangeAppLifecycleState].
  void _openSettings() {
    _settingsOpened = true;
    (widget.onOpenSettings ?? openAppSettings)();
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

    // O código já diz qual pacote é: o cartão mostra o final dele, "lendo",
    // enquanto o OCR trabalha — até ~2,5 s na primeira leitura, em que nada
    // mudava na tela. Só para pacote novo: a olhada a mais num já lido não
    // mexe no cartão antes de saber se é o pacote na mão ([_record]). E
    // direto, sem [_show]: ele piscaria ✗ em todo pacote novo, logo antes do
    // ✓. Contar, o ✓ e a vibração continuam em [_record].
    if (_session[label.shipmentId] == null) {
      setState(() {
        _flash = _Flash(label.shipmentId, _FlashKind.reading);
        _rejected = null;
      });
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

  /// A mira que o [ReaderLayout] mediu e desenhou ([_geometry]), levada ao
  /// quadro da câmera — o espaço dos cantos dos códigos e das linhas do OCR.
  ///
  /// `null` enquanto a tela ou o quadro não têm tamanho, ou sem mira (a
  /// câmera em erro, ou nenhum espaço entre o cartão e o painel): aí nenhum
  /// código de cima conta e o CEP sem a âncora fica desligado, que é o lado
  /// que não conta a etiqueta vizinha.
  Rect? _windowInFrame(Size frame) {
    final geometry = _geometry.value;
    if (geometry.view.isEmpty || geometry.window.isEmpty || frame.isEmpty) {
      return null;
    }
    return coverToFrame(geometry.window, frame: frame, view: geometry.view);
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
      // Depois do OCR, e não antes: o parse da tabela corre junto com ele —
      // na primeira leitura, atrás dos ~2,5 s de aquecimento. Sem o asset, a
      // tabela é `null` e a leitura é a de antes dela.
      read = readLabel(
        shipmentId: id,
        qrCorners: corners,
        lines: lines,
        window: cepWindow,
        ceps: await _cepTable,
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
    // O cartão dizendo "Não é etiqueta" não mostra pacote nenhum.
    if (_rejected != null) return null;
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

  /// A lista pedida pelo painel, com a câmera rodando: enquanto ela está
  /// aberta, a câmera não conta nada por baixo.
  Future<void> _openList(PackageListFilter filter) async {
    setState(() => _sheetOpen = true);
    await _listSheet(filter);
    if (mounted) setState(() => _sheetOpen = false);
  }

  /// A folha da lista, sem mexer em [_sheetOpen] nem na câmera: quem a abre
  /// é o painel ([_openList]) ou a revisão ([_openReview]), e cada um sabe o
  /// que vem depois dela.
  Future<void> _listSheet(PackageListFilter filter) {
    return showModalBottomSheet<void>(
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
  }

  /// A conferência, num laço: Salvar devolve a carga, Voltar a ler religa a
  /// câmera, e um grupo de "A conferir" leva à lista e volta.
  ///
  /// Corrigir **fecha** a revisão, abre a lista já filtrada e, quando ela
  /// fecha, monta uma revisão nova a partir da sessão, com o [ReviewDraft]
  /// do que o entregador tinha mudado. Uma folha sobre a outra o deixaria sem
  /// saber qual fechar, e a revisão de baixo mostraria o total de antes da
  /// correção. Sem o rascunho, um bairro tirado em Editar voltaria em
  /// silêncio para `adress` e `pacotesPorBairro`.
  ///
  /// Se a lista tirou o último pacote, não sobra o que conferir: uma revisão
  /// de zero pacotes só teria "Voltar a ler", e o laço sai por ele.
  ///
  /// A câmera fica parada a volta inteira, e [_reviewing] e [_sheetOpen]
  /// também: a lista aberta daqui é parte da conferência, e voltar do
  /// segundo plano no meio dela não pode religar nada.
  Future<void> _openReview() async {
    setState(() => _sheetOpen = true);
    // A leitura que estava no meio entra antes da conferência; senão o
    // pacote contaria na sessão e não no número que o entregador confirmou.
    await _inFlight;
    if (!mounted) return;

    _reviewing = true;
    unawaited(_controller.stop());

    ReviewDraft? draft;
    while (true) {
      final exit = await _reviewSheet(draft);
      if (!mounted) return;

      switch (exit) {
        case _ReviewSave(:final load):
          Navigator.of(context).pop(load);
          return;
        case _ReviewFix(:final filter, draft: final kept):
          draft = kept;
          await _listSheet(filter);
          if (!mounted) return;
          if (_session.isEmpty) {
            _backToReading();
            return;
          }
        // Arrastar a folha para baixo, ou tocar fora dela, é o mesmo "Voltar
        // a ler".
        case _ReviewBack() || null:
          _backToReading();
          return;
      }
    }
  }

  /// "Voltar a ler": a conferência acaba sem salvar, e a câmera religa.
  void _backToReading() {
    _reviewing = false;
    unawaited(_startCamera());
    setState(() => _sheetOpen = false);
  }

  /// Uma revisão, montada da sessão de agora com o [draft] por cima, e como
  /// ela fechou. `null` quando a folha foi arrastada ou tocada fora.
  Future<_ReviewExit?> _reviewSheet(ReviewDraft? draft) {
    return showModalBottomSheet<_ReviewExit>(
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
              initialDraft: draft,
              onSave: (load) => Navigator.of(sheet).pop(_ReviewExit.save(load)),
              onBack: () => Navigator.of(sheet).pop(const _ReviewExit.back()),
              onOpenList: (filter, changed) =>
                  Navigator.of(sheet).pop(_ReviewExit.fix(filter, changed)),
            ),
          ),
        );
      },
    );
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
    // Sem AppBar, a câmera vai até a borda de cima: a barra de status, clara,
    // fica sobre a imagem dela.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: PopScope(
        // `Navigator.pop` direto (salvar, descartar) não passa por aqui; só o
        // gesto de voltar e os dois "Voltar" da tela, o de cima e o da
        // câmera em erro, que chamam `Navigator.maybePop`.
        canPop: _session.isEmpty,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _confirmDiscard();
        },
        child: Scaffold(
          backgroundColor: ReaderTone.background,
          // O estado da câmera chega pelo controller: é dele que a tela sabe
          // se há imagem sobre a qual desenhar a mira, e que a lanterna sabe
          // se está acesa. A câmera entra como `child`, montada uma vez.
          body: ValueListenableBuilder<MobileScannerState>(
            valueListenable: _controller,
            child: _camera,
            builder: (context, state, camera) {
              final error = state.error;
              final mark = _mark;
              final debugFrame = _debugFrame;

              return ReaderLayout(
                camera: camera!,
                geometry: _geometry,
                overlay: error == null,
                top: _top(context),
                // Com pacotes lidos, o painel fica mesmo com a câmera morta:
                // Finalizar não precisa dela — a revisão já a para. Um `start`
                // que falha na volta do app do Mercado Livre não pode deixar
                // 87 pacotes atrás de só "Tentar de novo" e "Voltar".
                bottom: error == null || !_session.isEmpty
                    ? PackageCounterBar(
                        session: _session,
                        torchOn: _torchOf(state),
                        onTorch: () => unawaited(_controller.toggleTorch()),
                        askLetterFor: _askLetterFor,
                        onPickType: _setType,
                        onOpenList: _openList,
                        onFinish: _openReview,
                      )
                    : null,
                mark: mark == null
                    ? null
                    : ScanMark(kind: mark, serial: _markSerial),
                message: error == null
                    ? null
                    : CameraErrorView(
                        problem: cameraProblemOf(error.errorCode),
                        onOpenSettings: _openSettings,
                        onRetry: () => unawaited(_startCamera()),
                        onBack: () => Navigator.maybePop(context),
                      ),
                debug: _debug && debugFrame != null
                    ? IgnorePointer(
                        child: CustomPaint(painter: _DebugPainter(debugFrame)),
                      )
                    : null,
              );
            },
          ),
        ),
      ),
    );
  }

  /// O que fica em cima da mira: o voltar, o cartão da leitura e, em debug,
  /// o botão do desenho de depuração. Numa linha só: cada pedaço de altura
  /// que o topo toma sai da mira.
  Widget _top(BuildContext context) {
    // Vidro sem desfoque, como o cartão: os botões ficam sobre o fosco da
    // mira, e um segundo filtro reamostraria a câmera a cada quadro.
    Widget button({
      required Key key,
      required IconData icon,
      required String tooltip,
      required VoidCallback onTap,
    }) => GlassCircleButton(
      key: key,
      icon: icon,
      iconColor: ReaderTone.ink,
      size: _topButton,
      iconSize: 24,
      blur: 0,
      tooltip: tooltip,
      onTap: onTap,
    );

    return Row(
      children: [
        // `maybePop` passa pelo `PopScope`: com pacotes lidos, pergunta antes
        // de descartar.
        button(
          key: const ValueKey('voltar'),
          icon: Icons.arrow_back,
          tooltip: 'Voltar',
          onTap: () => Navigator.maybePop(context),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: ReaderCard(data: _cardData, onCountAgain: _countAgain),
        ),
        if (kDebugMode) ...[
          const SizedBox(width: 8),
          button(
            key: const ValueKey('depurar'),
            icon: _debug ? Icons.bug_report : Icons.bug_report_outlined,
            tooltip: 'Depurar leitura',
            onTap: () => setState(() => _debug = !_debug),
          ),
        ],
      ],
    );
  }

  /// O diâmetro dos botões do topo: o mínimo de um toque.
  static const _topButton = 48.0;

  /// O que o cartão do topo diz: o QR recusado, enquanto ele é a última
  /// coisa vista, ou o último pacote — lendo, lido, já lido ou tirado.
  ReaderCardData get _cardData {
    if (_rejected != null) return const ReaderCardData.rejected();
    final flash = _flash;
    if (flash == null) return const ReaderCardData.idle();

    final id = flash.shipmentId;
    switch (flash.kind) {
      case _FlashKind.reading:
        return ReaderCardData.reading(id);
      case _FlashKind.removed:
        return ReaderCardData.removed(id);
      case _FlashKind.read:
      case _FlashKind.repeated:
        // Tirado pela lista depois de mostrado: o cartão volta ao convite.
        final entry = _session[id];
        if (entry == null) return const ReaderCardData.idle();
        return flash.kind == _FlashKind.read
            ? ReaderCardData.read(entry)
            : ReaderCardData.repeated(entry);
    }
  }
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

/// Como uma revisão fechou: salvar com a carga, voltar a ler, ou corrigir na
/// lista em [_ReviewFix.filter], levando o [_ReviewFix.draft] para a revisão
/// que vem depois dela.
sealed class _ReviewExit {
  const _ReviewExit();

  const factory _ReviewExit.save(PackageLoad load) = _ReviewSave;
  const factory _ReviewExit.back() = _ReviewBack;
  const factory _ReviewExit.fix(PackageListFilter filter, ReviewDraft draft) =
      _ReviewFix;
}

final class _ReviewSave extends _ReviewExit {
  const _ReviewSave(this.load);

  final PackageLoad load;
}

final class _ReviewBack extends _ReviewExit {
  const _ReviewBack();
}

final class _ReviewFix extends _ReviewExit {
  const _ReviewFix(this.filter, this.draft);

  final PackageListFilter filter;
  final ReviewDraft draft;
}

/// O que o cartão mostra do último pacote. [reading] é o código já lido com
/// o OCR ainda trabalhando — o pacote ainda não conta.
enum _FlashKind { reading, read, repeated, removed }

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
      ..color = ReaderTone.debugOcr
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
        ..color = ReaderTone.debugQr
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3;
      canvas.drawPath(
        Path()..addPolygon(frame.corners.map(map).toList(), true),
        qr,
      );
    }

    final linear = Paint()
      ..color = ReaderTone.debugLinear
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
