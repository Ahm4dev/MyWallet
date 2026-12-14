import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/reference_ui.dart';
import 'package:mywallet_flutter/services.dart';

class ReferenceMemoryStorage extends Storage {
  Data saved;
  ReferenceMemoryStorage(Wallet wallet)
      : saved = wallet.copy(),
        super(Directory.systemTemp);
  @override
  Future<Wallet> load() async => Wallet.decode(saved);
  @override
  Future<void> save(Wallet w) async {
    w.validate();
    saved = w.copy();
  }

  @override
  Future<Data> security() async => {};
}

void main() {
  testWidgets(
      'Saudi riyal viewport: six navigation destinations and all pages render without overflow',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    tester.view.devicePixelRatio = 1;
    final fixture =
            jsonDecode(File('test/original_fixture.json').readAsStringSync()),
        wallet = Wallet.decode(Map<String, dynamic>.from(fixture['input']));
    wallet.s['setup'] = 1;
    wallet.s['theme'] = 'light';
    wallet.s['lang'] = 'ar';
    wallet.s['base'] = 'SAR';
    wallet.s['gold'] = {'c': 'USD', 'p': 100};
    wallet.s['on'] = ['USD', 'EGP', 'SAR'];
    walletClock = () => DateTime(2026, 12, 9, 12);
    final font = FontLoader('Cairo')
      ..addFont(rootBundle.load('assets/Cairo-400.ttf'))
      ..addFont(rootBundle.load('assets/Cairo-600.ttf'))
      ..addFont(rootBundle.load('assets/Cairo-700.ttf'))
      ..addFont(rootBundle.load('assets/Cairo-800.ttf'));
    final emoji = FontLoader('Noto Color Emoji')
      ..addFont(Future.value(ByteData.sublistView(
          File('/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf')
              .readAsBytesSync())));
    await tester.runAsync(() => emoji.load());
    final material = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.sublistView(File(
              '../toolchain/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf')
          .readAsBytesSync())));
    await tester.runAsync(() => material.load());
    await tester.runAsync(() => font.load());
    await tester.pumpWidget(RepaintBoundary(
        key: const Key('reference-frame'),
        child: WalletApp(
            storageOverride: ReferenceMemoryStorage(wallet), testMode: true)));
    await tester.pumpAndSettle();
    expect(find.byType(ReferenceNavigation), findsOneWidget);
    final nav =
        tester.widget<ReferenceNavigation>(find.byType(ReferenceNavigation));
    for (var i = 0; i < 6; i++) {
      nav.onChanged(i);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Page $i');
      await tester.runAsync(() async {
        final boundary = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(const Key('reference-frame')));
        final image = await boundary.toImage(pixelRatio: 1),
            bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        File('../inspection/parity/native-sar-${[
          'home',
          'tx',
          'acc',
          'bud',
          'rep',
          'money'
        ][i]}.png')
            .writeAsBytesSync(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    addTearDown(() => tester.view.resetDevicePixelRatio());
  });
}
