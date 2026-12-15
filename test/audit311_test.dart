import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/domain_updates.dart';
import 'package:mywallet_flutter/reconciliation_preview.dart';
import 'package:mywallet_flutter/reference_palette.dart';
import 'package:mywallet_flutter/reference_ui.dart';
import 'package:mywallet_flutter/number_pad.dart';
import 'package:mywallet_flutter/entry_sheet.dart';
import 'package:mywallet_flutter/source_panel.dart';
import 'package:mywallet_flutter/app_notice.dart';
import 'package:mywallet_flutter/transaction_editor.dart';
import 'reference_ui_test.dart' show ReferenceMemoryStorage;

Wallet fixture() => Wallet.decode(Map<String, dynamic>.from(
    jsonDecode(File('test/audit308_fixture.json').readAsStringSync())));
Future<dynamic> launch(WidgetTester t, Wallet w,
    {double width = 393, double height = 760}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = Size(width, height);
  await t.binding.setSurfaceSize(Size(width, height));
  await t.pumpWidget(
      WalletApp(storageOverride: ReferenceMemoryStorage(w), testMode: true));
  await t.pumpAndSettle();
  return t.state(find.byType(WalletHome));
}

void main() {
  setUp(() => walletClock = () => DateTime(2026, 12, 11, 12));
  test(
      'Gold settings convert canonical USD price to each app currency without modifying data',
      () {
    final w = fixture();
    w.s['gold'] = {'p': 100.1234, 'c': 'USD'};
    w.s['rates'].addAll({'SAR': 3.75, 'KWD': .307});
    for (final base in ['USD', 'EGP', 'SAR', 'KWD']) {
      w.s['base'] = base;
      final before = jsonEncode(w.s);
      expect(displayedGoldPriceMinor(w), w.convert(10012.34, 'USD', base));
      expect(jsonEncode(w.s), before);
    }
    w.s['base'] = 'ZZZ';
    expect(displayedGoldPriceMinor(w), isNull);
  });
  test(
      'Live reconciliation preview agrees with saved dated and edited adjustments and preserves original data',
      () {
    for (final date in ['2026-11-06', '2026-12-03', '2026-12-11']) {
      for (final actual in [0.0, 250000.0, 900000.0, -100.0]) {
        for (final rid in ['', 'recon1', 'recon2']) {
          final w = fixture(), before = jsonEncode(fixture().s);
          final p = previewReconciliation(w, 'a', actual, date, recordId: rid);
          expect(jsonEncode(w.s), before);
          final copy = Wallet(w.copy());
          final ids = copy.list('rcn').map((r) => r['id']).toSet();
          copy.saveReconciliation('a', actual, date, '', recordId: rid);
          final saved = copy.list('rcn').firstWhere(
              (r) => rid.isEmpty ? !ids.contains(r['id']) : r['id'] == rid);
          expect(p['book'], saved['book']);
          expect(p['diff'], saved['diff']);
          expect(p['actual'], saved['actual']);
        }
      }
    }
  });
  testWidgets(
      'Top notices replace queued messages, use dark palette, expire and retain Undo',
      (t) async {
    final c = AppNoticeController();
    var undid = false;
    await t.pumpWidget(MaterialApp(
        theme: ThemeData.dark()
            .copyWith(extensions: [const ReferencePalette('teal', true)]),
        home: AppNoticeHost(
            controller: c, child: const Scaffold(body: Text('body')))));
    c.show('first');
    c.show('second', label: 'Undo', onAction: () => undid = true);
    await t.pump();
    expect(find.text('first'), findsNothing);
    expect(find.text('second'), findsOneWidget);
    expect(t.getTopLeft(find.byKey(const ValueKey('app-top-notice'))).dy,
        lessThan(60));
    final banner =
        t.widget<Material>(find.byKey(const ValueKey('app-top-notice')));
    expect(banner.color, const ReferencePalette('teal', true).surface);
    await t.tap(find.text('Undo'));
    await t.pump();
    expect(undid, true);
    expect(find.text('second'), findsNothing);
    c.show('expires');
    await t.pump(const Duration(seconds: 5));
    expect(find.text('expires'), findsNothing);
    await t.pumpWidget(const SizedBox());
    c.dispose();
  });
  test(
      'Android bars match selected light and dark application surfaces and readable icons',
      () {
    for (final dark in [false, true]) {
      final p = ReferencePalette('teal', dark),
          style = walletSystemChrome(ReferencePalette('teal', dark));
      expect(style.statusBarColor, p.background);
      expect(style.systemNavigationBarColor, p.surface);
      expect(style.systemNavigationBarIconBrightness,
          dark ? Brightness.light : Brightness.dark);
      expect(style.statusBarIconBrightness,
          dark ? Brightness.light : Brightness.dark);
      expect(style.systemNavigationBarContrastEnforced, false);
    }
  });
  testWidgets(
      'Silent/background and no-op saves show no confirmation; real save shows one top notice and Undo restores data',
      (t) async {
    final clean = Wallet();
    clean.s['setup'] = 1;
    clean.s['live'] = 0;
    final home = await launch(t, clean);
    await home.change(() => throw StateError('background failure'),
        announce: false, reportErrors: false);
    await home.change(() {}, announce: false);
    await t.pumpAndSettle();
    await home.change(() {});
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('app-top-notice')), findsNothing,
        reason:
            t.state<WalletAppState>(find.byType(WalletApp)).notices.message);
    final old = home.w.s['hbar'];
    await home.change(() => home.w.s['hbar'] = 'test');
    await t.pumpAndSettle();
    expect(find.text('تم الحفظ'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    await t.tap(find.text('تراجع'));
    await t.pumpAndSettle();
    expect(home.w.s['hbar'], old);
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
  });
  testWidgets(
      'Regular account pickers exclude accrued/gold accounts; prepaid appears last in the expense account strip; linked existing movement retains its account',
      (t) async {
    final w = fixture(), home = await launch(t, fixture());
    home.transactionForm();
    await t.pumpAndSettle();
    expect(find.byType(TransactionEditor), findsOneWidget);
    // Prepaid expenses with a balance are offered at the end of the same
    // account strip (no separate row), for expenses only.
    expect(find.text('من مصروف مقدم'), findsNothing);
    expect(find.text('Rent'), findsOneWidget);
    // Rent sits in the same horizontal strip as the regular accounts, after them.
    final strip = find
        .ancestor(
            of: find.text('Rent'),
            matching: find.byWidgetPredicate((w) =>
                w is SingleChildScrollView &&
                w.scrollDirection == Axis.horizontal))
        .first;
    final inStrip = find
        .descendant(of: strip, matching: find.byType(Text))
        .evaluate()
        .map((e) => (e.widget as Text).data ?? '')
        .toList();
    expect(inStrip, contains('Cash'));
    expect(inStrip, contains('Bank'));
    expect(inStrip.indexOf('Rent'), greaterThan(inStrip.indexOf('Bank')));
    expect(inStrip.indexOf('Rent'), greaterThan(inStrip.indexOf('Cash')));
    await t.tap(find.text('↗ إيراد'));
    await t.pumpAndSettle();
    expect(find.text('Rent'), findsNothing);
    await t.tap(find.text('↙ مصروف'));
    await t.pumpAndSettle();
    expect(find.text('Bills'), findsNothing);
    expect(find.text('Gold'), findsNothing);
    expect(find.text('Cash'), findsWidgets);
    expect(find.text('Bank'), findsWidgets);
    Navigator.of(t.element(find.byType(TransactionEditor))).pop();
    await t.pumpAndSettle();
    home.transactionForm(existing: {
      'id': 'legacy',
      'type': 'out',
      'acc': 'pre',
      'cur': 'USD',
      'amt': 100,
      'date': '2026-12-11',
      'cat': 'أخرى',
      'to': ''
    });
    await t.pumpAndSettle();
    expect(find.text('Rent'), findsWidgets);
    expect(jsonEncode(w.s), jsonEncode(fixture().s));
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
  });
  testWidgets(
      'Reconciliation opens numeric pad and shows icon, book balance and updated difference without saving',
      (t) async {
    final home = await launch(t, fixture(), width: 320, height: 640);
    final before = jsonEncode(home.w.s);
    home.reconcileForm(home.w.account('a'));
    await t.pumpAndSettle();
    expect(find.byType(ReferenceNumberPad), findsOneWidget);
    final summary = find.byKey(const ValueKey('reconciliation-preview'));
    expect(
        find.descendant(
            of: summary, matching: find.byType(ReferenceAccountIcon)),
        findsOneWidget);
    expect(find.text('الرصيد قبل التسوية'), findsOneWidget);
    expect(find.text('فرق التسوية'), findsOneWidget);
    final actual =
        t.widget<TextField>(find.byKey(const ValueKey('form-actual')));
    final old = t
        .widgetList<ReferenceMoneyText>(find.descendant(
            of: summary, matching: find.byType(ReferenceMoneyText)))
        .last
        .value;
    final pad = t.widget<ReferenceNumberPad>(find.byType(ReferenceNumberPad));
    pad.onKey('9');
    await t.pump();
    expect(actual.controller!.text, '9');
    final next = t
        .widgetList<ReferenceMoneyText>(find.descendant(
            of: summary, matching: find.byType(ReferenceMoneyText)))
        .last
        .value;
    expect(next, isNot(old));
    expect(jsonEncode(home.w.s), before);
    expect(t.takeException(), isNull);
    expect(t.getRect(find.widgetWithText(FilledButton, 'حفظ')).bottom,
        lessThanOrEqualTo(640));
    expect(t.getRect(find.byKey(const ValueKey('form-actual'))).bottom,
        lessThan(t.getRect(find.widgetWithText(FilledButton, 'حفظ')).top));
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
  });
  testWidgets(
      'Generic text forms auto open system keyboard and fit with Android IME; numeric switch closes it',
      (t) async {
    final home = await launch(t, fixture(), width: 320, height: 640);
    home.form('Test', [
      {'k': 'name', 'label': 'Name', 'value': '', 'options': null},
      {'k': 'amount', 'label': 'Amount', 'number': true, 'value': '10'},
    ]);
    await t.pumpAndSettle();
    expect(t.testTextInput.isVisible, true);
    t.view.viewInsets = const FakeViewPadding(bottom: 280);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(t.getRect(find.widgetWithText(FilledButton, 'حفظ')).bottom,
        lessThanOrEqualTo(360));
    await t.ensureVisible(find.byKey(const ValueKey('form-amount')));
    await t.tap(find.byKey(const ValueKey('form-amount')));
    await t.pumpAndSettle();
    expect(t.testTextInput.isVisible, false);
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    expect(find.byType(ReferenceNumberPad), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
  });
  testWidgets(
      'Specialized editors focus text or numbers according to the first original field at narrow viewport',
      (t) async {
    final home = await launch(t, fixture(), width: 320, height: 640);
    for (final kind in [
      EntryKind.budget,
      EntryKind.allocation,
      EntryKind.gold,
      EntryKind.sale
    ]) {
      final w = home.w as Wallet;
      home.openReferenceEntry(kind, (Data r) async => null,
          initial: kind == EntryKind.allocation ? w.list('goals').first : null,
          lot: kind == EntryKind.sale
              ? w.accounts.firstWhere((a) => a['type'] == 'gold')['lots'][0]
              : null);
      await t.pumpAndSettle();
      if(kind==EntryKind.gold){
        expect(t.testTextInput.isVisible,isTrue);
        expect(find.byType(ReferenceNumberPad),findsNothing);
        await t.ensureVisible(find.byKey(const Key('form-g')));
        await t.tap(find.byKey(const Key('form-g')));
        await t.pumpAndSettle();
      }
      expect(find.byType(ReferenceNumberPad), findsOneWidget, reason: '$kind');
      expect(t.takeException(), isNull, reason: '$kind');
      Navigator.of(t.element(find.byType(ReferenceEntrySheet))).pop();
      await t.pumpAndSettle();
    }
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
  });
}
