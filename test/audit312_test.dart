import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/number_pad.dart';
import 'package:mywallet_flutter/reference_forms.dart';
import 'package:mywallet_flutter/entry_sheet.dart';
import 'package:mywallet_flutter/reference_palette.dart';
import 'package:mywallet_flutter/reference_ui.dart';
import 'package:mywallet_flutter/reconciliation_preview.dart';
import 'package:mywallet_flutter/transaction_editor.dart';
import 'reference_ui_test.dart' show ReferenceMemoryStorage;

Wallet clean() {
  final w = Wallet();
  w.s['setup'] = 1;
  w.s['live'] = 0;
  w.s['on'] = ['USD', 'EGP'];
  w.s['rates'] = {'USD': 1, 'EGP': 50};
  w.s['accs'] = [
    {'id': 'a', 'name': 'Cash', 'type': 'cash', 'cur': 'USD', 'open': 100000.0},
    {'id': 'b', 'name': 'Bank', 'type': 'bank', 'cur': 'EGP', 'open': 0.0}
  ];
  return w;
}

Future<dynamic> launch(WidgetTester t) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(393, 852);
  await t.binding.setSurfaceSize(const Size(393, 852));
  await t.pumpWidget(WalletApp(
      storageOverride: ReferenceMemoryStorage(clean()), testMode: true));
  await t.pumpAndSettle();
  return t.state(find.byType(WalletHome));
}

