import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/reference_forms.dart';
import 'package:mywallet_flutter/number_pad.dart';
import 'package:mywallet_flutter/reference_text_scale.dart';
import 'reference_ui_test.dart' show ReferenceMemoryStorage;
import 'audit312_test.dart' show clean;

Future<dynamic> launch(WidgetTester t,
    {double factor = 1, double width = 393}) async {
  walletClock = () => DateTime(2026, 12, 12, 12);
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = Size(width, 852);
  t.platformDispatcher.textScaleFactorTestValue = factor;
  await t.binding.setSurfaceSize(Size(width, 852));
  final w = clean();
  w.s['accs'] = [
    {'id': 'a', 'name': 'Cash', 'type': 'cash', 'cur': 'USD', 'open': 100000},
    {'id': 'b', 'name': 'Bank', 'type': 'bank', 'cur': 'USD', 'open': 200000}
  ];
  await t.pumpWidget(RepaintBoundary(
      key: const Key('frame319'),
      child: WalletApp(
          storageOverride: ReferenceMemoryStorage(w), testMode: true)));
  await t.pumpAndSettle();
  return t.state(find.byType(WalletHome));
}

Future<void> capture(WidgetTester t, String name) async {
  await t.runAsync(() async {
    Directory('../inspection/audit319').createSync(recursive: true);
    final boundary = t.renderObject<RenderRepaintBoundary>(
            find.byKey(const Key('frame319'))),
        img = await boundary.toImage(pixelRatio: 1),
        data = await img.toByteData(format: ui.ImageByteFormat.png);
    File('../inspection/audit319/$name.png')
        .writeAsBytesSync(data!.buffer.asUint8List());
    img.dispose();
  });
}

void main() {
  testWidgets(
      'Home account rows preserve original fonts and show only intervening dividers',
      (t) async {
    for (final weight in [400, 600, 700, 800]) {
      final f = FontLoader('Cairo')
        ..addFont(rootBundle.load('assets/Cairo-$weight.ttf'));
      await t.runAsync(f.load);
    }
    for (final e in {
      'MaterialIcons':
          '../toolchain/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      'Noto Color Emoji': '/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf'
    }.entries) {
      final f = FontLoader(e.key)
        ..addFont(Future.value(
            ByteData.sublistView(File(e.value).readAsBytesSync())));
      await t.runAsync(f.load);
    }
    await launch(t);
    await capture(t, 'home-standard');
    final a = t.widget<Container>(find.byKey(const Key('home-account-a'))),
        b = t.widget<Container>(find.byKey(const Key('home-account-b')));
    expect((b.decoration as BoxDecoration).border, isNotNull);
    expect((a.decoration as BoxDecoration).border, isNull);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
  });
  testWidgets(
      'Prepaid date/note controls align; blank amounts stay blank after keypad dismissal and clear',
      (t) async {
    final dynamic h = await launch(t);
    h.prepaidAccountForm();
    await t.pumpAndSettle();
    final amt = find.byKey(const Key('form-amt')),
        date = find.byKey(const Key('form-date')),
        note = find.byKey(const Key('form-note'));
    expect(find.text('التصنيف'), findsOneWidget);
    expect(find.byKey(const Key('choice-pcat-أخرى')), findsOneWidget);
    await capture(t, 'prepaid-empty');
    expect(t.widget<TextField>(amt).controller!.text, isEmpty);
    expect(t.widget<TextField>(amt).decoration!.hintText, '-');
    expect(t.getRect(date).height, closeTo(t.getRect(note).height, .01));
    expect(t.widget<TextField>(date).style!.fontSize,
        t.widget<TextField>(note).style!.fontSize);
    await t.ensureVisible(amt);
    await t.tap(amt);
    await t.pumpAndSettle();
    t.widget<ReferenceNumberPad>(find.byType(ReferenceNumberPad)).onDone();
    await t.pumpAndSettle();
    expect(t.widget<TextField>(amt).controller!.text, isEmpty);
    await t.tap(amt);
    await t.pumpAndSettle();
    var pad = t.widget<ReferenceNumberPad>(find.byType(ReferenceNumberPad));
    pad.onKey('5');
    await t.pump();
    expect(t.widget<TextField>(amt).controller!.text, '5');
    pad.onClear!();
    await t.pump();
    pad.onDone();
    await t.pumpAndSettle();
    expect(t.widget<TextField>(amt).controller!.text, isEmpty);
    expect((h.w as Wallet).transactions, isEmpty);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
  });
  testWidgets(
      'Prepaid category is selectable and a new funding entry preserves its chosen category and balances',
      (t) async {
    final dynamic h = await launch(t);
    h.prepaidAccountForm();
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('form-name')), 'Prepaid sample');
    final amount = find.byKey(const Key('form-amt'));
    await t.ensureVisible(amount);
    await t.tap(amount);
    await t.pumpAndSettle();
    t.widget<ReferenceNumberPad>(find.byType(ReferenceNumberPad)).onKey('5');
    await t.pump();
    final category = find.byKey(const Key('choice-pcat-إيجار'));
    await t.ensureVisible(category);
    await t.tap(category);
    await t.pumpAndSettle();
    await t.tap(find.text('حفظ').last);
    await t.pumpAndSettle();
    final Wallet w = h.w;
    final prepaid = w.accounts.singleWhere((a) => a['type'] == 'pre');
    expect(prepaid['pcat'], 'إيجار');
    expect(w.balance(prepaid), 500);
    expect(w.balance(w.account('a')!), 99500);
    expect(w.transactions.single['type'], 'tr');
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
  });
  testWidgets('Debt directions show distinct lending and borrowing arrows',
      (t) async {
    final dynamic h = await launch(t);
    h.debtForm();
    await t.pumpAndSettle();
    await capture(t, 'debt-directions');
    expect(find.byKey(const Key('debt-lent-icon')), findsOneWidget);
    expect(find.byKey(const Key('debt-borrowed-icon')), findsOneWidget);
    expect(t.widget<Icon>(find.byKey(const Key('debt-lent-icon'))).icon,
        Icons.call_made);
    expect(t.widget<Icon>(find.byKey(const Key('debt-borrowed-icon'))).icon,
        Icons.call_received);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
  });
  testWidgets(
      'Android font preference is preserved throughout the app and scaled entry forms remain usable',
      (t) async {
    for (final width in [320.0, 393.0])
      for (final factor in [1.0, 1.15, 1.3]) {
        final dynamic h = await launch(t, factor: factor, width: width);
        final context = t.element(find.byType(WalletHome));
        expect(MediaQuery.textScalerOf(context).scale(14),
            closeTo(14 * referenceTextFactor(width) * factor, .001));
        h.prepaidAccountForm();
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: '$width/$factor');
        if (t.testTextInput.isVisible) {
          t.view.viewInsets = const FakeViewPadding(bottom: 300);
          await t.pumpAndSettle();
          expect(t.takeException(), isNull, reason: 'IME $width/$factor');
          t.view.resetViewInsets();
          await t.pumpAndSettle();
        }
        Navigator.of(t.element(find.byType(Scaffold).last)).pop();
        await t.pumpAndSettle();
        await t.pumpWidget(const SizedBox());
        await t.pumpAndSettle();
      }
    t.platformDispatcher.clearTextScaleFactorTestValue();
    t.view.resetPhysicalSize();
    t.view.resetDevicePixelRatio();
  });
}
