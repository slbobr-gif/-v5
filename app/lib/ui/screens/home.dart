// Главная: вкладки «Путь», «Карта», «Герой», «Журнал» в тёмном доке снизу (v5.3).
// «Путь»: пейзажная шапка, активное событие, маршрут главы и всего пути,
// темп/погода, дневные цели, состояние, недельное испытание и утренняя мысль.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/app_controller.dart';
import '../../app/ui_flags.dart';
import '../../engine/engine.dart';
import '../../engine/world.dart';
import '../../l10n/app_localizations.dart';
import '../theme/tokens.dart';
import '../widgets/coach_tour.dart';
import '../widgets/common.dart';
import '../widgets/stop_banner.dart';
import '../widgets/route_ribbon.dart';
import '../widgets/vessels.dart';
import 'finished_home.dart';
import 'hero_tab.dart';
import 'journal_tab.dart';
import 'manual_steps_dialog.dart';
import 'map_tab.dart';
import 'overflow_screens.dart' show OverflowBanner;
import 'settings_screen.dart';
import 'stop_screens.dart';
import 'thought_screen.dart';

final _num = NumberFormat.decimalPattern('ru');
final _mult = NumberFormat('0.##', 'ru');

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  int _tab = 0;

  /// «Прочитано до» на момент открытия журнала: записи позже отмечены точкой, пока вкладка открыта.
  int? _journalSince;

  /// Время последней записи журнала (служебные zone_fallback не в счёт).
  static int _lastJournalT(AppModel m) {
    final j = m.hero?.journal;
    if (j == null) return 0;
    for (var i = j.length - 1; i >= 0; i--) {
      if (j[i].kind != 'zone_fallback') return j[i].t;
    }
    return 0;
  }

  void _go(int i) {
    final m = ref.read(appProvider);
    final flags = ref.read(uiFlagsProvider);
    final last = _lastJournalT(m);
    if (i == 3 && _tab != 3) {
      _journalSince = flags.journalReadAt;
      ref.read(uiFlagsProvider.notifier).markJournalRead(last);
    } else if (i != 3 && _tab == 3) {
      // записи, пришедшие, пока журнал был открыт, тоже прочитаны
      ref.read(uiFlagsProvider.notifier).markJournalRead(last);
    }
    if (i != _tab) ref.read(appProvider.notifier).screen(const ['path', 'map', 'hero', 'journal'][i]);
    setState(() => _tab = i);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final m = ref.watch(appProvider);
    final flags = ref.watch(uiFlagsProvider);
    final lastT = _lastJournalT(m);
    if (flags.loaded && flags.journalReadAt == 0 && lastT > 0) {
      // профиль прошлых сборок: всё, что уже записано, считаем прочитанным
      Future.microtask(() => ref.read(uiFlagsProvider.notifier).markJournalRead(lastT));
    }
    final journalDot = _tab != 3 && flags.loaded && flags.journalReadAt > 0 && lastT > flags.journalReadAt;
    // Тур по главной и подсказки по случаю (docs/v5/09 §6) — поверх всего, включая нижний бар.
    return HomeCoach(
      tab: _tab,
      child: Scaffold(
        body: IndexedStack(
          index: _tab,
          children: [
            // «Карта» в ленте главы переключает на вкладку карты
            PathTab(onOpenMap: () => _go(1), onOpenBackpack: () => _go(2)),
            const MapTab(),
            const HeroTab(),
            JournalTab(newSince: _journalSince ?? flags.journalReadAt),
          ],
        ),
        bottomNavigationBar: _DockBar(
          index: _tab,
          journalDot: journalDot,
          labels: [l.tabPath, l.tabMap, l.tabHero, l.tabJournal],
          onTap: _go,
          newEntriesLabel: l.tabNewEntries(l.tabJournal),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- нижний бар-док

const _tabIcons = <String>[
  'assets/art/ui/tab_path.svg',
  'assets/art/ui/tab_map.svg',
  'assets/art/ui/tab_hero.svg',
  'assets/art/ui/tab_journal.svg',
];

/// Приглушение неактивных значков: насыщенность 0.45.
const _desaturate = ColorFilter.matrix(<double>[
  0.56693, 0.39336, 0.03971, 0, 0, //
  0.11693, 0.84336, 0.03971, 0, 0, //
  0.11693, 0.39336, 0.48971, 0, 0, //
  0, 0, 0, 1, 0, //
]);

/// Тёмная карточка-док: фон #16222F, рамка #1F3043, радиус 18, отступ 10 от краёв; снизу — системная шторка.
class _DockBar extends StatelessWidget {
  const _DockBar({
    required this.index,
    required this.journalDot,
    required this.labels,
    required this.onTap,
    required this.newEntriesLabel,
  });

  final int index;
  final bool journalDot;
  final List<String> labels;
  final ValueChanged<int> onTap;
  final String newEntriesLabel;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 3, 8, 6),
        child: TourAnchor(
          id: 'navbar',
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(Gap.radiusDock),
              boxShadow: const [BoxShadow(color: Color(0x99050A10), blurRadius: 20, offset: Offset(0, -8))],
            ),
            // Material, чтобы рябь нажатия была видна на тёмной карточке.
            child: Material(
              color: Palette.inkRaised,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(Gap.radiusDock),
                side: const BorderSide(color: Palette.inkHigh),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 64),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                  child: MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.3,
                    child: Row(
                      mainAxisSize: MainAxisSize.max,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        for (var i = 0; i < labels.length; i++)
                          Expanded(
                            child: _DockTab(
                              icon: _tabIcons[i],
                              label: labels[i],
                              active: i == index,
                              dot: i == 3 && journalDot,
                              semantics: (i == 3 && journalDot) ? newEntriesLabel : labels[i],
                              onTap: () => onTap(i),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DockTab extends StatelessWidget {
  const _DockTab({
    required this.icon,
    required this.label,
    required this.active,
    required this.dot,
    required this.semantics,
    required this.onTap,
  });

  final String icon;
  final String label;
  final bool active;
  final bool dot;
  final String semantics;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final glyph = Opacity(opacity: active ? 1 : .9, child: Art(icon, width: 46, height: 42, fit: BoxFit.contain));
    return Semantics(
      button: true,
      selected: active,
      label: semantics,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        // heightFactor: 1 — иначе Center растягивается на всю доступную высоту
        // и док в bottomNavigationBar занимает весь экран (баг 0.5.4).
        child: Center(
          heightFactor: 1,
          child: Container(
            width: double.infinity,
            margin: const EdgeInsets.symmetric(horizontal: 2),
            padding: const EdgeInsets.fromLTRB(4, 5, 4, 5),
            decoration: BoxDecoration(
              gradient: active ? const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Palette.accentDeep, Palette.inkRaised]) : null,
              color: active ? null : Colors.transparent,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: active ? Palette.accent : Colors.transparent),
              boxShadow: active ? [BoxShadow(color: Palette.accent.withAlpha(65), blurRadius: 12, spreadRadius: 1)] : null,
            ),
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    glyph,
                    const SizedBox(height: 3),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.fade,
                      softWrap: false,
                      style: TextStyle(
                        fontFamily: 'serif', fontSize: 13,
                        color: active ? Palette.parchment : Palette.parchmentDim,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
                if (dot)
                  Positioned(
                    top: -1,
                    right: -2,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: Palette.accent,
                        shape: BoxShape.circle,
                        border: Border.all(color: Palette.lead, width: 1.5),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- погода

String weatherName(AppLocalizations l, String w) => switch (w) {
      'clear' => l.wxClear,
      'cloudy' => l.wxCloudy,
      'rain' => l.wxRain,
      'wind' => l.wxWind,
      'fog' => l.wxFog,
      'heat' => l.wxHeat,
      'snow' => l.wxSnow,
      _ => w,
    };

IconData weatherIcon(String w) => switch (w) {
      'clear' => Icons.wb_sunny_outlined,
      'cloudy' => Icons.cloud_outlined,
      'rain' => Icons.umbrella_outlined,
      'wind' => Icons.air,
      'fog' => Icons.blur_on,
      'heat' => Icons.thermostat,
      'snow' => Icons.ac_unit,
      _ => Icons.cloud_outlined,
    };

String dayPartName(AppLocalizations l, double phase) {
  if (phase < 0.2) return l.dayMorning;
  if (phase < 0.55) return l.dayDay;
  if (phase < 0.75) return l.dayEvening;
  return l.dayNight;
}

// ---------------------------------------------------------------- вкладка «Путь»

class PathTab extends ConsumerStatefulWidget {
  const PathTab({super.key, this.onOpenMap, this.onOpenBackpack});

  final VoidCallback? onOpenMap;
  final VoidCallback? onOpenBackpack;

  @override
  ConsumerState<PathTab> createState() => _PathTabState();
}

class _PathTabState extends ConsumerState<PathTab> {
  bool _surveyShown = false;
  bool _refreshing = false;

  void _openStop() {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const StopScreen()));
  }

  void _openSettings() {
    ref.read(appProvider.notifier).screen('settings');
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen()));
  }

  void _openMap() => widget.onOpenMap?.call();

  /// Ручное обновление шагов (вместо свайпа вниз, который мешал листать карту).
  Future<void> _manualRefresh() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    try {
      await ref.read(appProvider.notifier).refresh();
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  bool _doneShown = false;

  /// После финала: сообщение «Путь пройден» один раз (флаг finishMsgShown в ui_flags).
  void _maybeDoneMessage(bool finishedHere) {
    if (!finishedHere || _doneShown) return;
    final flags = ref.read(uiFlagsProvider);
    if (!flags.loaded || flags.finishMsgShown) return;
    _doneShown = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) showDoneMessage(context, ref);
    });
  }

  void _maybeSurvey() {
    if (_surveyShown) return;
    final c = ref.read(appProvider.notifier);
    if (!c.shouldAskSurvey()) return;
    _surveyShown = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final l = AppLocalizations.of(context);
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(l.surveyTitle),
          content: Text(l.surveyBody),
          actions: [
            for (final (key, label) in [
              ('yes', l.surveyYes),
              ('likely', l.surveyLikely),
              ('unlikely', l.surveyUnlikely),
              ('no', l.surveyNo),
            ])
              TextButton(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  c.answerSurvey(key);
                },
                child: Text(label),
              ),
          ],
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final m = ref.watch(appProvider);
    final c = ref.read(appProvider.notifier);
    final content = m.content!;
    final hero = m.hero!;
    final eng = Engine(content.world, hero);
    final w = content.world;
    final ch = w.chapterAt(hero.pos);
    final chapter = w.chapterById(ch);
    final phase = eng.dayPhase();
    final wx = eng.weatherHere();
    _maybeSurvey();
    _maybeDoneMessage(hero.finished && hero.stop == null);

    final stop = hero.stop;
    final nowMs = DateTime.now().millisecondsSinceEpoch;

    // Источники шагов: оба выключены в настройках — отдельная заметная плашка
    final prof = m.profile;
    final sensorOn = prof?.stepsSensor ?? true;
    final hcOn = prof?.stepsHc ?? true;
    final stepsOff = !sensorOn && !hcOn;
    final noSource = !stepsOff && !m.stepsStatus.anyEnabled(sensor: sensorOn, hc: hcOn);

    final shownSteps = math.max(m.todaySteps, eng.s.daySteps[c.today] ?? 0);
    final day = c.journeyDay();

    final daysLeft = eng.daysLeft();
    final paceValue = hero.finished
        ? l.finishedShort
        : (daysLeft == null ? l.homePaceUnknownShort : l.homePaceDays(daysLeft));

    const side = EdgeInsets.symmetric(horizontal: 10);
    const spacing = SizedBox(height: 6);
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 72,
        flexibleSpace: ChapterArtwork(chapter: ch),
        title: ScreenTitle(kicker: l.homeHeroLine(day, ch), title: '${chapter['title']}'),
        actions: [
          IconButton(
            tooltip: l.homeRefreshSteps,
            style: IconButton.styleFrom(backgroundColor: Palette.ink.withAlpha(205), foregroundColor: Palette.parchment),
            icon: _refreshing
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.refresh),
            onPressed: _refreshing ? null : _manualRefresh,
          ),
          IconButton(
            tooltip: l.settingsTitle,
            style: IconButton.styleFrom(backgroundColor: Palette.ink.withAlpha(205), foregroundColor: Palette.parchment),
            icon: const Icon(Icons.settings_outlined),
            onPressed: _openSettings,
          ),
          const SizedBox(width: Gap.xs),
        ],
      ),
      // Без RefreshIndicator: обычная прокрутка (п. 10 заказа v5.3)
      body: ListView(
        padding: const EdgeInsets.fromLTRB(0, Gap.xs, 0, Gap.l),
        children: [
          if (stepsOff || noSource)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, Gap.s),
              child: WarnBox(text: stepsOff ? l.stepsOffBanner : l.noStepsSource, onTap: _openSettings),
            ),
          const OverflowBanner(),
          if (stop != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
              child: KeyedSubtree(key: const ValueKey('path-active-stop'), child: JourneyStopBanner(onOpen: _openStop)),
            ),
          if (hero.finished && stop == null)
            const Padding(
              padding: EdgeInsets.fromLTRB(12, 0, 12, Gap.s),
              child: FinishedCards(),
            ),
          Padding(
            padding: side,
            child: TourAnchor(
              id: 'map',
              child: RouteRibbonCard(
                world: w,
                heroPos: hero.pos,
                zone: c.zoneHere(),
                onMap: _openMap,
              ),
            ),
          ),
          spacing,
          if (hero.delayUntil > nowMs) ...[
            Padding(
              padding: side,
              child: _NoteCard(
                icon: Icons.hourglass_bottom,
                text: l.delayBanner(((hero.delayUntil - nowMs) / msHour).ceil()),
              ),
            ),
            spacing,
          ],
          if (hero.detour != null) ...[
            Padding(
              padding: side,
              child: _NoteCard(
                icon: Icons.alt_route,
                text: l.detourBanner((hero.detour!.remaining / 1000).toStringAsFixed(1)),
              ),
            ),
            spacing,
          ],
          Padding(
            padding: side,
            child: _PaceCard(
              value: paceValue,
              weatherIcon: weatherIcon(wx),
              weather: l.homeWeatherShort(dayPartName(l, phase), weatherName(l, wx)),
            ),
          ),
          spacing,
          Padding(padding: side, child: _TodayCard(key: const ValueKey('path-today'), eng: eng, shownSteps: shownSteps)),
          spacing,
          Padding(padding: side, child: TourAnchor(id: 'stats', child: _VesselsCard(key: const ValueKey('path-vitals'), eng: eng, onTap: widget.onOpenBackpack))),
          spacing,
          // 25.11: испытание недели
          if (ref.read(appProvider.notifier).challengeView() != null) ...[
            Padding(padding: side, child: _ChallengeCard(key: const ValueKey('path-challenge'))),
            spacing,
          ],
          Padding(padding: side, child: _ThoughtCard(key: const ValueKey('path-thought'))),
          spacing,
          if (eng.canClaimLogin(c.today)) ...[
            Padding(padding: side, child: FilledButton.icon(
              onPressed: () {
                final got = c.claimLogin();
                if (got > 0) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l.loginClaimed(got))));
              }, icon: const Icon(Icons.toll, color: Palette.coin),
              label: Text(l.loginClaim(toI(eng.b['dailyGoals']['loginCoins']))),
            )),
            spacing,
          ],
          if (AppController.testBuild && stop == null && !hero.finished)
            Padding(padding: side, child: OutlinedButton.icon(
              onPressed: () => c.debugSkipToNext(), icon: const Icon(Icons.fast_forward), label: Text(l.debugSkipNext))),
        ],
      ),
    );
  }
}

