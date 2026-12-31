// Рендер реальных экранов Flutter на контролируемых состояниях.
// Не скриншоты Android APK, не полное прохождение. Профиль и прогресс только в памяти теста.
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:putnik/app/app_controller.dart';
import 'package:putnik/app/challenges.dart';
import 'package:putnik/app/ui_flags.dart';
import 'package:putnik/data/content_repository.dart';
import 'package:putnik/data/storage.dart';
import 'package:putnik/engine/state.dart';
import 'package:putnik/platform/steps_platform.dart';
import 'package:putnik/l10n/app_localizations.dart';
import 'package:putnik/ui/screens/home.dart';
import 'package:putnik/ui/screens/hero_tab.dart';
import 'package:putnik/engine/engine.dart';
import 'package:putnik/ui/screens/stop_screens.dart';
import 'package:putnik/ui/screens/onboarding.dart' show PrologueView;
import 'package:putnik/ui/widgets/family_scene.dart';
import 'package:putnik/ui/widgets/camp_scene.dart';
import 'package:putnik/ui/screens/settings_screen.dart';
import 'package:putnik/ui/screens/coin_shop_screen.dart';
import 'package:putnik/ui/screens/paywall_screen.dart';
import 'package:putnik/ui/screens/subscription_screen.dart';
import 'package:putnik/ui/screens/watch_help_screen.dart';
import 'package:putnik/ui/screens/journeys_screen.dart';
import 'package:putnik/engine/world.dart';
import 'package:putnik/ui/theme/tokens.dart';
import 'package:putnik/ui/widgets/item_icon.dart';

class _FixtureController extends AppController {
  _FixtureController(this.fixture, this.date, this.day);
  final AppModel fixture;
  final String date;
  final int day;
  @override
  AppModel build() => fixture;
  @override
  String get today => date;
  @override
  int journeyDay() => day;
  @override
  void screen(String name) {}
}

class _FixtureFlags extends UiFlagsController {
  @override
  UiFlags build() => UiFlags(loaded: true, introDone: true, firstStepDone: true,
    tourDone: true, tipsEnabled: false, journalReadAt: 1);
  @override
  Future<void> update(void Function(UiFlags f) change) async {
    final f = state.copy();
    change(f);
    state = f;
  }
}

