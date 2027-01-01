// Separate Android visual evidence entrypoint. Never imported by lib/main.dart.
// flutter run --debug -t tool/android_design_entry.dart
// Controlled renderer fixture, not a production APK or a played game.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:putnik/app/app_controller.dart';
import 'package:putnik/app/ui_flags.dart';
import 'package:putnik/data/content_repository.dart';
import 'package:putnik/data/storage.dart';
import 'package:putnik/engine/state.dart';
import 'package:putnik/engine/engine.dart';
import 'package:putnik/l10n/app_localizations.dart';
import 'package:putnik/ui/screens/home.dart';
import 'package:putnik/ui/screens/hero_tab.dart';
import 'package:putnik/ui/theme/tokens.dart';
import 'package:putnik/ui/widgets/item_icon.dart';

const _ids = <String>[
  'amulet_leshy', 'twig_leshy', 'spruce_leshy', 'ball_yaga',
  'thread_yaga', 'shell_vodyanoy', 'hook_vodyanoy', 'ember_domovoy',
  'lapot_domovoy', 'venik_bannik', 'stone_bannik', 'bead_kikimora',
  'kudel_kikimora', 'ear_poludnitsa', 'wreath_poludnitsa', 'ribbon_rusalka',
  'pearl_rusalka', 'key_ovinnik', 'sheaf_ovinnik', 'trekking_poles',
];
const _sizes = <double>[32, 48, 64];
const _perPage = 4;

Future<void> main() async {
  if (!kDebugMode) {
    throw StateError('Android design evidence is debug-only');
  }
  WidgetsFlutterBinding.ensureInitialized();
  final assets = await AssetIndex.load();
  for (final id in _ids) {
    if (!assets.contains('assets/art/items/$id.svg')) {
      throw StateError('Missing item asset: $id');
    }
  }
  runApp(MaterialApp(
    theme: buildTheme(),
    locale: const Locale('ru'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: const _Evidence(),
  ));
}

class _FixtureController extends AppController {
  _FixtureController(this.fixture, this.date);
  final AppModel fixture;
  final String date;
  @override
  AppModel build() => fixture;
  @override
  String get today => date;
  @override
  int journeyDay() => 5;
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

Future<void> _openGame(BuildContext context, int chapter, bool inventory) async {
  final content = await loadGameContent();
  final w = content.world;
  final now = DateTime.now();
  final today = dayKey(now);
  final hero = HeroState.create(w, 27, now.millisecondsSinceEpoch, today);
  hero.pos = w.chapterStartPos(chapter) + (w.chapterEndPos(chapter) - w.chapterStartPos(chapter)) * .5;
  hero.maxPos = hero.pos;
  hero.applyLoadout(w, ['raincoat', 'trekking_poles', 'gas_stove', 'first_aid'],
    {'bread': 2, 'water': 1, 'thermos': 1, 'oatmeal': 1, 'chocolate': 1});
  // Deliberately overfilled visual fixture: never persisted or used in production.
  for (final id in _ids.where((id) => id != 'trekking_poles')) {
    if (w.itemType(id) == 'gear') {
      hero.gear.add(id);
    } else {
      hero.inv[id] = 1;
    }
    final uses = w.itemSpec(id)['uses'];
    if (uses is num && uses > 0) {
      hero.gearUses[id] = uses.toInt();
    }
  }
  hero.gearUses['thread_yaga'] = 1;
  hero.gearUses['hook_vodyanoy'] = 3;
  hero.portionsLeft['thermos'] = 2;
  hero.portionsLeft['oatmeal'] = 2;
  hero.gearUses['gas_stove'] = 7;
  hero.stats.addAll({'satiety': 10.0, 'water': 100.0, 'warmth': 70.0});
  final engine = Engine(w, hero);
  if (engine.portionsOpen('thermos') != 2 ||
      engine.usesLeft('thread_yaga') != 1 ||
      engine.usesLeft('hook_vodyanoy') != 3 ||
      !_ids.every((id) => hero.gear.contains(id) || (hero.inv[id] ?? 0) > 0)) {
    throw StateError('Invalid inventory evidence fixture');
  }
  final model = AppModel(loading: false, content: content, hero: hero,
    profile: Profile(onboarded: true, prologueRead: true, consent: true, surveyAnswered: true, sound: false));
  if (!context.mounted) return;
  await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ProviderScope(
    overrides: [
      appProvider.overrideWith(() => _FixtureController(model, today)),
      uiFlagsProvider.overrideWith(_FixtureFlags.new),
    ],
    child: inventory ? const Scaffold(body: SafeArea(child: HeroTab())) : const HomeShell(),
  )));
}

class _Evidence extends StatefulWidget {
  const _Evidence();
  @override
  State<_Evidence> createState() => _EvidenceState();
}

class _EvidenceState extends State<_Evidence> {
  int _page = 0;
  int _chapter = 1;
  int get _pages => (_ids.length / _perPage).ceil();

  @override
  Widget build(BuildContext context) {
    final ids = _ids.skip(_page * _perPage).take(_perPage);
    return Scaffold(
      backgroundColor: Palette.inkRaised,
      appBar: AppBar(title: const Text('DEBUG • ItemIcon')),
      body: SafeArea(
        child: Column(
          children: [
            Text('Fixture page ${_page + 1}/$_pages'),
            const Text('32 / 48 / 64 dp • not gameplay'),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              DropdownButton<int>(value: _chapter, items: [
                for (var ch = 1; ch <= 6; ch++) DropdownMenuItem(value: ch, child: Text('Chapter $ch')),
              ], onChanged: (value) => setState(() => _chapter = value!)),
              TextButton(onPressed: () => _openGame(context, _chapter, false), child: const Text('Game')),
              TextButton(onPressed: () => _openGame(context, _chapter, true), child: const Text('Inventory')),
            ]),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                children: [
                  for (final id in ids)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Column(
                        children: [
                          Text(id, key: ValueKey('evidence:$id')),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              for (final size in _sizes)
                                ItemIcon(id, size: size),
                            ],
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                TextButton(
                  onPressed: _page == 0 ? null : () => setState(() => _page--),
                  child: const Text('Previous'),
                ),
                TextButton(
                  onPressed: _page + 1 == _pages ? null : () => setState(() => _page++),
                  child: const Text('Next'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