/// «При твоём темпе осталось N дней» + погода — одна компактная строка.
class _PaceCard extends StatelessWidget {
  const _PaceCard({required this.value, required this.weatherIcon, required this.weather});

  final String value;
  final IconData weatherIcon;
  final String weather;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: cardDecoration(radius: Gap.radiusS),
      child: Row(
        children: [
          const Icon(Icons.calendar_month_outlined, color: Palette.parchmentDim, size: 23),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(l.homePaceLabel, style: const TextStyle(fontSize: 11.5, color: Palette.parchmentDim, height: 1.1)),
                const SizedBox(height: 2),
                Text(value, style: const TextStyle(fontFamily: 'serif', fontSize: 14, fontWeight: FontWeight.w700, height: 1.15)),
              ],
            ),
          ),
          Container(height: 23, width: 1, color: Palette.chipLine),
          const SizedBox(width: 8),
          Icon(weatherIcon, size: 22, color: Palette.parchmentDim),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              weather,
              style: const TextStyle(fontSize: 12.5, color: Palette.parchmentDim),
              maxLines: 2,
              textAlign: TextAlign.end,
            ),
          ),
        ],
      ),
    );
  }
}

/// Сосуды показателей + строка порогов или «Бонус включён».
class _VesselsCard extends StatelessWidget {
  const _VesselsCard({super.key, required this.eng, this.onTap});

