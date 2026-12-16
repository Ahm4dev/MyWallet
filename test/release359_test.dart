import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/financial_advisor.dart';
import 'package:mywallet_flutter/smart_insights.dart';
import 'reference_ui_test.dart' show ReferenceMemoryStorage;
import 'release358_test.dart' show year;

/// The year of release358, plus everything an adviser must read: a loan two
/// installments from the end, money owed both ways, a prepaid insurance about
/// to end, an accrued bill, a goal with a date and freelance income still due.
Wallet life() {
  final w = year();
  var i = 0;
  void tx(Data t) => w.putTx({
        'id': 'l${i++}', 'tm': '10:00', 'to': '', 'amt2': 0, 'note': '', ...t
      });
  for (final m in ['2026-09', '2026-10', '2026-11']) {
    tx({'type': 'in', 'acc': 'bank', 'amt': 100000, 'date': '$m-20', 'cat': 'أعمال حرة'});
  }
  w.putAccount({
    'id': 'ins', 'name': 'تأمين السيارة', 'type': 'pre', 'cur': 'USD', 'open': 240000,
    'pcat': 'تأمينات',
    'amortPlans': [
      {'id': 'pi', 'months': 12, 'total': 240000, 'start': '2026-02-10', 'on': 1}
    ]
  });
  w.processPlans();
  w.putAccount({'id': 'net', 'name': 'فاتورة الإنترنت', 'type': 'acr', 'cur': 'USD', 'open': 0, 'pcat': 'اتصالات'});
  tx({'type': 'out', 'acc': 'net', 'amt': 25000, 'date': '2026-11-20', 'cat': 'اتصالات'});
  w.s['debts'] = [
    {'id': 'car', 'who': 'قرض السيارة', 'dir': 'in', 'amt': 1200000, 'paid': 1000000, 'cur': 'USD',
      'date': '2026-01-15', 'plan': {'n': 12, 'start': '2026-02-20', 'every': 'm'}},
    {'id': 'ahmad', 'who': 'أحمد', 'dir': 'out', 'amt': 50000, 'paid': 0, 'cur': 'USD',
      'date': '2026-10-01', 'due': '2026-12-01'},
    {'id': 'khaled', 'who': 'خالد', 'dir': 'in', 'amt': 30000, 'paid': 0, 'cur': 'USD',
      'date': '2026-11-01', 'due': '2026-12-10'},
  ];
  w.s['goals'] = [
    {'id': 'g', 'name': 'سيارة جديدة', 'target': 3000000, 'saved': 500000, 'cur': 'USD', 'date': '2027-04-01'}
  ];
  w.validate();
  return w;
}

Data fact(Data model, String kind) =>
    rows(model['items']).firstWhere((f) => f['kind'] == kind);

