import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/app_controller.dart';
import '../../engine/engine.dart';
import '../../l10n/app_localizations.dart';
import '../theme/tokens.dart';
import 'common.dart';

class JourneyStopBanner extends ConsumerWidget {
  const JourneyStopBanner({super.key, required this.onOpen});
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final m = ref.watch(appProvider);
    final hero = m.hero!;
    final content = m.content!;
    final st = hero.stop!;
    final (icon, title, sub) = switch (st['type']) {
      'event' => (
          Icons.auto_stories_outlined,
          l.stopEvent,
          '${Engine(content.world, hero).currentEvent()?['title'] ?? ''}',
        ),
      'place' => (Icons.cottage_outlined, l.stopPlace, content.placeName('${st['place']}')),
      'chapter_end' => (Icons.flag_outlined, l.stopChapter, content.placeName('${st['place']}')),
      'death' => (Icons.nightlight_outlined, l.stopDeath, content.placeName('${st['place']}')),
      'finish' => (Icons.waves, l.stopFinish, content.placeName('teriberka')),
      'night' => (Icons.bedtime_outlined, l.stopNight, l.nightTitle),
      'cold' => (Icons.local_fire_department_outlined, l.stopCold, l.coldTitle),
      _ => (Icons.place_outlined, l.stopEvent, ''),
    };
    return ParchmentPanel(
      onTap: onOpen,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      child: Row(
        children: [
          if (st['type'] == 'event') const ReferenceGlyph('event_book', size: 46)
          else Icon(icon, color: ParchmentPanel.ink, size: 32),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(color: ParchmentPanel.muted, fontFamily: 'serif', fontSize: 11, height: 1.1, letterSpacing: .5)),
                const SizedBox(height: 2),
                Text(sub, style: const TextStyle(fontFamily: 'serif', fontSize: 19, fontWeight: FontWeight.w700, color: ParchmentPanel.ink)),
                if (hero.buffer > 500)
                  Text(
                    l.bufferWaiting((hero.buffer / 1000).toStringAsFixed(1)),
                    style: const TextStyle(color: ParchmentPanel.muted, fontSize: 12),
                  ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: ParchmentPanel.ink),
        ],
      ),
    );
  }
}