  final Engine eng;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final s = eng.s.stats;
    final danger = eng.dangerBelow;
    final bonus = (eng.b['bonus'] as Map).cast<String, dynamic>();
    final bonusAt = toD(bonus['satietyAtLeast']);
    final maxStat = eng.maxStat.round();
    final inBonus = eng.inBonus();
    final sat = s['satiety'] ?? 0.0;
    final wat = s['water'] ?? 0.0;
    final warm = s['warmth'] ?? 0.0;
    final a11y = [
      l.vesselA11y(l.statSatiety, sat.round(), maxStat),
      l.vesselA11y(l.statWater, wat.round(), maxStat),
      l.vesselA11y(l.statWarmth, warm.round(), maxStat),
    ].join('. ');
    return Container(
      padding: const EdgeInsets.fromLTRB(7, 5, 7, 5),
      decoration: cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l.homeVitalsTitle, style: const TextStyle(fontFamily: 'serif', fontSize: 17, color: Palette.parchment)),
          const SizedBox(height: 4),
          VesselsPanel(
            satiety: VesselInfo(
              value: sat,
              label: l.statSatiety,
              dangerLabel: l.vesselLabelDanger(l.statSatiety, l.vesselHungry),
            ),
            water: VesselInfo(
              value: wat,
              label: l.statWater,
              dangerLabel: l.vesselLabelDanger(l.statWater, l.vesselThirsty),
            ),
            warmth: VesselInfo(
              value: warm,
              label: l.statWarmth,
              dangerLabel: l.vesselLabelDanger(l.statWarmth, l.vesselCold),
            ),
            dangerBelow: danger,
            bonusAt: bonusAt,
            bonus: inBonus,
            semanticsLabel: a11y,
            maxStat: eng.maxStat,
            onTap: onTap,
          ),
          const SizedBox(height: 4),
          if (inBonus)
            TourAnchor(
              id: 'bonus',
              child: Wrap(
                spacing: 6,
                runSpacing: 2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(l.vesselBonusOn,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Palette.accent)),
                  Text(
                    l.vesselBonusMult(
                      _mult.format(toD(bonus['eventMultiplier'])),
                      _mult.format(toD(bonus['drainMultiplier'])),
                    ),
                    style: const TextStyle(fontSize: 12, color: Palette.parchmentDim),
                  ),
                ],
              ),
            )
          else
            Wrap(
              spacing: 12,
              runSpacing: 2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _LegendItem(
                  swatch: const SizedBox(width: 10, height: 10, child: CustomPaint(painter: _HatchSwatchPainter())),
                  label: l.vesselLegendDanger(danger.round()),
                ),
                _LegendItem(
                  swatch: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: Palette.accent,
                      borderRadius: BorderRadius.circular(2),
                      border: Border.all(color: Palette.lead),
                    ),
                  ),
                  label: l.vesselLegendBonus(bonusAt.round()),
                ),
              ],
            ),
          if (inBonus && eng.noticed()) ...[
            const SizedBox(height: 4),
            Text(l.bonusNoticed, style: const TextStyle(color: Palette.ember, fontSize: 12.5, height: 1.3)),
          ],
        ],
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({required this.swatch, required this.label});

  final Widget swatch;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        swatch,
        const SizedBox(width: 5),
        // В Wrap ширина ограничена — Flexible переносит длинную подпись вместо переполнения строки.
        Flexible(child: Text(label, style: const TextStyle(fontSize: 11.5, color: Palette.parchmentDim))),
      ],
    );
  }
}

