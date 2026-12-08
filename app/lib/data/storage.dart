// Хранение на телефоне: профиль, состояние героя, ответы на утренние мысли.

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../engine/state.dart';
import '../engine/world.dart';

class Profile {
  Profile({
    this.name = '',
    this.email = '',
    this.consent = false,
    this.analyticsConsent = false,
    int thoughtReadThrough = 0,
    Map<int, int>? thoughtDays,
    this.onboarded = false,
    this.prologueRead = false,
    this.morningHour = 8,
    this.morningMinute = 0,
    this.notifications = true,
    this.surveyAnswered = false,
    this.stepsSensor = true,
    this.stepsHc = true,
    this.stepMul = 5,
    this.premiumTest = true,
    this.sound = true,
    List<Map<String, dynamic>>? journeys,
    List<String>? wildSeen,
    List<String>? randomSeen,
    List<String>? nightSeen,
    Map<String, List<String>>? collected,
    Map<String, String>? postcards,
    this.challenge,
    List<String>? challengeHistory,
    this.challengesDone = 0,
  })  : thoughtReadThrough = thoughtReadThrough < 0 ? 0 : thoughtReadThrough,
        thoughtDays = thoughtDays ?? {},
        journeys = journeys ?? [],
        wildSeen = wildSeen ?? [],
        randomSeen = randomSeen ?? [],
        nightSeen = nightSeen ?? [],
        collected = collected ?? {},
        postcards = postcards ?? {},
        challengeHistory = challengeHistory ?? [];

  String name;
  String email;
  bool consent;
  bool analyticsConsent;
  // Сквозная позиция цикла хранится в профиле. Дни привязаны к текущему пути.
  int thoughtReadThrough;
  final Map<int, int> thoughtDays;

  int thoughtOrdinal(int day) => thoughtDays[day] ?? thoughtReadThrough + 1;

  bool recordThoughtViewed(int day, int ordinal) {
    if (day < 1 || thoughtDays.containsKey(day) || ordinal != thoughtReadThrough + 1) return false;
    thoughtDays[day] = ordinal;
    thoughtReadThrough = ordinal;
    return true;
  }

  void startThoughtJourney() => thoughtDays.clear();

  bool onboarded;
  bool prologueRead;
  int morningHour;
  int morningMinute;
  bool notifications;
  bool surveyAnswered;

  /// Какие источники шагов учитываются: датчик телефона и Health Connect (по умолчанию оба).
  /// Датчик в фоне копит данные независимо от переключателя — меняется только то, что засчитывается.
  bool stepsSensor;
  bool stepsHc;

  /// Соотношение шагов: сколько игровых шагов за один реальный (1, 3 или 5). Переживает сброс пути.
  int stepMul;

  /// Подписка в тестовой сборке (оплаты ещё нет): переключатель в настройках. По умолчанию включена,
  /// чтобы тестировщики шли дальше первой главы; выключи — увидишь бесплатную версию.
  bool premiumTest;

  /// Звуки природы на ночёвках и в событиях (25.11). По умолчанию включены.
  bool sound;

  /// Итоги пройденных путей (снимки JourneyStats.toJson + даты): переживают сброс пути, видны в Журнале.
  List<Map<String, dynamic>> journeys;

  /// Дикие звери, встреченные во всех путях (V5-64): в новом пути сначала выпадают остальные.
  List<String> wildSeen;
  /// Случайные события, что игрок уже видел в прошлых путях (25.11): в новом пути сначала остальные.
  List<String> randomSeen;
  /// Круг ночёвок продолжается и в новом пути (25.11): сначала сцены, которых ещё не было.
  List<String> nightSeen;

  /// Записная книжка путника (25.11): всё, что игрок видел во всех путях — не сбрасывается.
  /// Разделы: spirits, animals, meetings, nights, places, thoughts.
  Map<String, List<String>> collected;
  /// Открытки с маршрута: место → дата, когда Сергей туда впервые пришёл (yyyy-MM-dd).
  Map<String, String> postcards;

  /// Испытание недели (25.11): собирается генератором, см. app/challenges.dart. null — ещё не выдано.
  Map<String, dynamic>? challenge;
  /// Что уже выпадало (вид, название, примета) — чтобы не повторяться.
  List<String> challengeHistory;
  int challengesDone;

