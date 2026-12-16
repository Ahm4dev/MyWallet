import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/smart_insights.dart';
import 'package:mywallet_flutter/reference_ui.dart';
import 'reference_ui_test.dart' show ReferenceMemoryStorage;

/// Smart insights on data with known answers (amounts in cents, USD).
Wallet history({bool bigRent = false, bool fixed = false}) {
  var c = 0;
  walletIdOverride = () => 'h${c++}';
  final w = Wallet()
    ..s['setup'] = 1
    ..s['live'] = 0;
  w.putAccount({'id': 'cash', 'name': 'Cash', 'type': 'cash', 'cur': 'USD', 'open': 100000});
  var i = 0;
  void tx(String type, String cat, int amt, String date) => w.putTx({
        'id': 'x${i++}', 'type': type, 'acc': 'cash', 'amt': amt, 'date': date, 'tm': '10:00',
        'cat': cat, 'to': '', 'amt2': 0, 'note': ''
      });
  for (final m in ['2026-09', '2026-10', '2026-11']) {
    tx('in', 'راتب', 500000, '$m-01');
    tx('out', 'مطاعم', 10000, '$m-05'); // usual: 100 by the 15th
    tx('out', 'اتصالات', 13401, '$m-03'); // a monthly subscription
    tx('out', 'بقالة', 20000, '$m-10'); // usual: 200 by the 15th
  }
  tx('in', 'راتب', 500000, '2026-12-01');
  tx('out', 'مطاعم', 40000, '2026-12-05'); // 4x the usual
  tx('out', 'اتصالات', 13401, '2026-12-03');
  tx('out', 'بقالة', 2000, '2026-12-10'); // well below the usual
  for (var d = 1; d <= 5; d++) {
    tx('out', 'مطاعم', 5000, '2025-12-0$d'); // last December: 250 in all
  }
  if (fixed) {
    for (final m in ['2026-09', '2026-10', '2026-11']) {
      tx('out', 'إيجار', 200000, '$m-02'); // rent, usually on the 2nd
      tx('out', 'تأمينات', 30000, '$m-25'); // insurance, on the 25th
    }
    w.s['bud'] = [
      {'id': 'ins', 'cat': 'تأمينات', 'amt': 30000, 'cur': 'USD', 'per': 'm', 'fixed': true}
    ];
  }
  w.s['goals'] = [
    {'id': 'g1', 'name': 'سيارة', 'target': 100000, 'saved': 40000, 'cur': 'USD'}
  ];
  if (bigRent) {
    w.s['rec'] = [
      {'id': 'rent', 'on': 1, 'type': 'out', 'amt': 2000000, 'acc': 'cash', 'cur': 'USD',
        'cat': 'إيجار', 'per': 'm', 'next': '2026-12-20', 'day': 20}
    ];
  }
  w.validate();
  return w;
}

const december = InsightScope(
    from: '2026-12-01',
    to: '2026-12-15',
    previousFrom: '2026-11-01',
    previousTo: '2026-11-15',
    monthly: true);