/// Квадратик со штриховкой «ниже порога — опасно».
class _HatchSwatchPainter extends CustomPainter {
  const _HatchSwatchPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.drawRect(r, Paint()..color = const Color(0xFF231A24));
    canvas.save();
    canvas.clipRect(r);
    final p = Paint()
      ..color = Palette.coralLine
      ..strokeWidth = 1.6;
    for (var x = 0.0; x < size.width + size.height; x += 4) {
      canvas.drawLine(Offset(x, 0), Offset(x - size.height, size.height), p);
    }
    canvas.restore();
    canvas.drawRect(
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Palette.lead,
    );
  }

  @override
  bool shouldRepaint(covariant _HatchSwatchPainter oldDelegate) => false;
}

// ---------------------------------------------------------------- карточки «Пути»

/// Короткая заметка в одну строку (ожидание, ответвление).
class _NoteCard extends StatelessWidget {
  const _NoteCard({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: Gap.s + 2),
      child: Row(children: [
        Icon(icon, color: Palette.accent, size: 20),
        const SizedBox(width: Gap.s + 4),
        Expanded(child: Text(text, style: const TextStyle(fontSize: 13))),
      ]),
    );
  }
}

/// Испытание недели (25.11): название, примета главы, цель, прогресс, срок и награда.
class _ChallengeCard extends ConsumerWidget {
  const _ChallengeCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final m = ref.watch(appProvider);
    final c = ref.read(appProvider.notifier);
    final view = c.challengeView();
    if (view == null) return const SizedBox.shrink();
    final (ch, n, of) = view;
    final dict = m.content!.challenges;
    final kind = (dict['kinds'] as Map?)?['${ch['kind']}'] as Map? ?? const {};
    final titles = (kind['titles'] as List?) ?? const [];
    final flavors = (((dict['flavor'] as Map?)?['${ch['chapter']}']) as List?) ?? const [];
    final title = titles.isEmpty ? '' : '${titles[toI(ch['title']) % titles.length]}';
    final flavor = flavors.isEmpty ? '' : '${flavors[toI(ch['flavor']) % flavors.length]}';
    final goal = '${kind['goal'] ?? ''}'
        .replaceAll('{target}', '${ch['target']}')
        .replaceAll('{steps}', _num.format(toI(ch['steps'])))
        .replaceAll('{place}', m.content!.placeName('${ch['place']}'));
    final done = ch['state'] == 'done';
    final failed = ch['failed'] == true;
    final left = DateTime.parse('${ch['end']}').difference(DateTime.parse(c.today)).inDays + 1;
    final item = '${ch['item']}';
    final reward = item.isEmpty
        ? l.challengeRewardCoins(toI(ch['coins']))
        : l.challengeReward(toI(ch['coins']), m.content!.itemName(item));
    final status = done ? l.challengeDone : (failed ? l.challengeFailed : l.challengeDaysLeft(left));
    final progress = of == 0 ? 0.0 : (n / of).clamp(0.0, 1.0).toDouble();
    void details() => showDialog<void>(context: context, builder: (ctx) => AlertDialog(
      title: Text(l.challengeKicker),
      content: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        if (title.isNotEmpty) Text(title, style: const TextStyle(fontFamily: 'serif', fontSize: 18, fontWeight: FontWeight.w700)),
        Text(goal),
        const SizedBox(height: 8),
        AccentProgress(value: progress, color: failed ? Palette.ember : Palette.accent),
        Text('$n / $of · $status'),
        const SizedBox(height: 6),
        Text(reward, style: const TextStyle(color: Palette.coin)),
        if (flavor.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(flavor,
          style: const TextStyle(fontStyle: FontStyle.italic, color: Palette.parchmentDim))),
      ])),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(MaterialLocalizations.of(ctx).closeButtonLabel))],
    ));
    return SectionCard(
      padding: const EdgeInsets.fromLTRB(7, 5, 6, 5),
      child: Column(children: [
        InkWell(onTap: details, borderRadius: BorderRadius.circular(9), child: Row(children: [
          const ReferenceGlyph('challenge_target', size: 37),
          const SizedBox(width: 6),
          Expanded(flex: 5, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(l.challengeKicker, style: const TextStyle(fontFamily: 'serif', fontSize: 16,
              fontWeight: FontWeight.w700, height: 1.05)),
            Text(goal.isEmpty ? title : goal, maxLines: 2, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontFamily: 'serif', fontSize: 11, height: 1.12, color: Palette.parchment)),
            const SizedBox(height: 4),
            AccentProgress(value: progress, color: failed ? Palette.ember : Palette.accent),
          ])),
          const SizedBox(width: 6),
          Container(width: 1, height: 35, color: Palette.chipLine),
          const SizedBox(width: 6),
          Expanded(flex: 3, child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(reward, textAlign: TextAlign.end, maxLines: 2, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontFamily: 'serif', fontSize: 11, height: 1.1, color: Palette.coin)),
            Text('$n / $of', style: const TextStyle(fontFamily: 'serif', fontSize: 11, height: 1.1, color: Palette.parchment)),
            Text(status, textAlign: TextAlign.end, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 9, height: 1.1, color: Palette.parchmentDim)),
          ])),
          const Icon(Icons.chevron_right, size: 14, color: Palette.parchmentDim),
        ])),
        if (done) FilledButton.icon(
          onPressed: () async {
            await c.claimChallenge();
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l.challengeClaimed(reward))));
            }
          },
          icon: const Icon(Icons.card_giftcard), label: Text(l.challengeClaim),
        ),
      ]),
    );
  }
}

