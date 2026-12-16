import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/expense_nature.dart';
import 'package:mywallet_flutter/smart_insights.dart';
import 'package:mywallet_flutter/reference_ui.dart';
import 'reference_ui_test.dart' show ReferenceMemoryStorage;

/// A year of ordinary life (USD cents), today 15 December 2026: each kind of
/// expense behaves the way it does for real people.
Wallet year() {
  var c = 0;
  walletIdOverride = () => 'y${c++}';
  final w = Wallet()
    ..s['setup'] = 1
    ..s['live'] = 0;
  w.putAccount({'id': 'bank', 'name': 'Bank', 'type': 'bank', 'cur': 'USD', 'open': 2000000});
  var i = 0;
  void tx(String type, String cat, int amt, String date) => w.putTx({
        'id': 't${i++}', 'type': type, 'acc': 'bank', 'amt': amt, 'date': date, 'tm': '10:00',
        'cat': cat, 'to': '', 'amt2': 0, 'note': ''
      });
  String d(String m, int day) => '$m-${day.toString().padLeft(2, '0')}';
  final months = [
    for (var k = 12; k >= 1; k--) addMonths('2026-12-01', -k).substring(0, 7)
  ]; // 2025-12 … 2026-11
  for (final m in months) {
    final mm = int.parse(m.substring(5));
    tx('in', 'راتب', 800000, d(m, 1));
    tx('out', 'إيجار', 300000, d(m, 1)); // rent
    for (final day in [3, 10, 17, 24]) {
      tx('out', 'بقالة وسوبر ماركت', 15000, d(m, day)); // weekly groceries
    }
    for (final day in [4, 12, 20]) {
      tx('out', 'مطاعم وكافيهات', 8000, d(m, day)); // three meals out
    }
    // Electricity: higher in summer, and last December a little.
    tx('out', 'كهرباء', mm >= 6 && mm <= 8 ? 45000 : m == '2025-12' ? 30000 : 20000, d(m, 6));
    tx('out', 'اشتراكات', 5000, d(m, 9));
    tx('out', 'مصروفات بنكية', 1500, d(m, 28));
    tx('out', 'نادي', 10000, d(m, 15)); // a custom name; the history tells
  }
  tx('out', 'تعليم', 120000, '2026-01-10'); // school fees, January
  tx('out', 'تعليم', 80000, '2026-09-05');
  tx('out', 'صحة', 5000, '2026-03-11');
  tx('out', 'صحة', 8000, '2026-07-19');
  // December so far.
  tx('in', 'راتب', 800000, '2026-12-01');
  tx('out', 'إيجار', 320000, '2026-12-01'); // the rent went up
  tx('out', 'بقالة وسوبر ماركت', 25000, '2026-12-03'); // bigger baskets
  tx('out', 'بقالة وسوبر ماركت', 25000, '2026-12-10');
  for (final day in [1, 3, 5, 8, 11, 14]) {
    tx('out', 'مطاعم وكافيهات', 8000, d('2026-12', day)); // twice as often
  }
  tx('out', 'كهرباء', 32000, '2026-12-06'); // winter heating, like last year
  tx('out', 'صحة', 40000, '2026-12-07'); // a doctor's visit
  tx('out', 'زكاة وصدقات', 100000, '2026-12-08'); // giving
  tx('out', 'مصروفات بنكية', 1500, '2026-12-02');
  tx('out', 'اشتراكات', 5000, '2026-12-09');
  w.s['bud'] = [
    {'id': 'b1', 'cat': 'بقالة وسوبر ماركت', 'amt': 70000, 'cur': 'USD', 'per': 'm'},
    {'id': 'b2', 'cat': 'إيجار', 'amt': 300000, 'cur': 'USD', 'per': 'm', 'fixed': true},
    {'id': 'b3', 'cat': 'اشتراكات', 'amt': 50000, 'cur': 'USD', 'per': 'm'},
  ];
  w.validate();
  return w;
}

Data fact(List<Data> advice, String kind, [String? cat]) =>
    advice.firstWhere((f) => f['kind'] == kind && (cat == null || f['cat'] == cat));

