import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:putnik/ui/screens/map_tab.dart';
import 'package:putnik/ui/screens/journal_tab.dart';
import 'package:putnik/app/journal_view.dart';
import 'package:putnik/ui/theme/tokens.dart';
import 'package:putnik/ui/widgets/vessels.dart';
import 'package:putnik/ui/widgets/spirit_card.dart';
import 'package:putnik/ui/widgets/chapter_map.dart';
import 'package:putnik/ui/widgets/common.dart';
import 'package:putnik/ui/screens/home.dart';
import 'package:putnik/ui/widgets/finale_widgets.dart';
import 'package:putnik/ui/screens/finale_flow.dart';
import 'package:putnik/l10n/app_localizations.dart';
import 'package:putnik/data/content_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('journal icons distinguish real entry types', () {
    expect(journalEntryIcon(JKind.story, 'place'), Icons.place_outlined);
    expect(journalEntryIcon(JKind.camp, 'night'), Icons.nights_stay_outlined);
    expect(journalEntryIcon(JKind.random, 'event'), Icons.auto_awesome_outlined);
    expect(journalEntryIcon(JKind.quest, 'event'), Icons.flag_outlined);
    expect(journalEntryIcon(JKind.death, 'death'), Icons.warning_amber_rounded);
    expect(JKind.values.map((kind) => journalEntryIcon(kind, null)).toSet().length,
      JKind.values.length);
  });
  testWidgets('reference daily reward rail preserves all real tiers at 390 and 320', (tester) async {
    final content = (await tester.runAsync(loadGameContent))!;
    final tiers = (content.world.balance['dailyGoals']['tiers'] as List).cast<Map>();
    expect(tiers.length, 11);
    for (final width in [390.0, 320.0]) {
      await tester.binding.setSurfaceSize(Size(width, 640));
      await tester.pumpWidget(MaterialApp(theme: buildTheme(), locale: const Locale('ru'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: StepRewardRail(tiers: tiers, steps: 11300, claimed: const [0,1,2]))));
      for (var i = 0; i < tiers.length; i++) {
        expect(find.byKey(ValueKey('step-tier-$i')), findsOneWidget);
      }
      expect(StepRewardRail.progressIndex(tiers, 11300), closeTo(2.52, .001));
      expect(earnedStepCoins(tiers, const [0,1,2]), 14);
      expect(tester.takeException(), isNull);
    }
    await tester.binding.setSurfaceSize(null);
  });
  test('reference map glyphs exist and decorative fauna stays off the route', () async {
    final content = await loadGameContent();
    final line = RouteLine.of(content, chapter: 1);
    final decor = mapDecorations(line, 1);
    expect(decor, isNotEmpty);
    expect(decor.length, lessThanOrEqualTo(3));
    expect(mapDecorations(line, 1), decor);
    expect(mapDecorations(line, 2), isEmpty);
    for (final (_, point) in decor) {
      expect(line.nearest(point).$1, greaterThan(0));
      expect(line.water.any((p) => p.contains(point)), isFalse);
    }
    for (final name in [...mapLayerArtwork, 'map_deer', 'map_fox', 'map_hare']) {
      expect((await rootBundle.load('assets/art/ui/$name.webp')).lengthInBytes, greaterThan(100));
    }
  });
  test('scene candidates preserve the actual spirit and mood', () {
    final paths = eventArtCandidates({'creature': 'leshy', 'mood': 'angry', 'art': 'forest'});
    expect(paths.first, 'assets/art/spirits/leshy_angry.svg');
    expect(paths.last, 'assets/art/scenes/forest.svg');
    expect(eventArtCandidates({'art': 'river'}), ['assets/art/scenes/river.svg']);
  });
  test('illustrated chapter orientation preserves real distances and ordered positions', () async {
    final content = await loadGameContent();
    final w = content.world;
    final raw = RouteLine.of(content);
    for (var ch = 1; ch <= 6; ch++) {
      final line = RouteLine.of(content, chapter: ch);
      final a = w.chapterStartPos(ch), b = w.chapterEndPos(ch);
      final original = raw.at(b) - raw.at(a);
      final displayed = line.at(b) - line.at(a);
      expect(displayed.dx, greaterThan(0));
      expect(displayed.dy, lessThan(0));
      expect(displayed.distance, closeTo(original.distance, .00001));
      expect(line.pos, raw.pos);
      for (final p in [a, (a + b) / 2, b]) {
        expect((line.at(p) - line.at(a)).distance, closeTo((raw.at(p) - raw.at(a)).distance, .00001));
      }
    }
  });
  testWidgets('map footer exposes exactly six existing chapters and selects one', (tester) async {
    final content = (await tester.runAsync(loadGameContent))!;
    var selected = 0;
    await tester.pumpWidget(MaterialApp(theme: buildTheme(), locale: const Locale('ru'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: Center(child: SizedBox(width: 320, child: MapJourneyFooter(
        world: content.world, currentChapter: 1, heroPos: 0, label: '0 / 2099',
        onPick: (value) => selected = value,
      )))),
    ));
    for (var ch = 1; ch <= 6; ch++) {
      expect(find.byKey(ValueKey('map-chapter-$ch')), findsOneWidget);
    }
    await tester.tap(find.byKey(const ValueKey('map-chapter-6')));
    expect(selected, 6);
    expect(tester.takeException(), isNull);
  });
  test('seven reference resources are bundled', () async {
    for (final path in [
      'assets/art/scenes/map_mixed_forest.webp', 'assets/art/scenes/place_tver.webp',
      'assets/art/ui/backpack_banner.webp', 'assets/art/items/trekking_poles.webp',
      'assets/art/ui/event_book.webp', 'assets/art/ui/thought_feather.webp', 'assets/art/ui/challenge_target.webp',
    ]) {
      expect((await rootBundle.load(path)).lengthInBytes, greaterThan(100));
    }
  });
  test('scene references match real places and supported regions', () async {
    final forest = sceneReferencePath(1, 'forest');
    final city = sceneReferencePath(2, 'town', placeId: 'novgorod');
    expect(forest, isNotNull);
    expect(city, isNotNull);
    expect(sceneReferencePath(6, 'forest'), isNull);
    expect(sceneReferencePath(1, 'town', placeId: 'khimki'), isNull);
    expect(mapPlaceArtwork('novgorod'), city);
    for (final path in [forest!, city!]) {
      expect((await rootBundle.load(path)).lengthInBytes, greaterThan(100));
    }
  });
  test('painted neutral spirits have real bundled art and do not replace moods', () async {
    for (final id in ['leshy', 'vodyanoy']) {
      expect(usesPaintedSpirit({'creature': id}), isTrue);
      expect(usesPaintedSpirit({'creature': id, 'mood': 'angry'}), isFalse);
      expect(usesPaintedSpirit({'creature': id, 'mood': 'cunning'}), isFalse);
      expect(usesPaintedSpirit({'creature': id, 'mood': 'kind'}), isFalse);
      expect((await rootBundle.load('assets/art/spirits/${id}_neutral.webp')).lengthInBytes, greaterThan(100));
    }
    expect(usesPaintedSpirit({'creature': 'domovoy'}), isFalse);
  });
  test('daily step rewards use claimed tiers, not wallet balance', () {
    final tiers = <Map>[{'steps': 5000, 'coins': 10}, {'steps': 7500, 'coins': 2}, {'steps': 10000, 'coins': 2}];
    expect(earnedStepCoins(tiers, []), 0);
    expect(earnedStepCoins(tiers, [0, 1, 2]), 14);
    expect(earnedStepCoins(tiers, [0, 0, 99, -1]), 10);
  });
  testWidgets('medal front and reverse use real stats, small screen', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const data = MedalData(days: 83, steps: 2798654, distKm: 2120, bestSteps: 22000,
      events: 112, deaths: 0, questsDone: 10, questsTotal: 12, totalKm: 2099,
      startDay: '2026-05-01', endDay: '2026-07-22');
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(), locale: const Locale('ru'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const Scaffold(body: MedalBody(data: data)),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(MedalView), findsOneWidget);
    expect(find.byKey(const ValueKey('front')), findsOneWidget);
    await tester.tap(find.byType(MedalView));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('back')), findsOneWidget);
    expect(find.text(groupInt(data.steps)), findsWidgets);
    expect(tester.takeException(), isNull);
  });
  testWidgets('chapter story banner allows long titles without overflow', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (var ch = 1; ch <= 6; ch++) {
      await tester.pumpWidget(MaterialApp(theme: buildTheme(), home: Scaffold(body: ListView(children: [
        ChapterSceneBanner(chapter: ch, title: 'Chapter title with a long destination name', kicker: 'Chapter $ch',
          subtitle: 'A long route name from one destination to the next'),
      ]))));
      expect(tester.takeException(), isNull);
    }
  });
  test('future encounters cannot be completed, even with an inconsistent record', () {
    expect(mapEncounterCompleted(eventPos: 100, heroPos: 99, recorded: true), isFalse);
    expect(mapEncounterCompleted(eventPos: 100, heroPos: 100, recorded: false), isFalse);
    expect(mapEncounterCompleted(eventPos: 100, heroPos: 100, recorded: true), isTrue);
    expect(mapEncounterCompleted(eventPos: 100, heroPos: 200, recorded: true), isTrue);
  });
  test('nearby event markers separate, reserve hero and preserve route anchor', () {
    const at = Offset(100, 100);
    final marks = <MapMark>[
      const MapMark(id: 'place', at: at, tappable: true, child: SizedBox.shrink()),
      const MapMark(id: '_hero', at: at, shift: Offset(0, 24), child: SizedBox.shrink()),
      for (var i = 0; i < 3; i++)
        MapMark(id: 'e$i', at: at, shift: const Offset(0, 26), tappable: true, leader: true, child: const SizedBox.shrink()),
    ];
    for (final zoom in [1.0, 3.0]) {
      final m = Matrix4.diagonal3Values(zoom, zoom, 1);
      final centers = mapMarkCenters(marks, m, Offset.zero);
      expect(centers['place'], Offset(100 * zoom, 100 * zoom));
      expect(centers['_hero'], centers['place']! + const Offset(0, 24));
      for (var i = 0; i < 3; i++) {
        final pt = centers['e$i']!;
        expect((pt - centers['_hero']!).distance, greaterThanOrEqualTo(24));
        expect((pt - centers['place']!).distance, inInclusiveRange(24, 72));
        for (var j = 0; j < i; j++) {
          expect((pt - centers['e$j']!).distance, greaterThanOrEqualTo(24));
        }
      }
      expect(mapMarkCenters(marks, m, Offset.zero), centers);
    }
  });
  test('map badges reserve the visible place label footprint', () {
    const at = Offset(100, 100);
    const label = MapMark(id: 'lbl:town', at: at, shift: Offset(11, 0),
      align: Alignment.centerLeft, labelFootprint: Size(72, 20), child: SizedBox.shrink());
    const badge = MapMark(id: 'event', at: at, shift: Offset(26, 0),
      tappable: true, leader: true, child: SizedBox.shrink());
    for (final scale in [1.0, 3.0]) {
      final matrix = Matrix4.diagonal3Values(scale, scale, 1);
      final centers = mapMarkCenters([label, badge], matrix, Offset.zero);
      final area = Rect.fromLTWH(100 * scale + 11, 100 * scale - 10, 72, 20).inflate(15);
      expect(area.contains(centers['event']!), isFalse);
      expect((centers['event']! - at * scale).distance, lessThanOrEqualTo(72));
      expect(centers['lbl:town'], at * scale + const Offset(11, 0));
    }
  });
  test('map place illustrations correspond only to actual place ids', () async {
    final content = await loadGameContent();
    final ids = content.world.places.map((p) => p['id']).whereType<String>().toSet();
    for (final id in ['kremlin','tver','khimki','gorodnya','zavidovo']) {
      expect(ids.contains(id), isTrue);
      final path = mapPlaceArtwork(id);
      expect(path, isNotNull);
      expect((await rootBundle.load(path!)).lengthInBytes, greaterThan(100));
    }
    expect(mapPlaceArtwork('unmapped_place'), isNull);
  });
  test('map buttons respect gesture zoom boundaries', () {
    expect(mapButtonScale(1, 1, false), 1);
    expect(mapButtonScale(7, 1, true), 7);
    expect(mapButtonScale(2, 1, true), closeTo(2.8, .0001));
    expect(mapButtonScale(2.8, 1, false), closeTo(2, .0001));
  });
  test('map terrain comes from three real assets, no event or location data', () async {
    final paths = {for (var ch = 1; ch <= 6; ch++) mapTerrainPath(ch)};
    expect(paths.length, 3);
    for (final p in paths) {
      expect((await rootBundle.load(p)).lengthInBytes, greaterThan(100));
    }
  });
  test('four map layers, without duplicate identifiers', () {
    expect(mapLayerIds, ['spirits', 'nights', 'events', 'markets']);
    expect(mapLayerIds.toSet().length, 4);
  });
  testWidgets('same vitality widget handles zero, danger, normal and full on a small screen', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final level in [0.0, 10.0, 70.0, 100.0]) {
      await tester.pumpWidget(MaterialApp(theme: buildTheme(), home: Scaffold(body: Row(children: [
        for (final stat in ['satiety','water','warmth'])
          Expanded(child: JourneyVitalTile(kind: stat, label: stat, value: level, max: 100, threshold: 25)),
      ]))));
      expect(find.text('${level.round()}%'), findsNWidgets(3));
      expect(tester.takeException(), isNull);
    }
  });
  testWidgets('vital tile is interactive and uses the real maximum', (tester) async {
    var taps = 0;
    await tester.pumpWidget(MaterialApp(theme: buildTheme(), home: Scaffold(body: Center(
      child: SizedBox(width: 140, child: JourneyVitalTile(
        kind: 'water', label: 'Вода', value: 50, max: 200, threshold: 25,
        onTap: () => taps++,
      )),
    ))));
    expect(find.text('25%'), findsOneWidget);
    await tester.tap(find.text('25%'));
    expect(taps, 1);
    expect(tester.takeException(), isNull);
  });
  test('all six real chapters have separate header and route art', () async {
    final content = await loadGameContent();
    final ids = content.world.chapters.map((c) => c['id']).toList();
    expect(ids, [1, 2, 3, 4, 5, 6]);
    final paths = <String>{};
    for (final id in ids.cast<int>()) {
      for (final route in [false, true]) {
        final path = chapterArtworkPath(id, route: route);
        expect(paths.add(path), isTrue);
        expect((await rootBundle.load(path)).lengthInBytes, greaterThan(100));
      }
    }
    expect(paths.length, 12);
  });
  testWidgets('approved navigation pictograms and chapter one art are in asset bundle', (tester) async {
    for (final path in [
      'assets/art/ui/tab_path.webp', 'assets/art/ui/tab_map.webp',
      'assets/art/ui/tab_hero.webp', 'assets/art/ui/tab_journal.webp',
      'assets/art/scenes/chapter_1_header.webp',
      'assets/art/items/vital_bowl.webp',
      'assets/art/items/vital_bowl_empty.webp',
      'assets/art/items/vital_flask.webp',
      'assets/art/items/vital_lantern.webp',
      'assets/art/items/bread.webp',
      'assets/art/items/water.webp',
      'assets/art/items/thermos.webp',
      'assets/art/items/oatmeal.webp',
      'assets/art/items/chocolate.webp',
      'assets/art/items/raincoat.webp',
      'assets/art/items/gas_stove.webp',
      'assets/art/items/first_aid.webp',
    ]) {
      final bytes = await rootBundle.load(path);
      expect(bytes.lengthInBytes, greaterThan(100), reason: path);
    }
  });
}