/// «Сегодня N шагов»: полоса до следующей цели дня, монеты, бонус за вход.
/// Сумма уже начисленных наград именно за шаги. Не остаток кошелька и не бонус за вход.
int earnedStepCoins(List<Map> tiers, Iterable<int> claimed) {
  var sum = 0;
  for (final i in claimed.toSet()) {
    if (i >= 0 && i < tiers.length) sum += toI(tiers[i]['coins']);
  }
  return sum;
}

/// Связанная шкала наград. Шаги определяют положение прогресса, а галочки —
/// только реальные начисления. Узкий экран и крупный шрифт прокручивают шкалу.
class StepRewardRail extends StatelessWidget {
  const StepRewardRail({super.key, required this.tiers, required this.steps, required this.claimed});
  final List<Map> tiers;
  final int steps;
  final Iterable<int> claimed;

  static double progressIndex(List<Map> tiers, int steps) {
    if (tiers.length <= 1) return 0;
    for (var i = 1; i < tiers.length; i++) {
      final a = toI(tiers[i - 1]['steps']), b = toI(tiers[i]['steps']);
      if (steps <= b) return i - 1 + (b <= a ? 0.0 : ((steps - a) / (b - a)).clamp(0.0, 1.0).toDouble());
    }
    return (tiers.length - 1).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    if (tiers.isEmpty) return const SizedBox.shrink();
    final awarded = claimed.toSet();
    final next = tiers.indexWhere((t) => steps < toI(t['steps']));
    return LayoutBuilder(builder: (context, box) {
      final scale = MediaQuery.textScalerOf(context).scale(1);
      // Keep full step thresholds legible rather than squeezing them into tiny labels.
      final minCell = 42.0 * math.max(1.0, scale);
      final width = math.max(box.maxWidth, minCell * tiers.length);
      final cell = width / tiers.length;
      final span = math.max(0.0, width - cell);
      final walked = progressIndex(tiers, steps) * cell;
      final rail = SizedBox(width: width, child: Stack(children: [
        Positioned(top: 6, left: cell / 2, width: span, child: Container(height: 2, color: Palette.chipLine)),
        if (walked > 0) Positioned(top: 6, left: cell / 2, width: walked, child: Container(height: 2, color: Palette.accent)),
        Row(children: [
          for (var i = 0; i < tiers.length; i++)
            SizedBox(width: cell, child: Semantics(
              key: ValueKey('step-tier-$i'),
              selected: awarded.contains(i),
              label: l.nextGoal(_num.format(toI(tiers[i]['steps'])), toI(tiers[i]['coins'])),
              excludeSemantics: true,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 14, height: 14, decoration: BoxDecoration(
                  color: awarded.contains(i) ? Palette.accent : Palette.inkRaised,
                  shape: BoxShape.circle, border: Border.all(
                    color: awarded.contains(i) ? Palette.accent : i == next ? Palette.coin : Palette.parchmentDim,
                    width: i == next ? 1.8 : 1)),
                  child: awarded.contains(i) ? const Icon(Icons.check, size: 11, color: Palette.ink) : null),
                const SizedBox(height: 3),
                Padding(padding: const EdgeInsets.symmetric(horizontal: 1), child: FittedBox(fit: BoxFit.scaleDown,
                  child: Text(_num.format(toI(tiers[i]['steps'])), maxLines: 1,
                    style: const TextStyle(fontFamily: 'serif', fontSize: 10.5, height: 1.1)))),
                Text('+${toI(tiers[i]['coins'])}', style: const TextStyle(fontFamily: 'serif', fontSize: 11,
                  height: 1.1, color: Palette.coin)),
              ]),
            )),
        ]),
      ]));
      return width > box.maxWidth + .1
        ? SingleChildScrollView(scrollDirection: Axis.horizontal, child: rail) : rail;
    });
  }
}

