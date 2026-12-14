import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/main.dart';
import 'reference_ui_test.dart' show ReferenceMemoryStorage;

void main() {
  testWidgets('Secondary page language and dark-mode layout matrix',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    tester.view.devicePixelRatio = 1;
    addTearDown(() => tester.view.resetDevicePixelRatio());
    walletClock = () => DateTime(2026, 12, 10, 12);
    final wallet = Wallet.decode(Map<String, dynamic>.from(jsonDecode(
        File('test/subpage_reference_fixture.json').readAsStringSync())));
    for (final weight in [400, 600, 700, 800]) {
      final loader = FontLoader('Cairo')
        ..addFont(rootBundle.load('assets/Cairo-$weight.ttf'));
      await tester.runAsync(() => loader.load());
    }
    for (final entry in {
      'Noto Color Emoji': '/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf',
      'MaterialIcons':
          '../toolchain/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'
    }.entries) {
      final loader = FontLoader(entry.key)
        ..addFont(Future.value(
            ByteData.sublistView(File(entry.value).readAsBytesSync())));
      await tester.runAsync(() => loader.load());
    }
    for (final language in ['ar', 'en']) {
      for (final theme in ['light', 'dark']) {
        wallet.s['lang'] = language;
        wallet.s['theme'] = theme;
        final storage = ReferenceMemoryStorage(wallet);
        await tester.pumpWidget(RepaintBoundary(
            key: const Key('frame'),
            child: WalletApp(
                key: ValueKey('$language-$theme'),
                storageOverride: storage,
                testMode: true)));
        await tester.pumpAndSettle();
        final dynamic home = tester.state(find.byType(WalletHome));
        final routes = {
          'root': 'الإعدادات',
          'gen': 'اللغة والمظهر',
          'home': 'تخصيص الصفحة الرئيسية',
          'cur': 'العملات والأسعار',
          'voice': 'الإدخال الصوتي',
          'sec': 'الأمان والخصوصية',
          'data': 'النسخ الاحتياطي',
          'cat': 'التصنيفات',
          'debt': 'الديون والحقوق',
          'pe': 'المصروف المقدم والمستحق',
          'rcn': 'تسويات الأرصدة',
          'rec': 'الحركات المتكررة',
          'notes': 'المهام والملاحظات'
        };
        for (final route in routes.entries) {
          home.openDynamic(route.value,
              () => List<Widget>.from(home.secondaryPage(route.key)));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: route.key);
          Navigator.of(tester.element(find.byType(Scaffold).last)).pop();
          await tester.pumpAndSettle();
        }
        expect(storage.saved['tx'].length, wallet.transactions.length);
        expect(storage.saved['accs'].length, wallet.accounts.length);
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
      }
    }
  });
}
