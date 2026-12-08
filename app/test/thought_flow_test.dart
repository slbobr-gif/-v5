import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:putnik/app/app_controller.dart';
import 'package:putnik/app/journal_view.dart';
import 'package:putnik/app/notification_planner.dart';
import 'package:putnik/data/content_repository.dart';
import 'package:putnik/data/storage.dart';
import 'package:putnik/engine/state.dart';
import 'package:putnik/l10n/app_localizations.dart';
import 'package:putnik/ui/screens/thought_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ThoughtController extends AppController {
  _ThoughtController(this.model, {this.subscribed = true});

  final AppModel model;
  final bool subscribed;
  int day = 5;

  @override
  AppModel build() => model;

  @override
  int journeyDay() => day;

  @override
  bool get premium => subscribed;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late GameContent content;
  late Storage storage;
  late HeroState hero;

  setUp(() async {
    content = await loadGameContent();
    SharedPreferences.setMockInitialValues({});
    storage = Storage(await SharedPreferences.getInstance());
    hero = HeroState.create(content.world, 1, DateTime(2026, 12, 1).millisecondsSinceEpoch, '2026-12-01');
  });

  Future<void> openThought(WidgetTester tester, _ThoughtController controller, int day, int route) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [appProvider.overrideWith(() => controller)],
      child: MaterialApp(
        locale: const Locale('ru'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ThoughtScreen(key: ValueKey(route), day: day),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('открытие карточки сохраняет мысль за днём; следующее утро продолжает очередь', (tester) async {
    final profile = Profile(thoughtReadThrough: 90);
    final controller = _ThoughtController(AppModel(content: content, storage: storage, hero: hero, profile: profile));

    await openThought(tester, controller, 5, 1);
    expect(find.text('«${content.thoughtForDay(91).quote}»'), findsOneWidget);
    expect(storage.loadProfile().thoughtReadThrough, 91);
    expect(controller.thoughtSeenToday(), isTrue);
    expect(controller.thoughtNumber(5), 91);

    controller.day = 10;
    await openThought(tester, controller, 5, 2);
    expect(profile.thoughtReadThrough, 91);
    expect(controller.thoughtNumber(10), 92);
    expect(controller.thoughtSeenToday(), isFalse);
    final journal = controller.journalView()!;
    expect(journal.rows.where((r) => r.kind == JKind.thought).map((r) => r.day), [5, 10]);
    expect(journal.days.map((d) => d.day), contains(9));

    await openThought(tester, controller, 10, 3);
    expect(find.text('«${content.thoughtForDay(92).quote}»'), findsOneWidget);
    expect(storage.loadProfile().thoughtReadThrough, 92);
    expect(profile.collected['thoughts'], ['91', '92']);
  });

  testWidgets('экран подписки не отмечает закрытую мысль просмотренной', (tester) async {
    final profile = Profile(thoughtReadThrough: 90);
    final controller = _ThoughtController(AppModel(content: content, storage: storage, hero: hero, profile: profile),
        subscribed: false);
    await openThought(tester, controller, 5, 1);
    expect(find.byIcon(Icons.lock_outline), findsOneWidget);
    expect(profile.thoughtReadThrough, 90);
    expect(controller.thoughtSeenToday(), isFalse);
  });

  test('уведомления только напоминают об очереди и не показывают будущие цитаты', () {
    final profile = Profile()
      ..recordThoughtViewed(1, 1);
    final texts = NotificationTexts.ru();
    final list = NotificationPlanner(
      content: content,
      hero: hero,
      profile: profile,
      texts: texts,
      journeyDayOf: (date) => date.day,
    ).plan(DateTime(2026, 12, 1, 7)).where((n) => n.id >= 100 && n.id < 200).toList();
    expect(list.length, 6);
    expect(list.first.at.day, 2);
    expect(list.map((n) => n.body), everyElement(texts.l.notifMorningLocked));
    expect(profile.thoughtReadThrough, 1);
  });
}
