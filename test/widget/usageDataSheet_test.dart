import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iter/services/telemetry.dart';
import 'package:iter/widget/usageDataSheet.dart';

import '../support/fakeUsageSink.dart';

/// O disco é de verdade, e só anda dentro do `runAsync`: uma volta por `await`
/// do caminho.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pumpAndSettle();
  }
}

Future<void> _open(WidgetTester tester) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showUsageDataSheet(context),
            child: const Text('abrir'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await _settle(tester);
}

final _switch = find.byKey(const Key('usage-data-switch'));

bool _value(WidgetTester tester) =>
    tester.widget<SwitchListTile>(_switch).value;

void main() {
  testWidgets('abre ligado, e desligar para a coleta', (tester) async {
    final sink = await fakeTelemetry(tester);
    await _open(tester);
    expect(_value(tester), isTrue);

    await tester.tap(_switch);
    await _settle(tester);

    expect(_value(tester), isFalse);
    expect(sink.collection, [true, false]);
    late bool enabled;
    await tester.runAsync(
      () async => enabled = await Telemetry.instance.isEnabled(),
    );
    expect(enabled, isFalse);
  });

  testWidgets('sem conseguir ler, trava o interruptor e diz', (tester) async {
    Telemetry.instance = Telemetry(
      sink: FakeUsageSink(),
      allowed: true,
      directory: () async => throw const FileSystemException('disco'),
    );
    await _open(tester);

    expect(tester.widget<SwitchListTile>(_switch).onChanged, isNull);
    expect(find.textContaining('nada é enviado'), findsOneWidget);
  });
}
