// Separate Android visual evidence entrypoint. Never imported by lib/main.dart.
// flutter run --debug -t tool/android_design_entry.dart
// Controlled renderer fixture, not a production APK or a played game.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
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
    home: const _Evidence(),
  ));
}

class _Evidence extends StatefulWidget {
  const _Evidence();
  @override
  State<_Evidence> createState() => _EvidenceState();
}

class _EvidenceState extends State<_Evidence> {
  int _page = 0;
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
