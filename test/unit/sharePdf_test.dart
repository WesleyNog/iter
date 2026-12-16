import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iter/services/sharePdf.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('cada envio troca o anterior, em vez de acumular', () async {
    final temp = await Directory.systemTemp.createTemp('iter_share_test');
    addTearDown(() => temp.delete(recursive: true));

    final shared = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    void mock(String name, Object? Function(MethodCall call) answer) {
      final channel = MethodChannel(name);
      messenger.setMockMethodCallHandler(channel, (call) async => answer(call));
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    }

    mock('plugins.flutter.io/path_provider', (_) => temp.path);
    mock('dev.fluttercommunity.plus/share', (call) {
      final path = ((call.arguments as Map)['paths'] as List).single as String;
      // O arquivo existe, inteiro, na hora em que a folha abre.
      expect(File(path).readAsBytesSync(), isNotEmpty);
      shared.add(path);
      return 'ok';
    });

    await sharePdf(Uint8List.fromList([1]), '2025.pdf', origin: Rect.zero);
    await sharePdf(Uint8List.fromList([2, 3]), '2026.pdf', origin: Rect.zero);

    expect(shared.map((path) => path.split('/').last), [
      '2025.pdf',
      '2026.pdf',
    ]);
    final left = temp.listSync(recursive: true).whereType<File>();
    expect(left.map((file) => file.path.split('/').last), ['2026.pdf']);
    expect(left.single.readAsBytesSync(), [2, 3]);
  });
}
