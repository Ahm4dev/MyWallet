import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/number_pad.dart';
import 'package:mywallet_flutter/transaction_editor.dart';
import 'reference_ui_test.dart' show ReferenceMemoryStorage;
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/gold_piece.dart';
import 'package:mywallet_flutter/goal_templates.dart';
import 'package:mywallet_flutter/review_queries.dart';
import 'package:mywallet_flutter/integrity.dart';

Wallet wallet() {
  walletClock = () => DateTime(2026, 12, 18, 14, 35);
  var c = 0;
  walletIdOverride = () => 'r${c++}';
  final w = Wallet()
    ..s['setup'] = 1
    ..s['live'] = 0
    ..s['bc'] = {'ex': 1};
  w.putAccount({
    'id': 'bank', 'name': 'Bank', 'type': 'bank', 'cur': 'USD', 'open': 3000000
  });
  w.putAccount({
    'id': 'cash', 'name': 'Cash', 'type': 'cash', 'cur': 'USD', 'open': 100000
  });
  return w;
}

// Gold savings 50,000, cash savings 20,000; a car goal of 100,000 and a
// furniture goal of 30,000.
Wallet savings() {
  final w = wallet();
  w.s['accs'].add({
    'id': 'gold', 'name': 'Gold', 'type': 'gold', 'cur': 'USD', 'open': 0,
    'lots': [
      {'id': 'l', 'n': 'سبيكة', 'g': 500, 'k': 24, 'p': 4000000,
        'd': '2026-01-01', 'sales': <Data>[]}
    ]
  });
  w.s['gold'] = {'p': 100, 'c': 'USD'};
  w.setSavings(w.account('bank')!, 2000000, '2026-12-01');
  w.commitGoals([
    {'id': 'car', 'name': 'سيارة', 'cur': 'USD', 'target': 10000000,
      'saved': 0, 'date': '', 'note': ''},
    {'id': 'home', 'name': 'أثاث', 'cur': 'USD', 'target': 3000000,
      'saved': 0, 'date': '', 'note': ''}
  ]);
  return w;
}

