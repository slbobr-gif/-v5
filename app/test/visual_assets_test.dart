import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:putnik/data/content_repository.dart';
import 'package:putnik/l10n/app_localizations.dart';
import 'package:putnik/ui/widgets/finale_widgets.dart';
import 'package:putnik/ui/widgets/item_icon.dart';
import 'package:putnik/ui/widgets/spirit_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('каждый предмет каталога имеет новую иллюстрацию в сборке', () async {
    final content = await loadGameContent();
    final index = await AssetManifest.loadFromAssetBundle(rootBundle);
    expect(index.listAssets(), containsAll([
      for (final id in content.world.items.keys) 'assets/art/items/$id.webp',
    ]));
  });

  test('для согласованных событий Лешего игра берёт иллюстрацию сцены', () async {
    final content = await loadGameContent();
    final index = await AssetManifest.loadFromAssetBundle(rootBundle);
    final assets = index.listAssets().toSet();
    for (final id in ['ch1_leshy_first_forest', 'fq_leshy_s4']) {
      final event = content.world.eventsById[id]!;
      expect(AssetIndex.pick(assets, eventArtCandidates(event)), 'assets/art/events/$id.webp');
    }
    final bannik = content.world.eventsById['ch1_bannik_first_steam']!;
    expect(AssetIndex.pick(assets, eventArtCandidates(bannik)), 'assets/art/spirits/bannik_neutral.svg');
  });

  testWidgets('оборот медали показывает данные игрока и переворачивается обратно', (tester) async {
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('ru'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const Scaffold(
        body: MedalView(
          size: 220,
          ribbon: false,
          data: MedalData(
            days: 88,
            steps: 559734,
            distKm: 2099,
            bestSteps: 18000,
            events: 20,
            deaths: 0,
            questsDone: 3,
            questsTotal: 12,
            totalKm: 2099,
            startDay: '2026-01-01',
            endDay: '2026-03-29',
          ),
        ),
      ),
    ));
    final medal = find.byType(MedalView);
    expect(find.byType(MedalFace), findsOneWidget);
    await tester.tap(medal);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('back')), findsOneWidget);
    expect(find.textContaining(RegExp(r'559\s734')), findsOneWidget);
    expect(find.textContaining('88'), findsOneWidget);
    await tester.tap(medal);
    await tester.pumpAndSettle();
    expect(find.byType(MedalFace), findsOneWidget);
  });

  testWidgets('значок предмета выбирает WebP в игровом виджете', (tester) async {
    await tester.runAsync(AssetIndex.load);
    await tester.pumpWidget(const MaterialApp(home: ItemIcon('stew')));
    await tester.pumpAndSettle();
    final image = tester.widget<Image>(find.byType(Image));
    expect((image.image as AssetImage).assetName, 'assets/art/items/stew.webp');
  });
}
