import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/reference_ui.dart';
import 'package:mywallet_flutter/review_queries.dart';
import 'reference_ui_test.dart' show ReferenceMemoryStorage;

Data auditFixture() => Map<String, dynamic>.from(jsonDecode(
    File('test/full_audit_parity_fixtures.json').readAsStringSync()));
void main() {
  test(
      '304 original transaction filter, sort, drilldown and attribution cases match exactly',
      () {
    walletClock = () => DateTime(2026, 12, 10, 12);
    final f = auditFixture(), w = Wallet.decode(f['input']);
    for (final c in f['filters']) {
      final options = Map<String, dynamic>.from(c['options']);
      expect(
          w
              .filteredTransactions(f['from'], f['to'], options: options)
              .map((t) => t['id'])
              .toList(),
          c['ids'],
          reason: jsonEncode(options));
    }
  });
  test(
      '60 original receipt/payment classifications reconcile with the same cash totals',
      () {
    walletClock = () => DateTime(2026, 12, 10, 12);
    final f = auditFixture(), w = Wallet.decode(f['input']);
    for (final c in f['cash']) {
      final o = c['options'],
          actual = w.cashFlowDetails(f['from'], f['to'],
              accounts: List<String>.from(o['accs']),
              currencies: List<String>.from(o['curs']),
              archived: o['archived'],
              future: o['future']);
      expect(actual, c['expected'], reason: jsonEncode(o));
    }
  });
  test(
      'Transaction filter limits reject negatives, malformed input and inverted dates',
      () {
    expect(transactionFilterIssue({'min': '١٠', 'max': '٢٥'}), isNull);
    expect(transactionFilterIssue({'min': '-1'}), 'amount');
    expect(transactionFilterIssue({'min': 'x'}), 'amount');
    expect(transactionFilterIssue({'min': '2', 'max': '1'}), 'limits');
    expect(
        transactionFilterIssue(
            {'period': 'c', 'from': '2026-12-31', 'to': '2026-12-01'}),
        'dates');
    expect(
        transactionFilterIssue({'period': 'c', 'from': '2026-02-31'}), 'dates');
    expect(
        transactionFilterIssue({'period': 'c', 'from': '', 'to': ''}), isNull);
  });
  testWidgets(
      'Gold account summary converts USD gold to each display currency exactly once and preserves negative signs',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    walletClock = () => DateTime(2026, 12, 10, 12);
    for (final c in ['USD', 'SAR', 'EGP', 'KWD', 'JPY']) {
      final w = Wallet();
      w.s.addAll({
        'setup': 1,
        'live': 0,
        'lang': 'ar',
        'theme': 'light',
        'base': c,
        'on': [c],
        'rates': {'USD': 1, 'SAR': 3.75, 'EGP': 50, 'KWD': .307, 'JPY': 150},
        'gold': {'c': 'USD', 'p': 100},
        'accs': [
          {'id': 'a', 'name': 'Cash', 'type': 'cash', 'cur': c, 'open': 100000},
          {
            'id': 'g',
            'name': 'Gold',
            'type': 'gold',
            'cur': 'USD',
            'open': 0,
            'lots': [
              {
                'id': 'l',
                'g': 4,
                'k': 24,
                'p': 100,
                'd': '2026-01-01',
                'sales': <Data>[]
              }
            ]
          }
        ]
      });
      await tester.pumpWidget(WalletApp(
          key: ValueKey(c),
          storageOverride: ReferenceMemoryStorage(w),
          testMode: true));
      await tester.pumpAndSettle();
      final dynamic h = tester.state(find.byType(WalletHome));
      h.refreshView(() {
        h.tab = 2;
        h.accTab = 0;
      });
      await tester.pumpAndSettle();
      final Wallet live = h.w;
      final gold = live.goldValue(live.account('g')!),
          hero = find.byType(ReferenceCard).first,
          values = tester
              .widgetList<ReferenceMoneyText>(find.descendant(
                  of: hero, matching: find.byType(ReferenceMoneyText)))
              .map((t) => t.value)
              .toList();
      expect(values, contains(h.fmt(gold)), reason: c);
      expect(values, contains(h.fmt(gold + 100000)), reason: c);
      expect(h.plain(-12345, c), startsWith('('));
      expect(h.percent(-30), '(30%)');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    }
  });
  testWidgets(
      'Linked goals update the home progress after a savings/gold valuation change',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    walletClock = () => DateTime(2026, 12, 10, 12);
    final w = Wallet();
    w.s.addAll({
      'setup': 1,
      'live': 0,
      'theme': 'light',
      'hbar': 'goal',
      'base': 'USD',
      'rates': {'USD': 1},
      'gold': {'c': 'USD', 'p': 100},
      'accs': [
        {
          'id': 'g',
          'name': 'Gold',
          'type': 'gold',
          'cur': 'USD',
          'open': 0,
          'lots': [
            {
              'id': 'l',
              'g': 4,
              'k': 24,
              'p': 100,
              'd': '2026-01-01',
              'sales': <Data>[]
            }
          ]
        }
      ],
      'goals': [
        {
          'id': 'goal',
          'name': 'Goal',
          'cur': 'USD',
          'target': 100000,
          'saved': 0,
          'allocationMode': 'actual',
          'allocationShare': 5000
        }
      ]
    });
    await tester.pumpWidget(
        WalletApp(storageOverride: ReferenceMemoryStorage(w), testMode: true));
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<ReferenceProgress>(
                find.byType(ReferenceProgress).first)
            .value,
        closeTo(.2, .00001));
    final dynamic h = tester.state(find.byType(WalletHome));
    h.refreshView(() => h.w.s['gold']['p'] = 200);
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<ReferenceProgress>(
                find.byType(ReferenceProgress).first)
            .value,
        closeTo(.4, .00001));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
  testWidgets('Editing a stored disabled currency does not silently replace it',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    final w = Wallet();
    w.s.addAll({
      'setup': 1,
      'live': 0,
      'theme': 'light',
      'base': 'USD',
      'on': ['USD'],
      'rates': {'USD': 1, 'EUR': .9}
    });
    await tester.pumpWidget(
        WalletApp(storageOverride: ReferenceMemoryStorage(w), testMode: true));
    await tester.pumpAndSettle();
    final dynamic h = tester.state(find.byType(WalletHome));
    Data? result;
    h.form('Currency audit', <Data>[
      h.field('cur', 'العملة', 'Currency',
          value: 'EUR', options: <String, String>{'USD': 'USD'})
    ]).then((dynamic value) => result = value as Data?);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('choice-cur-EUR')), findsOneWidget);
    await tester.tap(find.text('حفظ').last);
    await tester.pumpAndSettle();
    expect(result?['cur'], 'EUR');
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
  test('Account edit protection preserves denomination and active type', () {
    final w = Wallet();
    final a = <String, dynamic>{
      'id': 'a',
      'type': 'bank',
      'cur': 'USD',
      'open': 10000
    };
    w.putAccount(a);
    expect(accountEditIssue(w, a, {...a, 'cur': 'SAR'}), 'opening-currency');
    expect(accountEditIssue(w, a, {...a, 'type': 'cash'}), 'active-type');
    expect(accountEditIssue(w, a, {...a, 'name': 'Renamed'}), isNull);
    final b = <String, dynamic>{
      'id': 'b',
      'type': 'bank',
      'cur': 'USD',
      'open': 0,
      'savingsReserve': 100
    };
    w.putAccount(b);
    expect(accountEditIssue(w, b, {...b, 'cur': 'SAR'}), 'reserved-currency');
  });
  testWidgets(
      'Prepaid and accrued creation have distinct cash and expense effects; edits preserve transactions',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 1000));
    walletClock = () => DateTime(2026, 12, 10, 12);
    final w = Wallet();
    w.s.addAll({
      'setup': 1,
      'live': 0,
      'theme': 'light',
      'base': 'USD',
      'on': ['USD'],
      'rates': {'USD': 1}
    });
    w.s['cat'] = jsonDecode(
        File('test/typography_fixture.json').readAsStringSync())['cat'];
    w.putAccount({
      'id': 'bank',
      'name': 'Bank',
      'type': 'bank',
      'cur': 'USD',
      'open': 100000
    });
    final storage = ReferenceMemoryStorage(w);
    await tester
        .pumpWidget(WalletApp(storageOverride: storage, testMode: true));
    await tester.pumpAndSettle();
    final dynamic h = tester.state(find.byType(WalletHome));
    Future<void> set(String key, String text) async {
      final f = tester.widget<TextField>(find.byKey(ValueKey('form-$key')));
      f.controller!.text = text;
      await tester.pump();
    }

    Future<void> save() async {
      await tester.ensureVisible(find.text('حفظ').last);
      await tester.tap(find.text('حفظ').last);
      await tester.pumpAndSettle();
    }

    h.prepaidAccountForm();
    await tester.pumpAndSettle();
    await set('name', 'Rent prepaid');
    await set('amt', '120');
    await save();
    expect(h.w.accounts.length, 2,
        reason: tester
            .widgetList<Text>(find.byType(Text))
            .map((t) => t.data)
            .join('|'));
    final pre = h.w.accounts.last as Data;
    expect(pre['type'], 'pre');
    expect(h.w.transactions.last['type'], 'tr');
    expect(h.w.balance(h.w.account('bank')), 88000);
    expect(h.w.balance(pre), 12000);
    final original = jsonEncode(h.w.transactions);
    h.prepaidAccountForm(a: pre);
    await tester.pumpAndSettle();
    await set('name', 'Rent renamed');
    await save();
    expect(jsonEncode(h.w.transactions), original);
    h.prepaidAccountForm(kind: 'acr');
    await tester.pumpAndSettle();
    await set('name', 'Accrued utilities');
    await set('amt', '50');
    await save();
    final accrued = h.w.accounts.last as Data;
    expect(accrued['type'], 'acr');
    expect(h.w.transactions.last['type'], 'out');
    expect(h.w.balance(accrued), -5000);
    expect(h.w.balance(h.w.account('bank')), 88000);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
  testWidgets('Manual gold price in SAR converts to USD per gram once',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    walletClock = () => DateTime(2026, 12, 10, 12);
    final w = Wallet();
    w.s.addAll({
      'setup': 1,
      'live': 0,
      'theme': 'light',
      'base': 'SAR',
      'on': ['USD', 'SAR'],
      'rates': {'USD': 1, 'SAR': 3.75}
    });
    await tester.pumpWidget(
        WalletApp(storageOverride: ReferenceMemoryStorage(w), testMode: true));
    await tester.pumpAndSettle();
    final dynamic h = tester.state(find.byType(WalletHome));
    h.manualGoldPrice();
    await tester.pumpAndSettle();
    tester
        .widget<TextField>(find.byKey(const ValueKey('form-price')))
        .controller!
        .text = '375';
    await tester.tap(find.text('حفظ').last);
    await tester.pumpAndSettle();
    expect(h.w.s['gold']['p'], 100);
    expect(h.w.s['gold']['c'], 'USD');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
  testWidgets(
      'Unknown gold cost can be left blank and monthly day 31 survives editing',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 1000));
    walletClock = () => DateTime(2026, 12, 10, 12);
    final w = Wallet();
    w.s['setup'] = 1;
    w.s['cat'] = jsonDecode(
        File('test/typography_fixture.json').readAsStringSync())['cat'];
    w.putAccount({
      'id': 'audit-bank',
      'name': 'Bank',
      'cur': 'USD',
      'type': 'bank',
      'open': 100000
    });
    w.s['live'] = 0;
    w.s['theme'] = 'light';
    w.s['lang'] = 'ar';
    await tester.pumpWidget(
        WalletApp(storageOverride: ReferenceMemoryStorage(w), testMode: true));
    await tester.pumpAndSettle();
    final dynamic h = tester.state(find.byType(WalletHome));
    Future<void> set(String key, String text) async {
      await tester.ensureVisible(find.byKey(ValueKey('form-$key')));
      tester
          .widget<TextField>(find.byKey(ValueKey('form-$key')))
          .controller!
          .text = text;
      await tester.pump();
    }

    Future<void> save() async {
      await tester.ensureVisible(find.text('حفظ').last);
      await tester.tap(find.text('حفظ').last);
      await tester.pumpAndSettle();
    }

    final before = h.w.accounts
        .where((a) => a['type'] == 'gold')
        .expand((a) => rows(a['lots']))
        .length;
    h.goldBuyForm();
    await tester.pumpAndSettle();
    await set('n', 'Unknown cost');
    await set('g', '2');
    await save();
    expect(
        h.w.accounts
            .where((a) => a['type'] == 'gold')
            .expand((a) => rows(a['lots']))
            .length,
        before + 1,
        reason: tester
            .widgetList<Text>(find.byType(Text))
            .map((t) => t.data)
            .join('|'));
    final payer = h.w.accounts.firstWhere((a) => a['type'] == 'bank');
    final rec = <String, dynamic>{
      'id': 'audit-rec',
      'type': 'out',
      'amt': 100,
      'acc': payer['id'],
      'cur': payer['cur'],
      'cat': h.w.list('cat').firstWhere((c) => c['t'] == 'out')['n'],
      'per': 'm',
      'next': '2027-02-28',
      'end': '',
      'day': 31,
      'on': 1,
      'note': 'Before'
    };
    h.w.upsert('rec', rec);
    h.recurringForm(rec);
    await tester.pumpAndSettle();
    await set('note', 'After');
    await save();
    final saved = h.w.list('rec').firstWhere((r) => r['id'] == 'audit-rec');
    expect(saved['day'], 31);
    expect(saved['note'], 'After');
    expect(saved['next'], '2027-02-28');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
  testWidgets(
      'Filter apply rejects invalid limits, keeps edits open and applies a valid range',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    walletClock = () => DateTime(2026, 12, 10, 12);
    final w = Wallet();
    w.s.addAll({'setup': 1, 'live': 0, 'theme': 'light'});
    w.putAccount({
      'id': 'a',
      'name': 'Bank',
      'type': 'bank',
      'cur': 'USD',
      'open': 1000
    });
    await tester.pumpWidget(
        WalletApp(storageOverride: ReferenceMemoryStorage(w), testMode: true));
    await tester.pumpAndSettle();
    final dynamic h = tester.state(find.byType(WalletHome));
    h.transactionFilters();
    await tester.pumpAndSettle();
    Future<void> set(String key, String value) async {
      await tester.ensureVisible(find.byKey(ValueKey('form-$key')));
      tester
          .widget<TextField>(find.byKey(ValueKey('form-$key')))
          .controller!
          .text = value;
    }

    await set('min', '-1');
    await tester.tap(find.text('تطبيق'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('form-error')), findsOneWidget);
    await set('min', '10');
    await set('max', '5');
    await tester.tap(find.text('تطبيق'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('form-error')), findsOneWidget);
    await set('min', '5');
    await set('max', '10');
    await tester.tap(find.text('تطبيق'));
    await tester.pumpAndSettle();
    expect(h.txOptions['min'], '5');
    expect(h.txOptions['max'], '10');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
}
