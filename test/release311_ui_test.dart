import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/reference_forms.dart';
import 'package:mywallet_flutter/reference_ui.dart';
import 'package:mywallet_flutter/review_queries.dart';
import 'ui_sweep_test.dart' as sweep;

Future<dynamic> open(WidgetTester tester, Wallet w) async {
  walletClock = () => DateTime(2026, 12, 23, 14, 30);
  tester.view.physicalSize = const Size(393, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(() => walletClock = DateTime.now);
  await sweep.loadFonts(tester);
  await tester.pumpWidget(
      WalletApp(storageOverride: sweep.memoryStorage(w), testMode: true));
  await tester.pumpAndSettle();
  return tester.state(find.byType(WalletHome));
}

Future<void> close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 10));
}

void main() {
  testWidgets('repeating an entry makes a new one dated now', (tester) async {
    final h = await open(tester, sweep.sampleWallet('ar', 'light'));
    final before = (h.w as Wallet).transactions,
        source = before.firstWhere((t) => t['note'] == 'Uber 25');
    h.refreshView(() => h.tab = 1);
    await tester.pumpAndSettle();
    await tester.longPress(find.byKey(ValueKey('row-tx-${source['id']}')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تكرار بتاريخ اليوم'));
    await tester.pumpAndSettle();
    expect(find.text('حفظ'), findsOneWidget);
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    final after = (h.w as Wallet).transactions;
    expect(after, hasLength(before.length + 1));
    final made = after.firstWhere((t) => before.every((b) => b['id'] != t['id']));
    for (final k in ['type', 'amt', 'acc', 'cat', 'note']) {
      expect(made[k], source[k]);
    }
    expect(made['date'], '2026-12-23');
    expect(made['tm'], '14:30');
    expect(after.firstWhere((t) => t['id'] == source['id'])['date'], '2026-12-22');
    await close(tester);
  });

  testWidgets('entries that belong to a record are not offered for repeating',
      (tester) async {
    final w = sweep.sampleWallet('ar', 'light');
    w.newDebt({'id': 'x', 'who': 'سعد', 'dir': 'out', 'amt': 1000, 'cur': 'SAR', 'date': '2026-12-22'}, 'bank');
    final id = w.transactions.firstWhere((t) => t['debtId'] == 'x')['id'];
    final h = await open(tester, w);
    h.refreshView(() => h.tab = 1);
    await tester.pumpAndSettle();
    await tester.longPress(find.byKey(ValueKey('row-tx-$id')));
    await tester.pumpAndSettle();
    expect(find.text('تعديل'), findsOneWidget);
    expect(find.text('تكرار بتاريخ اليوم'), findsNothing);
    await close(tester);
  });

  testWidgets('the most used category comes first and is the starting one',
      (tester) async {
    final w = sweep.sampleWallet('ar', 'light');
    final h = await open(tester, w);
    h.transactionForm();
    await tester.pumpAndSettle();
    // In 180 days: 7 transport entries, 7 "other"; the page order breaks ties.
    final chips = tester
        .widgetList<EntryChoice>(find.byType(EntryChoice))
        .map((c) => (c.label, c.selected))
        .toList();
    final at = chips.indexWhere((c) => c.$1.contains('مواصلات')),
        other = chips.indexWhere((c) => c.$1.contains('أخرى')),
        unused = chips.indexWhere((c) => c.$1.contains('بقالة'));
    expect(at, isNonNegative);
    expect(at, lessThan(unused));
    expect(other, lessThan(unused));
    expect(chips[at < other ? at : other].$2, isTrue);
    await close(tester);
  });

  testWidgets('the month summary repeats income only without the green card',
      (tester) async {
    final h = await open(tester, sweep.sampleWallet('ar', 'light'));
    // Once in the green card and once in the chart key.
    expect(find.text('إيرادات'), findsNWidgets(2));
    await h.change(() {
      final w = h.w as Wallet;
      w.s['home'] = [
        for (final c in rows(w.s['home'])) {...c, if (c['k'] == 'hero') 'on': 0}
      ];
    });
    await tester.pumpAndSettle();
    expect(find.text('إيرادات'), findsNWidgets(2));
    expect(find.text('صافي الإيرادات والمصروفات'), findsOneWidget);
    await close(tester);
  });

  testWidgets('empty pages have one add button', (tester) async {
    final w = Wallet();
    w.s.addAll({'setup': 1, 'live': 0, 'base': 'SAR', 'lang': 'ar', 'rates': {'USD': 1, 'SAR': 3.75}});
    final h = await open(tester, w);
    expect(find.textContaining('+ حساب'), findsOneWidget);
    expect(find.text('+ إضافة حساب'), findsNothing);
    for (final (page, own) in [('rec', '+ إضافة حركة متكررة'), ('debt', '+ إضافة حق أو التزام')]) {
      h.openDynamic('x', () => h.secondaryPage(page) as List<Widget>);
      await tester.pumpAndSettle();
      expect(find.text(own), findsOneWidget);
      expect(find.text('+ إضافة'), findsNothing);
      Navigator.of(tester.element(find.text(own))).pop();
      await tester.pumpAndSettle();
    }
    await close(tester);
  });

  test('every cash flow line has an icon', () {
    walletClock = () => DateTime(2026, 12, 23, 14, 30);
    addTearDown(() => walletClock = DateTime.now);
    final w = sweep.sampleWallet('ar', 'light');
    w.newDebt({'id': 'x', 'who': 'سعد', 'dir': 'out', 'amt': 1000, 'cur': 'SAR', 'date': '2026-12-22'}, 'bank');
    final d = w.cashFlowDetails('2026-12-01', '2026-12-31',
        categoryIcon: (name, type) => '$name|$type');
    for (final side in ['in', 'out']) {
      expect((d[side] as Map), isNotEmpty);
      expect((d['icons'][side] as Map).keys, containsAll((d[side] as Map).keys));
    }
    expect(d['icons']['out']['مواصلات'], 'مواصلات|out');
    expect(d['icons']['out']['سلف ممنوحة'], '🤝');
  });

  testWidgets('a currency shows its full balance and two equal tiles',
      (tester) async {
    final w = sweep.sampleWallet('ar', 'light');
    w.setSavings(w.account('bank')!, 2500000, '2026-12-22');
    final h = await open(tester, w);
    h.refreshView(() => h.tab = 2);
    await tester.pumpAndSettle();
    final total = w.balance(w.account('bank')!) + w.balance(w.account('cash')!);
    expect(
        tester
            .widget<ReferenceMoneyText>(
                find.byKey(const ValueKey('currency-total-SAR')))
            .value,
        h.fmt(total, 'SAR'));
    expect(find.byKey(const ValueKey('currency-total-EGP')), findsOneWidget);
    final free = find.byKey(const ValueKey('purpose-متاح')),
        kept = find.byKey(const ValueKey('purpose-مجنب للادخار'));
    // Once for the currency and once for the account itself.
    expect(free, findsNWidgets(2));
    for (var i = 0; i < 2; i++) {
      expect(tester.getSize(free.at(i)), tester.getSize(kept.at(i)));
      expect(tester.getTopLeft(free.at(i)).dy, tester.getTopLeft(kept.at(i)).dy);
    }
    await close(tester);
  });
}