void main() {
  setUp(() => walletClock = () => DateTime(2026, 12, 11, 12));
  testWidgets(
      'Shared keypad preserves transaction key sizes, colors, outlines and typography without a Done row',
      (t) async {
    for (final dark in [false, true]) {
      final c = ReferencePalette('teal', dark);
      await t.pumpWidget(MaterialApp(
          theme: ThemeData(
              brightness: dark ? Brightness.dark : Brightness.light,
              colorScheme: ColorScheme.fromSeed(
                      seedColor: c.primary,
                      brightness: dark ? Brightness.dark : Brightness.light)
                  .copyWith(primary: c.primary),
              extensions: [c]),
          home: Scaffold(
              body: ReferenceNumberPad(onKey: (_) {}, onDone: () {}))));
      await t.pumpAndSettle();
      expect(find.byType(TextButton), findsNothing);
      expect(find.text('تم'), findsNothing);
      expect(find.text('Done'), findsNothing);
      expect(find.byType(InkWell), findsNWidgets(16));
      final one = find.byKey(const Key('number-key-1')), box = t.getRect(one);
      final metrics = EntryMetrics(t.element(one));
      expect(box.height, closeTo(metrics.keyHeight, .01));
      expect(t.widget<Text>(find.text('1')).style!.fontSize, metrics.keyFont);
      expect(t.widget<Text>(find.text('1')).style!.fontWeight, FontWeight.w700);
      final material = t.widget<Material>(
              find.ancestor(of: one, matching: find.byType(Material)).first),
          shape = material.shape as RoundedRectangleBorder;
      expect(shape.borderRadius, BorderRadius.circular(metrics.keyRadius));
      expect(shape.side.color, c.border);
      expect(material.color, c.panel);
      final remove = t.widget<Icon>(find.byIcon(Icons.backspace_outlined));
      expect(remove.color, c.expense);
    }
    await t.pumpWidget(const SizedBox());
  });
  testWidgets(
      'Transfer arithmetic updates the received currency amount and persists the correct balances',
      (t) async {
    final home = await launch(t);
    home.transactionForm(type: 'tr');
    await t.pumpAndSettle();
    final dynamic state = t.state(find.byType(TransactionEditor));
    for (final k in ['1', '0', '0', '+', '5', '0']) {
      t.widget<ReferenceNumberPad>(find.byType(ReferenceNumberPad)).onKey(k);
      await t.pump();
    }
    expect(state.controls['amt'].text, '100+50');
    expect(state.controls['amt2'].text, '7500');
    await t.tap(find.text('حفظ'));
    await t.pumpAndSettle();
    expect(find.byType(TransactionEditor), findsNothing);
    expect(t.takeException(), isNull);
    final w = home.w as Wallet;
    expect(w.transactions.length, 1);
    expect(w.transactions.single['amt'], 15000);
    expect(w.transactions.single['amt2'], 750000);
    expect(w.balance(w.account('a')!), 85000);
    expect(w.balance(w.account('b')!), 750000);
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
  });
  testWidgets(
      'Incomplete transfer expressions retain the last valid received amount; long delete clears the entire entry',
      (t) async {
    final home = await launch(t);
    home.transactionForm(type: 'tr');
    await t.pumpAndSettle();
    final dynamic state = t.state(find.byType(TransactionEditor));
    final pad = t.widget<ReferenceNumberPad>(find.byType(ReferenceNumberPad));
    pad.onKey('2');
    await t.pump();
    expect(state.controls['amt2'].text, '100');
    pad.onKey('+');
    await t.pump();
    expect(state.controls['amt2'].text, '100');
    pad.onKey('3');
    await t.pump();
    expect(state.controls['amt2'].text, '250');
    expect(t.getRect(find.byKey(const Key('number-key-1'))).left,
        closeTo(393 * .03, .01));
    await t.longPress(find.byKey(const Key('number-key-⌫')));
    await t.pump();
    expect(state.controls['amt'].text, '');
    expect(state.controls['amt2'].text, isEmpty);
    expect((home.w as Wallet).transactions, isEmpty);
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
  });
  testWidgets(
      'More shows the tools as tiles and the settings directly below them',
      (t) async {
    await launch(t);
    t
        .widget<ReferenceNavigation>(find.byType(ReferenceNavigation))
        .onChanged(5);
    await t.pumpAndSettle();
    final prepaid = t.getRect(find.text('المقدم والمستحق')),
        debts = t.getRect(find.text('الحقوق والالتزامات'));
    // Two tools per row.
    expect((prepaid.center.dy - debts.center.dy).abs(), lessThan(24));
    final settings = find.byKey(const ValueKey('more-settings'));
    expect(settings, findsOneWidget);
    for (final label in ['اللغة والمظهر', 'الأمان والخصوصية', 'النسخ الاحتياطي']) {
      expect(find.descendant(of: settings, matching: find.text(label)),
          findsOneWidget);
    }
    // The last settings row has no bottom separator; the one before has.
    final last = t.widget<Container>(find
        .ancestor(of: find.text('النسخ الاحتياطي'), matching: find.byType(Container))
        .first);
    expect((last.decoration as BoxDecoration).border, isNull);
    final previous = t.widget<Container>(find
        .ancestor(of: find.text('التصنيفات'), matching: find.byType(Container))
        .first);
    expect((previous.decoration as BoxDecoration).border, isA<Border>());
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
  });
  testWidgets(
      'Currency conversion evaluates a numeric expression even after switching to a text field',
      (t) async {
    final home = await launch(t);
    home.openReferenceEntry(EntryKind.goal, (Data r) async => null);
    await t.pumpAndSettle();
    final target = find.byKey(const ValueKey('form-target'));
    await t.ensureVisible(target);
    await t.tap(target);
    await t.pumpAndSettle();
    for (final k in ['1', '+', '2']) {
      t.widget<ReferenceNumberPad>(find.byType(ReferenceNumberPad)).onKey(k);
      await t.pump();
    }
    final note = find.byKey(const ValueKey('form-note'));
    await t.ensureVisible(note);
    await t.tap(note);
    await t.pumpAndSettle();
    expect(find.byType(ReferenceNumberPad), findsNothing);
    final currency = find.byKey(const ValueKey('choice-cur-EGP'));
    await t.ensureVisible(currency);
    await t.tap(currency);
    await t.pumpAndSettle();
    expect(t.widget<TextField>(target).controller!.text, '150');
    expect(t.takeException(), isNull);
    expect((home.w as Wallet).list('goals'), isEmpty);
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
  });
  testWidgets(
      'Before-reconciliation balance remains visible while the amount expression is incomplete',
      (t) async {
    final w = clean(), before = jsonEncode(clean().s);
    Widget view(String actual) => MaterialApp(
        home: Scaffold(
            body: ReconciliationPreview(
                wallet: w,
                values: {'acc': 'a', 'actual': actual, 'date': today},
                money: (value, cur) => '$value $cur')));
    await t.pumpWidget(view('5'));
    await t.pump();
    final book = t
        .widgetList<ReferenceMoneyText>(find.byType(ReferenceMoneyText))
        .first
        .value;
    await t.pumpWidget(view('5+'));
    await t.pump();
    final values = t
        .widgetList<ReferenceMoneyText>(find.byType(ReferenceMoneyText))
        .map((e) => e.value)
        .toList();
    expect(values.first, book);
    expect(values.last, '—');
    expect(jsonEncode(w.s), before);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets(
      'Long delete and swipe dismissal work in the generic and specialized input forms without saving data',
      (t) async {
    final home = await launch(t);
    home.form('Value', [
      {'k': 'amount', 'label': 'Amount', 'number': true, 'value': '123'}
    ]);
    await t.pumpAndSettle();
    expect(t.getRect(find.byKey(const Key('number-key-1'))).left,
        closeTo(393 * .03, .01));
    await t.longPress(find.byKey(const Key('number-key-⌫')));
    await t.pump();
    expect(
        t
            .widget<TextField>(find.byKey(const ValueKey('form-amount')))
            .controller!
            .text,
        '');
    // Since 3.0.69 a drag down on the pad moves the whole sheet: it closes
    // the form together with its pad, without saving.
    await t.fling(find.byType(ReferenceNumberPad), const Offset(0, 180), 1000);
    await t.pumpAndSettle();
    expect(find.byType(ReferenceNumberPad), findsNothing);
    expect(find.byKey(const ValueKey('form-amount')), findsNothing);
    home.openReferenceEntry(EntryKind.budget, (Data r) async => null);
    await t.pumpAndSettle();
    t.widget<ReferenceNumberPad>(find.byType(ReferenceNumberPad)).onKey('9');
    await t.pump();
    expect(t.getRect(find.byKey(const Key('number-key-1'))).left,
        closeTo(393 * .03, .01));
    await t.longPress(find.byKey(const Key('number-key-⌫')));
    await t.pump();
    expect(
        t
            .widget<TextField>(find.byKey(const ValueKey('form-amt')))
            .controller!
            .text,
        '');
    expect((home.w as Wallet).list('bud'), isEmpty);
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
  });
  testWidgets(
      'Deleting all categories does not crash the transaction editor or create an uncategorized expense',
      (t) async {
    final home = await launch(t);
    home.w.s['cat'] = [];
    home.transactionForm();
    await t.pumpAndSettle();
    expect(find.byType(TransactionEditor), findsOneWidget);
    expect(find.text('+ تصنيف'), findsOneWidget);
    expect(t.takeException(), isNull);
    t.widget<ReferenceNumberPad>(find.byType(ReferenceNumberPad)).onKey('5');
    await t.pump();
    await t.tap(find.text('حفظ'));
    await t.pumpAndSettle();
    expect(find.byType(TransactionEditor), findsOneWidget);
    expect(find.textContaining('أضف تصنيفًا أولًا'), findsOneWidget);
    expect((home.w as Wallet).transactions, isEmpty);
    Navigator.of(t.element(find.byType(TransactionEditor))).pop();
    await t.pumpAndSettle();
    home.transactionForm(type: 'tr');
    await t.pumpAndSettle();
    expect(find.byType(TransactionEditor), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
  });
  testWidgets(
      'Editing an old transaction preserves its deleted category instead of silently replacing it',
      (t) async {
    final home = await launch(t);
    home.transactionForm();
    await t.pumpAndSettle();
    t.widget<ReferenceNumberPad>(find.byType(ReferenceNumberPad)).onKey('5');
    await t.pump();
    await t.tap(find.text('حفظ'));
    await t.pumpAndSettle();
    final w = home.w as Wallet, oldCategory = w.transactions.single['cat'];
    w.s['cat'] = w
        .list('cat')
        .where((c) => c['t'] != 'out' || c['n'] != oldCategory)
        .toList();
    home.transactionForm(existing: w.transactions.single);
    await t.pumpAndSettle();
    final dynamic editor = t.state(find.byType(TransactionEditor));
    expect(editor.values['cat'], oldCategory);
    t.widget<ReferenceNumberPad>(find.byType(ReferenceNumberPad)).onKey('7');
    await t.pump();
    await t.tap(find.text('حفظ'));
    await t.pumpAndSettle();
    expect(w.transactions.single['cat'], oldCategory);
    expect(w.transactions.single['amt'], 700);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
  });
}
