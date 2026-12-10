import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:putnik/ui/screens/map_tab.dart';
import 'package:putnik/ui/theme/tokens.dart';
import 'package:putnik/ui/widgets/vessels.dart';

void main() {
  test('future encounters cannot be completed, even with an inconsistent record', () {
    expect(mapEncounterCompleted(eventPos: 100, heroPos: 99, recorded: true), isFalse);
    expect(mapEncounterCompleted(eventPos: 100, heroPos: 100, recorded: false), isFalse);
    expect(mapEncounterCompleted(eventPos: 100, heroPos: 100, recorded: true), isTrue);
    expect(mapEncounterCompleted(eventPos: 100, heroPos: 200, recorded: true), isTrue);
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
