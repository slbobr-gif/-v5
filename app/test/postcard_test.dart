import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:putnik/data/content_repository.dart';
import 'package:putnik/l10n/app_localizations.dart';
import 'package:putnik/ui/widgets/postcard.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late GameContent content;
  setUp(() async => content = await loadGameContent());

  testWidgets('открытка в полном размере содержит подпись города и имеет формат 3:2', (tester) async {
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('ru'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Center(child: PostcardCard(content: content, placeId: 'novgorod', day: '2026-12-09')),
    ));
    final face = find.byType(PostcardFace);
    final size = tester.getSize(face);
    expect(size.width / size.height, closeTo(1.5, 0.001));
    final city = find.descendant(of: face, matching: find.text('Великий Новгород'));
    expect(city, findsOneWidget);
    expect(tester.widget<Text>(city).style?.fontFamily, 'Lobster');
    final art = find.descendant(of: face, matching: find.byType(Image));
    expect((tester.widget<Image>(art).image as AssetImage).assetName, 'assets/art/postcards/novgorod.webp');
    expect(tester.getRect(art).bottom, lessThan(tester.getRect(city).top));
    expect(tester.takeException(), isNull);
  });

  testWidgets('закрытая открытка имеет тот же формат и скрывает иллюстрацию', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Center(child: SizedBox(width: 156, child: PostcardFace(placeId: 'tver', title: null))),
    ));
    final face = find.byType(PostcardFace);
    expect(tester.getSize(face), const Size(156, 104));
    expect(find.text('?'), findsOneWidget);
    expect(find.byType(Image), findsNothing);
    expect(find.text('Тверь'), findsNothing);
  });
}
