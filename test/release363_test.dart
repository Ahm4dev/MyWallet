import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/engine.dart';

// Rent budget 1,200 with a prepaid rent account: 1,000 a month on the 25th.
// Other rent spending (maintenance) 100 on the 5th, paid from the bank.
Wallet wallet(DateTime now) {
  walletClock = () => now;
  var c = 0;
  walletIdOverride = () => 'r${c++}';
  final w = Wallet()
    ..s['setup'] = 1
    ..s['live'] = 0
    ..s['bc'] = {'ex': 1};
  w.putAccount(
      {'id': 'bank', 'name': 'Bank', 'type': 'bank', 'cur': 'USD', 'open': 500000});
  w.putAccount({
    'id': 'pre',
    'name': 'Rent',
    'type': 'pre',
    'cur': 'USD',
    'open': 300000,
    'pcat': 'إيجار',
    'amortPlans': [
      {'id': 'plan', 'total': 300000, 'months': 3, 'start': '2026-11-25', 'on': 1}
    ]
  });
  w.putTx({
    'id': 'm', 'type': 'out', 'acc': 'bank', 'amt': 10000, 'date': '2026-12-05',
    'tm': '10:00', 'cat': 'إيجار', 'to': '', 'amt2': 0, 'note': ''
  });
  w.s['bud'] = [
    {'id': 'b', 'cat': 'إيجار', 'amt': 120000, 'cur': 'USD', 'per': 'm'}
  ];
  w.processPlans();
  return w;
}

Data item(Wallet w, String m) =>
    w.budgetItem(w.list('bud').single, m);

void main() {
  test('before its due date the prepaid installment shows apart from the plan',
      () {
    final w = wallet(DateTime(2026, 12, 10, 12));
    final r = item(w, '2026-12');
    expect(r['exPlan'], 100000);
    expect(r['plan'], 20000);
    expect(r['spent'], 10000);
    expect(r['remaining'], 10000);
  });

  test('once due it disappears and joins the actual and the plan', () {
    final w = wallet(DateTime(2026, 12, 26, 12));
    final r = item(w, '2026-12');
    expect(r['exPlan'], 0);
    expect(r['plan'], 120000);
    expect(r['spent'], 110000);
    expect(r['remaining'], 10000); // unchanged by the due date
    expect(r['prepaid'], 100000);
    // On the due day itself it is already due.
    final d = item(wallet(DateTime(2026, 12, 25, 12)), '2026-12');
    expect(d['exPlan'], 0);
    expect(d['spent'], 110000);
  });

  test('past months show it in the actual; future months reserve it', () {
    final w = wallet(DateTime(2026, 12, 10, 12));
    final past = item(w, '2026-11');
    expect(past['exPlan'], 0);
    expect(past['plan'], 120000);
    expect(past['spent'], 100000);
    final next = item(w, '2027-01');
    expect(next['exPlan'], 100000);
    expect(next['plan'], 20000);
    expect(next['spent'], 0);
  });

  test('the projection does not spread a one-off installment over the month',
      () {
    final r = item(wallet(DateTime(2026, 12, 26, 12)), '2026-12');
    // 100 over 26 days → 119.23 for 31 days, plus the 1,000 installment.
    expect(r['forecast'], closeTo(111923, 1));
    expect(r['status'], isNot('ahead'));
  });

  test('without the option prepaid spending counts like any other', () {
    final w = wallet(DateTime(2026, 12, 10, 12))..s['bc'] = {'ex': 0};
    final r = item(w, '2026-12');
    expect(r['exPlan'], 0);
    expect(r['plan'], 120000);
    expect(r['spent'], 10000);
  });

  test('an installment larger than the budget is not an overspend once due',
      () {
    final w = wallet(DateTime(2026, 12, 26, 12));
    w.s['bud'] = [
      {'id': 'b', 'cat': 'إيجار', 'amt': 50000, 'cur': 'USD', 'per': 'm'}
    ];
    final r = item(w, '2026-12');
    // Budget 500, installment 1,000: before the change remaining was
    // max(0, 500 - 1,000) - 100 = -100; it stays so after the due date.
    expect(r['plan'], 100000);
    expect(r['spent'], 110000);
    expect(r['remaining'], -10000);
    final before = item(wallet(DateTime(2026, 12, 10, 12))
      ..s['bud'] = [
        {'id': 'b', 'cat': 'إيجار', 'amt': 50000, 'cur': 'USD', 'per': 'm'}
      ], '2026-12');
    expect(before['remaining'], -10000);
  });
}