class _TodayCard extends ConsumerWidget {
  const _TodayCard({super.key, required this.eng, required this.shownSteps});
  final Engine eng;
  final int shownSteps;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final m = ref.watch(appProvider);
    final c = ref.read(appProvider.notifier);
    final today = c.today;
    final tiers = (eng.b['dailyGoals']['tiers'] as List).cast<Map>();
    final todaySteps = eng.s.daySteps[today] ?? 0;
    Map? next;
    for (final t in tiers) {
      if (todaySteps < toI(t['steps'])) {
        next = t;
        break;
      }
    }
    final claimed = eng.s.claimed[today]?.tiers ?? const <int>[];
    final earned = earnedStepCoins(tiers, claimed);
    return SectionCard(
      padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(child: Text(l.homeTodayTitle, style: const TextStyle(fontFamily: 'serif', fontSize: 19, height: 1.1, fontWeight: FontWeight.w700))),
            if (c.manualSteps().containsKey(today))
              Flexible(child: Text(l.manualEditedMark, maxLines: 2, style: const TextStyle(color: Palette.parchmentDim, fontSize: 11)))
            else if (c.canEditSteps(today))
              Flexible(child: Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                style: TextButton.styleFrom(padding: const EdgeInsets.only(left: 4), minimumSize: const Size(44, 34),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                onPressed: () => openManualSteps(context, ref, today),
                icon: Icon(c.premium ? Icons.edit_outlined : Icons.lock_outline, size: 14),
                label: Text(l.stepsMismatch, maxLines: 2, textAlign: TextAlign.end, style: const TextStyle(fontSize: 10.5)),
              ))),
          ]),
          Row(children: [
            const Icon(Icons.directions_walk, size: 25, color: Palette.parchmentDim),
            const SizedBox(width: 6),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(l.homeStepsToday, style: const TextStyle(fontSize: 11, color: Palette.parchmentDim)),
              Text(_num.format(shownSteps), style: const TextStyle(fontFamily: 'serif', fontSize: 23, height: 1.1, fontWeight: FontWeight.w700)),
            ])),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(l.homeStepCoins(earned), textAlign: TextAlign.end,
                style: const TextStyle(fontFamily: 'serif', color: Palette.coin, fontSize: 11.5, height: 1.1, fontWeight: FontWeight.w600)),
              // Баланс доступен в рюкзаке; в «Сегодня» показываем именно награду за шаги.
              
              Text(next == null ? l.allGoalsDone : l.nextGoal(_num.format(toI(next['steps'])), toI(next['coins'])),
                textAlign: TextAlign.end, style: const TextStyle(fontSize: 10.5, color: Palette.parchmentDim)),
            ])),
          ]),
          if (tiers.isNotEmpty) ...[
            const SizedBox(height: 5),
            StepRewardRail(tiers: tiers, steps: todaySteps, claimed: claimed),
          ],
          if (m.lastSyncSources.isNotEmpty) ...[
            const SizedBox(height: Gap.s),
            Text(
              l.stepsSources(_num.format(m.lastSyncSources['sensor'] ?? 0), _num.format(m.lastSyncSources['hc'] ?? 0)),
              style: const TextStyle(color: Palette.parchmentDim, fontSize: 11),
            ),
          ],

        ],
      ),
    );
  }
}

