import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/packageLabel.dart';
import 'package:iter/Utils/packageSession.dart';
import 'package:iter/widget/packageCounterBar.dart';
import 'package:iter/widget/readerCard.dart';
import 'package:iter/widget/readerLayout.dart';
import 'package:iter/widget/scanFrame.dart';

/// Um iPhone de 390×844, com a barra de status (47) e a de início (34).
const _view = Size(390, 844);
const _statusBar = 47.0;
const _homeBar = 34.0;

/// Onde o cartão começa e onde o painel termina: a margem de 12 além das
/// barras do sistema.
const _ceiling = _statusBar + 12;
const _floor = 844 - _homeBar - 12;

const _mira = ValueKey('mira');
const _top = ValueKey('topo');
const _panel = ValueKey('painel');

/// Um pedaço da tela cuja altura cresce com a fonte do sistema, como o
/// cartão e o painel: [fixed] não muda, [scaled] passa pelo `textScaler`.
/// Rola, como o painel de verdade: medido com menos altura do que pede, não
/// estoura.
class _Grows extends StatelessWidget {
  const _Grows({
    super.key,
    required this.fixed,
    required this.scaled,
    this.child,
  });

  final double fixed;
  final double scaled;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final height = fixed + MediaQuery.textScalerOf(context).scale(scaled);
    return SingleChildScrollView(
      child: SizedBox(height: height, child: child),
    );
  }
}

/// O cartão de verdade mede 70, 108 e 151 em 1, 2 e 3; este, 70, 108 e 146.
const _card = _Grows(key: _top, fixed: 32, scaled: 38);

/// O painel de verdade mede 221, 255 e 309 (tarefa 12b e reconferido aqui);
/// este, 221, 255 e 289.
Widget _panelWith({VoidCallback? onFinish}) => _Grows(
  key: _panel,
  fixed: 187,
  scaled: 34,
  child: Align(
    alignment: Alignment.bottomRight,
    child: TextButton(
      key: const ValueKey('finalizar'),
      onPressed: onFinish ?? () {},
      child: const Text('Finalizar'),
    ),
  ),
);

/// A câmera de mentira: conta quantas vezes o elemento nasceu e morreu.
class _Camera extends StatefulWidget {
  const _Camera(this.life);

  final List<String> life;

  @override
  State<_Camera> createState() => _CameraState();
}

class _CameraState extends State<_Camera> {
  @override
  void initState() {
    super.initState();
    widget.life.add('init');
  }

  @override
  void dispose() {
    widget.life.add('dispose');
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      const ColoredBox(key: ValueKey('camera'), color: Colors.black);
}

/// Um cartão que cresce sozinho, sem o leitor reconstruir.
class _GrowingTop extends StatefulWidget {
  const _GrowingTop({super.key});

  @override
  State<_GrowingTop> createState() => _GrowingTopState();
}

class _GrowingTopState extends State<_GrowingTop> {
  double height = 70;

  void grow() => setState(() => height = 160);

  @override
  Widget build(BuildContext context) => SizedBox(height: height);
}

ValueNotifier<ScanGeometry> _geometry() {
  final geometry = ValueNotifier<ScanGeometry>((
    view: Size.zero,
    window: Rect.zero,
  ));
  addTearDown(geometry.dispose);
  return geometry;
}

Future<void> _pump(
  WidgetTester tester,
  ValueNotifier<ScanGeometry> geometry, {
  double scale = 1,
  bool overlay = true,
  Widget camera = const ColoredBox(color: Colors.black),
  Widget? top = _card,
  Widget? bottom,
  bool noBottom = false,
  Widget? mark,
  Widget? message,
  Widget? debug,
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

  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: ReaderLayout(
            camera: camera,
            geometry: geometry,
            overlay: overlay,
            top: top,
            bottom: noBottom ? null : (bottom ?? _panelWith()),
            mark: mark,
            message: message,
            debug: debug,
          ),
        ),
      ),
    ),
  );
}

Rect _rect(WidgetTester tester, Key key) => tester.getRect(find.byKey(key));

/// A borda que o fosco desenha.
RenderObject _border(WidgetTester tester) => tester.renderObject(
  find.descendant(
    of: find.byType(ScanFrame),
    matching: find.byType(CustomPaint),
  ),
);

