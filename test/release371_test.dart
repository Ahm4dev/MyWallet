import 'package:material_ui/material_ui.dart' show Color;
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/excel_wallet.dart';
import 'package:mywallet_flutter/reference_palette.dart';

void main() {
  test('the main theme, the six earlier ones, wood brown and black', () {
    expect(referenceThemes, hasLength(9));
    expect(referenceThemes.first[0], '');
    for (final t in referenceThemes.skip(1)) {
      for (final dark in [false, true]) {
        final p = ReferencePalette(t[0], dark);
        // A real palette of its own, not the teal fallback.
        expect(p.primary, isNot(ReferencePalette('teal', dark).primary),
            reason: t[0]);
      }
    }
    expect({for (final t in referenceThemes) t[1]}, hasLength(9));
  });

  test('the main teal theme is unchanged', () {
    const light = ReferencePalette('teal', false), dark = ReferencePalette('teal', true);
    expect(light.primary, const Color(0xff0f766e));
    expect(light.background, const Color(0xfff1f5f9));
    expect(dark.primary, const Color(0xff2dd4bf));
    // 3.0.74: the dark green card is darker at night.
    expect(dark.heroStart, const Color(0xff0d625b));
  });

  test('an unknown theme falls back to the main one', () {
    for (final old in ['unknown', 'teal', '', null, 7]) {
      expect(referenceThemeId(old), '');
    }
    expect(referenceThemeId('orange'), 'orange');
  });

  test('the theme survives an Excel export and import', () {
    for (final t in referenceThemes) {
      final w = Wallet();
      w.s['setup'] = 1;
      w.s['pal'] = t[0];
      expect(WalletExcel.decode(WalletExcel.encode(w)).s['pal'], t[0], reason: t[0]);
    }
  });
}
