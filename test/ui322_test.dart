import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/domain_updates.dart';
import 'package:mywallet_flutter/entry_scroll.dart';
import 'package:mywallet_flutter/transaction_editor.dart';
import 'package:mywallet_flutter/gold_screen.dart';
import 'ui319_test.dart' show launch;
import 'ui320_test.dart' show selected;

Future<void> done(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.pumpAndSettle();
}

Finder verticalEntry() => find
    .descendant(
        of: find.byType(EntryScrollView),
        matching: find.byType(SingleChildScrollView))
    .first;
Finder sheetMaterial() => find
    .descendant(
        of: find.byType(EntrySheetDrag).first, matching: find.byType(Material))
    .first;
Future<void> reversePull(WidgetTester t) async {
  final scroll = verticalEntry(),
      surface = sheetMaterial(),
      top = t.getTopLeft(surface).dy;
  final pointer =
      await t.startGesture(t.getRect(scroll).topCenter + const Offset(0, 30));
  await pointer.moveBy(const Offset(0, 20));
  await t.pump();
  await pointer.moveBy(const Offset(0, 180));
  await t.pump();
  expect(t.getTopLeft(surface).dy - top, greaterThan(95),
      reason: 'sheet follows live downward drag');
  await pointer.moveBy(const Offset(0, -220));
  await t.pump();
  expect(t.getTopLeft(surface).dy, closeTo(top, 1),
      reason: 'same pointer restores sheet before release');
  await pointer.up();
  await t.pumpAndSettle();
  expect(find.byType(EntrySheetDrag), findsWidgets,
      reason: 'release after reversal keeps the draft open');
}

