/// Como o iter abre uma tela, e como a telemetria sabe qual ficou à vista. Ver
/// `docs/specs/telemetria.md`.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:iter/Utils/appScreen.dart';
import 'package:iter/services/telemetry.dart';

/// Uma `MaterialPageRoute` que diz qual tela é.
///
/// **Toda tela abre por aqui.** Sem nome a rota não apareceria nos relatórios e
/// nada avisaria, então um teste recusa `MaterialPageRoute(` em qualquer outro
/// arquivo.
class AppRoute<T> extends MaterialPageRoute<T> {
  AppRoute(this.screen, WidgetBuilder builder) : super(builder: builder);

  final AppScreen screen;
}

AppRoute<T> appRoute<T>(AppScreen screen, WidgetBuilder builder) =>
    AppRoute<T>(screen, builder);

/// A única rota nomeada do app, que não passa por [appRoute].
const addIterRoute = '/addIter';

/// Diz à [Telemetry] qual tela está à vista.
///
/// Não é o `FirebaseAnalyticsObserver`: para ele a primeira rota seria só `/`,
/// e nela moram o login, as quatro abas da Home e as três de Amigos. Quem está
/// lá avisa por [showBase], e voltar para a Home conta a aba, não `/`.
class ScreenTracker extends NavigatorObserver {
  ScreenTracker({Telemetry? telemetry}) : _injected = telemetry;

  static final ScreenTracker instance = ScreenTracker();

  final Telemetry? _injected;

  /// Só páginas. Folhas, diálogos e menus passam por cima sem trocar de tela.
  final List<PageRoute<dynamic>> _pages = [];

  AppScreen? _base;
  bool _scheduled = false;

  /// O que a primeira rota mostra: o login ou a aba. Com outra tela por cima,
  /// só vale quando ela fechar.
  void showBase(AppScreen screen) {
    _base = screen;
    _schedule();
  }

  AppScreen? get _visible {
    if (_pages.length <= 1) return _base;
    final top = _pages.last;
    if (top is AppRoute) return top.screen;
    if (top.settings.name == addIterRoute) return AppScreen.novaRota;
    return null;
  }

  /// Num microtask: `popUntil` fecha várias telas de uma vez, e as do meio não
  /// chegaram a ser vistas.
  void _schedule() {
    if (_scheduled) return;
    _scheduled = true;
    scheduleMicrotask(() {
      _scheduled = false;
      final screen = _visible;
      if (screen != null) (_injected ?? Telemetry.instance).screen(screen);
    });
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is! PageRoute) return;
    _pages.add(route);
    _schedule();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _removed(route);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _removed(route);

  void _removed(Route<dynamic> route) {
    if (route is PageRoute && _pages.remove(route)) _schedule();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final at = oldRoute is PageRoute ? _pages.indexOf(oldRoute) : -1;
    if (at < 0) return;
    if (newRoute is PageRoute) {
      _pages[at] = newRoute;
    } else {
      _pages.removeAt(at);
    }
    _schedule();
  }
}
