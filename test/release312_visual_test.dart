import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/entry_sheet.dart';
import 'package:mywallet_flutter/transaction_editor.dart';
import 'package:mywallet_flutter/number_pad.dart';
import 'package:mywallet_flutter/reference_ui.dart';
import 'package:mywallet_flutter/engine.dart';
import 'reference_ui_test.dart' show ReferenceMemoryStorage;
import 'audit312_test.dart' show clean;

void main() {
  testWidgets(
      'Final More and shared keyboard review in light and dark Arabic Android layouts',
      (t) async {
    walletClock = () => DateTime(2026, 12, 11, 12);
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
    Future<void> capture(String name) async {
      await t.runAsync(() async {
        final boundary = t.renderObject<RenderRepaintBoundary>(
                find.byKey(const Key('final-frame'))),
            img = await boundary.toImage(pixelRatio: 1),
            data = await img.toByteData(format: ui.ImageByteFormat.png);
        File('../inspection/audit312/$name.png')
            .writeAsBytesSync(data!.buffer.asUint8List());
        img.dispose();
      });
    }

    for (final dark in [false, true]) {
      final w = clean();
      w.s['theme'] = dark ? 'dark' : 'light';
      await t.pumpWidget(RepaintBoundary(
          key: const Key('final-frame'),
          child: WalletApp(
              storageOverride: ReferenceMemoryStorage(w), testMode: true)));
      await t.pumpAndSettle();
      final dynamic home = t.state(find.byType(WalletHome));
      t
          .widget<ReferenceNavigation>(find.byType(ReferenceNavigation))
          .onChanged(5);
      await t.pumpAndSettle();
      await capture('more-${dark ? 'dark' : 'light'}');
      home.transactionForm();
      await t.pumpAndSettle();
      expect(find.byType(ReferenceNumberPad), findsOneWidget);
      await capture('transaction-pad-${dark ? 'dark' : 'light'}');
      Navigator.of(t.element(find.byType(TransactionEditor))).pop();
      await t.pumpAndSettle();
      home.form('مراجعة لوحة الأرقام', [
        {'k': 'amount', 'label': 'المبلغ', 'value': '123', 'number': true}
      ]);
      await t.pumpAndSettle();
      expect(find.text('تم'), findsNothing);
      await capture('generic-pad-${dark ? 'dark' : 'light'}');
      Navigator.of(t.element(find.byType(Scaffold).last)).pop();
      await t.pumpAndSettle();
      home.openReferenceEntry(EntryKind.budget, (Data r) async => null);
      await t.pumpAndSettle();
      await capture('budget-pad-${dark ? 'dark' : 'light'}');
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      await t.pumpAndSettle();
    }
  });
}
