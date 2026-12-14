import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/reference_ui.dart';
import 'reference_ui_test.dart' show ReferenceMemoryStorage;
import 'audit312_test.dart' show clean;

void main() {
  setUp(() => walletClock = () => DateTime(2026, 12, 11, 12));
  test(
      'Android launcher label is MyWallet with the same update package and activity',
      () {
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('android:label="MyWallet"'));
    expect(manifest, contains('com.auditcafe.mywallet.MainActivity'));
  });
  testWidgets(
      'Launcher brand stays MyWallet while the Arabic home heading is localized',
      (t) async {
    final w = clean();
    await t.pumpWidget(
        WalletApp(storageOverride: ReferenceMemoryStorage(w), testMode: true));
    await t.pumpAndSettle();
    expect(t.widget<MaterialApp>(find.byType(MaterialApp)).title, 'MyWallet');
    expect(find.text('MyWallet'), findsNothing);
    expect(find.text('محفظتي'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
  });
  testWidgets(
      'Settings contains only seven preferences; every subsection works and More links remain available across languages and themes',
      (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(393, 852);
    await t.binding.setSurfaceSize(const Size(393, 852));
    for (final weight in [400, 600, 700, 800]) {
      final loader = FontLoader('Cairo')
        ..addFont(rootBundle.load('assets/Cairo-$weight.ttf'));
      await t.runAsync(loader.load);
    }
    for (final e in {
      'MaterialIcons':
          '../toolchain/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      'Noto Color Emoji': '/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf'
    }.entries) {
      final loader = FontLoader(e.key)
        ..addFont(Future.value(
            ByteData.sublistView(File(e.value).readAsBytesSync())));
      await t.runAsync(loader.load);
    }
    for (final english in [false, true])
      for (final dark in [false, true]) {
        final w = clean();
        w.s['lang'] = english ? 'en' : 'ar';
        w.s['theme'] = dark ? 'dark' : 'light';
        await t.pumpWidget(RepaintBoundary(
            key: const Key('settings-frame'),
            child: WalletApp(
                storageOverride: ReferenceMemoryStorage(w), testMode: true)));
        await t.pumpAndSettle();
        final dynamic home = t.state(find.byType(WalletHome));
        final before = jsonEncode(home.w.s);
        final settings = english ? 'Settings' : 'الإعدادات';
        final domains = english
            ? [
                'Prepaid and accrued',
                'Debts and rights',
                'Balance adjustments',
                'Recurring transactions',
                'Tasks and notes'
              ]
            : [
                'المقدم والمستحق',
                'الديون والحقوق',
                'تسويات الأرصدة',
                'الحركات المتكررة',
                'المهام والملاحظات'
              ];
        final preferences = english
            ? [
                'Language and appearance',
                'Customize home',
                'Currencies and prices',
                'Voice input',
                'Security and privacy',
                'Categories',
                'Backups'
              ]
            : [
                'اللغة والمظهر',
                'تخصيص الصفحة الرئيسية',
                'العملات والأسعار',
                'الإدخال الصوتي',
                'الأمان والخصوصية',
                'التصنيفات',
                'النسخ الاحتياطي'
              ];
        t
            .widget<ReferenceNavigation>(find.byType(ReferenceNavigation))
            .onChanged(5);
        await t.pumpAndSettle();
        for (final title in domains) expect(find.text(title), findsOneWidget);
        await t.ensureVisible(find.text(settings));
        await t.tap(find.text(settings));
        await t.pumpAndSettle();
        for (final title in domains) expect(find.text(title), findsNothing);
        for (final title in preferences)
          expect(find.text(title), findsOneWidget);
        expect(find.text('MyWallet'), findsOneWidget);
        expect(t.takeException(), isNull);
        if (!english)
          await t.runAsync(() async {
            final boundary = t.renderObject<RenderRepaintBoundary>(
                    find.byKey(const Key('settings-frame'))),
                img = await boundary.toImage(pixelRatio: 1),
                data = await img.toByteData(format: ui.ImageByteFormat.png);
            File('../inspection/audit313/settings-${dark ? 'dark' : 'light'}.png')
                .writeAsBytesSync(data!.buffer.asUint8List());
            img.dispose();
          });
        for (final title in preferences) {
          await t.ensureVisible(find.text(title));
          await t.tap(find.text(title));
          await t.pumpAndSettle();
          expect(t.takeException(), isNull, reason: title);
          expect(find.text(title), findsWidgets);
          Navigator.of(t.element(find.byType(DynamicPage).last)).pop();
          await t.pumpAndSettle();
        }
        expect(jsonEncode(home.w.s), before);
        Navigator.of(t.element(find.byType(DynamicPage))).pop();
        await t.pumpAndSettle();
        for (final title in domains) expect(find.text(title), findsOneWidget);
        await t.pumpWidget(const SizedBox());
        await t.pumpAndSettle();
      }
  });
}
