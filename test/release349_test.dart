import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/alerts.dart';
import 'package:mywallet_flutter/spending_forecast.dart';
import 'reference_ui_test.dart' show ReferenceMemoryStorage;

/// Every cached total must equal a full recomputation, after every kind of
/// change. Values read inside readScope (cached, read twice so the second is
/// a cache hit) are compared with values computed outside it (always fresh).
String snapshot(Wallet w) => jsonEncode({
      'balances': {for (final a in w.accounts) a['id']: w.balance(a)},
      'available': w.available(),
      'cash': w.cash('2026-12-01', '2026-12-31'),
      'cashFuture': w.cash('2026-12-01', '2026-12-31', future: true),
      'query': w.query('2026-12-01', '2026-12-31'),
      'queryNov': w.query('2026-11-01', '2026-11-30'),
      'forecast': SpendingForecast.month(w),
      'alerts': w.alertList(),
      'budget': w.budget('2026-12'),
      'wealth': w.wealthParts('2026-12-31'),
      'debts': [for (final d in w.list('debts')) w.debtLeftAt(d, '2026-12-31')],
    });

void expectFresh(Wallet w, String step) {
  final fresh = snapshot(w);
  final first = w.readScope(() => snapshot(w));
  final second = w.readScope(() => snapshot(w));
  expect(first, fresh, reason: '$step (first read)');
  expect(second, fresh, reason: '$step (cached read)');
}

void main() {
  setUp(() => walletClock = () => DateTime(2026, 12, 15, 12));

  testWidgets('cached totals always match a full recomputation', (t) async {
    var c = 0;
    walletIdOverride = () => 'z${c++}';
    final w0 = Wallet()
      ..s['setup'] = 1
      ..s['live'] = 0;
    w0.putAccount({'id': 'cash', 'name': 'Cash', 'type': 'cash', 'cur': 'USD', 'open': 500000});
    w0.putAccount({'id': 'bank', 'name': 'Bank', 'type': 'bank', 'cur': 'USD', 'open': 100000});
    Data tx(String id, String type, int amt, String date, {String acc = 'cash', String to = '', int offset = 0}) => {
          'id': id, 'type': type, 'acc': acc, 'amt': amt, 'date': date, 'tm': '10:00',
          'cat': type == 'in' ? 'راتب' : type == 'out' ? 'أخرى' : '', 'to': to,
          'amt2': type == 'tr' ? amt : 0, 'note': '', if (offset == 1) 'incomeMonthOffset': 1
        };
    for (var i = 0; i < 40; i++) {
      w0.putTx(tx('o$i', 'out', 1000 + i * 10, '2026-${i < 20 ? 11 : 12}-${(1 + i % 14).toString().padLeft(2, '0')}'));
    }
    w0.putTx(tx('inc', 'in', 300000, '2026-11-28', offset: 1));
    w0.putTx(tx('fut', 'out', 5000, '2026-12-20'));
    w0.validate();

    await t.pumpWidget(WalletApp(storageOverride: ReferenceMemoryStorage(w0), testMode: true));
    await t.pumpAndSettle();
    final app = t.state<WalletAppState>(find.byType(WalletApp));
    final home = t.state(find.byType(WalletHome)) as dynamic;
    Wallet w() => app.wallet;
    Future<void> step(String name, Future<void> Function() action) async {
      // Fill the cache from a real screen first, then change, then compare.
      for (final tab in [0, 1, 2, 3, 4]) {
        home.refreshView(() => home.tab = tab);
        await t.pump();
      }
      await action();
      await t.pumpAndSettle();
      expectFresh(w(), name);
    }

    expectFresh(w(), 'start');
    await step('add', () async => home.change(() => w().putTx(tx('n1', 'out', 7777, '2026-12-10'))));
    await step('edit', () async => home.change(() => w().editTx('n1', tx('n1', 'out', 8888, '2026-12-11'))));
    await step('transfer', () async => home.change(() => w().putTx(tx('tr1', 'tr', 2500, '2026-12-12', to: 'bank'))));
    await step('delete', () async => home.change(() => w().removeTx('o25')));
    await step('new account', () async => home.change(() => w().putAccount({'id': 'b2', 'name': 'B2', 'type': 'bank', 'cur': 'USD', 'open': 4200})));
    await step('undo (wallet replaced)', () async {
      final old = w().copy();
      await home.change(() => w().removeTx('o30'));
      await app.mutate(() => app.wallet = Wallet(old));
    });
    await step('automatic posting', () async {
      await home.change(() => w().s['rec'] = [
            {'id': 'r', 'on': 1, 'type': 'out', 'amt': 4321, 'acc': 'cash', 'cur': 'USD', 'cat': 'أخرى', 'per': 'm', 'next': '2026-12-15', 'day': 15}
          ]);
      await app.autoProcess();
    });
    await step('next day', () async => walletClock = () => DateTime(2026, 12, 21, 9));
    await step('failed save rolls back', () async {
      await home.change(() {
        w().putTx(tx('bad', 'out', 100, '2026-12-13'));
        throw StateError('rejected');
      }, reportErrors: false);
    });
    await step('direct list change without save', () async {
      (w().s['tx'] as List).add({...tx('raw', 'out', 1234, '2026-12-05'), 'cur': 'USD', 'av': 1234});
    });
    await step('import (wallet replaced)', () async {
      await app.mutate(() => app.wallet = Wallet(w().copy()));
    });

    // A reader editing its copy never affects the next reader.
    final q = w().readScope(() => w().query('2026-12-01', '2026-12-31'));
    q['o'] = -1;
    (q['all'] as List).clear();
    expect(w().readScope(() => w().query('2026-12-01', '2026-12-31'))['o'], isNot(-1));
    expectFresh(w(), 'after a reader edited its copy');

    // An in-place edit that bypasses every save path is noticed at once
    // (the cache is keyed by a fingerprint of the data content).
    final cash = w().accounts.firstWhere((a) => a['id'] == 'cash');
    final before = w().readScope(() => w().balance(cash));
    final raw = (w().s['tx'] as List).firstWhere((x) => x['id'] == 'o35') as Map;
    raw['amt'] = 999999;
    raw['av'] = 999999;
    final after = w().readScope(() => w().balance(cash));
    expect(after, isNot(before));
    expect(after, w().balance(cash));
    expectFresh(w(), 'in-place edit without saving');
    expect(w().cacheRepairs, 0);

    // Screens reuse the cache between rebuilds while nothing changes.
    home.refreshView(() => home.tab = 0);
    await t.pumpAndSettle();
    expect(w().cachedResults, greaterThan(0));
  });
}