void main() {
  setUp(() => walletClock = () => DateTime(2026, 12, 15, 12));

  test('knows the nature of each expense, by name or by its history', () {
    final w = year();
    expect(w.natureOf('إيجار'), ExpenseNature.fixed);
    expect(w.natureOf('كهرباء'), ExpenseNature.bill);
    expect(w.natureOf('بقالة وسوبر ماركت'), ExpenseNature.essential);
    expect(w.natureOf('مطاعم وكافيهات'), ExpenseNature.flexible);
    expect(w.natureOf('تعليم'), ExpenseNature.seasonal);
    expect(w.natureOf('صحة'), ExpenseNature.irregular);
    expect(w.natureOf('زكاة وصدقات'), ExpenseNature.giving);
    expect(w.natureOf('مصروفات بنكية'), ExpenseNature.fees);
    // No name to go by: same amount every month, once a month.
    expect(w.natureOf('نادي'), ExpenseNature.fixed);
    expect(ExpenseNature.fromName('Restaurants & cafes'), ExpenseNature.flexible);
  });

  test('judges each expense by its nature, history and budget', () {
    final advice = year().categoryAdvice();
    // Essentials: pace against the budget and a weekly allowance.
    final pace = fact(advice, 'pace', 'بقالة وسوبر ماركت');
    expect(pace['projected'], closeTo(80000, .01)); // 500 + the usual 300 to come
    expect(pace['left'], closeTo(20000, .01));
    expect(pace['weekly'], closeTo(20000 / (17 / 7), 1));
    expect(pace['reason'], 'ticket'); // the same trips, bigger baskets
    // Flexible: above the habit, and why (more often, not dearer).
    final above = fact(advice, 'above', 'مطاعم وكافيهات');
    expect(above['reason'], 'count');
    expect(above['count'], 6);
    expect(above['usualCount'], 2);
    // A bill above its average, but as every winter.
    final bill = fact(advice, 'bill-high', 'كهرباء');
    expect(bill['seasonal'], isTrue);
    expect(bill['sameLastYear'], 30000);
    // A fixed cost that changed.
    final rent = fact(advice, 'fixed-changed', 'إيجار');
    expect(rent['latest'], 320000);
    expect(rent['usual'], 300000);
    // Seasonal: January's school fees are coming.
    final ahead = fact(advice, 'seasonal-ahead', 'تعليم');
    expect(ahead['month'], '2027-01');
    expect(ahead['amount'], 120000);
    // Unplanned, never blamed; bank fees; a budget that is never used.
    expect(fact(advice, 'irregular', 'صحة')['spent'], 40000);
    expect(fact(advice, 'fees', 'مصروفات بنكية')['year'], closeTo(19500, .01));
    expect(fact(advice, 'slack', 'اشتراكات')['recentAvg'], closeTo(5000, .01));
    // Giving is a choice, not a problem; rent and bills are not habits.
    expect(advice.where((f) => f['cat'] == 'زكاة وصدقات'), isEmpty);
    expect(advice.where((f) => f['kind'] == 'above' || f['kind'] == 'below').map((f) => f['cat']),
        everyElement(isIn(['بقالة وسوبر ماركت', 'مطاعم وكافيهات'])));
  });

  test('an essential always over budget points at the budget, not the person', () {
    final w = year();
    w.s['bud'] = [
      {'id': 'b1', 'cat': 'بقالة وسوبر ماركت', 'amt': 45000, 'cur': 'USD', 'per': 'm'}
    ];
    w.validate();
    final over = fact(w.categoryAdvice(), 'over', 'بقالة وسوبر ماركت');
    expect(over['overMonths'], 3);
    expect(over['recentAvg'], closeTo(60000, .01));
  });

  test('a change caused by when a fixed cost was paid is called timing', () {
    final w = year();
    final c = w.changeDrivers(const InsightScope(
        from: '2026-12-01', to: '2026-12-15', previousFrom: '2026-11-01', previousTo: '2026-11-15',
        monthly: true))!;
    final drivers = rows(c['drivers']);
    expect(drivers.map((d) => d['cat']), contains('زكاة وصدقات'));
    expect(drivers.every((d) => d['timing'] == false), isTrue);
    // Rent recorded on the 1st last month but not yet this month: timing.
    w.removeTx(w.transactions.firstWhere((t) => t['cat'] == 'إيجار' && t['date'] == '2026-12-01')['id']);
    final later = w.changeDrivers(const InsightScope(
        from: '2026-12-01', to: '2026-12-15', previousFrom: '2026-11-01', previousTo: '2026-11-15',
        monthly: true))!;
    final rent = rows(later['drivers']).firstWhere((d) => d['cat'] == 'إيجار');
    expect(rent['timing'], isTrue);
  });

  testWidgets('the insights read like an adviser who knows each expense', (t) async {
    await t.pumpWidget(WalletApp(storageOverride: ReferenceMemoryStorage(year()), testMode: true));
    await t.pumpAndSettle();
    final home = t.state(find.byType(WalletHome)) as dynamic;
    home.refreshView(() {
      home.tab = 4;
      home.insightsAll = true;
    });
    await t.pumpAndSettle();
    final card = find.byKey(const Key('smart-insights'));
    await t.scrollUntilVisible(card, 300, scrollable: find.byType(Scrollable).first);
    await t.pumpAndSettle();
    final all = t
        .widgetList<ReferenceMoneyText>(find.descendant(of: card, matching: find.byType(ReferenceMoneyText)))
        .map((e) => e.value.replaceAll(RegExp('[\u2066-\u2069]'), ''))
        .join('\n');
    // ignore: avoid_print
    print(all);
    expect(all, contains('أسبوعيًا لبقية الشهر')); // groceries: planned
    expect(all, contains('متوسط المرة ارتفع')); // …and why
    expect(all, contains('زكاة وصدقات (+1,000 \$، عطاء)'));
    expect(all, isNot(contains('كهرباء بنحو'))); // a bill is not a recurring entry
    expect(all, contains('السبب عدد المرات')); // restaurants: how often
    expect(all, contains('نمط موسمي متوقع')); // electricity in winter
    expect(all, contains('بعد أن كان')); // the rent went up
    expect(all, contains('حدّث بنده في الموازنة'));
    expect(all, contains('استعد لشهر')); // January's school fees
    expect(all, contains('مصروف طارئ بطبيعته')); // health, not blamed
    expect(all, contains('رسومًا بنكية'));
    expect(all, contains('بعد المصروفات الثابتة والفواتير')); // top category is not rent
    expect(all, contains('يوم دفع')); // the highest day was rent day
    expect(all, isNot(contains('زكاة وصدقات أعلى'))); // giving is never a problem
  });
}
