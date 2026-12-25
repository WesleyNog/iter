import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/appScreen.dart';
import 'package:iter/Utils/usageEvent.dart';
import 'package:iter/services/telemetry.dart';

import '../support/fakeUsageSink.dart';

void main() {
  late Directory dir;
  late FakeUsageSink sink;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('telemetria');
    sink = FakeUsageSink();
  });
  tearDown(() => dir.delete(recursive: true));

  Telemetry build({bool allowed = true}) =>
      Telemetry(sink: sink, allowed: allowed, directory: () async => dir);

  test('muda até o start', () {
    build()
      ..screen(AppScreen.lista)
      ..log(UsageEvent.meiPdf);

    expect(sink.screens, isEmpty);
    expect(sink.events, isEmpty);
  });

  test('nasce ligada, e conta a tela que já estava aberta', () async {
    final telemetry = build()..screen(AppScreen.graficos);
    await telemetry.start();

    expect(sink.collection, [true]);
    expect(sink.screens, ['graficos']);

    telemetry.log(UsageEvent.meiPdf);
    expect(sink.events.single.$1, 'mei_pdf');
  });

  test('a mesma tela seguida conta uma', () async {
    final telemetry = build();
    await telemetry.start();
    telemetry
      ..screen(AppScreen.lista)
      ..screen(AppScreen.lista)
      ..screen(AppScreen.resumo)
      ..screen(AppScreen.lista);

    expect(sink.screens, ['lista', 'resumo', 'lista']);
  });

  test('o build de desenvolvimento não coleta', () async {
    final telemetry = build(allowed: false)..screen(AppScreen.lista);
    await telemetry.start();
    await telemetry.setEnabled(true);
    telemetry.log(UsageEvent.meiPdf);

    expect(sink.collection, isNot(contains(true)));
    expect(sink.screens, isEmpty);
    expect(sink.events, isEmpty);
  });

  test('desligar para na hora e vale depois de reabrir', () async {
    final telemetry = build();
    await telemetry.start();
    expect(await telemetry.setEnabled(false), isTrue);
    telemetry
      ..screen(AppScreen.lista)
      ..log(UsageEvent.meiPdf);
    expect(sink.collection.last, isFalse);

    final reopened = build()..screen(AppScreen.graficos);
    await reopened.start();
    reopened.log(UsageEvent.meiPdf);

    expect(await reopened.isEnabled(), isFalse);
    expect(sink.collection.last, isFalse);
    expect(sink.screens, isEmpty);
    expect(sink.events, isEmpty);
  });

  test('religar conta a tela de agora', () async {
    final telemetry = build();
    await telemetry.start();
    await telemetry.setEnabled(false);
    telemetry.screen(AppScreen.resumo);
    await telemetry.setEnabled(true);

    expect(sink.screens, ['resumo']);
    expect(await telemetry.isEnabled(), isTrue);
  });

  // "Não deu para saber" não pode virar "pode".
  test('escolha ilegível não coleta', () async {
    final telemetry = Telemetry(
      sink: sink,
      allowed: true,
      directory: () async => throw const FileSystemException('disco'),
    );
    await telemetry.start();
    telemetry.log(UsageEvent.meiPdf);

    expect(sink.collection, [false]);
    expect(sink.events, isEmpty);
    expect(await telemetry.setEnabled(false), isFalse);
  });

  test('o SDK falhando não lança', () async {
    final telemetry = build();
    await telemetry.start();
    sink.fail = true;
    telemetry
      ..screen(AppScreen.lista)
      ..log(UsageEvent.meiPdf);
    await telemetry.reset();
    await telemetry.start();
    await Future<void>.delayed(Duration.zero);
  });
}