void main() {
  testWidgets(
      'Root title is localized and the header scrolls away with the page content',
      (t) async {
    final dynamic h = await launch(t);
    expect(find.text('محفظتي'), findsOneWidget);
    expect(find.text('MyWallet'), findsNothing);
    expect(t.widget<Scaffold>(find.byType(Scaffold)).appBar, isNull);
    final header = find.byKey(const Key('scrolling-page-header'));
    final before = t.getTopLeft(header).dy;
    await t.drag(find.byType(ListView).first, const Offset(0, -400));
    await t.pumpAndSettle();
    if (header.evaluate().isNotEmpty)
      expect(t.getTopLeft(header).dy, lessThan(before - 100));
    await t.drag(find.byType(ListView).first, const Offset(0, 700));
    await t.pumpAndSettle();
    expect(header, findsOneWidget);
    h.refreshView(() {
      h.w.s['lang'] = 'en';
    });
    await t.pumpAndSettle();
    expect(find.text('MyWallet'), findsOneWidget);
    await done(t);
  });
  testWidgets(
      'Secondary and gold page headings also scroll with their full content',
      (t) async {
    final dynamic h = await launch(t);
    h.openDynamic(
        'Secondary scroll',
        () => [
              for (var i = 0; i < 20; i++)
                SizedBox(height: 80, child: Text('Row $i'))
            ]);
    await t.pumpAndSettle();
    final header = find.byKey(const Key('scrolling-page-header'));
    final top = t.getTopLeft(header).dy;
    await t.drag(find.byType(ListView).last, const Offset(0, -450));
    await t.pumpAndSettle();
    if (header.evaluate().isNotEmpty)
      expect(t.getTopLeft(header).dy, lessThan(top - 100));
    Navigator.pop(t.element(find.byType(Scaffold).last));
    await t.pumpAndSettle();
    final bars = <Data>[
      for (var i = 0; i < 80; i++)
        {
          'date': dateKey(DateTime(2026, 9, 1).add(Duration(days: i))),
          't': DateTime(2026, 9, 1)
              .add(Duration(days: i))
              .millisecondsSinceEpoch,
          'close': 2000.0 + i,
          'open': 2000.0 + i,
          'high': 2010.0 + i,
          'low': 1990.0 + i
        }
    ];
    Navigator.of(t.element(find.byType(Scaffold).first)).push(MaterialPageRoute(
        builder: (_) => GoldScreen(
            wallet: h.w as Wallet,
            initialBars: bars,
            mutate: (f) async => f())));
    await t.pumpAndSettle();
    final gHeader = find.byKey(const Key('scrolling-page-header'));
    final gTop = t.getTopLeft(gHeader).dy;
    await t.drag(find.byType(ListView).last, const Offset(0, -450));
    await t.pumpAndSettle();
    if (gHeader.evaluate().isNotEmpty)
      expect(t.getTopLeft(gHeader).dy, lessThan(gTop - 100));
    expect(t.takeException(), isNull);
    await done(t);
  });
  testWidgets(
      'Every shared entry family can reverse a downward pull without closing or changing financial records',
      (t) async {
    final dynamic h = await launch(t);
    final before = jsonEncode((h.w as Wallet).s);
    final routes = <String, void Function()>{
      'expense': () => h.transactionForm(type: 'out'),
      'income': () => h.transactionForm(type: 'in'),
      'transfer': () => h.transactionForm(type: 'tr'),
      'prepaid': () => h.prepaidAccountForm(),
      'accrued': () => h.prepaidAccountForm(kind: 'acr'),
      'savings': () => h.savingsForm((h.w as Wallet).account('a')!),
      'account': () => h.accountForm(),
      'debt': () => h.debtForm(),
      'inventory': () => h.reconcileForm((h.w as Wallet).account('a')!),
      'recurring': () => h.recurringForm(),
      'budget': () => h.budgetForm(),
      'goal': () => h.goalForm(),
      'gold': () => h.goldBuyForm(),
    };
    for (final e in routes.entries) {
      e.value();
      await t.pumpAndSettle();
      final draft = t.widget<TextField>(find.byType(TextField).first).controller!;
      draft.text = '123';
      await t.pump();
      await reversePull(t);
      expect(t.widget<TextField>(find.byType(TextField).first).controller, same(draft), reason: e.key);
      expect(draft.text, '123', reason: 'draft retained for ${e.key}');
      expect(t.takeException(), isNull, reason: e.key);
      Navigator.pop(t.element(find.byType(EntrySheetDrag).first));
      await t.pumpAndSettle();
      expect(jsonEncode((h.w as Wallet).s), before, reason: e.key);
    }
    await done(t);
  });
  testWidgets(
      'The same finger can pull down, restore upward, then deliberately dismiss on a fresh pull and release',
      (t) async {
    final dynamic h = await launch(t);
    h.transactionForm();
    await t.pumpAndSettle();
    final scroll = verticalEntry(),
        surface = sheetMaterial(),
        top = t.getTopLeft(surface).dy;
    final pointer =
        await t.startGesture(t.getRect(scroll).topCenter + const Offset(0, 30));
    await pointer.moveBy(const Offset(0, 20));
    await pointer.moveBy(const Offset(0, 170));
    await t.pump();
    expect(find.byType(TransactionEditor), findsOneWidget);
    await pointer.moveBy(const Offset(0, -220));
    await t.pump();
    expect(t.getTopLeft(surface).dy, closeTo(top, 1));
    await pointer.moveBy(const Offset(0, 150));
    await t.pump();
    expect(find.byType(TransactionEditor), findsOneWidget);
    await pointer.up();
    await t.pumpAndSettle();
    expect(find.byType(TransactionEditor), findsNothing);
    expect((h.w as Wallet).transactions, isEmpty);
    await done(t);
  });
  testWidgets(
      'A gesture begun inside scrolled content only scrolls, even after reaching its top edge',
      (t) async {
    final dynamic h = await launch(t);
    t.view.physicalSize = const Size(393, 600);
    await t.binding.setSurfaceSize(const Size(393, 600));
    h.form('Scrollable draft', <Data>[
      for (var i = 0; i < 20; i++)
        h.field('note$i', 'حقل $i', 'Field $i') as Data
    ]);
    await t.pumpAndSettle();
    final state = t.state<ScrollableState>(find
        .descendant(of: verticalEntry(), matching: find.byType(Scrollable))
        .first);
    expect(state.position.maxScrollExtent, greaterThan(0));
    state.position.jumpTo(math.min(60, state.position.maxScrollExtent));
    await t.pump();
    await t.dragFrom(t.getRect(verticalEntry()).topCenter + const Offset(0, 50),
        const Offset(0, 300));
    await t.pumpAndSettle();
    expect(find.byType(EntrySheetDrag), findsOneWidget);
    expect(t.takeException(), isNull);
    await done(t);
  });
  testWidgets(
      'Inventory is a fourth equal-width account column and opens its actual linked adjustment',
      (t) async {
    final dynamic h = await launch(t);
    final w = h.w as Wallet;
    w.saveReconciliation('a', 90000, today, 'count');
    h.refreshView(() {
      h.tab = 2;
      h.detail = null;
    });
    await t.pumpAndSettle();
    final cells = [
      for (final k in ['open', 'in', 'out', 'adjust'])
        find.byKey(Key('account-flow-a-$k'))
    ];
    for (final c in cells) {
      expect(c, findsOneWidget);
      expect(t.getSize(c).width, closeTo(t.getSize(cells.first).width, .01));
    }
    await t.ensureVisible(cells.last);
    await t.tap(cells.last);
    await t.pumpAndSettle();
    expect(selected(h), [w.list('rcn').single['txId']]);
    await done(t);
  });
  testWidgets(
      'Historical inventory adjustments stay in the opening balance and do not create a current-month adjustment column',
      (t) async {
    final dynamic h = await launch(t);
    final w = h.w as Wallet;
    w.saveReconciliation('a', 90000, '2026-11-20', 'previous month');
    h.refreshView(() {
      h.tab = 2;
      h.detail = null;
    });
    await t.pumpAndSettle();
    expect(find.byKey(const Key('account-flow-a-adjust')), findsNothing);
    final open = find.byKey(const Key('account-flow-a-open'));
    await t.ensureVisible(open);
    await t.tap(open);
    await t.pumpAndSettle();
    expect(selected(h), [w.list('rcn').single['txId']]);
    await done(t);
  });
}