  Json toJson() => {
        'name': name,
        'email': email,
        'consent': consent,
        'analyticsConsent': analyticsConsent,
        'thoughtReadThrough': thoughtReadThrough,
        'thoughtDays': thoughtDays.map((day, ordinal) => MapEntry('$day', ordinal)),
        'onboarded': onboarded,
        'prologueRead': prologueRead,
        'morningHour': morningHour,
        'morningMinute': morningMinute,
        'notifications': notifications,
        'surveyAnswered': surveyAnswered,
        'stepsSensor': stepsSensor,
        'stepsHc': stepsHc,
        'stepMul': stepMul,
        'premiumTest': premiumTest,
        'sound': sound,
        'journeys': journeys,
        'wildSeen': wildSeen,
        'randomSeen': randomSeen,
        'nightSeen': nightSeen,
        'collected': collected,
        'postcards': postcards,
        'challenge': challenge,
        'challengeHistory': challengeHistory,
        'challengesDone': challengesDone,
      };

  static Profile fromJson(Json j, {int? journeyDay, Set<int> answerDays = const {}}) {
    final profile = Profile(
        name: j['name'] as String? ?? '',
        email: j['email'] as String? ?? '',
        consent: j['consent'] == true,
        analyticsConsent: j['analyticsConsent'] == true,
        thoughtReadThrough: toI(j['thoughtReadThrough'] ?? 0),
        thoughtDays: {
          for (final entry in ((j['thoughtDays'] as Map?) ?? const {}).entries)
            if (int.tryParse('${entry.key}') case final int day when day > 0)
              if (entry.value is int && entry.value > 0) day: entry.value as int,
        },
        onboarded: j['onboarded'] == true,
        prologueRead: j['prologueRead'] == true,
        morningHour: toI(j['morningHour'] ?? 8),
        morningMinute: toI(j['morningMinute'] ?? 0),
        notifications: j['notifications'] != false,
        surveyAnswered: j['surveyAnswered'] == true,
        // Старые сохранения без этих полей: оба источника включены.
        stepsSensor: j['stepsSensor'] != false,
        stepsHc: j['stepsHc'] != false,
        stepMul: const [1, 3, 5].contains(j['stepMul']) ? toI(j['stepMul']) : 5,
        premiumTest: j['premiumTest'] != false,
        sound: j['sound'] != false,
        journeys: [for (final x in (j['journeys'] as List?) ?? const []) if (x is Map) x.cast<String, dynamic>()],
        wildSeen: [for (final x in (j['wildSeen'] as List?) ?? const []) if (x is String) x],
        randomSeen: [for (final x in (j['randomSeen'] as List?) ?? const []) if (x is String) x],
        nightSeen: [for (final x in (j['nightSeen'] as List?) ?? const []) if (x is String) x],
        collected: {
          for (final e in ((j['collected'] as Map?) ?? const {}).entries)
            '${e.key}': [for (final x in (e.value as List?) ?? const []) if (x is String) x],
        },
        postcards: {
          for (final e in ((j['postcards'] as Map?) ?? const {}).entries)
            if (e.value is String) '${e.key}': e.value as String,
        },
        challenge: (j['challenge'] as Map?)?.cast<String, dynamic>(),
        challengeHistory: [for (final x in (j['challengeHistory'] as List?) ?? const []) if (x is String) x],
        challengesDone: toI(j['challengesDone'] ?? 0),
      );
    if (!j.containsKey('thoughtDays')) profile._migrateThoughts(j, journeyDay, answerDays);
    return profile;
  }

  void _migrateThoughts(Json j, int? journeyDay, Set<int> answerDays) {
    final hadCursor = j.containsKey('thoughtReadThrough');
    final opened = {
      for (final id in collected['thoughts'] ?? const <String>[])
        if (int.tryParse(id) case final int number when number > 0) number,
    };
    if (!hadCursor) {
      // Самые старые версии сохраняли только номера открытых мыслей в книжке.
      while (opened.contains(thoughtReadThrough + 1)) {
        thoughtReadThrough++;
      }
    }
    if (journeyDay == null) return;
    final ahead = ((j['thoughtReadAhead'] as List?) ?? const []).whereType<int>().toSet();
    final skipped = ((j['thoughtSkip'] as List?) ?? const []).whereType<int>().toSet();
    var ordinal = toI(j['thoughtStart'] ?? 0);
    for (var day = 1; day <= journeyDay; day++) {
      ordinal++;
      while (skipped.contains(ordinal)) {
        ordinal++;
      }
      final wasViewed = ordinal <= thoughtReadThrough ||
          (hadCursor ? ahead.contains(ordinal) : opened.contains(ordinal));
      if (answerDays.contains(day) || (wasViewed && (day < journeyDay || ordinal <= thoughtReadThrough))) {
        thoughtDays[day] = ordinal;
      }
    }
  }
}

