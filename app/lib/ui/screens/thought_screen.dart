// Утренняя мысль: цитата стоика, рассуждение Сергея и приватный ответ игрока.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/app_controller.dart';
import '../../engine/engine.dart';
import '../../l10n/app_localizations.dart';
import '../theme/tokens.dart';
import '../widgets/common.dart';
import 'home.dart' show weatherName;
import 'paywall_screen.dart';

class ThoughtScreen extends ConsumerStatefulWidget {
  const ThoughtScreen({super.key, required this.day});
  final int day;

  @override
  ConsumerState<ThoughtScreen> createState() => _ThoughtScreenState();
}

class _ThoughtScreenState extends ConsumerState<ThoughtScreen> {
  late final TextEditingController _answer;
  final ScrollController _scroll = ScrollController();
  bool _saved = false;
  bool _readFull = false;

  /// Дочитал до конца (до поля ответа) — один раз за открытие; короткая мысль без прокрутки — сразу.
  void _checkFull() {
    if (_readFull || !_scroll.hasClients) return;
    if (_scroll.position.extentAfter < 160) {
      _readFull = true;
      ref.read(appProvider.notifier).thoughtReadFull(widget.day);
    }
  }

  @override
  void initState() {
    super.initState();
    final c = ref.read(appProvider.notifier);
    _answer = TextEditingController(text: (c.answers()['${widget.day}']?['text'] as String?) ?? '');
    if (c.thoughtLocked(widget.day)) return;
    c.thoughtOpened(widget.day);
    if (widget.day == c.journeyDay()) {
      Future.microtask(() => c.markThoughtSeen(widget.day));
    }
    _scroll.addListener(_checkFull);
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkFull());
  }

  @override
  void dispose() {
    _answer.dispose();
    _scroll.dispose();
    super.dispose();
  }

  String _fill(String text) {
    final m = ref.read(appProvider);
    final c = ref.read(appProvider.notifier);
    final l = AppLocalizations.of(context);
    final hero = m.hero!;
    final w = m.content!.world;
    final eng = Engine(w, hero);
    final place = c.content.placeName('${w.lastPlaceBefore(hero.pos)['id']}');
    final chapter = '${w.chapterById(w.chapterAt(hero.pos))['title']}';
    final km = NumberFormat.decimalPattern('ru').format(eng.kmLeft().round());
    return text
        .replaceAll('{place}', place)
        .replaceAll('{chapter}', chapter)
        .replaceAll('{km_left}', km)
        .replaceAll('{weather}', weatherName(l, eng.weatherHere()).toLowerCase());
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = ref.read(appProvider.notifier);
    final t = c.content.thoughtForDay(widget.day);
    final m = ref.watch(appProvider);
    if (c.thoughtLocked(widget.day)) return _Locked(day: widget.day);
    return Scaffold(
      appBar: AppBar(toolbarHeight: 88,
        flexibleSpace: ChapterArtwork(chapter: c.content.world.chapterAt(m.hero?.pos ?? 0.0)),
        title: ScreenTitle(title: l.thoughtDay(widget.day))),
      body: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: ExcludeSemantics(
              child: ChapterArtwork(
                chapter: c.content.world.chapterAt(m.hero?.pos ?? 0.0),
                route: true,
              ),
            ),
          ),
          const Positioned.fill(child: ColoredBox(color: Color(0xB3071C20))),
          SafeArea(
            child: ListView(
              controller: _scroll,
              padding: const EdgeInsets.all(Gap.l),
              children: [
                Text('«${t.quote}»',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(fontFamily: 'serif', fontStyle: FontStyle.italic, height: 1.4)),
                const SizedBox(height: Gap.s),
                Text('— ${t.author}${t.source.isNotEmpty ? ', ${t.source}' : ''}',
                    style: const TextStyle(color: Palette.parchmentDim)),
                const SizedBox(height: Gap.l),
                StoryText(_fill(t.text), style: Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.55)),
                if (t.isOpen) ...[
                  const SizedBox(height: Gap.l),
                  Text(t.question, style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Palette.accent)),
                ],
                const SizedBox(height: Gap.m),
                TextField(
                  controller: _answer,
                  minLines: 3,
                  maxLines: 8,
                  decoration: InputDecoration(
                    labelText: l.answerLabel,
                    helperText: l.answerPrivate,
                    // Короткая фраза мельче и до двух строк: на узком экране не обрезается многоточием
                    helperMaxLines: 2,
                    helperStyle: const TextStyle(fontSize: 12, color: Palette.parchmentDim),
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: (_) => setState(() => _saved = false),
                ),
                const SizedBox(height: Gap.s),
                FilledButton(
                  onPressed: _answer.text.trim().isEmpty
                      ? null
                      : () async {
                          await c.saveAnswer(widget.day, _answer.text, open: t.isOpen);
                          if (mounted) setState(() => _saved = true);
                        },
                  child: Text(_saved ? l.answerSaved : l.answerSave),
                ),
                const SizedBox(height: Gap.l),
                Text(l.thoughtLicense, style: const TextStyle(color: Palette.parchmentDim, fontSize: 11)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Мысль за пределами бесплатных (V5-52): заголовок, пояснение и путь к подписке.
class _Locked extends ConsumerWidget {
  const _Locked({required this.day});
  final int day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final c = ref.read(appProvider.notifier);
    return Scaffold(
      appBar: AppBar(title: Text(l.thoughtDay(day))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Gap.l),
          children: [
            const Icon(Icons.lock_outline, color: Palette.accent, size: 36),
            const SizedBox(height: Gap.m),
            Text(l.thoughtLockedTitle(c.thoughtNumber(day)), style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: Gap.s),
            StoryText(l.thoughtLockedBody(c.freeThoughts)),
            const SizedBox(height: Gap.l),
            FilledButton(onPressed: () => openPaywall(context, ref, 'thought'), child: Text(l.paywallBuy)),
          ],
        ),
      ),
    );
  }
}
