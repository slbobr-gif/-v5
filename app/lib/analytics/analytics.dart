// Аналитика: AppMetrica (если задан ключ при сборке) + локальный журнал для отладки.
// Вложенные параметры (Map в Map) можно: плагин кодирует их в JSON, в отчёте — дерево.
// Ключ: --dart-define=APPMETRICA_KEY=... (в GitHub — секрет APPMETRICA_KEY).
// Где взять: appmetrica.yandex.ru → «Добавить приложение» → «Ключ API» (см. docs/HOWTO-APK.md).

import 'dart:async';

import 'package:appmetrica_plugin/appmetrica_plugin.dart';

class LoggedEvent {
  LoggedEvent(this.at, this.name, this.params);
  final DateTime at;
  final String name;
  final Map<String, Object> params;
}

class Analytics {
  Analytics._();
  static final Analytics instance = Analytics._();

  static const _key = String.fromEnvironment('APPMETRICA_KEY');
  bool _active = false;
  final List<LoggedEvent> log = [];

  bool get remoteEnabled => _active;

  /// Ключ AppMetrica — UUID. Кривой ключ (пробел, кавычки) не передаём в SDK: он может уронить запуск.
  static String get _cleanKey => _key.trim().replaceAll('"', '').replaceAll("'", '');
  static final _uuid = RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');

  bool _activated = false;
  bool _consentRequested = false;
  Future<void> _consentChange = Future<void>.value();

  Future<void> setConsent(bool granted) {
    _consentRequested = granted;
    if (!granted) _active = false;
    return _consentChange = _consentChange.then((_) async {
      final key = _cleanKey;
      if (!_uuid.hasMatch(key)) return;
      try {
        if (!_activated && granted) {
          await AppMetrica.activate(AppMetricaConfig(
            key,
            dataSendingEnabled: false,
            locationTracking: false,
            advIdentifiersTracking: false,
            appOpenTrackingEnabled: false,
          ));
          _activated = true;
        }
        if (_activated) {
          if (granted && _consentRequested) await AppMetrica.setUserProfileID(null);
          await AppMetrica.setDataSendingEnabled(granted && _consentRequested);
          _active = granted && _consentRequested;
        }
      } catch (_) {
        _active = false;
      }
    });
  }

  void event(String name, [Map<String, Object> params = const {}]) {
    _record(name, params);
    if (!_active) return;
    final report = params.isEmpty ? AppMetrica.reportEvent(name) : AppMetrica.reportEventWithMap(name, params);
    unawaited(report.catchError((Object _) {}));
  }

  /// Атрибуты профиля (одно значение на пользователя, новое затирает старое): глава, километры, монеты…
  /// Каждый атрибут сначала заводят в AppMetrica: Настройки → Атрибуты профилей (иначе значение не сохранится).
  Future<void> profileAttrs(Map<String, Object> attrs) async {
    _record('profile_attrs', attrs);
    if (!_active || attrs.isEmpty) return;
    try {
      await AppMetrica.reportUserProfile(AppMetricaUserProfile([
        for (final e in attrs.entries)
          if (e.value is num)
            AppMetricaNumberAttribute.withValue(e.key, (e.value as num).toDouble())
          else
            AppMetricaStringAttribute.withValue(e.key, '${e.value}'),
      ]));
    } catch (_) {}
  }

  void _record(String name, Map<String, Object> params) {
    log.add(LoggedEvent(DateTime.now(), name, params));
    if (log.length > 300) log.removeRange(0, log.length - 300);
  }

  /// Корзина для числа: в отчёте AppMetrica видно распределение («100–199» монет), а не тысяча разных значений.
  static String bucket(num v, List<num> edges) {
    if (v < edges.first) return '<${edges.first}';
    for (var i = 0; i + 1 < edges.length; i++) {
      if (v < edges[i + 1]) return '${edges[i]}–${edges[i + 1] - 1}';
    }
    return '${edges.last}+';
  }

  Future<void> flush() async {
    if (!_active) return;
    try {
      await AppMetrica.sendEventsBuffer();
    } catch (_) {}
  }
}