class Storage {
  Storage(this._p);
  final SharedPreferences _p;

  static const _kProfile = 'profile_v1';
  static const _kHero = 'hero_v1';
  static const _kHeroSnapshot = 'hero_snapshot_v2';
  static const _kAnswers = 'answers_v1';
  static const _kThoughtSeen = 'thought_seen_v1';
  static const _kNotifSent = 'notif_sent_v1';
  static const _kNotifPlanned = 'notif_planned_v1';
  static const _kHeroBroken = 'hero_v1_broken';
  static const _kHeroBackup = 'hero_v1_backup';
  static const _kHeroRev = 'hero_rev_v1';
  static const _kLoadout = 'loadout_v1';
  static const _kSummaryDay = 'analytics_summary_day_v1';
  static const _kManualSteps = 'manual_steps_v1';

  Profile loadProfile({int? journeyDay}) {
    final raw = _p.getString(_kProfile);
    if (raw == null) return Profile();
    try {
      final json = (jsonDecode(raw) as Map).cast<String, dynamic>();
      final answerDays = {
        if (journeyDay != null && !json.containsKey('thoughtDays'))
          for (final key in loadAnswers().keys)
            if (int.tryParse(key) case final int day) day,
      };
      return Profile.fromJson(json, journeyDay: journeyDay, answerDays: answerDays);
    } catch (_) {
      return Profile();
    }
  }

  Future<void> saveProfile(Profile p) async {
    if (!await _p.setString(_kProfile, jsonEncode(p.toJson()))) {
      throw StateError('Could not save profile');
    }
  }

  // MainActivity uses singleTask. Serialize writes and resets from any controller in its Dart isolate.
  static Future<void> _heroWrites = Future<void>.value();
  int _heroRev = 0;
  bool _resetting = false;

  Future<T> _queueHeroWrite<T>(Future<T> Function() operation) {
    final result = _heroWrites.then((_) => operation());
    _heroWrites = result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }

  ({int revision, String? current, String? previous}) _readSnapshot() {
    final raw = _p.getString(_kHeroSnapshot);
    if (raw != null) {
      final snapshot = jsonDecode(raw) as Map<String, dynamic>;
      return (
        revision: snapshot['revision'] as int,
        current: snapshot['current'] as String?,
        previous: snapshot['previous'] as String?,
      );
    }
    // Both the published format and V5-79's separate backup can be migrated.
    return (
      revision: _p.getInt(_kHeroRev) ?? 0,
      current: _p.getString(_kHero),
      previous: _p.getString(_kHeroBackup),
    );
  }

  /// With [world], legacy hero state is migrated by HeroState.fromJson.
  HeroState? loadHero([World? world]) {
    final snapshot = _readSnapshot();
    _heroRev = snapshot.revision;
    final hero = _decodeHero(snapshot.current, world) ?? _decodeHero(snapshot.previous, world);
    if (hero == null && (snapshot.current != null || snapshot.previous != null)) {
      throw const FormatException('Hero save could not be read');
    }
    return hero;
  }

  HeroState? _decodeHero(String? raw, World? world) {
    if (raw == null) return null;
    try {
      final data = (jsonDecode(raw) as Map).cast<String, dynamic>();
      if (data['pos'] is! num || data['startDay'] is! String || data['stats'] is! Map) {
        return null;
      }
      return HeroState.fromJson(data, world);
    } catch (_) {
      return null;
    }
  }

  // Capture before the first await: the controller can mutate the same HeroState again.
  Future<bool> saveHero(HeroState hero) {
    if (_resetting) return Future.value(false);
    final raw = jsonEncode(hero.toJson());
    return _queueHeroWrite(() async {
      await _p.reload();
      final disk = _readSnapshot();
      if (disk.revision > _heroRev) return false;
      final previous = _decodeHero(disk.current, null) != null ? disk.current : disk.previous;
      return _writeSnapshot(disk.revision + 1, raw, previous ?? raw);
    });
  }