void main() {
  test('a transaction without a time gets the current time', () {
    final w = wallet();
    w.putTx({'id': 't', 'type': 'out', 'acc': 'bank', 'amt': 100,
      'date': '2026-12-18', 'cat': 'طعام', 'to': '', 'amt2': 0, 'note': ''});
    expect(w.transactions.single['tm'], '14:35');
    w.putTx({...w.transactions.single, 'tm': '25:99'});
    expect(w.transactions.single['tm'], '14:35');
    w.putTx({...w.transactions.single, 'tm': '09:05'});
    expect(w.transactions.single['tm'], '09:05');
  });

  test('a transfer fee takes the transfer date, time and account', () {
    final w = wallet();
    w.putTx({'id': 'tr', 'type': 'tr', 'acc': 'bank', 'to': 'cash',
      'amt': 50000, 'amt2': 50000, 'date': '2026-12-10', 'tm': '08:15',
      'cat': '', 'note': ''});
    w.setTransferFee(
        w.transactions.firstWhere((t) => t['id'] == 'tr'), 250);
    final fee = w.transactions.singleWhere((t) => t['feeFor'] == 'tr');
    expect(fee['date'], '2026-12-10');
    expect(fee['tm'], '08:15');
    expect(fee['acc'], 'bank');
    expect(fee['cat'], 'مصروفات بنكية');
    expect(fee['amt'], 250);
    // Moving the transfer moves its fee.
    final moved = {
      ...w.transactions.firstWhere((t) => t['id'] == 'tr'),
      'date': '2026-12-12', 'tm': '19:40'
    };
    w.putTx(moved);
    w.syncTransferFees(moved);
    final again = w.transactions.singleWhere((t) => t['feeFor'] == 'tr');
    expect(again['date'], '2026-12-12');
    expect(again['tm'], '19:40');
    // A zero fee removes it.
    w.setTransferFee(moved, 0);
    expect(w.transactions.where((t) => t['feeFor'] == 'tr'), isEmpty);
  });

  test('gold piece kinds are recognized from the name', () {
    expect(goldPieceOf('سبيكة 10 جم'), GoldPiece.bar);
    expect(goldPieceOf('جنيه ذهب'), GoldPiece.coin);
    expect(goldPieceOf('خاتم'), GoldPiece.ring);
    expect(goldPieceOf('حلق'), GoldPiece.earrings);
    expect(goldPieceOf('Earrings'), GoldPiece.earrings);
    expect(goldPieceOf('سلسلة'), GoldPiece.chain);
    expect(goldPieceOf('شيء آخر'), GoldPiece.other);
    for (final name in goldPiecePresets.keys) {
      expect(goldPieceOf(name), isNot(GoldPiece.other), reason: name);
    }
  });

  group('goals linked to gold or cash savings separately', () {
    test('the pools are known per source', () {
      final p = savings().savingsPools();
      expect(p['gold'], 5000000);
      expect(p['cash'], 2000000);
      expect(p['all'], 7000000);
    });

    test('gold funds the car and cash funds the furniture', () {
      final w = savings();
      w.commitGoals(w.goalDistribution([
        {'id': 'car', 'on': true, 'share': 10000, 'source': 'gold'},
        {'id': 'home', 'on': true, 'share': 10000, 'source': 'cash'}
      ]));
      final car = w.list('goals').firstWhere((g) => g['id'] == 'car'),
          home = w.list('goals').firstWhere((g) => g['id'] == 'home');
      expect(w.goalSource(car), 'gold');
      expect(w.goalSource(home), 'cash');
      expect(w.goalSaved(car), 5000000); // 50% of 100,000
      expect(w.goalSaved(home), 2000000); // 66.7% of 30,000
      final cap = w.goalCapacity();
      expect(cap['totalAllocated'], 7000000);
      expect(cap['free'], 0);
      // Both sources are fully used.
      expect(w.goalShareBudget(w.list('goals'), 'gold'), 10000);
      expect(w.goalShareBudget(w.list('goals'), 'all'), 0);
    });

    test('the gold value change moves only the gold goal', () {
      final w = savings();
      w.commitGoals(w.goalDistribution([
        {'id': 'car', 'on': true, 'share': 10000, 'source': 'gold'},
        {'id': 'home', 'on': true, 'share': 10000, 'source': 'cash'}
      ]));
      w.s['gold'] = {'p': 120, 'c': 'USD'};
      final goals = w.list('goals');
      expect(w.goalSaved(goals.firstWhere((g) => g['id'] == 'car')), 6000000);
      expect(w.goalSaved(goals.firstWhere((g) => g['id'] == 'home')), 2000000);
    });

    test('one source cannot be shared beyond 100%', () {
      final w = savings();
      expect(
          () => w.commitGoals(w.goalDistribution([
                {'id': 'car', 'on': true, 'share': 6000, 'source': 'gold'},
                {'id': 'home', 'on': true, 'share': 5000, 'source': 'gold'}
              ])),
          throwsStateError);
    });

    test('all savings cannot double count what a source already funds', () {
      final w = savings();
      expect(
          () => w.commitGoals(w.goalDistribution([
                {'id': 'car', 'on': true, 'share': 10000, 'source': 'all'},
                {'id': 'home', 'on': true, 'share': 10000, 'source': 'cash'}
              ])),
          throwsStateError);
      // What is left of the total after the cash goal is the gold.
      final rows = w.goalDistribution([
        {'id': 'car', 'on': true, 'share': 0, 'source': 'all'},
        {'id': 'home', 'on': true, 'share': 10000, 'source': 'cash'}
      ]);
      final allowed = w.goalShareBudget(rows, 'all')!;
      expect(allowed / 10000 * 7000000, closeTo(5000000, 700));
    });

    test('old linked goals keep using all savings', () {
      final w = savings();
      final g = {...w.list('goals').first, 'allocationMode': 'actual',
        'allocationShare': 5000};
      expect(w.goalSource(g), 'all');
    });
  });

  group('income moved to the next month in cash flow', () {
    Wallet salary(DateTime now) {
      final w = wallet();
      walletClock = () => now;
      w.putTx({'id': 's', 'type': 'in', 'acc': 'bank', 'amt': 500000,
        'date': '2026-12-28', 'tm': '09:00', 'cat': 'راتب', 'to': '',
        'amt2': 0, 'note': '', 'incomeMonthOffset': 1});
      w.putTx({'id': 'o', 'type': 'out', 'acc': 'bank', 'amt': 100000,
        'date': '2026-12-20', 'tm': '09:00', 'cat': 'طعام', 'to': '',
        'amt2': 0, 'note': ''});
      return w;
    }

    test('the month it was received shows it apart, closing stays real', () {
      final w = salary(DateTime(2026, 12, 30, 12));
      final c = w.cash('2026-12-01', '2026-12-31',
          accounts: ['bank'], includeSavings: true, incomePeriod: true);
      expect(c['open'], 3000000);
      expect(c['in'], 0);
      expect(c['out'], 100000);
      expect(c['deferred'], 500000);
      expect(c['close'], 3400000);
      expect(c['rounding'], 0);
      // Without the option nothing changes.
      final plain = w.cash('2026-12-01', '2026-12-31',
          accounts: ['bank'], includeSavings: true);
      expect(plain['in'], 500000);
      expect(plain['deferred'], 0);
    });

    test('the next month counts it in receipts, not in the opening', () {
      final w = salary(DateTime(2027, 1, 5, 12));
      final c = w.cash('2027-01-01', '2027-01-31',
          accounts: ['bank'], includeSavings: true, incomePeriod: true);
      expect(c['open'], 2900000);
      expect(c['in'], 500000);
      expect(c['deferred'], 0);
      expect(c['close'], 3400000);
      final details = w.cashFlowDetails('2027-01-01', '2027-01-31',
          accounts: ['bank'], incomePeriod: true);
      expect(details['in'], {'راتب': 500000});
    });
  });

  test('a share is shown without needless decimals', () {
    expect(sharePercent(10000), '100%');
    expect(sharePercent(5000), '50%');
    expect(sharePercent(1250), '12.5%');
    expect(sharePercent(1234), '12.34%');
    expect(sharePercent(0), '0%');
  });

  group('a fully saved account', () {
    test('saves its whole balance, also as the balance changes', () {
      final w = wallet();
      final bank = w.account('bank')!;
      w.setSavings(bank, 0, '2026-12-01', full: true);
      expect(w.savingsFull(bank), isTrue);
      expect(w.reserved(bank), 3000000);
      w.putTx({'id': 'i', 'type': 'in', 'acc': 'bank', 'amt': 50000,
        'date': '2026-12-10', 'tm': '10:00', 'cat': 'راتب', 'to': '',
        'amt2': 0, 'note': ''});
      expect(w.reserved(w.account('bank')!), 3050000);
      w.putTx({'id': 'o', 'type': 'out', 'acc': 'bank', 'amt': 1000000,
        'date': '2026-12-11', 'tm': '10:00', 'cat': 'طعام', 'to': '',
        'amt2': 0, 'note': ''});
      expect(w.reserved(w.account('bank')!), 2050000);
      expect(w.savingsPools()['cash'], 2050000);
    });

    test('back to a fixed amount', () {
      final w = wallet();
      w.setSavings(w.account('bank')!, 0, '2026-12-01', full: true);
      w.setSavings(w.account('bank')!, 100000, '2026-12-05');
      expect(w.savingsFull(w.account('bank')!), isFalse);
      expect(w.reserved(w.account('bank')!), 100000);
      // Before the change it was still fully saved.
      expect(w.reserved(w.account('bank')!, '2026-12-03'), 3000000);
    });
  });

  group('moving a goal share lowers the goals it conflicts with', () {
    List<Data> draft(List<List<dynamic>> rows) => [
          for (final r in rows)
            {'id': r[0], 'on': true, 'share': r[1], 'source': r[2]}
        ];

    test('within one source the two never pass 100%', () {
      final w = savings();
      final rows = w.goalRebalance(
          draft([['car', 6000, 'gold'], ['home', 4000, 'gold']]), 'car', 8000);
      expect(rows.map((r) => r['share']), [8000, 2000]);
      final more = w.goalRebalance(rows, 'home', 10000);
      expect(more.map((r) => r['share']), [0, 10000]);
    });

    test('different sources do not affect each other', () {
      final w = savings();
      final rows = w.goalRebalance(
          draft([['car', 10000, 'gold'], ['home', 10000, 'cash']]),
          'car', 5000);
      expect(rows.map((r) => r['share']), [5000, 10000]);
    });

    test('all savings frees money from the cash and gold goals', () {
      final w = savings();
      final rows = w.goalRebalance(
          draft([['car', 10000, 'all'], ['home', 10000, 'cash']]), 'car',
          10000);
      expect(rows.first['share'], 10000);
      expect(rows.last['share'], 0);
      w.commitGoals(w.goalDistribution(rows));
      // A cash goal raised later lowers the all savings goal instead.
      final back = w.goalRebalance(
          draft([['car', 10000, 'all'], ['home', 0, 'cash']]), 'home', 5000);
      expect(back.last['share'], 5000);
      final c = w.goalCapacity(w.goalDistribution(back));
      expect(c['excess'], 0);
      expect(back.first['share'], lessThan(10000));
    });
  });

  test('the goal library gives every goal an icon', () {
    expect(goalTemplates.map((g) => g.key), [
      'home', 'car', 'travel', 'wedding', 'furnishing', 'gold', 'investment',
      'certificates', 'entertainment', 'electronics', 'occasions', 'general',
      'custom'
    ]);
    expect(goalTemplates.map((g) => g.icon).toSet().length,
        goalTemplates.length);
    expect(goalIcon({'name': 'شراء سيارة'}), '🚗');
    expect(goalIcon({'name': 'تجديد الأثاث'}), '🛋️');
    expect(goalIcon({'name': 'رحلة الصيف'}), '✈️');
    expect(goalIcon({'name': 'Wedding'}), '💍');
    expect(goalIcon({'name': 'شيء آخر'}), '🎯');
    // A chosen icon wins over the name.
    expect(goalIcon({'name': 'سيارة', 'ic': '💰'}), '💰');
  });

  test('a goal icon is validated', () {
    final w = savings();
    w.commitGoals([
      {...w.list('goals').first, 'ic': '🚗'}
    ]);
    expect(w.list('goals').first['ic'], '🚗');
    w.validateFinancialIntegrity();
    w.s['goals'] = [
      {...w.list('goals').first, 'ic': 5}
    ];
    expect(() => w.validateFinancialIntegrity(), throwsA(anything));
  });

  testWidgets('one drag down closes the entry sheet with its number pad',
      (t) async {
    walletClock = () => DateTime(2026, 12, 10, 12);
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(393, 852);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final w = Wallet.decode(Map<String, dynamic>.from(
        jsonDecode(File('test/audit308_fixture.json').readAsStringSync())));
    await t.pumpWidget(WalletApp(
        storageOverride: ReferenceMemoryStorage(w), testMode: true));
    await t.pumpAndSettle();
    final home = t.state(find.byType(WalletHome)) as dynamic;
    home.transactionForm();
    await t.pumpAndSettle();
    expect(find.byType(ReferenceNumberPad), findsOneWidget);
    await t.drag(find.text('7').last, const Offset(0, 300));
    await t.pumpAndSettle();
    expect(find.byType(TransactionEditor), findsNothing);
  });
}
