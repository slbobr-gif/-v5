import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:putnik/ui/widgets/camp_scene.dart';
import 'package:putnik/ui/widgets/family_scene.dart';
import 'package:putnik/ui/widgets/spirit_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('camp follows the recorded stop, not the current stock of matches', () {
    expect(campMode({'matches': 2}, 'clear'), CampMode.flame);
    expect(campMode({'matches': 1, 'want': 5}, 'rain'), CampMode.flame);
    expect(campMode({'free': true, 'matches': 0}, 'rain'), CampMode.flame);
    expect(campMode({'matches': 0, 'nofire': true}, 'clear'), CampMode.dark);
    expect(campMode({'matches': 0}, 'rain'), CampMode.rain);
    expect(campMode({'matches': 1, 'nofire': true}, 'rain'), CampMode.rain);
    expect(campMode({'scene': 'n1_rain_tarp', 'nofire': true}, 'clear'), CampMode.rain);
    for (final shelter in ['roof', 'open']) {
      expect(campMode({}, 'rain', shelter: shelter), isNull);
    }
    expect(CampMode.rain.sound, 'rain');
    expect(CampMode.dark.sound, 'wind');
    expect(CampMode.flame.sound, 'campfire');
  });

  testWidgets('gaze changes, pauses in background and respects reduced motion', (tester) async {
    Widget build(CampMode mode, {bool reduced = false}) => MediaQuery(
      data: MediaQueryData(disableAnimations: reduced),
      child: Directionality(textDirection: TextDirection.ltr,
          child: CampScene(mode, key: ValueKey(mode.name))),
    );
    double gaze() => tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity;
    await tester.pumpWidget(build(CampMode.flame));
    expect(gaze(), 0);
    await tester.pump(const Duration(seconds: 5));
    expect(gaze(), 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 6));
    expect(gaze(), 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 6));
    expect(gaze(), 0);
    await tester.pumpWidget(build(CampMode.flame, reduced: true));
    await tester.pump(const Duration(seconds: 9));
    expect(gaze(), 0);
    for (final mode in [CampMode.rain, CampMode.dark]) {
      await tester.pumpWidget(build(mode));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(AnimatedOpacity), findsNothing);
      expect(find.byKey(ValueKey(mode)), findsOneWidget);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // Large asset strings decode in isolates outside a widget test's simulated clock.
  test('family art resolves actual story IDs and all packaged frames', () async {
    final files = (await AssetManifest.loadFromAssetBundle(rootBundle)).listAssets().toSet();
    for (final asset in [
      for (var i = 1; i <= 5; i++) 'prologue_$i',
      'camp_sky', 'camp_dark', 'camp_flame', 'camp_rain',
      for (final sheet in familyFrames.values.map((f) => f.$1).toSet()) 'family_$sheet',
    ]) {
      expect(files, contains('assets/art/scenes/$asset.webp'));
    }
    Future<dynamic> read(String file) async =>
        jsonDecode(await rootBundle.loadString('assets/content/$file'));
    final index = await read('index.json') as Map;
    final ids = <String>{};
    for (final file in [...(index['anchored'] as List), 'events_random.json']) {
      final events = await read(file as String) as List;
      for (final event in events) {
        ids.add(event['id'] as String);
        if (event['line'] == 'sasha') expect(familyFrames.containsKey(event['id']), isTrue);
      }
    }
    expect(ids, containsAll(familyFrames.keys));
    expect(familyFrames.values.toSet().length, 16);
  });

  testWidgets('family encounters select the intended panel', (tester) async {
    for (final id in ['ch1_chester_photo', 'ch4_call_strawberries', 'ch6_family_last_call']) {
      await tester.pumpWidget(Directionality(textDirection: TextDirection.ltr,
          child: Center(child: SizedBox(width: 320, height: 190,
            child: JourneySceneArt(chapter: 1, art: 'night', event: {'id': id})))));
      expect(tester.widget<FamilyScene>(find.byType(FamilyScene)).frame, familyFrames[id]);
      expect(tester.takeException(), isNull);
    }
  });
}
