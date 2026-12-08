// Открытка с маршрута (25.11): витражная сцена места, название, фраза Сергея, дата и километр.
// Её можно отправить картинкой — через shareCardDialog, как карточку главы.

import 'package:flutter/material.dart';

import '../../data/content_repository.dart';
import '../../engine/world.dart';
import '../../l10n/app_localizations.dart';
import '../theme/tokens.dart';
import 'common.dart';
import 'finale_widgets.dart';

const _illustratedCities = {'tver', 'torzhok', 'novgorod', 'petrozavodsk', 'murmansk'};

/// Оттенок главы поверх сцены, чтобы открытки разных глав отличались.
Color _chapterTint(int ch) => switch (ch) {
      1 => const Color(0x332B3E9E),
      2 => const Color(0x33C9A227),
      3 => const Color(0x33E9DFC8),
      4 => const Color(0x331F9E6B),
      5 => const Color(0x335BB5E8),
      _ => const Color(0x333FD6CC),
    };

/// Одна лицевая сторона для коллекции, просмотра и экспорта.
class PostcardFace extends StatelessWidget {
  const PostcardFace({super.key, required this.placeId, required this.title, this.chapter = 0});

  final String placeId;
  final String? title;
  final int chapter;

  @override
  Widget build(BuildContext context) => AspectRatio(
        aspectRatio: 3 / 2,
        child: LayoutBuilder(builder: (context, constraints) {
          final width = constraints.maxWidth;
          final city = title;
          final hasCityArt = _illustratedCities.contains(placeId);
          return DecoratedBox(
            decoration: const BoxDecoration(color: Color(0xFFE6CEA2)),
            child: Padding(
              padding: EdgeInsets.all(width * 0.024),
              child: city == null
                  ? const ColoredBox(
                      color: Palette.inkHigh,
                      child: Center(child: Text('?', style: TextStyle(fontSize: 28, color: Palette.parchmentDim))),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              if (hasCityArt)
                                Image.asset('assets/art/postcards/$placeId.webp', fit: BoxFit.cover)
                              else ...[
                                Art(placeId == 'teriberka' ? 'assets/art/scenes/lake.svg' : 'assets/art/scenes/town.svg'),
                                ColoredBox(color: _chapterTint(chapter)),
                              ],
                            ],
                          ),
                        ),
                        _PostcardCaption(city: city, width: width),
                      ],
                    ),
            ),
          );
        }),
      );
}

const _postcardInk = Color(0xFFFFE6B9);

class _PostcardCaption extends StatelessWidget {
  const _PostcardCaption({required this.city, required this.width});

  final String city;
  final double width;

  @override
  Widget build(BuildContext context) => Container(
        height: width * 0.16,
        alignment: Alignment.centerLeft,
        padding: EdgeInsets.symmetric(horizontal: width * 0.045, vertical: width * 0.012),
        color: const Color(0xFF163235),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: CustomPaint(
            foregroundPainter: const _PostcardFlourish(),
            child: Padding(
              padding: EdgeInsets.only(bottom: width * 0.017),
              child: Text(
                city,
                maxLines: 1,
                style: TextStyle(fontFamily: 'Lobster', fontSize: width * 0.106, height: 1.1, color: _postcardInk),
              ),
            ),
          ),
        ),
      );
}

class _PostcardFlourish extends CustomPainter {
  const _PostcardFlourish();

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width * 0.24, size.height * 0.95)
      ..quadraticBezierTo(size.width * 0.6, size.height * 0.86, size.width * 0.98, size.height * 0.88)
      ..quadraticBezierTo(size.width * 0.6, size.height * 0.91, size.width * 0.24, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = _postcardInk);
  }

  @override
  bool shouldRepaint(_PostcardFlourish oldDelegate) => false;
}

class PostcardCard extends StatelessWidget {
  const PostcardCard({super.key, required this.content, required this.placeId, this.day});

  final GameContent content;
  final String placeId;
  final String? day;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final w = content.world;
    final place = w.placeById[placeId] ?? const <String, dynamic>{};
    final ch = toI(place['chapter'] ?? 0);
    final km = (w.posOf[placeId] ?? 0) / 1000.0;
    return ShareCardFrame(
      right: day == null ? l.postcardKicker : fmtDay(l, day),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: Gap.s),
          PostcardFace(placeId: placeId, title: content.placeName(placeId), chapter: ch),
          const SizedBox(height: Gap.s),
          StoryText(
            '_${content.postcards[placeId] ?? ''}_',
            style: const TextStyle(fontSize: 15, height: 1.4),
          ),
          const SizedBox(height: 6),
          Text(
            km < 1 ? l.postcardStart : l.postcardKm(fmtKm(km)),
            style: const TextStyle(color: Palette.parchmentDim, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