void main() {
  testWidgets('a mira fica entre o cartão e o painel, e encolhe quando eles '
      'crescem com a fonte', (tester) async {
    final heights = <double, double>{};
    for (final scale in const [1.0, 2.0, 3.0]) {
      final geometry = _geometry();
      await _pump(tester, geometry, scale: scale);

      final top = _rect(tester, _top);
      final panel = _rect(tester, _panel);
      final mira = _rect(tester, _mira);
      final reason = 'textScaler $scale';

      // O cartão e o painel têm a altura que pedem, nas margens de sempre.
      expect(top.top, _ceiling, reason: reason);
      expect(top.height, 32 + 38 * scale, reason: reason);
      expect(panel.bottom, _floor, reason: reason);
      expect(panel.height, 187 + 34 * scale, reason: reason);
      expect(top.left, 12, reason: reason);
      expect(top.right, 390 - 12, reason: reason);
      expect(panel.left, 12, reason: reason);
      expect(panel.right, 390 - 12, reason: reason);

      // A mira nunca passa por baixo do painel nem por cima do cartão.
      expect(mira.top, greaterThanOrEqualTo(top.bottom), reason: reason);
      expect(mira.bottom, lessThanOrEqualTo(panel.top), reason: reason);
      expect(mira.left, greaterThanOrEqualTo(0), reason: reason);
      expect(mira.right, lessThanOrEqualTo(390), reason: reason);
      expect(mira.center.dx, closeTo(195, 1e-9), reason: reason);
      expect(
        mira.width / mira.height,
        closeTo(ScanFrame.labelAspect, 1e-9),
        reason: reason,
      );
      expect(
        mira.height,
        greaterThanOrEqualTo(ReaderLayout.minWindow),
        reason: reason,
      );
      expect(tester.takeException(), isNull, reason: reason);
      heights[scale] = mira.height;
    }

    // Com o cartão de 70 e o painel de 221 medidos, sobram 424 entre os 12
    // de folga de cada lado.
    expect(heights[1.0], closeTo(424, 1e-9));
    expect(heights[2.0], lessThan(heights[1.0]!));
    expect(heights[3.0], lessThan(heights[2.0]!));
  });

  testWidgets('a geometria é a mira desenhada, na tela em que foi medida', (
    tester,
  ) async {
    for (final scale in const [1.0, 2.0, 3.0]) {
      final geometry = _geometry();
      await _pump(tester, geometry, scale: scale);

      expect(geometry.value.view, _view);
      expect(geometry.value.window, _rect(tester, _mira));
      expect(
        _border(tester),
        paints..rrect(
          rrect: RRect.fromRectAndRadius(
            geometry.value.window,
            ScanFrame.radius,
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('o painel que pede mais que a tela deixa 120 para a mira, e o '
      'cartão para em 30% da altura', (tester) async {
    final geometry = _geometry();
    await _pump(
      tester,
      geometry,
      scale: 3,
      top: const _Grows(key: _top, fixed: 1000, scaled: 0),
      bottom: const _Grows(key: _panel, fixed: 2000, scaled: 0),
    );

    final top = _rect(tester, _top);
    final panel = _rect(tester, _panel);
    final mira = _rect(tester, _mira);

    expect(top.height, closeTo(844 * ReaderLayout.topShare, 1e-9));
    expect(panel.bottom, _floor);
    expect(mira.height, closeTo(ReaderLayout.minWindow, 1e-9));
    expect(mira.top, greaterThanOrEqualTo(top.bottom));
    expect(mira.bottom, lessThanOrEqualTo(panel.top));
    expect(geometry.value.window, mira);
    expect(tester.takeException(), isNull);
  });

  testWidgets('o ✓ fica no meio da mira, a depuração cobre a câmera, e o '
      'toque passa pelo fosco até o painel', (tester) async {
    var finished = 0;
    final geometry = _geometry();
    await _pump(
      tester,
      geometry,
      bottom: _panelWith(onFinish: () => finished++),
      mark: const SizedBox(key: ValueKey('marca'), width: 120, height: 120),
      debug: const SizedBox.expand(key: ValueKey('depuracao')),
    );

    expect(
      _rect(tester, const ValueKey('marca')).center,
      _rect(tester, _mira).center,
    );
    expect(_rect(tester, const ValueKey('depuracao')), Offset.zero & _view);

    await tester.tap(find.byKey(const ValueKey('finalizar')));
    expect(finished, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sem overlay, a mensagem fica acima do painel, e a mira, o '
      'cartão, o ✓ e a depuração somem', (tester) async {
    for (final scale in const [1.0, 3.0]) {
      final geometry = _geometry();
      await _pump(
        tester,
        geometry,
        scale: scale,
        overlay: false,
        mark: const SizedBox(key: ValueKey('marca'), width: 120, height: 120),
        message: const SizedBox.expand(key: ValueKey('mensagem')),
        debug: const SizedBox.expand(key: ValueKey('depuracao')),
      );
      final reason = 'textScaler $scale';

      final message = _rect(tester, const ValueKey('mensagem'));
      final panel = _rect(tester, _panel);
      expect(message.top, greaterThanOrEqualTo(_statusBar), reason: reason);
      expect(message.bottom, lessThanOrEqualTo(panel.top), reason: reason);
      expect(message.height, greaterThan(0), reason: reason);

      expect(find.byKey(_mira), findsNothing, reason: reason);
      expect(find.byType(ScanFrame), findsNothing, reason: reason);
      expect(find.byKey(_top), findsNothing, reason: reason);
      expect(find.byKey(const ValueKey('marca')), findsNothing);
      expect(find.byKey(const ValueKey('depuracao')), findsNothing);
      // Sem mira desenhada, a que decide também não contém nada: nenhum
      // código de cima conta pela mira de um layout que não a mostra.
      expect(geometry.value.window.isEmpty, isTrue, reason: reason);
      expect(tester.takeException(), isNull, reason: reason);
    }
  });

  testWidgets('sem overlay e sem painel, a mensagem desce até a margem', (
    tester,
  ) async {
    await _pump(
      tester,
      _geometry(),
      overlay: false,
      noBottom: true,
      message: const SizedBox.expand(key: ValueKey('mensagem')),
    );

    final message = _rect(tester, const ValueKey('mensagem'));
    expect(message.top, _ceiling);
    expect(message.bottom, _floor);
    expect(find.byKey(_panel), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a câmera é o primeiro filho e sobrevive à troca do overlay', (
    tester,
  ) async {
    final life = <String>[];
    final camera = _Camera(life);
    final geometry = _geometry();

    for (final overlay in const [true, false, true]) {
      await _pump(
        tester,
        geometry,
        overlay: overlay,
        camera: camera,
        message: const SizedBox.expand(),
      );
      final layout = tester.widget<CustomMultiChildLayout>(
        find.descendant(
          of: find.byType(ReaderLayout),
          matching: find.byType(CustomMultiChildLayout),
        ),
      );
      expect(
        (layout.children.first as LayoutId).child,
        same(camera),
        reason: 'overlay $overlay',
      );
      expect(
        _rect(tester, const ValueKey('camera')),
        Offset.zero & _view,
        reason: 'overlay $overlay',
      );
    }

    expect(life, ['init']);
  });

  testWidgets('com o cartão e o painel de verdade, a mira fica entre os dois '
      'em 1, 2 e 3, e Finalizar responde por cima do fosco', (tester) async {
    // Um envio inventado e um nome da lista: nenhum dado de etiqueta.
    final session = PackageSession()
      ..add(
        const LabelRead(
          shipmentId: '40000000001',
          type: PackageType.residencial,
          bairro: 'Papicu',
          rawBairro: 'Papicu',
        ),
      );
    final heights = <double, double>{};

    for (final scale in const [1.0, 2.0, 3.0]) {
      var finished = 0;
      final geometry = _geometry();
      await _pump(
        tester,
        geometry,
        scale: scale,
        top: ReaderCard(
          data: ReaderCardData.read(session['40000000001']!),
          onCountAgain: (_) {},
        ),
        bottom: PackageCounterBar(
          session: session,
          torchOn: false,
          onTorch: () {},
          onPickType: (_, _) {},
          onOpenList: (_) {},
          onFinish: () => finished++,
        ),
      );
      final reason = 'textScaler $scale';

      final card = _rect(tester, const ValueKey('cartao'));
      final panel = _rect(tester, const ValueKey('painel'));
      final mira = _rect(tester, _mira);

      expect(card.top, _ceiling, reason: reason);
      expect(panel.bottom, _floor, reason: reason);
      expect(mira.top, greaterThanOrEqualTo(card.bottom), reason: reason);
      expect(mira.bottom, lessThanOrEqualTo(panel.top), reason: reason);
      expect(
        mira.height,
        greaterThanOrEqualTo(ReaderLayout.minWindow),
        reason: reason,
      );
      expect(geometry.value.window, mira, reason: reason);
      expect(find.byType(ScanFrame), findsOneWidget, reason: reason);
      expect(tester.takeException(), isNull, reason: reason);
      heights[scale] = mira.height;

      await tester.tap(find.byKey(const ValueKey('finalizar')));
      expect(finished, 1, reason: reason);
    }

    expect(heights[2.0], lessThan(heights[1.0]!));
    expect(heights[3.0], lessThanOrEqualTo(heights[2.0]!));
  });

  testWidgets('o cartão que cresce sozinho move a mira no mesmo quadro, sem '
      'reconstruir o fosco', (tester) async {
    final top = GlobalKey<_GrowingTopState>();
    final geometry = _geometry();
    await _pump(tester, geometry, top: _GrowingTop(key: top));
    // O foco do botão do painel se acomoda no quadro seguinte ao primeiro.
    await tester.pump();
    final before = _rect(tester, _mira);

    // O que reconstruir dentro do leitor. O resto da árvore (o foco do
    // `MaterialApp` se acomodando depois do primeiro quadro) não importa.
    final rebuilt = <Widget>[];
    debugOnRebuildDirtyWidget = (element, _) {
      if (element.widget is ReaderLayout ||
          element.findAncestorWidgetOfExactType<ReaderLayout>() != null) {
        rebuilt.add(element.widget);
      }
    };
    addTearDown(() => debugOnRebuildDirtyWidget = null);

    top.currentState!.grow();
    await tester.pump();
    debugOnRebuildDirtyWidget = null;

    final card = tester.getRect(find.byKey(top));
    final mira = _rect(tester, _mira);
    expect(card.height, 160);
    expect(mira.top, greaterThanOrEqualTo(card.bottom));
    expect(mira.height, lessThan(before.height));
    expect(geometry.value.window, mira);
    expect(
      _border(tester),
      paints..rrect(rrect: RRect.fromRectAndRadius(mira, ScanFrame.radius)),
    );
    // Só o cartão reconstruiu: a mira chegou ao fosco pela pintura.
    expect(rebuilt.map((w) => w.runtimeType).toSet(), {_GrowingTop});
    expect(tester.takeException(), isNull);
  });
}
