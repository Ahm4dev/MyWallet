import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/reference_ui.dart';
import 'package:mywallet_flutter/original_metadata.dart';

void main() {
  test('Savings icons exclude pigs while preserving valid account emoji', () {
    expect(walletIconText('🐷'), '💰');
    expect(walletIconText('🐖'), '💰');
    for (final icon in ['💵', '🏦', '💰', '💳', '🥇', '🇸🇦']) {
      expect(walletIconText(icon), icon);
      expect(utf8.decode(utf8.encode(walletIconText(icon))), icon);
    }
  });
  test('Bundled picker offers no pig, pork, alcohol or smoking icons', () {
    final blocked = [
      '🐷',
      '🐖',
      '🐽',
      '🐗',
      '🥓',
      '🍷',
      '🍺',
      '🍻',
      '🥂',
      '🍾',
      '🥃',
      '🍸',
      '🍹',
      '🍶',
      '🚬'
    ];
    for (final value in OriginalData.values['emoji']) {
      expect(blocked.any((icon) => '$value'.contains(icon)), isFalse);
    }
  });
}
