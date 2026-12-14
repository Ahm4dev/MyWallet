import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/services.dart';

Wallet fixture() {
  final w = Wallet();
  w.s['rates'] = {'USD': 1, 'EGP': 50, 'SAR': 3.75, 'KWD': .307};
  w.s['accs'] = [
    {'id': 'a', 'name': 'Cash', 'type': 'cash', 'cur': 'USD', 'open': 100000},
    {'id': 'b', 'name': 'Bank', 'type': 'bank', 'cur': 'EGP', 'open': 500000}
  ];
  return w;
}

void main() {
  test('original forbids a transaction currency different from its account',
      () {
    final w = fixture();
    expect(
        () => w.putTx({
              'id': 'fx',
              'type': 'out',
              'acc': 'b',
              'cur': 'USD',
              'amt': 200,
              'date': today,
              'cat': 'أخرى'
            }),
        throwsStateError);
    expect(w.transactions, isEmpty);
  });
  test('new amounts round to the currency precision', () {
    final w = fixture();
    w.putTx({
      'id': 'round',
      'type': 'out',
      'acc': 'a',
      'amt': 100.6,
      'date': today,
      'cat': 'أخرى'
    });
    expect(w.transactions.single['amt'], 101);
    expect(w.transactions.single['av'], 101);
  });

  test('historical position uses cutoff balances and gold purchase dates', () {
    final w = fixture();
    w.s['gold'] = {'c': 'USD', 'p': 100};
    w.buyGold({
      'id': 'l',
      'g': 10,
      'k': 24,
      'd': '2090-01-01',
      'p': 100,
      'cost': 100000,
      'costCur': 'USD'
    }, null);
    expect(w.wealth('2020-01-01'), 110000);
  });
  test('unlinking an installment marks it skipped and prevents duplication',
      () {
    final w = fixture();
    w.putAccount({
      'id': 'p',
      'name': 'Prepaid',
      'type': 'pre',
      'cur': 'USD',
      'open': 10000,
      'pcat': 'إيجار',
      'amortPlans': [
        {'id': 'p1', 'months': 1, 'total': 10000, 'start': today, 'on': 1}
      ]
    });
    w.processPlans();
    w.unlink(w.transactions.single['id']);
    expect(w.processPlans(), 0);
    expect(w.transactions.length, 1);
    expect(w.balance(w.account('p')!), 0);
  });
  test('unlinking reconciliation removes its matching control record', () {
    final w = fixture();
    w.reconcile(w.account('a')!, 80000, today, 'Count');
    w.unlink(w.transactions.single['id']);
    expect(w.list('rcn'), isEmpty);
    expect(w.balance(w.account('a')!), 80000);
  });

  test('calculator handles precedence, negatives and invalid input', () {
    expect(calculate('(100+20)*3-50/2'), 335);
    expect(calculate('-5+2'), -3);
    expect(() => calculate('1/0'), throwsFormatException);
    expect(() => calculate('1+'), throwsFormatException);
  });
  test(
      'original JavaScript engine: balances, savings, reporting and four budget modes',
      () {
    final f = jsonDecode(File('test/original_fixture.json').readAsStringSync());
    final oldClock = walletClock;
    walletClock = () => DateTime.parse(f['asOf']);
    addTearDown(() => walletClock = oldClock);
    final w = Wallet.decode(f['input']);
    for (final b in f['balance']) {
      expect(w.balance(w.account(b[0])!), closeTo(n(b[1]), .000001));
    }
    for (final b in f['reserved']) {
      expect(w.reserved(w.account(b[0])!), closeTo(n(b[1]), .000001));
    }
    final m = w.month(f['month']);
    expect(m['income'], closeTo(n(f['monthly']['i']), .00001));
    expect(m['expense'], closeTo(n(f['monthly']['o']), .00001));
    for (final mode in f['budget']) {
      w.s['bc'] = {'ex': mode['ex'], 'dm': mode['dm']};
      final actual = w.budget(f['month']);
      for (final k in ['plan', 'spent', 'remaining']) {
        expect(n(actual[k]), closeTo(n(mode[k]), .00001),
            reason: '$k mode $mode');
      }
      for (final item in mode['items']) {
        final b = w.list('bud').firstWhere((b) => b['id'] == item['id']);
        final r = w.budgetItem(b, f['month']);
        for (final k in ['plan', 'spent', 'remaining', 'prepaid']) {
          expect(n(r[k]), closeTo(n(item[k]), .00001), reason: 'item $k');
        }
      }
    }
  });
  test('transfer preserves total value and credits destination amount', () {
    final w = fixture();
    final before = w.available();
    w.putTx({
      'id': 't',
      'type': 'tr',
      'acc': 'a',
      'to': 'b',
      'amt': 10000,
      'date': today,
      'cat': ''
    });
    expect(w.balance(w.account('a')!), 90000);
    expect(w.balance(w.account('b')!), 1000000);
    expect(w.available(), closeTo(before, .00001));
  });
  test('future movement does not alter today balance', () {
    final w = fixture();
    w.putTx({
      'id': 'f',
      'type': 'out',
      'acc': 'a',
      'amt': 10000,
      'cat': 'أخرى',
      'date': '2099-01-01'
    });
    expect(w.balance(w.account('a')!), 100000);
    expect(w.month('2099-01')['expense'], 0);
  });
  test('historical FX snapshot survives changes in live rates', () {
    final w = fixture();
    w.putTx({
      'id': 't',
      'type': 'out',
      'acc': 'b',
      'amt': 50000,
      'date': today,
      'cat': 'أخرى'
    });
    final t = w.transactions.first;
    expect(w.txBase(t), 1000);
    w.s['rates']['EGP'] = 100;
    expect(w.txBase(t), 1000);
  });
  test('missing rate raises an error instead of assuming 1:1', () {
    final w = fixture();
    expect(() => w.convert(100, 'EUR', 'USD'), throwsStateError);
  });
  test('income next-month attribution is independent of cash date', () {
    final w = fixture();
    final date = '$monthNow-01';
    w.putTx({
      'id': 'i',
      'type': 'in',
      'acc': 'a',
      'amt': 10000,
      'date': date,
      'cat': 'راتب',
      'incomeMonthOffset': 1
    });
    expect(w.balance(w.account('a')!), 110000);
    expect(w.month(monthNow)['income'], 0);
    expect(w.month(addMonths(date, 1).substring(0, 7))['income'], 10000);
  });
  test('reserved savings capped at current balance, not a ledger transaction',
      () {
    final w = fixture();
    final a = w.account('a')!;
    w.setSavings(a, 50000, today);
    expect(w.transactions, isEmpty);
    expect(w.available(), 60000);
    w.putTx({
      'id': 't',
      'type': 'out',
      'acc': 'a',
      'amt': 80000,
      'date': today,
      'cat': 'أخرى'
    });
    expect(w.reserved(w.account('a')!), 20000);
  });
  test('goal allocation cannot exceed actual savings across goals', () {
    final w = fixture();
    w.setSavings(w.account('a')!, 10000, today);
    w.allocateGoal(
        {'id': 'g', 'name': 'G', 'cur': 'USD', 'target': 20000}, 7000);
    expect(
        () => w.allocateGoal({'id': 'g2', 'cur': 'USD', 'target': 10000}, 4000),
        throwsStateError);
  });
  test('debts change cash without entering income or expenses', () {
    final w = fixture();
    w.newDebt({
      'id': 'd',
      'who': 'Person',
      'dir': 'out',
      'amt': 10000,
      'cur': 'USD',
      'date': today
    }, 'a');
    expect(w.balance(w.account('a')!), 90000);
    expect(w.month(monthNow)['expense'], 0);
    w.repay(w.list('debts').first, 4000, 'a', today);
    expect(w.balance(w.account('a')!), 94000);
    expect(w.list('debts').first['paid'], 4000);
    expect(w.month(monthNow)['income'], 0);
  });
  test('reconciliation is excluded from income and expenses', () {
    final w = fixture();
    w.reconcile(w.account('a')!, 80000, today, 'Count');
    expect(w.balance(w.account('a')!), 80000);
    expect(w.month(monthNow)['expense'], 0);
    expect(w.list('rcn').single['diff'], -20000);
  });
  test('currency rounding uses original units, including three decimals', () {
    expect(moneyRound(123.45678, 'KWD'), 123.5);
    expect(moneyRound(-123.45678, 'KWD'), -123.5);
    expect(moneyRound(12345, 'JPY'), 12300);
    expect(amount('١٢٣٫٤٥'), 12345);
  });
  test(
      'prepaid installments preserve all minor units, including last remainder',
      () {
    final w = fixture();
    final a = {'id': 'p', 'cur': 'KWD', 'type': 'pre'};
    final p = {'total': 100.1, 'months': 3, 'start': '2026-01-31'};
    final total =
        List.generate(3, (i) => w.planAmount(p, i, a)).reduce((a, b) => a + b);
    expect(total, closeTo(100.1, 1e-9));
    expect(w.planDate(p, 1), '2026-02-28');
    expect(w.planDate(p, 2), '2026-03-31');
  });
  test('prepaid processing is idempotent and recognizes expense once', () {
    final w = fixture();
    w.putAccount({
      'id': 'p',
      'name': 'Prepaid',
      'cur': 'USD',
      'type': 'pre',
      'open': 10001,
      'pcat': 'إيجار',
      'amortPlans': [
        {'id': 'plan', 'total': 10001, 'months': 1, 'start': today, 'on': 1}
      ]
    });
    expect(w.processPlans(), 1);
    expect(w.processPlans(), 0);
    expect(w.balance(w.account('p')!), 0);
    expect(w.month(monthNow)['expense'], 10001);
  });
  test('recurring processing is idempotent and honors original day', () {
    final w = fixture();
    w.s['rec'] = [
      {
        'id': 'r',
        'on': 1,
        'type': 'in',
        'amt': 100,
        'acc': 'a',
        'cur': 'USD',
        'cat': 'راتب',
        'per': 'm',
        'next': today,
        'day': 31
      }
    ];
    expect(w.processRecurring(), 1);
    expect(w.processRecurring(), 0);
    expect(w.transactions.length, 1);
    expect(w.list('rec').first['next'], addMonthsWithDay(today, 1, 31));
  });
  test('gold sale reduces weight, updates cash and stays outside income', () {
    final w = fixture();
    w.s['gold'] = {'c': 'USD', 'p': 100};
    w.buyGold({
      'id': 'lot',
      'd': today,
      'g': 10,
      'k': 21,
      'p': 100,
      'cost': 87500,
      'costCur': 'USD'
    }, null);
    w.sellGold('lot', 2, 20000, 'a', today, 'Sale');
    final gold = w.accounts.firstWhere((a) => a['type'] == 'gold');
    expect(w.remainingGold(rows(gold['lots']).first), 8);
    expect(w.balance(w.account('a')!), 120000);
    expect(w.month(monthNow)['income'], 0);
    expect(() => w.sellGold('lot', 9, 10000, 'a', today, ''), throwsStateError);
  });
  test('invalid duplicate IDs and orphan transfers are rejected', () {
    final w = fixture();
    w.s['accs'] = [...w.accounts, w.accounts.first];
    expect(w.validate, throwsStateError);
    final x = fixture();
    expect(
        () => x.putTx({
              'id': 't',
              'type': 'tr',
              'acc': 'a',
              'to': 'missing',
              'amt': 100,
              'date': today
            }),
        throwsStateError);
  });
  test('native JSON envelope roundtrips without dropping linked metadata', () {
    final w = fixture();
    w.s['unknownFutureField'] = {'value': 17};
    final copy = Wallet.decode({'ts': 123, 'd': jsonEncode(w.s)});
    expect(copy.s, w.s);
  });
  test('atomic storage roundtrip and corrupt file protection', () async {
    final dir = await Directory.systemTemp.createTemp('wallet-test-');
    try {
      final store = Storage(dir);
      final w = fixture();
      await store.save(w);
      expect((await store.load()).s, w.s);
      await store.file.writeAsString('{invalid');
      await expectLater(store.load(), throwsFormatException);
      expect(await store.file.readAsString(), '{invalid');
    } finally {
      await dir.delete(recursive: true);
    }
  });
  test('PBKDF2 PIN authentication rejects a wrong PIN', () async {
    final state = await Security.setup('123456');
    expect(await Security.verify('123456', state), true);
    expect(await Security.verify('654321', state), false);
  });
}
