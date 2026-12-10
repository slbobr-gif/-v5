// Картинка события: дух в нужном настроении, иначе общий портрет существа, иначе сцена.

import 'package:flutter/material.dart';

import '../../engine/world.dart';
import 'item_icon.dart';
import 'common.dart';
import '../theme/tokens.dart';

/// Настроение духа из поля события `mood` (neutral | kind | cunning | angry), по умолчанию neutral.
String eventMood(Json ev) {
  final m = ev['mood'];
  if (m is String && m.isNotEmpty) return m;
  return 'neutral';
}

/// Портретные оригиналы из ранее подготовленной акварельной серии. Только нейтральное
/// настроение: не заменяем варианты kind/cunning/angry одной и той же картинкой.
bool usesPaintedSpirit(Json ev) => eventMood(ev) == 'neutral' &&
    const {'leshy', 'vodyanoy'}.contains(ev['creature']);

/// Пути картинки события по порядку: `spirits/<creature>_<mood>` → `spirits/<creature>_neutral` →
/// `creatures/<creature>` → `scenes/<art>`.
List<String> eventArtCandidates(Json ev) {
  final art = (ev['art'] as String?) ?? 'road';
  final creature = ev['creature'] as String?;
  final scene = 'assets/art/scenes/$art.svg';
  if (creature == null || creature.isEmpty) return [scene];
  final mood = eventMood(ev);
  return [
    'assets/art/spirits/${creature}_$mood.svg',
    if (mood != 'neutral') 'assets/art/spirits/${creature}_neutral.svg',
    'assets/art/creatures/$creature.svg',
    scene,
  ];
}

/// Широкая карточка события (витраж 360×200), обрезка по ширине.
class SpiritArt extends StatelessWidget {
  const SpiritArt({super.key, required this.event, this.height});

  final Json event;
  final double? height;

  @override
  Widget build(BuildContext context) {
    return FallbackArt(candidates: eventArtCandidates(event), height: height, width: double.infinity);
  }
}

/// Общая рамка встреч и остановок. Региональный фон не заменяет конкретного
/// духа, его настроение или сцену: исходная иллюстрация целиком остаётся в кадре.
class JourneySceneArt extends StatelessWidget {
  const JourneySceneArt({super.key, required this.chapter, required this.art,
    this.event, this.height});
  final int chapter;
  final String art;
  final Json? event;
  final double? height;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity, height: height,
    child: Stack(fit: StackFit.expand, children: [
      ChapterArtwork(chapter: chapter, route: true, shade: false),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: FallbackArt(
          candidates: event == null
            ? ['assets/art/scenes/$art.svg']
            : eventArtCandidates(event!),
          fit: BoxFit.contain,
        ),
      ),
      const IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
          colors: [Color(0x70071C20), Color(0x00071C20), Color(0x00071C20), Palette.ink],
          stops: [0, .22, .72, 1]),
      ))),
    ]),
  );
}
