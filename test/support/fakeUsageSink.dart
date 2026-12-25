import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:iter/services/telemetry.dart';

/// Anota o que sairia para o Analytics. [fail] imita o SDK lançando.
class FakeUsageSink implements UsageSink {
  final screens = <String>[];
  final events = <(String, Map<String, Object>)>[];
  final collection = <bool>[];
  int resets = 0;
  bool fail = false;

  void _maybeFail() {
    if (fail) throw StateError('sdk');
  }

  @override
  Future<void> setCollection(bool enabled) async {
    _maybeFail();
    collection.add(enabled);
  }

  @override
  Future<void> screen(String name) async {
    _maybeFail();
    screens.add(name);
  }

  @override
  Future<void> event(String name, Map<String, Object> parameters) async {
    _maybeFail();
    events.add((name, parameters));
  }

  @override
  Future<void> reset() async {
    _maybeFail();
    resets++;
  }
}

/// Põe no lugar da telemetria do app uma já ligada, e devolve o que ela conta.
Future<FakeUsageSink> installFakeTelemetry() async {
  final sink = FakeUsageSink();
  final dir = await Directory.systemTemp.createTemp('telemetria');
  Telemetry.instance = Telemetry(
    sink: sink,
    allowed: true,
    directory: () async => dir,
  );
  await Telemetry.instance.start();
  return sink;
}

/// O [installFakeTelemetry] para teste de widget, onde o disco só anda dentro
/// do `runAsync`.
Future<FakeUsageSink> fakeTelemetry(WidgetTester tester) async =>
    (await tester.runAsync(installFakeTelemetry))!;
