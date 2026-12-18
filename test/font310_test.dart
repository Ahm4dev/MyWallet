import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Original Cairo Arabic shaping widths match all four weights',
      (t) async {
    final loader = FontLoader('Cairo');
    for (final w in [400, 600, 700, 800])
      loader.addFont(rootBundle.load('assets/Cairo-$w.ttf'));
    await t.runAsync(() => loader.load());
    for (final w in [
      FontWeight.w400,
      FontWeight.w600,
      FontWeight.w700,
      FontWeight.w800
    ]) {
      final p = TextPainter(
          text: TextSpan(
              text: 'أغلب المؤشرات تشير إلى قوة في حركة السعر خلال الفترة.',
              style: TextStyle(
                  fontFamily: 'Cairo', fontSize: 13.6, fontWeight: w)),
          textDirection: TextDirection.rtl)
        ..layout();
      expect(
          p.width,
          closeTo(
              {
                400: 311.271875,
                600: 318.4609375,
                700: 337.58125,
                800: 346.6296875
              }[w.value]!,
              .5),
          reason: 'Original Arabic WOFF2 shaping metrics at ${w.value}');
    }
  });
}
