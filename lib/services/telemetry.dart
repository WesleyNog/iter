/// Quais telas são abertas e quais ações dão certo, para o dono ver no console
/// do Firebase. Ver `docs/specs/telemetria.md`.
library;

import 'dart:async';
import 'dart:io';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/foundation.dart';
import 'package:iter/Utils/appScreen.dart';
import 'package:iter/Utils/usageEvent.dart';
import 'package:path_provider/path_provider.dart';

/// O build que pode coletar: o de release, ou qualquer um com
/// `--dart-define=TELEMETRIA_DEBUG=true`, para conferir no DebugView. Sem isso
/// o dia de desenvolvimento viraria "uso".
const telemetryAllowed =
    kReleaseMode || bool.fromEnvironment('TELEMETRIA_DEBUG');

/// Para onde vai o que se conta. Existe para o teste não precisar do Firebase.
abstract interface class UsageSink {
  Future<void> setCollection(bool enabled);
  Future<void> screen(String name);
  Future<void> event(String name, Map<String, Object> parameters);
  Future<void> reset();
}

class FirebaseUsageSink implements UsageSink {
  FirebaseAnalytics get _analytics => FirebaseAnalytics.instance;

  @override
  Future<void> setCollection(bool enabled) =>
      _analytics.setAnalyticsCollectionEnabled(enabled);

  @override
  Future<void> screen(String name) =>
      _analytics.logScreenView(screenName: name);

  @override
  Future<void> event(String name, Map<String, Object> parameters) => _analytics
      .logEvent(name: name, parameters: parameters.isEmpty ? null : parameters);

  @override
  Future<void> reset() => _analytics.resetAnalyticsData();
}

/// **Muda até o [start]**: nos testes de tela ninguém a liga, e nada acontece.
///
/// Nenhum método daqui é esperado por tela nenhuma, e nenhum lança. Contar uso
/// é o trabalho menos importante do app.
class Telemetry {
  Telemetry({
    UsageSink? sink,
    this.allowed = telemetryAllowed,
    Future<Directory> Function()? directory,
  }) : _sink = sink ?? FirebaseUsageSink(),
       _directory = directory ?? getApplicationSupportDirectory;

  /// Trocável no teste, para conferir o que uma tela conta.
  static Telemetry instance = Telemetry();

  /// Existe = a pessoa desligou. O caso comum é não haver arquivo nenhum.
  @visibleForTesting
  static const optOutFileName = 'dados_de_uso_desligados';

  final bool allowed;
  final UsageSink _sink;
  final Future<Directory> Function() _directory;

  bool _on = false;
  AppScreen? _screen;

  Future<File> _optOutFile() async =>
      File('${(await _directory()).path}/$optOutFileName');

  /// O interruptor "Dados de uso". Lança se não der para ler.
  Future<bool> isEnabled() async => !await (await _optOutFile()).exists();

  /// Lê a escolha da pessoa e só então liga a coleta.
  ///
  /// Sem conseguir ler, **não coleta**: "não deu para saber" não pode virar
  /// "pode". O SDK guarda o próprio estado entre aberturas, e por isso o
  /// desligado também é dito a ele, e não só presumido.
  Future<void> start() => _guard(() async {
    var enabled = false;
    if (allowed) {
      try {
        enabled = await isEnabled();
      } catch (e) {
        debugPrint('telemetria: escolha ilegível: ${e.runtimeType}');
      }
    }
    await _apply(enabled);
  });

  /// Liga ou desliga. Devolve `false` quando a escolha não pôde ser **gravada**:
  /// ela voltaria atrás na próxima abertura, e a tela precisa dizer isso.
  Future<bool> setEnabled(bool enabled) async {
    // Desligar vale já, antes do disco: nada mais sai enquanto a gravação corre.
    if (!enabled) _on = false;

    try {
      final file = await _optOutFile();
      if (enabled) {
        if (await file.exists()) await file.delete();
      } else {
        await file.create(recursive: true);
      }
    } catch (e) {
      debugPrint('telemetria: escolha não gravada: ${e.runtimeType}');
      return false;
    }

    await _guard(() => _apply(enabled && allowed));
    return true;
  }

  Future<void> _apply(bool enabled) async {
    await _sink.setCollection(enabled);
    final turnedOn = enabled && !_on;
    _on = enabled;

    // A tela que já estava aberta quando a coleta ligou: a primeira do app
    // nasce antes de o arquivo ser lido.
    final screen = _screen;
    if (turnedOn && screen != null) await _sink.screen(screen.id);
  }

  /// A tela que ficou à vista. A mesma duas vezes seguidas conta uma: tocar na
  /// aba já aberta não é visita.
  void screen(AppScreen screen) {
    if (screen == _screen) return;
    _screen = screen;
    if (_on) unawaited(_guard(() => _sink.screen(screen.id)));
  }

  /// Uma ação **que deu certo**. Tocar em salvar com campo faltando não conta.
  void log(UsageEvent event) {
    if (_on) {
      unawaited(_guard(() => _sink.event(event.name, event.parameters)));
    }
  }

  /// Troca o código da instalação. Chamado ao excluir a conta: quem entrar
  /// depois neste aparelho não continua a história de quem saiu.
  Future<void> reset() => _guard(_sink.reset);

  /// Só o tipo do erro no log, que imprime em release também.
  Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      debugPrint('telemetria: falhou: ${e.runtimeType}');
    }
  }
}