  Future<bool> _writeSnapshot(int revision, String? current, String? previous) async {
    // All fields change in one preferences write, including the reset marker.
    final ok = await _p.setString(_kHeroSnapshot, jsonEncode({
      'revision': revision,
      'current': current,
      'previous': previous,
    }));
    if (ok) _heroRev = revision;
    return ok;
  }

  Future<bool> heroChangedElsewhere() async {
    await _heroWrites;
    await _p.reload();
    return _readSnapshot().revision > _heroRev;
  }

  Future<HeroState?> loadHeroFresh([World? world]) async {
    await _heroWrites;
    await _p.reload();
    return loadHero(world);
  }

  /// Ответы игрока Сергею: {день мысли: {text, at}} — только на телефоне.
  Map<String, Json> loadAnswers() {
    final raw = _p.getString(_kAnswers);
    if (raw == null) return {};
    try {
      return (jsonDecode(raw) as Map).map((k, v) => MapEntry(k as String, (v as Map).cast<String, dynamic>()));
    } catch (_) {
      return {};
    }
  }

  Future<void> saveAnswers(Map<String, Json> a) => _p.setString(_kAnswers, jsonEncode(a));

  /// Выбранный на экране «Собери рюкзак» набор (до создания героя): {gear: [...], pack: {...}, default: bool}.
  Json? loadLoadout() {
    final raw = _p.getString(_kLoadout);
    if (raw == null) return null;
    try {
      return (jsonDecode(raw) as Map).cast<String, dynamic>();
    } catch (_) {
      return null;
    }
  }

  Future<void> saveLoadout(Json j) => _p.setString(_kLoadout, jsonEncode(j));

  Future<void> clearLoadout() async {
    await _p.remove(_kLoadout);
  }

  /// Ручной ввод шагов (V5-54): {день yyyy-MM-dd: шагов за день по часам}. Одна поправка на дату.
  Map<String, int> loadManualSteps() {
    final raw = _p.getString(_kManualSteps);
    if (raw == null) return {};
    try {
      return (jsonDecode(raw) as Map).map((k, v) => MapEntry(k as String, toI(v)));
    } catch (_) {
      return {};
    }
  }

  Future<void> saveManualSteps(Map<String, int> m) => _p.setString(_kManualSteps, jsonEncode(m));

  /// День последней «сводки дня» для статистики (чтобы отправлять её раз в сутки).
  String? lastSummaryDay() => _p.getString(_kSummaryDay);
  Future<void> setSummaryDay(String day) => _p.setString(_kSummaryDay, day);


  /// Сколько событийных уведомлений уже ушло: {день: штук} — для лимита в день между перепланированиями.
  Map<String, int> loadNotifSent() {
    final raw = _p.getString(_kNotifSent);
    if (raw == null) return {};
    try {
      return (jsonDecode(raw) as Map).map((k, v) => MapEntry(k as String, toI(v)));
    } catch (_) {
      return {};
    }
  }

  /// Время (мс) событийных уведомлений из последнего плана.
  List<int> loadNotifPlanned() {
    final raw = _p.getString(_kNotifPlanned);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List).map(toI).toList();
    } catch (_) {
      return [];
    }
  }

  /// Записывает синхронно в кэш (await нужен только для диска), поэтому параллельные вызовы не теряют счёт.
  Future<void> saveNotifState(Map<String, int> sent, List<int> planned) => Future.wait([
        _p.setString(_kNotifSent, jsonEncode(sent)),
        _p.setString(_kNotifPlanned, jsonEncode(planned)),
      ]);

  Future<void> resetJourney() async {
    _resetting = true;
    try {
      await _queueHeroWrite(() async {
        await _p.reload();
        if (!await _writeSnapshot(_readSnapshot().revision + 1, null, null)) {
          throw StateError('Could not reset hero save');
        }
        for (final key in [
          _kHero, _kHeroRev, _kHeroBroken, _kHeroBackup, _kNotifPlanned,
          _kAnswers, _kThoughtSeen, _kLoadout, _kManualSteps,
        ]) {
          await _p.remove(key);
        }
      });
    } finally {
      _resetting = false;
    }
  }
}