void main() {
  setUp(() => walletClock = () => DateTime(2026, 12, 15, 12));

  test('explains the change against the previous period', () {
    final c = history().changeDrivers(december)!;
    expect(c['previousExpense'], 43401);
    expect(c['expense'], 55401);
    expect(c['delta'], 12000);
    final drivers = rows(c['drivers']);
    // Only causes in the same direction as the change.
    expect(drivers.map((d) => d['cat']), ['مطاعم']);
    expect(drivers.first['delta'], 30000);
  });

  test('compares each category with the usual spending to the same day', () {
    final w = history(), h = w.habitAnomalies(december);
    final above = rows(h['above']), below = rows(h['below']);
    expect(above.single['cat'], 'مطاعم');
    expect(above.single['usual'], 10000);
    expect(above.single['excess'], 30000);
    expect(below.single['cat'], 'بقالة');
    expect(below.single['saved'], 18000);
    // Not for multi-month reports.
    expect(rows(w.habitAnomalies(const InsightScope(from: '2026-10-01', to: '2026-12-15'))['above']), isEmpty);
  });

  test('values the saving and relates it to the first open goal', () {
    final w = history(), s = w.savingsChance(w.habitAnomalies(december))!;
    expect(s['amount'], 30000);
    expect((s['goal'] as Map)['name'], 'سيارة');
    expect(s['goalShare'], closeTo(.5, 1e-9)); // 300 of the 600 left
  });

  test('finds monthly charges that are not recurring entries', () {
    final f = history().fixedCosts();
    final c = rows(f['candidates']);
    expect(c.map((e) => e['cat']), contains('اتصالات'));
    expect(c.firstWhere((e) => e['cat'] == 'اتصالات')['amount'], closeTo(13401, .01));
    expect(f['usualIncome'], 500000);
    // Registering it as a recurring entry stops the suggestion.
    final w = history();
    w.s['rec'] = [
      {'id': 'tel', 'on': 1, 'type': 'out', 'amt': 13401, 'acc': 'cash', 'cur': 'USD',
        'cat': 'اتصالات', 'per': 'm', 'next': '2027-01-03', 'day': 3}
    ];
    expect(rows(w.fixedCosts()['candidates']).map((e) => e['cat']), isNot(contains('اتصالات')));
  });

  test('compares with the same month last year', () {
    final y = history().lastYear(december)!;
    expect(y['previous'], 25000);
    expect(y['delta'], 30401);
    expect(y['cat'], 'مطاعم');
  });

  test('cash forecast adds up and finds a shortfall day', () {
    final w = history(), f = w.cashForecast()!;
    expect(n(f['end']), closeTo(n(f['start']) + n(f['incoming']) - n(f['expected']), 1));
    expect(f['shortDay'], isNull);
    final tight = history(bigRent: true).cashForecast()!;
    expect(tight['shortDay'], '2026-12-20');
    expect(n(tight['lowest']), lessThan(0));
  });

  testWidgets('the reports page shows the insights, most important first', (t) async {
    await t.pumpWidget(WalletApp(storageOverride: ReferenceMemoryStorage(history(bigRent: true)), testMode: true));
    await t.pumpAndSettle();
    final home = t.state(find.byType(WalletHome)) as dynamic;
    home.refreshView(() => home.tab = 4);
    await t.pumpAndSettle();
    final card = find.byKey(const Key('smart-insights'));
    await t.scrollUntilVisible(card, 300, scrollable: find.byType(Scrollable).first);
    await t.pumpAndSettle();
    String text(int i) => t
        .widget<ReferenceMoneyText>(find.descendant(
            of: find.byKey(ValueKey('insight-$i')), matching: find.byType(ReferenceMoneyText)))
        .value;
    expect(text(0), contains('قد لا تكفي السيولة')); // the shortfall comes first
    expect(text(0), contains('20 ديسمبر')); // the app's digits
    final all = [for (var i = 0; i < 5; i++) text(i)].join('\n');
    expect(all, contains('المصروفات أعلى بـ'));
    expect(all, contains('أعلى من عادتك'));
    // More than five: the rest behind a button.
    await t.ensureVisible(find.byKey(const Key('insights-more')));
    await t.tap(find.byKey(const Key('insights-more')));
    await t.pumpAndSettle();
    expect(home.insightsAll, isTrue);
    expect(find.textContaining('يتكرر كل شهر', findRichText: true), findsWidgets);
    expect(find.textContaining('من المتبقي لهدف', findRichText: true), findsOneWidget);
  });

  test('recognises fixed monthly costs and where they stand this month', () {
    final items = history(fixed: true).fixedItems();
    final rent = items.firstWhere((i) => i['cat'] == 'إيجار'),
        insurance = items.firstWhere((i) => i['cat'] == 'تأمينات');
    expect(rent['amount'], closeTo(200000, .01));
    expect(rent['day'], 2);
    expect(rent['due'], isTrue);
    expect(rent['late'], isTrue); // the 15th, usually paid on the 2nd
    expect(insurance['source'], 'budget');
    expect(insurance['day'], 25);
    expect(insurance['due'], isTrue);
    expect(insurance['late'], isFalse);
    // Paying the rent clears it.
    final w = history(fixed: true);
    w.putTx({'id': 'rent12', 'type': 'out', 'acc': 'cash', 'amt': 200000, 'date': '2026-12-14',
      'tm': '10:00', 'cat': 'إيجار', 'to': '', 'amt2': 0, 'note': ''});
    final paid = w.fixedItems().firstWhere((i) => i['cat'] == 'إيجار');
    expect(paid['due'], isFalse);
    expect(paid['late'], isFalse);
  });

  test('fixed costs are left out of the habit comparison', () {
    final h = history(fixed: true).habitAnomalies(december);
    final cats = [...rows(h['above']), ...rows(h['below'])].map((e) => e['cat']);
    expect(cats, isNot(contains('إيجار'))); // unpaid rent is not "spent less"
    expect(cats, isNot(contains('تأمينات')));
  });

  test('the cash forecast counts the fixed costs still due once', () {
    final f = history(fixed: true).cashForecast()!;
    expect(f['fixedOut'], closeTo(230000, .01)); // rent 2,000 + insurance 300
    expect(n(f['end']), closeTo(n(f['start']) + n(f['incoming']) - n(f['expected']), 1));
  });

  testWidgets('the late fixed cost shows as an insight', (t) async {
    await t.pumpWidget(WalletApp(storageOverride: ReferenceMemoryStorage(history(fixed: true)), testMode: true));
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
        .map((e) => e.value)
        .join('\n');
    expect(all, contains('لم يُسجَّل هذا الشهر، وعادةً يُدفع حول يوم 2'));
    expect(all, contains('متبقٍ من المصروفات الثابتة'));
  });
}
