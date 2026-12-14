import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/gold_screen.dart';
import 'reference_ui_test.dart' show ReferenceMemoryStorage;

void main() {
  testWidgets(
      'Gold analysis and history fit real Android viewports in both languages and brightness modes',
      (t) async {
    walletClock = () => DateTime(2026, 12, 10, 12);
    final bars = rows(
        jsonDecode(File('test/gold_visual_fixture.json').readAsStringSync()));
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    for (final width in [320.0, 393.0, 430.0])
      for (final english in [false, true])
        for (final dark in [false, true]) {
          final w = Wallet.decode(Map<String, dynamic>.from(jsonDecode(
              File('test/audit308_fixture.json').readAsStringSync())));
          w.s['lang'] = english ? 'en' : 'ar';
          w.s['theme'] = dark ? 'dark' : 'light';
          w.s['gold'] = {
            'p': n(bars.last['close']) / 31.1034768,
            'c': 'USD',
            'source': 'manual'
          };
          t.view.physicalSize = Size(width, 760);
          await t.binding.setSurfaceSize(Size(width, 760));
          await t.pumpWidget(WalletApp(
              key: UniqueKey(),
              storageOverride: ReferenceMemoryStorage(w),
              testMode: true));
          await t.pumpAndSettle();
          Navigator.of(t.element(find.byType(Scaffold).first)).push(
              MaterialPageRoute(
                  builder: (_) => GoldScreen(
                      wallet: w, initialBars: bars, mutate: (f) async => f())));
          await t.pumpAndSettle();
          final scroller = find.byType(ListView).last;
          for (var i = 0; i < 5; i++) {
            await t.drag(scroller, const Offset(0, -470));
            await t.pumpAndSettle();
            expect(t.takeException(), isNull,
                reason: '$width/$english/$dark/analysis/$i');
          }
          final state = t.state<ScrollableState>(find
              .descendant(
                  of: find.byType(GoldScreen),
                  matching: find.byType(Scrollable))
              .first);
          state.position.jumpTo(0);
          await t.pumpAndSettle();
          await t.tap(find.text(english ? 'History' : 'السجل').first);
          await t.pumpAndSettle();
          for (var i = 0; i < 3; i++) {
            await t.drag(scroller, const Offset(0, -470));
            await t.pumpAndSettle();
            expect(t.takeException(), isNull,
                reason: '$width/$english/$dark/history/$i');
          }
        }
    await t.pumpWidget(const SizedBox());
  });
}
