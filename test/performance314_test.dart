import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/main.dart';
import 'baseline314/engine.dart' as baseline;
import 'reference_ui_test.dart' show ReferenceMemoryStorage;

class CountedWallet extends Wallet {
  int balanceCalls = 0, itemCalls = 0;
  CountedWallet(super.state);
  @override
  double balance(Data a, [String? cutoff]) {
    balanceCalls++;
    return super.balance(a, cutoff);
  }

  @override
  Data budgetItem(Data b, String m) {
    itemCalls++;
    return super.budgetItem(b, m);
  }
}

void main() {
  setUp(() {
    walletClock = () => DateTime(2026, 12, 11, 12);
    baseline.walletClock = walletClock;
  });
  test(
      'Read optimizations match the original engine on all accounts, cutoffs, currencies, self-transfers and reserve histories',
      () {
    var checks = 0;
    for (final size in [0, 1, 20, 1000])
      for (final currency in ['USD', 'EGP', 'KWD']) {
        final w = Wallet();
        w.s['rates'] = {'USD': 1, 'EGP': 50, 'KWD': .307};
        w.s['accs'] = [
          for (var i = 0; i < 5; i++)
            {
              'id': 'a$i',
              'name': 'Account$i',
              'type': i == 4
                  ? 'pre'
                  : i.isEven
                      ? 'bank'
                      : 'cash',
              'cur': currency,
              'open': i.isEven ? -12345.67 : 100000.0,
              'savingsReserve': 3000.0,
              'savingsHistory': [
                {'date': '2026-11-01', 'amount': 1000.0},
                {'date': '2026-12-08', 'amount': 2000.0}
              ]
            }
        ];
        w.s['tx'] = [
          for (var i = 0; i < size; i++)
            {
              'id': 't$i',
              'type': i % 4 == 0
                  ? 'tr'
                  : i % 3 == 0
                      ? 'in'
                      : 'out',
              'acc': 'a${i % 5}',
              'to': 'a${i % 7 == 0 ? i % 5 : (i + 2) % 5}',
              'date': i % 7 == 0
                  ? '2026-12-30'
                  : i % 6 == 0
                      ? '2026-11-30'
                      : '2026-12-10',
              'cur': currency,
              'amt': (i + 1) * 15.013,
              if (i.isEven) 'av': (i + 1) * 14.019,
              'amt2': (i + 1) * 12.037
            }
        ];
        final original = baseline.Wallet(w.copy()), before = jsonEncode(w.s);
        for (final a in w.accounts)
          for (final cutoff in [
            null,
            '2026-11-29',
            '2026-12-05',
            '2026-12-11',
            '2027-01-01'
          ]) {
            expect(w.balance(a, cutoff), original.balance(a, cutoff));
            expect(w.reserved(a, cutoff), original.reserved(a, cutoff));
            checks += 2;
          }
        expect(w.available(), original.available());
        expect(jsonEncode(w.s), before);
        checks++;
      }
    expect(checks, 612);
  });
  test(
      'Account lookup returns an isolated shallow copy and immediately reflects mutations and restoration',
      () {
    final w = Wallet();
    w.s['accs'] = [
      {
        'id': 'a',
        'name': 'Old',
        'type': 'cash',
        'cur': 'USD',
        'open': 100.0,
        'meta': {'color': 'blue'}
      }
    ];
    final a = w.account('a')!;
    a['name'] = 'Draft';
    expect(w.account('a')!['name'], 'Old');
    expect(identical(a['meta'], (w.s['accs'] as List).first['meta']), true);
    w.s['tx'] = [
      {
        'id': 'x',
        'date': today,
        'type': 'out',
        'acc': 'a',
        'amt': 10.0,
        'cur': 'USD'
      }
    ];
    expect(w.balance(w.account('a')!), 90);
    (w.s['tx'] as List).first['amt'] = 20.0;
    expect(w.balance(w.account('a')!), 80);
    w.s['tx'] = [];
    expect(w.balance(w.account('a')!), 100);
    w.s['accs'] = [];
    expect(w.account('a'), isNull);
  });
  testWidgets(
      'Account sorting scans each account once and dashboard budget items are calculated once without changing values',
      (t) async {
    final fixture = Map<String, dynamic>.from(
            jsonDecode(File('test/audit308_fixture.json').readAsStringSync())),
        storage = ReferenceMemoryStorage(Wallet.decode(fixture));
    await t.pumpWidget(WalletApp(storageOverride: storage, testMode: true));
    await t.pumpAndSettle();
    final app = t.state<WalletAppState>(find.byType(WalletApp));
    final dynamic home = t.state(find.byType(WalletHome));
    final w = CountedWallet(app.wallet.copy());
    app.wallet = w;
    final original = baseline.Wallet(w.copy());
    final expected = original.accounts
        .where((a) => original.liquid(a) && a['arch'] != 1)
        .toList()
      ..sort((a, b) {
        try {
          return original
              .toBase(original.balance(b), b['cur'])
              .compareTo(original.toBase(original.balance(a), a['cur']));
        } catch (_) {
          return '${a['name']}'.compareTo('${b['name']}');
        }
      });
    final actual = home.sortedAccounts() as List;
    expect(actual.map((a) => a['id']), expected.map((a) => a['id']));
    expect(w.balanceCalls, lessThanOrEqualTo(actual.length));
    final oldBudget = original.budget('2026-12'),
        oldPositive = original
            .list('bud')
            .fold(
                0.0,
                (v, b) =>
                    v +
                    baseline.n(original.budgetItem(b, '2026-12')['remaining']))
            .clamp(0, double.infinity);
    final current = home.knownBudget('2026-12');
    expect(current['plan'], oldBudget['plan']);
    expect(current['spent'], oldBudget['spent']);
    // Preserve the original per-item positive sum and order, including null values.
    double positive = 0;
    for (final b in original.list('bud')) {
      final value = baseline.n(original.budgetItem(b, '2026-12')['remaining']);
      positive += value > 0 ? value : 0;
    }
    expect(current['remainingPositive'], positive);
    expect(w.itemCalls, w.list('bud').length);
    expect(oldPositive, greaterThanOrEqualTo(0));
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
  });
}