void main() {
  setUp(() => walletClock = () => DateTime(2026, 12, 15, 12));

  test('reads rights and obligations with their schedules', () {
    final m = life().advisor();
    final overdue = fact(m, 'payable-overdue');
    expect(overdue['group'], 'alert');
    expect(overdue['who'], 'خالد');
    expect(overdue['late'], 5);
    final owed = fact(m, 'receivable-overdue');
    expect(owed['who'], 'أحمد');
    expect(owed['late'], 14);
    final ending = fact(m, 'debt-ending');
    expect(ending['left'], 2);
    expect(ending['monthly'], 100000);
    expect(ending['end'], '2027-01-20');
    final events = rows(m['timeline']);
    expect(events.any((e) => e['kind'] == 'installment-out' && e['date'] == '2026-12-20' && e['amount'] == -100000), isTrue);
    expect(events.first['overdue'], isTrue); // overdue first
    expect(m['debts']['payable'], 230000);
  });

  test('reads prepaid and accrued expenses', () {
    final m = life().advisor();
    final pre = fact(m, 'prepaid-ending');
    expect(pre['end'], '2027-02-10'); // coverage runs to the month after the last share
    expect(pre['renewal'], 240000);
    final acr = fact(m, 'accrued');
    expect(acr['amount'], 25000);
    expect(rows(acr['items']).single['since'], '2026-11-20');
    final h = m['headline'] as Map;
    expect(h['amortMonth'], 20000); // December's share, no cash
    expect(h['accrued'], 25000);
    expect(h['freeEnd'], closeTo(n(h['cashEnd']) - 25000, .01));
    // Insurance is consumed from the prepaid account: never "late".
    expect(rows(m['items']).where((f) => f['cat'] == 'تأمينات' && f['kind'] == 'fixed-late'), isEmpty);
  });

  test('expects usual income, and plans the month from all of it', () {
    final m = life().advisor();
    final events = rows(m['timeline']);
    final freelance = events.firstWhere((e) => e['kind'] == 'income-expected');
    expect(freelance['label'], 'أعمال حرة');
    expect(freelance['date'], '2026-12-20');
    expect(freelance['amount'], 100000);
    final h = m['headline'] as Map;
    // Projected saving = income (received + expected) − spending (so far +
    // what is still to come).
    expect(n(h['saving']), closeTo(n(h['income']) - n(h['expense']), .01));
    expect(n(h['income']), closeTo(800000 + 100000, .01));
    // Cash: today, then the dated flows and the usual daily spending.
    expect(n(h['committed']), greaterThanOrEqualTo(100000 + 30000)); // installment + Khaled
  });

  test('a goal with a date is measured against the usual saving', () {
    final g = fact(life().advisor(), 'goal-gap');
    expect(g['name'], 'سيارة جديدة');
    expect(g['months'], 4);
    expect(g['need'], closeTo(2500000 / 4, 1));
    expect(n(g['gap']), greaterThan(0));
  });

  test('a past month gets a review, not a forecast', () {
    final r = life().advisorReview(const InsightScope(
        from: '2026-11-01', to: '2026-11-30', previousFrom: '2026-10-01', previousTo: '2026-10-31',
        monthly: true));
    expect((r['headline'] as Map)['status'], 'review');
    expect(rows(r['items']).map((f) => f['kind']), contains('review-shape'));
    expect(rows(r['items']).map((f) => f['kind']), contains('review-budget'));
  });

  testWidgets('the card reads like an adviser, in both languages', (t) async {
    for (final lang in ['ar', 'en']) {
      await t.pumpWidget(WalletApp(
          key: ValueKey(lang), storageOverride: ReferenceMemoryStorage(life()..s['lang'] = lang), testMode: true));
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
      expect(t.takeException(), isNull);
      final texts = [
        for (final e in find.descendant(of: card, matching: find.byWidgetPredicate((w) => w is RichText)).evaluate())
          (e.widget as RichText).text.toPlainText().replaceAll(RegExp('[\\u2066-\\u2069]'), '')
      ].join('\n');
      // ignore: avoid_print
      print('==== $lang\n$texts');
      if (lang == 'ar') {
        expect(texts, contains('متوقع أن تنهي'));
        expect(texts, contains('يحتاج انتباهك'));
        expect(texts, contains('القادم خلال 30 يومًا'));
        expect(texts, contains('خالد'));
        expect(texts, contains('أحمد متأخر في سداد'));
        expect(texts, contains('تنتهي تغطية «تأمين السيارة»'));
        expect(texts, contains('مصروفات مستحقة لم تُسدد'));
        expect(texts, contains('يتبقى قسطان على قرض السيارة'));
        expect(texts, contains('هدف «سيارة جديدة» يحتاج'));
        expect(texts, contains('استهلاكًا من مصروفات مقدمة'));
      }
    }
  });

  test('a new wallet with no history gets a calm, correct verdict', () {
    walletIdOverride = null;
    final w = Wallet()
      ..s['setup'] = 1
      ..s['live'] = 0;
    w.putAccount({'id': 'c', 'name': 'Cash', 'type': 'cash', 'cur': 'USD', 'open': 50000});
    w.putTx({'id': 'a', 'type': 'out', 'acc': 'c', 'amt': 2000, 'date': '2026-12-14', 'tm': '10:00',
      'cat': 'بقالة وسوبر ماركت', 'to': '', 'amt2': 0, 'note': ''});
    w.validate();
    final m = w.advisor();
    final h = m['headline'] as Map;
    expect(h['cash'], 48000);
    expect(h['shortDay'], isNull);
    // Nothing to judge yet: no habit, budget or goal noise.
    expect(rows(m['items']).where((f) => f['group'] == 'alert'), isEmpty);
  });

  test('stays fast on years of data', () {
    walletIdOverride = null;
    final w = Wallet()
      ..s['setup'] = 1
      ..s['live'] = 0;
    w.putAccount({'id': 'b', 'name': 'Bank', 'type': 'bank', 'cur': 'USD', 'open': 10000000});
    final list = <Data>[];
    var k = 0;
    const cats = ['بقالة وسوبر ماركت', 'مطاعم وكافيهات', 'مواصلات', 'تسوق', 'فواتير', 'صحة'];
    for (var m = 0; m < 60; m++) {
      final month = addMonths('2022-01-01', m).substring(0, 7);
      list.add({'id': 's$m', 'type': 'in', 'acc': 'b', 'amt': 900000, 'av': 900000, 'cur': 'USD',
        'date': '$month-01', 'tm': '09:00', 'cat': 'راتب', 'to': '', 'amt2': 0, 'note': ''});
      for (var d = 0; d < 150; d++) {
        list.add({'id': 'x${k++}', 'type': 'out', 'acc': 'b', 'amt': 1000 + d * 37 % 5000,
          'av': 1000 + d * 37 % 5000, 'cur': 'USD',
          'date': '$month-${(d % 28 + 1).toString().padLeft(2, '0')}', 'tm': '10:00',
          'cat': cats[d % cats.length], 'to': '', 'amt2': 0, 'note': ''});
      }
    }
    w.s['tx'] = list;
    final watch = Stopwatch()..start();
    w.readScope(() => w.advisor());
    // ignore: avoid_print
    print('advisor on ${list.length} transactions: ${watch.elapsedMilliseconds} ms');
    expect(watch.elapsedMilliseconds, lessThan(3000));
  });
}
