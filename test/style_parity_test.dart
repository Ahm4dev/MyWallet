import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/reference_palette.dart';
import 'package:mywallet_flutter/reference_ui.dart';
import 'reference_ui_test.dart' show ReferenceMemoryStorage;

void main() {
  final reference =
      jsonDecode(File('test/reference_style_tokens.json').readAsStringSync())
          as Map;
  for (final entry in reference.entries) {
    test('Resolved reference CSS colors: ${entry.key}', () {
      final parts = (entry.key as String).split('-');
      final palette = ReferencePalette(parts[0], parts[1] == 'dark');
      for (final value in (entry.value as Map).entries) {
        if ('${value.value}'.isEmpty) continue;
        expect(palette.color('${value.key}').toARGB32(),
            int.parse('ff${value.value.toString().substring(1)}', radix: 16),
            reason: '${entry.key}: ${value.key}');
      }
    });
  }
  test('Default dark hero is a darker teal than the light one (3.0.74)', () {
    const palette = ReferencePalette('teal', true);
    expect(palette.heroStart, const Color(0xff0d625b));
    expect(palette.heroEnd, const Color(0xff0a4541));
  });
  test('Riyal amounts are isolated with the symbol on the physical left', () {
    expect(normalizeRiyalText('1,250.75 ⃁'), '\u2066⃁ 1,250.75\u2069');
    expect(normalizeRiyalText('+\u2066⃁ 123\u2069'), '\u2066⃁ +123\u2069');
    expect(normalizeRiyalText('(1,250) ⃁'), '\u2066⃁ (1,250)\u2069');
    expect(normalizeRiyalText('١٬٢٥٠٫٧٥ ⃁'), '\u2066⃁ ١٬٢٥٠٫٧٥\u2069');
    expect(normalizeRiyalText('— ⃁'), '\u2066⃁ —\u2069');
    expect(normalizeRiyalText('•••• ⃁'), '\u2066⃁ ••••\u2069');
    expect(normalizeRiyalText('⃁'), '⃁');
    expect(normalizeRiyalText('\u2066⃁ 123\u2069'), '\u2066⃁ 123\u2069');
    expect(normalizeRiyalText(r'123 $'), '123 \$');
  });
  testWidgets(
      'Saudi symbol inherits size/color and is left of Western and Arabic digits in both directions',
      (tester) async {
    final font = FontLoader('Cairo')
      ..addFont(rootBundle.load('assets/Cairo-400.ttf'));
    await tester.runAsync(() => font.load());
    for (final dir in [TextDirection.rtl, TextDirection.ltr]) {
      for (final number in ['1,250.75', '(1,250)', '١٬٢٥٠٫٧٥']) {
        final text = normalizeRiyalText('$number ⃁');
        final painter = TextPainter(
            text: TextSpan(
                text: text,
                style: const TextStyle(fontFamily: 'Cairo', fontSize: 28)),
            textDirection: dir)
          ..layout();
        final sign = painter
            .getBoxesForSelection(
                const TextSelection(baseOffset: 1, extentOffset: 2))
            .single;
        final amount = painter.getBoxesForSelection(
            TextSelection(baseOffset: 3, extentOffset: text.length - 1));
        expect(
            sign.right,
            lessThanOrEqualTo(
                amount.map((x) => x.left).reduce((a, b) => a < b ? a : b)));
        painter.dispose();
      }
    }
    await tester.pumpWidget(const MaterialApp(
        home: DefaultTextStyle(
            style: TextStyle(
                fontFamily: 'Cairo', fontSize: 28, color: Colors.white),
            child: ReferenceMoneyText('123 ⃁'))));
    final rich = tester.widget<RichText>(find.byType(RichText));
    expect(rich.text.style!.fontSize, 28);
    expect(rich.text.style!.color, Colors.white);
    expect(find.byType(WidgetSpan), findsNothing);
  });
  testWidgets(
      'All six destinations render for every reference theme and both languages with SAR',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final input = jsonDecode(
        File('test/original_fixture.json').readAsStringSync())['input'];
    walletClock = () => DateTime(2026, 12, 9, 12);
    for (final theme in reference.keys) {
      for (final language in ['ar', 'en']) {
        final parts = '$theme'.split('-');
        final wallet = Wallet.decode(
            Map<String, dynamic>.from(jsonDecode(jsonEncode(input))));
        wallet.s.addAll({
          'setup': 1,
          'pal': parts[0],
          'theme': parts[1],
          'lang': language,
          'base': 'SAR',
          'live': 0
        });
        await tester.pumpWidget(WalletApp(
            key: ValueKey('$theme-$language'),
            storageOverride: ReferenceMemoryStorage(wallet),
            testMode: true));
        await tester.pumpAndSettle();
        for (var i = 0; i < 6; i++) {
          tester
              .widget<ReferenceNavigation>(find.byType(ReferenceNavigation))
              .onChanged(i);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull,
              reason: '$theme/$language/page$i');
        }
      }
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
}
