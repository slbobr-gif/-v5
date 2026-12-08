// V5-44: «прошёл квесты, закрыл, зашёл — всё откатилось». Причина — два Flutter-движка (две MainActivity)
// писали одно сохранение; устаревший движок затирал свежую запись. Storage.saveHero теперь сверяет номер записи.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:putnik/data/content_repository.dart';
import 'package:putnik/data/storage.dart';
import 'package:putnik/engine/state.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('устаревшая копия героя не затирает свежее сохранение другого движка', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final w = (await loadGameContent()).world;
    final prefs = await SharedPreferences.getInstance();
    final first = Storage(prefs); // старый движок (в фоне)
    final second = Storage(prefs); // новый движок (открыт сейчас)
    expect(await first.saveHero(HeroState.create(w, 7, 1777622400000, '2026-05-01')), isTrue);

    final stale = first.loadHero(w)!;
    final fresh = second.loadHero(w)!;
    fresh.coins = 999; // игрок прошёл события во втором движке
    expect(await second.saveHero(fresh), isTrue);

    stale.coins = 1; // таймер старого движка пытается сохранить свою копию
    expect(await first.heroChangedElsewhere(), isTrue);
    expect(await first.saveHero(stale), isFalse);
    expect(second.loadHero(w)!.coins, 999);

    final adopted = (await first.loadHeroFresh(w))!;
    expect(adopted.coins, 999);
    expect(await first.saveHero(adopted), isTrue);
    expect(await second.heroChangedElsewhere(), isTrue);
  });

  test('после сброса можно начать новый путь', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final w = (await loadGameContent()).world;
    final st = Storage(await SharedPreferences.getInstance());
    expect(await st.saveHero(HeroState.create(w, 7, 1777622400000, '2026-05-01')), isTrue);
    await st.resetJourney();
    expect(st.loadHero(w), isNull);
    expect(await st.saveHero(HeroState.create(w, 8, 1777622400000, '2026-05-01')), isTrue);
  });
  test('повреждённое основное сохранение восстанавливается из резерва', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final w = (await loadGameContent()).world;
    final prefs = await SharedPreferences.getInstance();
    final st = Storage(prefs);
    final hero = HeroState.create(w, 7, 1777622400000, '2026-05-01');
    hero.coins = 123;
    expect(await st.saveHero(hero), isTrue);
    hero.coins = 456;
    expect(await st.saveHero(hero), isTrue);
    expect(st.loadHero(w)!.coins, 456);
    final snapshot = jsonDecode(prefs.getString('hero_snapshot_v2')!) as Map<String, dynamic>;
    snapshot['current'] = '{broken';
    await prefs.setString('hero_snapshot_v2', jsonEncode(snapshot));
    expect(st.loadHero(w)!.coins, 123);
    final recovered = st.loadHero(w)!;
    recovered.coins = 789;
    expect(await st.saveHero(recovered), isTrue);
    expect(st.loadHero(w)!.coins, 789);
    final next = jsonDecode(prefs.getString('hero_snapshot_v2')!) as Map<String, dynamic>;
    next['current'] = '{broken again';
    await prefs.setString('hero_snapshot_v2', jsonEncode(next));
    expect(st.loadHero(w)!.coins, 123);
  });

  test('первое сохранение имеет резерв; сброс удаляет обе копии', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final w = (await loadGameContent()).world;
    final prefs = await SharedPreferences.getInstance();
    final st = Storage(prefs);
    final hero = HeroState.create(w, 7, 1777622400000, '2026-05-01');
    hero.coins = 321;
    expect(await st.saveHero(hero), isTrue);
    final snapshot = jsonDecode(prefs.getString('hero_snapshot_v2')!) as Map<String, dynamic>;
    snapshot['current'] = null;
    await prefs.setString('hero_snapshot_v2', jsonEncode(snapshot));
    expect(st.loadHero(w)!.coins, 321);
    await st.resetJourney();
    expect(st.loadHero(w), isNull);
    expect(prefs.getString('hero_snapshot_v2'), contains('"previous":null'));
  });

  test('сохранение 0.7.11 читается и переносится при первой записи', () async {
    final world = (await loadGameContent()).world;
    final hero = HeroState.create(world, 7, 1777622400000, '2026-05-01')..coins = 42;
    SharedPreferences.setMockInitialValues({
      'hero_v1': jsonEncode(hero.toJson()),
      'hero_rev_v1': 40,
    });
    final prefs = await SharedPreferences.getInstance();
    final storage = Storage(prefs);
    final loaded = storage.loadHero(world)!;
    expect(loaded.coins, 42);
    loaded.coins = 43;
    expect(await storage.saveHero(loaded), isTrue);
    expect(Storage(prefs).loadHero(world)!.coins, 43);
    expect(prefs.getString('hero_snapshot_v2'), contains('"revision":41'));
  });

  test('быстрые записи сохраняются последовательно, сброс защищает от чужой старой копии', () async {
    SharedPreferences.setMockInitialValues({});
    final world = (await loadGameContent()).world;
    final prefs = await SharedPreferences.getInstance();
    final storage = Storage(prefs);
    final hero = HeroState.create(world, 7, 1777622400000, '2026-05-01')..coins = 20;
    final first = storage.saveHero(hero);
    hero.coins = 30;
    final second = storage.saveHero(hero);
    expect(await Future.wait([first, second]), [true, true]);
    final otherStorage = Storage(prefs);
    final oldCopy = otherStorage.loadHero(world)!;
    expect(oldCopy.coins, 30);
    await storage.resetJourney();
    expect(await otherStorage.saveHero(oldCopy), isFalse);
    expect(storage.loadHero(world), isNull);
  });

  test('нечитаемый путь не выглядит как новый игрок', () async {
    SharedPreferences.setMockInitialValues({'hero_v1': '{broken'});
    final storage = Storage(await SharedPreferences.getInstance());
    expect(storage.loadHero, throwsFormatException);
  });

  test('старое согласие на обработку шагов не включает отправку аналитики', () {
    final profile = Profile.fromJson({'consent': true});
    expect(profile.consent, isTrue);
    expect(profile.analyticsConsent, isFalse);
    profile.analyticsConsent = true;
    expect(Profile.fromJson(profile.toJson()).analyticsConsent, isTrue);
  });

  test('новый путь продолжает с 91-й; после 365-й начинается новый цикл', () async {
    final content = await loadGameContent();
    final profile = Profile();
    for (var day = 1; day <= 90; day++) {
      expect(profile.recordThoughtViewed(day, day), isTrue);
    }
    final loaded = Profile.fromJson(profile.toJson())..startThoughtJourney();
    expect(content.thoughts.length, 365);
    expect(content.thoughtForDay(loaded.thoughtOrdinal(1)).day, 91);
    for (var day = 1; day <= 275; day++) {
      expect(content.thoughtForDay(loaded.thoughtOrdinal(day)).day, 90 + day);
      expect(loaded.recordThoughtViewed(day, 90 + day), isTrue);
    }
    expect(content.thoughtForDay(loaded.thoughtOrdinal(275)).day, 365);
    expect(content.thoughtForDay(loaded.thoughtOrdinal(276)).day, 1);
    loaded.startThoughtJourney();
    expect(content.thoughtForDay(loaded.thoughtOrdinal(1)).day, 1);
    expect(loaded.recordThoughtViewed(1, 366), isTrue);
    expect(Profile.fromJson(loaded.toJson()).thoughtReadThrough, 366);
  });

  test('пропуск дней, повторное открытие и перезапуск не меняют порядок', () {
    final profile = Profile();
    expect(profile.thoughtOrdinal(1), 1);
    expect(profile.thoughtOrdinal(10), 1);
    expect(profile.recordThoughtViewed(10, 2), isFalse);
    expect(profile.recordThoughtViewed(10, 1), isTrue);
    expect(profile.thoughtOrdinal(10), 1);
    expect(profile.recordThoughtViewed(10, 2), isFalse);
    final loaded = Profile.fromJson(profile.toJson());
    expect(loaded.thoughtOrdinal(10), 1);
    expect(loaded.thoughtOrdinal(15), 2);
    expect(loaded.recordThoughtViewed(15, 2), isTrue);
    loaded.startThoughtJourney();
    expect(loaded.thoughtOrdinal(1), 3);
  });

  test('старый профиль продолжает с подтверждённого прогресса из книжки', () {
    final profile = Profile.fromJson({
      'collected': {'thoughts': [for (var n = 1; n <= 90; n++) '$n', '92']},
    }, journeyDay: 90);
    expect(profile.thoughtOrdinal(1), 1);
    expect(profile.thoughtOrdinal(90), 90);
    expect(profile.thoughtOrdinal(91), 91);
    profile.startThoughtJourney();
    expect(profile.thoughtOrdinal(1), 91);
  });

  test('миграция сохраняет исторические ответы, но текущая очередь идёт по порядку', () {
    final profile = Profile.fromJson({
      'thoughtStart': 90,
      'thoughtReadThrough': 91,
      'thoughtSkip': [92],
      'thoughtReadAhead': [92, 94],
    }, journeyDay: 5, answerDays: {2});
    expect(profile.thoughtDays, {1: 91, 2: 93, 3: 94});
    expect(profile.thoughtOrdinal(5), 92);
    expect(profile.recordThoughtViewed(5, 92), isTrue);
    expect(profile.thoughtOrdinal(6), 93);
  });
}
