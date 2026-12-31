import 'package:flutter/material.dart';

/// Narrative identifiers, independent of translations and choice order.
/// Four 2:1 panels per sheet, ordered from the top left, row by row.
const familyFrames = <String, (String, int)>{
  'ch1_sasha_sofa': ('chester', 0),
  'ch1_chester_photo': ('chester', 1),
  'ch1_ilya_bedtime': ('chester', 2),
  'rnd_city_phone_ilya': ('chester', 2),
  'rnd_city_photo_sasha': ('chester', 3),
  'ch5_call_sasha_words': ('chester', 3),
  'ch2_sasha_blisters': ('calls', 0),
  'ch4_sasha_anniversary': ('calls', 0),
  'ch5_sasha_sea': ('calls', 0),
  'ch6_sasha_tent': ('calls', 0),
  'rnd_sub_ch1_message_sasha': ('calls', 0),
  'ch2_sasha_porridge': ('calls', 1),
  'ch4_sasha_quarrel': ('calls', 1),
  'ch5_sasha_hard_week': ('calls', 1),
  'ch3_sasha_white_night': ('calls', 1),
  'ch1_sasha_told_mama': ('calls', 2),
  'ch1_sasha_work': ('calls', 2),
  'ch2_sasha_clinic': ('calls', 2),
  'ch3_sasha_diploma': ('calls', 2),
  'ch3_sasha_bridge': ('calls', 2),
  'ch4_sasha_silence': ('calls', 3),
  'ch5_sasha_north': ('calls', 3),
  'rnd_ch1_no_signal': ('calls', 3),
  'rnd_wild_ch2_hill_call': ('calls', 3),
  'rnd_wild_north_hill_call': ('calls', 3),
  'ch2_ilya_reads': ('ilya', 0),
  'ch5_call_ilya_sleep': ('ilya', 1),
  'ch3_call_bright_night': ('ilya', 2),
  'ch6_family_last_call': ('ilya', 2),
  'rnd_city_north_ilya_drawing': ('ilya', 3),
  'ch2_sasha_bike': ('outside', 0),
  'ch4_call_ilya_boots': ('outside', 1),
  'rnd_sub_north_photo_home': ('outside', 1),
  'ch4_call_strawberries': ('outside', 2),
  'ch3_call_ilya_word': ('outside', 3),
};

class FamilyScene extends StatelessWidget {
  const FamilyScene(this.frame, {super.key});
  final (String, int) frame;

  @override
  Widget build(BuildContext context) {
    final (sheet, index) = frame;
    const corners = [
      Alignment.topLeft, Alignment.topRight,
      Alignment.bottomLeft, Alignment.bottomRight,
    ];
    // Inset the inner seams by a few pixels to avoid bilinear bleed.
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: 880, height: 438,
          child: ClipRect(
            child: OverflowBox(
              alignment: corners[index],
              minWidth: 1774, maxWidth: 1774, minHeight: 887, maxHeight: 887,
              child: Image.asset('assets/art/scenes/family_$sheet.webp',
                  fit: BoxFit.fill, excludeFromSemantics: true),
            ),
          ),
        ),
      ),
    );
  }
}
