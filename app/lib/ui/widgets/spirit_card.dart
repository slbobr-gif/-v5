// Картинка события: дух в нужном настроении, иначе общий портрет существа, иначе сцена.

import 'package:flutter/material.dart';

import '../../engine/world.dart';
import 'item_icon.dart';
import 'common.dart';
import 'family_scene.dart';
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

/// Местный рисунок используется только для соответствующего места; лесная сцена
/// из референса подходит первым четырём главам, не подменяет северную тундру.
String? sceneReferencePath(int chapter, String art, {String? placeId}) {
  if (placeId == 'novgorod') return 'assets/art/scenes/place_novgorod.webp';
  if (placeId == 'tver') return 'assets/art/scenes/place_tver.webp';
  if (art == 'forest' && chapter >= 1 && chapter <= 4) return 'assets/art/scenes/scene_birch.webp';
  return null;
}

/// Общая рамка встреч и остановок: полноценная иллюстрация на весь фон,
/// портреты сохраняют пропорции, общие сцены без готового рисунка используют
/// честный региональный фон. Не рисуем костёр, которого могло не быть.
class JourneySceneArt extends StatelessWidget {
  const JourneySceneArt({super.key, required this.chapter, required this.art,
    this.event, this.height, this.placeId});
  final int chapter;
  final String art;
  final Json? event;
  final double? height;
  final String? placeId;

  @override
  Widget build(BuildContext context) {
    final creature = event?['creature'];
    final hasSpirit = creature is String && creature.isNotEmpty;
    final family = hasSpirit ? null : familyFrames[event?['id']];
    final path = sceneReferencePath(chapter, art, placeId: placeId);
    final generic = const {'road', 'town', 'village', 'night', 'forest'}.contains(art);
    Widget region() => ChapterArtwork(chapter: chapter, route: true, shade: false);
    return SizedBox(width: double.infinity, height: height,
      child: Stack(fit: StackFit.expand, children: [
        if (family != null)
          FamilyScene(family)
        else if (hasSpirit || (!generic && path == null))
          ColoredBox(
            color: Palette.ink,
            child: FallbackArt(
              candidates: event == null
                ? ['assets/art/scenes/$art.svg']
                : eventArtCandidates(event!),
              fit: BoxFit.contain,
              fallback: region(),
            ),
          )
        else if (path != null)
          Image.asset(path, fit: BoxFit.cover, alignment: Alignment.center,
            errorBuilder: (_, __, ___) => region())
        else
          region(),
        if (family == null && !hasSpirit && art == 'night')
          const ColoredBox(color: Color(0xB0061729)),
        const IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
            colors: [Color(0x48071C20), Color(0x00071C20), Color(0x20071C20), Palette.ink],
            stops: [0, .22, .72, 1]),
        ))),
      ]),
    );
  }
}