class _ThoughtCard extends ConsumerWidget {
  const _ThoughtCard({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    ref.watch(appProvider);
    final c = ref.read(appProvider.notifier);
    final day = c.journeyDay();
    final t = c.content.thoughtForDay(day);
    final seen = c.thoughtSeenToday();
    final model = ref.read(appProvider);
    final chapter = c.content.world.chapterAt(model.hero?.pos ?? 0);
    return Material(
      color: Palette.inkRaised,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Gap.radius),
        side: BorderSide(color: seen ? Palette.inkHigh : Palette.accent)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ThoughtScreen(day: day))),
        child: Stack(children: [
          Positioned.fill(child: ChapterArtwork(chapter: chapter, route: true)),
          const Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(
            colors: [Color(0xE6071C20), Color(0xB3071C20), Color(0x88071C20)])))),
          Padding(padding: const EdgeInsets.all(8), child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            const ReferenceGlyph('thought_feather', size: 40),
            const SizedBox(width: 8),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(l.thoughtCardTitle, style: const TextStyle(fontFamily: 'serif', fontSize: 17,
                color: Palette.parchment, fontWeight: FontWeight.w700, height: 1.1)),
              if (c.thoughtLocked(day))
                Row(children: [
                  const Icon(Icons.lock_outline, color: Palette.parchmentDim, size: 14),
                  const SizedBox(width: 4),
                  Expanded(child: Text(l.thoughtLockedTitle(c.thoughtNumber(day)), style: const TextStyle(fontSize: 12))),
                ])
              else ...[
                Text('«${t.quote}»', maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontFamily: 'serif', fontSize: 12, fontStyle: FontStyle.italic, height: 1.15)),
                Align(alignment: Alignment.centerRight, child: Text('— ${t.author}',
                  style: const TextStyle(fontFamily: 'serif', color: Palette.parchmentDim, fontSize: 11.5))),
              ],
            ])),
          ])),
        ]),
      ),
    );
  }
}
