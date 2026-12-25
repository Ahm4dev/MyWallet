import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/reference_ui.dart';
import 'package:mywallet_flutter/transaction_editor.dart';
import 'package:mywallet_flutter/transaction_filters.dart';
import 'package:mywallet_flutter/entry_scroll.dart';
import 'ui319_test.dart' show launch;
import 'ui320_test.dart' show selected;

Future<void> done(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
      'Filter pills sit after transaction tabs, use compact original styling and the header opens filters',
      (t) async {
    final dynamic h = await launch(t);
    h.accountFlowTransactions((h.w as Wallet).account('a')!, 'in');
    h.refreshView(() {h.query = 'Cash';});
    await t.pumpAndSettle();
    final pills = find.byKey(const Key('active-transaction-filters'));
    final tabs = find.byType(ReferenceSegments);
    expect(
        t.getTopLeft(pills).dy, greaterThanOrEqualTo(t.getBottomLeft(tabs).dy));
    expect(find.byKey(const Key('add-transaction-filter')), findsNothing);
    final chip = t.widget<InputChip>(find.byKey(const Key('tx-filter-acc')));
    expect(chip.shape, isA<StadiumBorder>());
    expect(t.getSize(find.byKey(const Key('tx-filter-acc'))).height, closeTo(30, .01));
    expect(chip.visualDensity, const VisualDensity(horizontal: -4, vertical: -1));
    expect(find.byType(TextField), findsNothing);
    await t.tap(find.byKey(const Key('transaction-filter-button')));
    await t.pumpAndSettle();
    expect(find.byType(TransactionFilters), findsOneWidget);
    await done(t);
  });
  testWidgets(
      'Custom date range replaces month arrows and current month removes only the period condition',
      (t) async {
    final dynamic h = await launch(t);
    h.accountFlowTransactions((h.w as Wallet).account('a')!, 'in');
    await t.pumpAndSettle();
    expect(find.byKey(const Key('transaction-period-range')), findsOneWidget);
    expect(find.text('1 ديسمبر 2026 → 12 ديسمبر 2026', findRichText: true),
        findsNothing); // calendar prefix belongs to the label
    final range = find.byKey(const Key('transaction-period-range'));
    expect(
        find.descendant(
            of: range,
            matching: find.textContaining('1 ديسمبر 2026 → 12 ديسمبر 2026')),
        findsOneWidget);
    await t.tap(find.byKey(const Key('transaction-current-month')));
    await t.pumpAndSettle();
    expect(h.txOptions['period'], 'm');
    expect(h.accFilter, 'a');
    expect(h.txOptions['cashFlow'], 'in');
    expect(find.byKey(const Key('transaction-period-range')), findsNothing);
    expect(find.text('ديسمبر 2026'), findsOneWidget);
    await done(t);
  });
  testWidgets(
      'Savings amount removes insignificant decimal zero without losing actual fractions',
      (t) async {
    final dynamic h = await launch(t);
    final a = (h.w as Wallet).account('a')!;
    for (final pair in [
      [10000, '100'],
      [10025, '100.25'],
      [0, '']
    ]) {
      a['savingsReserve'] = pair[0];
      h.savingsForm(a);
      await t.pumpAndSettle();
      final f = find.byKey(const Key('form-amt'));
      expect(t.widget<TextField>(f).controller!.text, pair[1]);
      Navigator.pop(t.element(f));
      await t.pumpAndSettle();
    }
    await done(t);
  });
  testWidgets(
      'Main sheet ignores short fast flicks; a sufficient pull closes only on release for all three types',
      (t) async {
    final dynamic h = await launch(t);
    final before = jsonEncode((h.w as Wallet).s);
    for (final type in ['out', 'in', 'tr']) {
      h.transactionForm(type: type);
      await t.pumpAndSettle();
      Finder scroll() => find
          .descendant(
              of: find.byType(EntryScrollView),
              matching: find.byType(SingleChildScrollView))
          .first;
      final first = await t
          .startGesture(t.getRect(scroll()).topCenter + const Offset(0, 30));
      await first.moveBy(const Offset(0, 65),
          timeStamp: const Duration(milliseconds: 30));
      await first.up();
      await t.pumpAndSettle();
      expect(find.byType(TransactionEditor), findsOneWidget,
          reason: 'short $type');
      final next = await t
          .startGesture(t.getRect(scroll()).topCenter + const Offset(0, 30));
      await next.moveBy(const Offset(0, 20),
          timeStamp: const Duration(milliseconds: 40));
      await t.pump();
      await next.moveBy(const Offset(0, 130),
          timeStamp: const Duration(milliseconds: 300));
      await t.pump();
      expect(find.byType(TransactionEditor), findsOneWidget,
          reason: 'before release $type');
      await next.up();
      await t.pumpAndSettle();
      expect(find.byType(TransactionEditor), findsNothing, reason: type);
    }
    expect(jsonEncode((h.w as Wallet).s), before);
    await done(t);
  });
  testWidgets(
      'Reserved savings are a note on the total, apart from the progress bar',
      (t) async {
    final dynamic h = await launch(t);
    final a = (h.w as Wallet).account('a')!;
    double top(Finder f) => t.getTopLeft(f).dy;
    double bottom(Finder f) => t.getBottomLeft(f).dy;
    final balance = find.byKey(const Key('home-hero-balance')),
        progress = find.byKey(const Key('home-hero-progress')),
        reserve = find.byKey(const Key('home-hero-reserve'));
    for (final amount in [10000.0, 0.0]) {
      (h.w as Wallet).setSavings(a, amount, today);
      h.refreshView(() {});
      await t.pumpAndSettle();
      if (amount == 0) {
        expect(reserve, findsNothing);
        expect(top(progress) - bottom(balance), closeTo(8, .01));
      } else {
        // Close to the total, clearly apart from the bar.
        expect(find.textContaining('مجنب للادخار: '), findsWidgets);
        expect(top(reserve) - bottom(balance), inInclusiveRange(0, 2));
        expect(top(progress) - bottom(reserve), greaterThanOrEqualTo(14));
      }
    }
    await done(t);
  });
  testWidgets(
      'Inventory reconciliation entered through UI appears in account summary and drills into its real linked movement',
      (t) async {
    final dynamic h = await launch(t);
    final a = (h.w as Wallet).account('a')!;
    h.reconcileForm(a);
    await t.pumpAndSettle();
    final actual = find.byKey(const Key('form-actual'));
    t.widget<TextField>(actual).controller!.text = '900';
    await t.tap(find.text('حفظ'));
    await t.pumpAndSettle();
    final w = h.w as Wallet;
    expect(w.list('rcn').length, 1);
    expect(w.list('rcn').single['diff'], -10000);
    h.refreshView(() {
      h.tab = 2;
      h.detail = null;
    });
    await t.pumpAndSettle();
    final stat = find.byKey(const Key('account-flow-a-adjust'));
    expect(stat, findsOneWidget);
    await t.ensureVisible(stat);
    await t.tap(stat);
    await t.pumpAndSettle();
    expect(selected(h), [w.list('rcn').single['txId']]);
    expect(find.text('تسويات بالنقص'), findsOneWidget);
    h.refreshView(() {
      h.tab = 2;
      h.detail = 'a';
      h.statementAll = true;
    });
    await t.pumpAndSettle();
    expect(find.textContaining('تسوية جردية'), findsWidgets);
    await done(t);
  });
  testWidgets(
      'Matched inventory record remains visible even though no zero-valued adjustment movement is created',
      (t) async {
    final dynamic h = await launch(t);
    h.reconcileForm((h.w as Wallet).account('a')!);
    await t.pumpAndSettle();
    t.widget<TextField>(find.byKey(const Key('form-actual'))).controller!.text =
        '1000';
    await t.tap(find.text('حفظ'));
    await t.pumpAndSettle();
    expect((h.w as Wallet).list('rcn').length, 1);
    expect((h.w as Wallet).transactions, isEmpty);
    h.refreshView(() {
      h.tab = 2;
      h.detail = null;
    });
    await t.pumpAndSettle();
    expect(find.byKey(const Key('account-flow-a-adjust')), findsOneWidget);
    expect(find.byKey(const Key('account-flow-b-adjust')), findsNothing);
    await done(t);
  });
}
