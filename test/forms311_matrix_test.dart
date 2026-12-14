import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/entry_sheet.dart';
import 'package:mywallet_flutter/reference_ui.dart';
import 'package:mywallet_flutter/account_appearance.dart';
import 'reference_ui_test.dart' show ReferenceMemoryStorage;

void main() {
  testWidgets(
      'Entry forms fit 320/393/430 Android viewports in Arabic/English and light/dark with text IME or docked numbers',
      (t) async {
    walletClock = () => DateTime(2026, 12, 11, 12);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetViewInsets);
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
    Future<void> capture(String name) async {
      await t.runAsync(() async {
        final boundary = t.renderObject<RenderRepaintBoundary>(
                find.byKey(const Key('frame311'))),
            img = await boundary.toImage(pixelRatio: 1);
        final data = await img.toByteData(format: ui.ImageByteFormat.png);
        File('../inspection/audit311/$name.png')
            .writeAsBytesSync(data!.buffer.asUint8List());
        img.dispose();
      });
    }

    for (final width in [320.0, 393.0, 430.0])
      for (final english in [false, true])
        for (final dark in [false, true]) {
          t.view.physicalSize = Size(width, 760);
          await t.binding.setSurfaceSize(Size(width, 760));
          final w = Wallet.decode(Map<String, dynamic>.from(jsonDecode(
              File('test/audit308_fixture.json').readAsStringSync())));
          w.s['lang'] = english ? 'en' : 'ar';
          w.s['theme'] = dark ? 'dark' : 'light';
          w.s['live'] = 0;
          await t.pumpWidget(RepaintBoundary(
              key: const Key('frame311'),
              child: WalletApp(
                  storageOverride: ReferenceMemoryStorage(w), testMode: true)));
          await t.pumpAndSettle();
          final dynamic home = t.state(find.byType(WalletHome));
          final actions = <String, void Function()>{
            'account': () => home.accountForm(w.accounts.first),
            'debt': () => home.debtForm(),
            'recurring': () => home.recurringForm(),
            'reconcile': () => home.reconcileForm(w.accounts.first),
            'prepaid': () => home.prepaidFunding(
                w.accounts.firstWhere((a) => a['type'] == 'pre')),
            'gold-price': () => home.manualGoldPrice(),
            'transaction': () => home.transactionForm(),
            'budget': () => home.openReferenceEntry(
                EntryKind.budget, (Data value) async => null),
            'allocation': () => home.openReferenceEntry(
                EntryKind.allocation, (Data value) async => null,
                initial: w.list('goals').first),
            'gold': () => home.openReferenceEntry(
                EntryKind.gold, (Data value) async => null),
            'sale': () => home.openReferenceEntry(
                EntryKind.sale, (Data value) async => null,
                lot: w.accounts.firstWhere((a) => a['type'] == 'gold')['lots']
                    [0]),
            'goal': () => home.openReferenceEntry(
                EntryKind.goal, (Data value) async => null),
          };
          for (final entry in actions.entries) {
            entry.value();
            await t.pumpAndSettle();
            expect(t.takeException(), isNull,
                reason: '$width/$english/$dark/${entry.key}');
            if (t.testTextInput.isVisible) {
              t.view.viewInsets = const FakeViewPadding(bottom: 300);
              await t.pumpAndSettle();
              expect(t.takeException(), isNull,
                  reason: 'IME $width/$english/$dark/${entry.key}');
              final saves = find.text(english ? 'Save' : 'حفظ');
              expect(saves, findsOneWidget, reason: '${entry.key}/$width');
              expect(t.getRect(saves).bottom, lessThanOrEqualTo(460));
              t.view.resetViewInsets();
              await t.pumpAndSettle();
            }
            if (width == 393 && !english && entry.key == 'reconcile')
              await capture('reconciliation-${dark ? 'dark' : 'light'}');
            Navigator.of(t.element(find.byType(Scaffold).last)).pop();
            await t.pumpAndSettle();
          }
          showModalBottomSheet(
              context: t.element(find.byType(Scaffold).first),
              isScrollControlled: true,
              useSafeArea: true,
              showDragHandle: true,
              builder: (_) => AccountAppearanceEditor(
                  account: w.accounts.first, english: english));
          await t.pumpAndSettle();
          t.view.viewInsets = const FakeViewPadding(bottom: 300);
          await t.pumpAndSettle();
          expect(t.takeException(), isNull,
              reason: 'appearance $width/$english/$dark');
          t.view.resetViewInsets();
          Navigator.of(t.element(find.byType(AccountAppearanceEditor))).pop();
          await t.pumpAndSettle();
          if (width == 393 && !english) {
            t
                .state<WalletAppState>(find.byType(WalletApp))
                .notices
                .show('تم الحفظ', label: 'تراجع', onAction: () {});
            await t.pumpAndSettle();
            await capture('notice-${dark ? 'dark' : 'light'}');
          }
          await t.pumpWidget(const SizedBox());
          await t.pumpAndSettle();
        }
  });
}