Future<void> _loadFont(String family, String file) async {
  final bytes = await File(file).readAsBytes();
  final loader = FontLoader(family)..addFont(Future.value(ByteData.sublistView(bytes)));
  await loader.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final enabled = Platform.environment['PUTNIK_DESIGN_EVIDENCE'] == '1';
  testWidgets('render and capture 4 real tabs in all 6 chapters', (tester) async {
    const size = Size(390, 844);
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final content = (await tester.runAsync(() async {
      await _loadFont('EvidenceSans', '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf');
      await _loadFont('sans-serif', '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf');
      final material = FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
      await material.load();
      await _loadFont('serif', '/usr/share/fonts/truetype/dejavu/DejaVuSerif.ttf');
      await Directory('build/design-evidence').create(recursive: true);
      return loadGameContent();
    }))!;
    final w = content.world;
    final theme = buildTheme();
    final displayTheme = theme.copyWith(
      textTheme: theme.textTheme.apply(fontFamily: 'EvidenceSans'),
      primaryTextTheme: theme.primaryTextTheme.apply(fontFamily: 'EvidenceSans'),
    );
    final now = DateTime.now();
    final today = dayKey(now);
    final labels = ['path', 'map', 'hero', 'journal'];
    final names = <String>[];
    Future<void> settle() async {
      // Дать реальному декодеру растров и SVG закончить загрузку, затем отрисовать кадр.
      for (var i = 0; i < 3; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120)));
        await tester.pump(const Duration(milliseconds: 300));
      }
      await tester.pumpAndSettle();
    }
    for (var ch = 1; ch <= 6; ch++) {
      final started = now.subtract(Duration(days: ch * 5 - 1));
      final hero = HeroState.create(w, 17 + ch, started.millisecondsSinceEpoch, dayKey(started));
      final a = w.chapterStartPos(ch), b = w.chapterEndPos(ch);
      hero.pos = a + (b - a) * (ch == 1 ? .9 : .5);
      hero.maxPos = hero.pos;
      hero.stats['satiety'] = ch.isOdd ? 10.0 : 80.0;
      hero.stats['water'] = 100.0;
      hero.stats['warmth'] = 75.0;
      hero.daySteps[today] = 11300;
      hero.claimed[today] = DayClaim(tiers: [0, 1, 2], login: ch.isEven);
      // Фикстуры завершённых встреч: настоящие идентификаторы из World, не реальное прохождение.
      final behind = w.anchored.where((e) => e.pos >= a && e.pos < hero.pos).take(4);
      for (final e in behind) {
        final ev = e.event;
        final id = '${ev['id']}';
        hero.seen.add(id);
        hero.journal.add(JournalEntry(now.subtract(const Duration(hours: 2)).millisecondsSinceEpoch, 'event',
          {'event': id, 'title': ev['title'], 'outcome': '', 'pos': e.pos}));
      }
      final profile = Profile(onboarded: true, prologueRead: true, consent: true, surveyAnswered: true);
      profile.challenge = generateChallenge(content, hero, profile, today);
      final model = AppModel(loading: false, content: content, hero: hero,
        profile: profile,
        todaySteps: 11300, stepsStatus: const StepsStatus(sensorAvailable: true, activityPermission: true));
      final boundaryKey = GlobalKey();
      await tester.pumpWidget(ProviderScope(key: ValueKey(ch), overrides: [
        appProvider.overrideWith(() => _FixtureController(model, today, ch * 5)),
        uiFlagsProvider.overrideWith(_FixtureFlags.new),
      ], child: MaterialApp(
        theme: displayTheme, locale: const Locale('ru'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: RepaintBoundary(key: boundaryKey, child: const HomeShell()),
      )));
      await settle();
      expect(find.byKey(const ValueKey('path-active-stop')), findsNothing);
      if (ch == 1) {
        final thought = find.byKey(const ValueKey('path-thought'));
        expect(thought, findsOneWidget);
        expect(tester.getTopLeft(thought).dy, lessThan(size.height - 96), reason: 'main thought starts above dock on the normal first-chapter fixture');
      }
      for (var tab = 0; tab < 4; tab++) {
        // Нижняя навигация реального HomeShell, не тестовая копия.
        if (tab > 0) {
          await tester.tapAt(Offset(size.width * (tab + .5) / 4, size.height - 44));
          await settle();
        }
        final stack = tester.widget<IndexedStack>(find.byType(IndexedStack).first);
        expect(stack.index, tab, reason: 'chapter $ch tab ${labels[tab]}');
        expect(tester.takeException(), isNull, reason: 'chapter $ch tab ${labels[tab]}');
        final name = 'chapter-$ch-${labels[tab]}.png';
        final boundary = boundaryKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 1);
          try {
            final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
            await File('build/design-evidence/$name').writeAsBytes(png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes));
          } finally {
            image.dispose();
          }
        });
        names.add(name);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }
    expect(names.length, 24);
    // Реальные экраны остановок: события из контента, остальные состояния — фикстуры.
    final spirit = w.anchored.firstWhere((e) => e.event['id'] == 'ch1_leshy_first_forest');
    final waterSpirit = w.anchored.firstWhere((e) => e.event['id'] == 'ch1_vodyanoy_volga');
    final ordinary = w.anchored.firstWhere((e) => e.event['kind'] != 'creature' && e.event['kind'] != 'reflection');
    final market = w.places.firstWhere((p) => p['market'] != null && p['kind'] == 'town' && w.posOf[p['id']] != null);
    final marketPos = w.posOf[market['id']]!;
    final stops = <(String, double, Json)>[
      ('spirit-leshy', spirit.pos, {'type': 'event', 'event': spirit.event['id']}),
      ('spirit-vodyanoy', waterSpirit.pos, {'type': 'event', 'event': waterSpirit.event['id']}),
      ('event', ordinary.pos, {'type': 'event', 'event': ordinary.event['id']}),
      ('market', marketPos, {'type': 'place', 'place': market['id']}),
      ('novgorod', w.posOf['novgorod']!, {'type': 'place', 'place': 'novgorod'}),
      ('night', marketPos, {'type': 'night', 'kind': 'cool', 'gain': {'warmth': 10}, 'matches': 2, 'morning': 'quiet'}),
      ('cold', marketPos, {'type': 'cold', 'matches': 3, 'want': 3, 'gain': 20}),
      ('death', marketPos, {'type': 'death', 'place': market['id'], 'cause': 'stats', 'back': 12, 'coinsLost': 5}),
    ];
    for (final (label, pos, stop) in stops) {
      final hero = HeroState.create(w, 18, now.millisecondsSinceEpoch, today);
      hero.pos = pos;
      hero.maxPos = pos;
      hero.stop = stop;
      final model = AppModel(loading: false, content: content, hero: hero,
        profile: Profile(onboarded: true, prologueRead: true, consent: true, surveyAnswered: true, sound: false));
      final boundaryKey = GlobalKey();
      await tester.pumpWidget(ProviderScope(key: ValueKey(label), overrides: [
        appProvider.overrideWith(() => _FixtureController(model, today, 1)),
        uiFlagsProvider.overrideWith(_FixtureFlags.new),
      ], child: MaterialApp(
        theme: displayTheme, locale: const Locale('ru'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: RepaintBoundary(key: boundaryKey, child: const TickerMode(enabled: false, child: StopScreen())),
      )));
      await settle();
      expect(tester.takeException(), isNull, reason: label);
      expect(find.byType(Scrollable), findsWidgets, reason: label);
      final name = 'stop-$label.png';
      final boundary = boundaryKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 1);
        try {
          final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
          await File('build/design-evidence/$name').writeAsBytes(png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes));
        } finally {
          image.dispose();
        }
      });
      names.add(name);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }
    expect(names.length, 32);
    // Вспомогательные экраны с настоящими виджетами; покупок и внешних действий нет.
    final extras = <(String, Widget)>[
      ('settings', const SettingsScreen()),
      ('coins', const CoinShopScreen()),
      ('paywall', const PaywallScreen(from: 'settings')),
      ('subscription', const SubscriptionScreen()),
      ('watch-help', const WatchHelpScreen()),
      ('journeys', const JourneysScreen()),
    ];
    for (final (label, screen) in extras) {
      final hero = HeroState.create(w, 19, now.millisecondsSinceEpoch, today);
      hero.pos = w.chapterStartPos(2) + 1000;
      hero.maxPos = hero.pos;
      final model = AppModel(loading: false, content: content, hero: hero,
        profile: Profile(onboarded: true, prologueRead: true, consent: true, surveyAnswered: true,
          sound: false, journeys: [{
            'days': 83, 'steps': 2798654, 'distKm': 2120, 'bestSteps': 22000,
            'events': 112, 'deaths': 0, 'questsDone': 10, 'questsTotal': 12, 'totalKm': 2099,
            'startDay': '2026-05-01', 'endDay': '2026-07-22',
          }]));
      final boundaryKey = GlobalKey();
      await tester.pumpWidget(ProviderScope(key: ValueKey(label), overrides: [
        appProvider.overrideWith(() => _FixtureController(model, today, 5)),
        uiFlagsProvider.overrideWith(_FixtureFlags.new),
      ], child: MaterialApp(
        theme: displayTheme, locale: const Locale('ru'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: RepaintBoundary(key: boundaryKey, child: screen),
      )));
      await settle();
      expect(tester.takeException(), isNull, reason: label);
      expect(find.byType(Scrollable), findsWidgets, reason: label);
      final name = 'extra-$label.png';
      final boundary = boundaryKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 1);
        try {
          final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
          await File('build/design-evidence/$name').writeAsBytes(png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes));
        } finally {
          image.dispose();
        }
      });
      names.add(name);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }
    expect(names.length, 38);
    final activeHero = HeroState.create(w, 21, now.millisecondsSinceEpoch, today);
    activeHero.pos = spirit.pos;
    activeHero.maxPos = spirit.pos;
    activeHero.stop = {'type': 'event', 'event': spirit.event['id']};
    final activeModel = AppModel(loading: false, content: content, hero: activeHero,
      profile: Profile(onboarded: true, prologueRead: true, consent: true, surveyAnswered: true, sound: false),
      stepsStatus: const StepsStatus(sensorAvailable: true, activityPermission: true));
    final activeKey = GlobalKey();
    await tester.pumpWidget(ProviderScope(key: const ValueKey('active-event'), overrides: [
      appProvider.overrideWith(() => _FixtureController(activeModel, today, 1)),
      uiFlagsProvider.overrideWith(_FixtureFlags.new),
    ], child: MaterialApp(theme: displayTheme, locale: const Locale('ru'),
      localizationsDelegates: AppLocalizations.localizationsDelegates, supportedLocales: AppLocalizations.supportedLocales,
      home: RepaintBoundary(key: activeKey, child: const HomeShell()))));
    await settle();
    expect(find.byKey(const ValueKey('path-active-stop')), findsOneWidget);
    for (final tab in [0, 3]) {
      if (tab == 3) {
        await tester.tapAt(Offset(size.width * 3.5 / 4, size.height - 44));
        await settle();
      }
      expect(tester.widget<IndexedStack>(find.byType(IndexedStack).first).index, tab);
      expect(tester.takeException(), isNull, reason: 'active event tab $tab');
      final name = 'active-event-${labels[tab]}.png';
      final boundary = activeKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 1);
        try {
          final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
          await File('build/design-evidence/$name').writeAsBytes(png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes));
        } finally { image.dispose(); }
      });
      names.add(name);
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(names.length, 40);
    // Наполнение как в эталоне, но только существующие предметы и реальные лимиты.
    final fullHero = HeroState.create(w, 27, now.millisecondsSinceEpoch, today);
    fullHero.pos = w.chapterStartPos(2) + 1000;
    fullHero.maxPos = fullHero.pos;
    fullHero.applyLoadout(w, ['raincoat', 'trekking_poles', 'gas_stove', 'first_aid'],
      {'bread': 2, 'water': 1, 'thermos': 1, 'oatmeal': 1, 'chocolate': 1});
    fullHero.gear.add('amulet_leshy');
    fullHero.inv['ball_yaga'] = 1;
    fullHero.portionsLeft['thermos'] = 2;
    fullHero.portionsLeft['oatmeal'] = 2;
    fullHero.gearUses['gas_stove'] = 7;
    fullHero.stats.addAll({'satiety': 10.0, 'water': 100.0, 'warmth': 70.0});
    final engine = Engine(w, fullHero);
    // Состояние с реальным размером рюкзака; не подменяем баланс цифрами макета.
    expect(engine.backpackSlots(), greaterThanOrEqualTo(6));
    expect(engine.portionsOpen('thermos'), 2);
    final fullModel = AppModel(loading: false, content: content, hero: fullHero,
      profile: Profile(onboarded: true, prologueRead: true, consent: true, surveyAnswered: true, sound: false));
    final fullKey = GlobalKey();
    await tester.pumpWidget(ProviderScope(key: const ValueKey('full-inventory'), overrides: [
      appProvider.overrideWith(() => _FixtureController(fullModel, today, 5)),
      uiFlagsProvider.overrideWith(_FixtureFlags.new),
    ], child: MaterialApp(theme: displayTheme, locale: const Locale('ru'),
      localizationsDelegates: AppLocalizations.localizationsDelegates, supportedLocales: AppLocalizations.supportedLocales,
      home: RepaintBoundary(key: fullKey, child: const HeroTab()))));
    await settle();
    Future<void> captureInventory(String name) async {
      expect(tester.takeException(), isNull, reason: name);
      final boundary = fullKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 1);
        try {
          final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
          await File('build/design-evidence/$name').writeAsBytes(png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes));
        } finally { image.dispose(); }
      });
      names.add(name);
    }
    await captureInventory('inventory-full.png');
    final polesName = content.itemName('trekking_poles');
    final poles = find.byKey(ValueKey<String>('slot-name:$polesName')).first;
    final polesLabel = tester.widget<Text>(poles);
    expect(polesLabel.data!.replaceAll('\n', ' '), polesName);
    expect(polesLabel.softWrap, isFalse);
    expect(polesLabel.semanticsLabel, polesName);
    await tester.ensureVisible(poles);
    await tester.tap(poles);
    await settle();
    expect(find.byKey(const ValueKey<String>('gear:trekking_poles')), findsOneWidget);
    expect(find.text(AppLocalizations.of(tester.element(find.byType(HeroTab))).overflowDrop), findsOneWidget);
    await captureInventory('inventory-selected-gear.png');
    final thermos = find.byKey(ValueKey<String>("slot-name:${content.itemName('thermos')}")).first;
    await tester.ensureVisible(thermos);
    await tester.tap(thermos);
    await settle();
    expect(find.byKey(const ValueKey<String>('gear:trekking_poles')), findsNothing);
    final details = find.byKey(const ValueKey<String>('pack:thermos'));
    expect(details, findsOneWidget);
    await tester.ensureVisible(details);
    await settle();
    await captureInventory('inventory-selected-thermos.png');
    final gifts = find.textContaining(AppLocalizations.of(tester.element(find.byType(HeroTab))).heroGiftsTitle).first;
    await tester.ensureVisible(gifts);
    await tester.tap(gifts);
    await settle();
    final gift = find.text(content.itemName('amulet_leshy')).first;
    await tester.ensureVisible(gift);
    await tester.tap(gift);
    await settle();
    expect(find.byKey(const ValueKey<String>('pack:thermos')), findsNothing);
    final giftDetails = find.byKey(const ValueKey<String>('gift:amulet_leshy'));
    expect(giftDetails, findsOneWidget);
    await tester.ensureVisible(giftDetails);
    await settle();
    await captureInventory('inventory-selected-gift.png');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(names.length, 44);
    // B3: actual ItemIcon asset selection, all documented gifts at three sizes.
    const giftIds = <String>['amulet_leshy', 'twig_leshy', 'spruce_leshy', 'ball_yaga', 'thread_yaga', 'shell_vodyanoy', 'hook_vodyanoy', 'ember_domovoy', 'lapot_domovoy', 'venik_bannik', 'stone_bannik', 'bead_kikimora', 'kudel_kikimora', 'ear_poludnitsa', 'wreath_poludnitsa', 'ribbon_rusalka', 'pearl_rusalka', 'key_ovinnik', 'sheaf_ovinnik'];
    final assets = (await tester.runAsync(AssetIndex.load))!;
    for (final id in giftIds) {
      expect(assets, contains('assets/art/items/$id.svg'));
    }
    await tester.binding.setSurfaceSize(const Size(480, 1600));
    final giftSheetKey = GlobalKey();
    await tester.pumpWidget(MaterialApp(
      theme: displayTheme,
      home: RepaintBoundary(key: giftSheetKey, child: Scaffold(
        backgroundColor: Palette.inkRaised,
        body: Column(children: [
          const Text('Gift ID / 32 / 48 / 64 dp'),
          for (final id in giftIds)
            SizedBox(height: 78, child: Row(children: [
              Expanded(child: Text(id, style: const TextStyle(fontSize: 12))),
              for (final size in [32.0, 48.0, 64.0])
                SizedBox(width: 84, child: Center(child: ItemIcon(id, size: size))),
            ])),
        ]),
      )),
    ));
    await settle();
    expect(find.byType(ItemIcon), findsNWidgets(57));
    expect(tester.takeException(), isNull);
    final giftBoundary = giftSheetKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await giftBoundary.toImage(pixelRatio: 1);
      try {
        final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        await File('build/design-evidence/gifts-32-48-64.png').writeAsBytes(png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes));
      } finally { image.dispose(); }
    });
    names.add('gifts-32-48-64.png');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    // B5: inventory of every real item, including the actual renderer at slot size.
    final itemIds = w.items.keys.toList()..sort();
    final audit = <String>[];
    for (final id in itemIds) {
      final svg = 'assets/art/items/$id.svg';
      final webp = 'assets/art/items/$id.webp';
      audit.add('$id | SVG: ${assets.contains(svg)} | WebP: ${assets.contains(webp)}');
    }
    await tester.binding.setSurfaceSize(const Size(480, 900));
    for (var start = 0; start < itemIds.length; start += 24) {
      final page = itemIds.skip(start).take(24).toList();
      final key = GlobalKey();
      await tester.pumpWidget(MaterialApp(theme: displayTheme,
        home: RepaintBoundary(key: key, child: Scaffold(
          backgroundColor: Palette.inkRaised,
          body: GridView.count(crossAxisCount: 4, childAspectRatio: 1,
            children: [
              for (final id in page)
                Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  ItemIcon(id, size: 48, type: w.itemType(id)),
                  Text(id, textAlign: TextAlign.center, style: const TextStyle(fontSize: 10)),
                ]),
            ]),
        )),
      ));
      await settle();
      expect(find.byType(ItemIcon), findsNWidgets(page.length));
      expect(tester.takeException(), isNull);
      final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final name = 'items-audit-${start ~/ 24 + 1}.png';
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 1);
        try {
          final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
          await File('build/design-evidence/$name').writeAsBytes(png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes));
        } finally { image.dispose(); }
      });
      names.add(name);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }
    await tester.runAsync(() => File('build/design-evidence/items-audit.txt').writeAsString(audit.join('\n')));
    names.add('items-audit.txt');
    // Small viewport checks on the real shell, with and without an active stop.
    for (final width in [320.0, 360.0]) {
      await tester.binding.setSurfaceSize(Size(width, 640));
      for (final hasStop in [false, true]) {
        final hero = HeroState.create(w, 31, now.millisecondsSinceEpoch, today);
        hero.pos = spirit.pos;
        hero.maxPos = hero.pos;
        if (hasStop) hero.stop = {'type': 'event', 'event': spirit.event['id']};
        hero.stats.addAll({'satiety': 10.0, 'water': 100.0, 'warmth': 75.0});
        final model = AppModel(loading: false, content: content, hero: hero,
          profile: Profile(onboarded: true, prologueRead: true, consent: true, surveyAnswered: true, sound: false));
        await tester.pumpWidget(ProviderScope(key: ValueKey('small-$width-$hasStop'), overrides: [
          appProvider.overrideWith(() => _FixtureController(model, today, 1)),
          uiFlagsProvider.overrideWith(_FixtureFlags.new),
        ], child: MaterialApp(theme: displayTheme, locale: const Locale('ru'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales, home: const HomeShell())));
        await settle();
        expect(find.byKey(const ValueKey('path-active-stop')), hasStop ? findsOneWidget : findsNothing);
        final vitals = find.byKey(const ValueKey('path-vitals'));
        // ListView builds children lazily; scroll until the actual card is mounted.
        await tester.scrollUntilVisible(vitals, 160,
          scrollable: find.descendant(of: find.byType(ListView).first, matching: find.byType(Scrollable)).first);
        await settle();
        expect(vitals, findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'small path $width stop=$hasStop');
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      }
    }
    // Exercise the same story widgets as the app and preserve timed frames.
    await tester.binding.setSurfaceSize(size);
    final familyIds = [
      'ch1_sasha_sofa', 'ch1_chester_photo', 'ch1_ilya_bedtime',
      'ch2_ilya_reads', 'ch3_call_ilya_word', 'ch4_call_strawberries',
      'ch4_call_ilya_boots', 'ch5_sasha_hard_week', 'ch6_family_last_call',
    ];
    for (final (label, stop, page) in <(String, Json?, int?)>[
      for (var i = 0; i < 5; i++) ('prologue-${i + 1}', null, i),
      for (final id in familyIds) ('family-$id', {'type': 'event', 'event': id}, null),
      ('camp-dark', {'type': 'night', 'kind': 'cool', 'gain': {'warmth': 5}, 'matches': 0, 'nofire': true}, null),
      ('camp-rain', {'type': 'night', 'scene': 'n1_rain_tarp', 'kind': 'cool', 'gain': {'warmth': 5}, 'matches': 0, 'nofire': true}, null),
      ('camp-fire', {'type': 'night', 'kind': 'mild', 'gain': {'warmth': 12}, 'matches': 2}, null),
    ]) {
      final hero = HeroState.create(w, 18, now.millisecondsSinceEpoch, today);
      if (stop?['type'] == 'event') {
        hero.pos = w.anchored.firstWhere((a) => a.event['id'] == stop?['event']).pos;
      }
      if (label == 'camp-dark') {
        hero.pos = [for (var i = 0; i <= 100; i++) w.chapterEndPos(1) * (i / 100)]
            .firstWhere((pos) => w.weatherAt(hero.seed, pos) != 'rain');
      }
      hero.maxPos = hero.pos;
      hero.stop = stop;
      final model = AppModel(loading: false, content: content, hero: hero,
        profile: Profile(onboarded: true, prologueRead: true, consent: true, surveyAnswered: true, sound: false));
      final key = GlobalKey();
      await tester.pumpWidget(ProviderScope(key: ValueKey(label), overrides: [
        appProvider.overrideWith(() => _FixtureController(model, today, 1)),
        uiFlagsProvider.overrideWith(_FixtureFlags.new),
      ], child: MaterialApp(
        theme: displayTheme, locale: const Locale('ru'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: RepaintBoundary(key: key, child: page == null ? const StopScreen() :
            PrologueView(initialPage: page, finishLabel: 'OK', onFinish: (_) async {})),
      )));
      // An active camp never settles. Advance a fixed amount of simulated time.
      for (var i = 0; i < 3; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
        await tester.pump(const Duration(milliseconds: 300));
      }
      if (label.startsWith('family-')) expect(find.byType(FamilyScene), findsOneWidget);
      if (label.startsWith('camp-')) {
        final mode = tester.widget<CampScene>(find.byType(CampScene)).mode;
        expect(mode, label == 'camp-rain' ? CampMode.rain : label == 'camp-dark' ? CampMode.dark : CampMode.flame);
      }
      Future<void> captureStory(String frame) async {
        expect(tester.takeException(), isNull, reason: frame);
        final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 1);
          try {
            final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
            await File('build/design-evidence/$frame.png').writeAsBytes(
                png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes));
          } finally {
            image.dispose();
          }
        });
        names.add('$frame.png');
      }
      await captureStory(label);
      if (label == 'camp-fire') {
        await tester.pump(const Duration(seconds: 4));
        await tester.pump(const Duration(milliseconds: 700));
        await captureStory('camp-sky');
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }
    await tester.runAsync(() => File('build/design-evidence/README.txt').writeAsString(
      'Widget render, Linux test host, 390x844 logical px, fixture state (not a live Android playthrough).\n'
      'Chapter 1: 90% of chapter; chapters 2-6: 50%. Odd chapters satiety 10%, even 80%, water 100%, warmth 75%.\n'
      'Fonts: DejaVu Sans and Serif for test-host Cyrillic; Android system fonts may differ.\n'
      'Four additional inventory frames exercise actual item selection, remaining portions and gift description; no actions consuming items.\n'
      'Completed encounters and 8 stop screens and 6 extra screens are fixtures (real event and place IDs); weekly challenge uses the existing generator; no actual playthrough or persisted state.\n'
      '${names.join('\n')}\n'));
  }, skip: !enabled);
}
