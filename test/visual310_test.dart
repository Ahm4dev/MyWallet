import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/gold_screen.dart';
import 'package:mywallet_flutter/reference_ui.dart';
import 'reference_ui_test.dart' show ReferenceMemoryStorage;

void main() {
  testWidgets(
      'Android-sized visual review of movement typography, report colors, gold and editing',
      (t) async {
    Directory('../inspection/audit310').createSync(recursive: true);
    final fonts = FontLoader('Cairo');
    for (final weight in [400, 600, 700, 800])
      fonts.addFont(rootBundle.load('assets/Cairo-$weight.ttf'));
    await t.runAsync(() => fonts.load());
    final emoji = FontLoader('Noto Color Emoji')
      ..addFont(Future.value(ByteData.sublistView(
          File('/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf')
              .readAsBytesSync())));
    await t.runAsync(() => emoji.load());
    final material = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.sublistView(File(
              '../toolchain/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf')
          .readAsBytesSync())));
    await t.runAsync(() => material.load());
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(393, 852);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    walletClock = () => DateTime(2026, 12, 10, 12);
    final w = Wallet.decode(Map<String, dynamic>.from(
            jsonDecode(File('test/audit308_fixture.json').readAsStringSync()))),
        bars = rows(jsonDecode(
            File('test/gold_visual_fixture.json').readAsStringSync()));
    w.s['rates'] = {...?w.s['rates'], 'SAR': 3.75};
    w.s['on'] = ['USD', 'EGP', 'SAR'];
    w.s['gold'] = {
      'p': n(bars.last['close']) / 31.1034768,
      'c': 'USD',
      'source': 'manual',
      'quality': 'manual'
    };
    await t.binding.setSurfaceSize(const Size(393, 852));
    await t.pumpWidget(RepaintBoundary(
        key: const Key('frame310'),
        child: WalletApp(
            storageOverride: ReferenceMemoryStorage(w), testMode: true)));
    await t.pumpAndSettle();
    final dynamic h = t.state(find.byType(WalletHome));
    Future<void> capture(String name) async {
      expect(t.takeException(), isNull, reason: name);
      await t.runAsync(() async {
        final boundary = t.renderObject<RenderRepaintBoundary>(
                find.byKey(const Key('frame310'))),
            im = await boundary.toImage(pixelRatio: 1),
            data = await im.toByteData(format: ui.ImageByteFormat.png);
        File('../inspection/audit310/native-$name.png')
            .writeAsBytesSync(data!.buffer.asUint8List());
        im.dispose();
      });
    }

    for (final route in ['tx', 'gold', 'rep-summary']) {
      h.refreshView(() {
        h.tab = route == 'tx'
            ? 1
            : route == 'gold'
                ? 2
                : 4;
        h.accTab = route == 'gold' ? 2 : 0;
        h.reportTab = 0;
        h.detail = null;
      });
      await t.pumpAndSettle();
      await capture(route);
      if (route == 'rep-summary') {
        for (var i = 1; i <= 5; i++) {
          await t.drag(find.byType(ListView).first, const Offset(0, -550));
          await t.pumpAndSettle();
          await capture('rep-$i');
        }
      }
    }
    Navigator.of(t.element(find.byType(Scaffold).first)).push(MaterialPageRoute(
        builder: (_) => GoldScreen(
            wallet: h.w, initialBars: bars, mutate: (f) async => f())));
    await t.pumpAndSettle();
    await t.tap(find.text('عيار 24').first);
    await t.pumpAndSettle();
    await capture('gi');
    for (var i = 1; i <= 4; i++) {
      await t.drag(find.byType(ListView).last, const Offset(0, -600));
      await t.pumpAndSettle();
      await capture('gi-$i');
    }
    final scroll = t.state<ScrollableState>(find
        .descendant(
            of: find.byType(GoldScreen), matching: find.byType(Scrollable))
        .first);
    scroll.position.jumpTo(0);
    await t.pumpAndSettle();
    await t.tap(find.text('السجل').first);
    await t.pumpAndSettle();
    await capture('gi-history');
    for (final width in [320.0, 430.0]) {
      t.view.physicalSize = Size(width, 852);
      await t.binding.setSurfaceSize(Size(width, 852));
      await t.pumpAndSettle();
      for (var i = 0; i < 3; i++) {
        await t.drag(find.byType(ListView).last, const Offset(0, -450));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: 'Gold history $width/$i');
      }
    }
    await t.pumpWidget(const SizedBox());
  });
}
