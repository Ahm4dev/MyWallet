import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/gold_screen.dart';
import 'package:mywallet_flutter/reference_ui.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/main.dart';
import 'reference_ui_test.dart' show ReferenceMemoryStorage;

void main() {
  testWidgets(
      'Priority visual screens: accounts, statement, reports and gold render without overflow',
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
    final storage = ReferenceMemoryStorage(wallet);
    await tester.pumpWidget(RepaintBoundary(
        key: const Key('frame'),
        child: WalletApp(storageOverride: storage, testMode: true)));
    await tester.pumpAndSettle();
    final dynamic home = tester.state(find.byType(WalletHome));
    Future<void> capture(String name) async {
      expect(tester.takeException(), isNull, reason: name);
      await tester.runAsync(() async {
        final boundary = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(const Key('frame')));
        final image = await boundary.toImage(pixelRatio: 1),
            data = await image.toByteData(format: ui.ImageByteFormat.png);
        File('../inspection/subpages/native-$name.png')
            .writeAsBytesSync(data!.buffer.asUint8List());
        image.dispose();
      });
    }

    for (final route in [
      'accounts',
      'statement',
      'report-summary',
      'report-cash',
      'report-position'
    ]) {
      home.refreshView(() {
        home.tab = route.startsWith('report') ? 4 : 2;
        home.detail = route == 'statement' ? 'a' : null;
        home.reportTab = {
              'report-summary': 0,
              'report-cash': 1,
              'report-position': 2
            }[route] ??
            0;
      });
      await tester.pumpAndSettle();
      await capture(route);
    }
    final bars =
        (jsonDecode(File('test/gold_visual_fixture.json').readAsStringSync())
                as List)
            .map((b) => Map<String, dynamic>.from(b))
            .toList();
    final Wallet live = home.w;
    live.s['gold'] = {
      'c': 'USD',
      'p': n(bars.last['close']) / 31.1034768,
      'source': 'manual',
      'quality': 'manual'
    };
    Navigator.of(tester.element(find.byType(Scaffold).last)).push(
        MaterialPageRoute(
            builder: (c) => GoldScreen(
                wallet: live,
                initialBars: bars,
                mutate: (fn) async {
                  fn();
                },
                navigation: ReferenceNavigation(
                    index: 0, onChanged: (_) {}, onAdd: () {}))));
    await tester.pumpAndSettle();
    await capture('gold');
    for (var i = 1; i <= 3; i++) {
      await tester.drag(find.byType(ListView).last, const Offset(0, -600));
      await tester.pumpAndSettle();
      await capture('gold-$i');
    }
    tester.state<ScrollableState>(find.descendant(of:find.byType(GoldScreen),matching:find.byType(Scrollable)).first).position.jumpTo(0);
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('عيار 24').first);
    await tester.tap(find.text('عيار 24').first);
    await tester.pumpAndSettle();
    await capture('gold-karat');
    await tester.tap(find.text('السجل').first);
    await tester.pumpAndSettle();
    await capture('gold-history');
    Navigator.of(tester.element(find.byType(Scaffold).last)).pop();
    await tester.pumpAndSettle();
    expect(storage.saved['tx'].length, wallet.transactions.length);
    expect(storage.saved['accs'].length, wallet.accounts.length);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
}
