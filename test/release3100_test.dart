import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mywallet_flutter/debt_plan.dart';
import 'package:mywallet_flutter/domain_updates.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/integrity.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/market_data.dart';
import 'package:mywallet_flutter/review_queries.dart';
import 'package:mywallet_flutter/services.dart';
import 'ui_sweep_test.dart' as sweep;

Wallet small() {
  final w = Wallet();
  w.s.addAll({
    'setup': 1, 'live': 0, 'base': 'SAR', 'lang': 'ar', 'on': ['SAR', 'KWD'],
    'rates': {'USD': 1, 'SAR': 3.75, 'KWD': .3073, 'JPY': 155.0}
  });
  for (final (id, name, cur) in [('a', 'الراجحي', 'SAR'), ('b', 'نقدي', 'SAR'), ('k', 'كويتي', 'KWD')]) {
    w.putAccount({'id': id, 'name': name, 'type': 'bank', 'cur': cur, 'open': 0});
  }
  return w;
}

Data out(String id, num amt, String date, {String acc = 'a', Data? more}) => {
      'id': id, 'type': 'out', 'amt': amt * 100, 'acc': acc, 'cat': 'مواصلات',
      'date': date, 'tm': '10:00', 'note': '', ...?more
    };

Future<dynamic> open(WidgetTester tester, Wallet w, {double height = 2000}) async {
  tester.view.physicalSize = Size(393, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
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
  tearDown(() => walletClock = DateTime.now);

  group('Engine', () {
    test('the last repayment is accepted in currencies with fractions', () {
      final w = small();
      w.newDebt({'id': 'd', 'who': 'س', 'dir': 'out', 'amt': 4156.2, 'cur': 'KWD', 'date': today}, 'k');
      w.repay(w.list('debts').single, 2331.9, 'k', today);
      final d = w.list('debts').single;
      w.repay(d, moneyRound(n(d['amt']) - n(d['paid']), 'KWD'), 'k', today);
      w.validateFinancialIntegrity();
      expect(w.list('debts').single['paid'], 4156.2);
      expect(w.debtLeftAt(w.list('debts').single, today), 0);
    });

    test('a debt typed with too many decimals is rounded, not refused', () {
      final w = small();
      w.newDebt({'id': 'd', 'who': 'س', 'dir': 'out', 'amt': 1000.5, 'cur': 'SAR', 'date': today}, 'a');
      w.validateFinancialIntegrity();
      expect(w.list('debts').single['amt'], 1001);
    });

    test('a tiny debt over many installments has a schedule', () {
      final d = {'cur': 'JPY', 'amt': 500.0, 'paid': 0, 'plan': {'n': 10, 'start': '2026-01-01', 'every': 'm'}};
      final amounts = small().debtSchedule(d).map((e) => n(e['amt'])).toList();
      expect(amounts.fold(0.0, (a, b) => a + b), 500);
      expect(amounts.every((v) => v >= 0), isTrue);
    });

    test('savings set for an earlier day keep the later entry current', () {
      final w = small();
      w.putAccount({...w.account('a')!, 'open': 100000});
      w.setSavings(w.account('a')!, 40000, today);
      w.setSavings(w.account('a')!, 25000, shiftDate(today, -30));
      w.validateFinancialIntegrity();
      expect(w.reserved(w.account('a')!), 40000);
      expect(w.reserved(w.account('a')!, shiftDate(today, -10)), 25000);
    });

    test('a past day shows what a foreign payment settled then', () {
      final w = small();
      final before = shiftDate(today, -20), paid = shiftDate(today, -5);
      w.newDebt({'id': 'd', 'who': 'س', 'dir': 'out', 'amt': 100000.0, 'cur': 'SAR', 'date': before}, 'a');
      w.repay(w.list('debts').single, 50000, 'k', paid);
      w.s['rates'] = {...w.s['rates'], 'KWD': .5};
      expect(w.debtLeftAt(w.list('debts').single, shiftDate(today, -10)), 100000);
      expect(w.debtLeftAt(w.list('debts').single, today), 50000);
    });

    test('unlinking frees a transfer fee; a gold purchase is refused clearly', () {
      final w = small();
      w.putTx({'id': 't', 'type': 'tr', 'amt': 1000, 'acc': 'a', 'to': 'b', 'date': today});
      w.setTransferFee(w.transactions.single, 50);
      final fee = w.transactions.firstWhere((t) => t['feeFor'] == 't');
      w.unlink(fee['id']);
      expect(w.transactions.any((t) => t['feeFor'] != null), isFalse);
      w.buyGold({'id': 'l', 'g': 1, 'k': 24, 'p': 100, 'd': today, 'cost': 37500, 'costCur': 'SAR'}, 'a');
      final buy = w.transactions.firstWhere((t) => t['lot'] == 'l');
      expect(() => w.unlink(buy['id']), throwsStateError);
      expect(w.goldLot('l'), isNotNull);
    });

    test('editing a goal keeps its place', () {
      final w = small();
      w.s['goals'] = [
        for (final g in ['x', 'y', 'z'])
          {'id': g, 'name': g, 'cur': 'SAR', 'target': 1000, 'saved': 0}
      ];
      w.commitGoals(w.goalsWith({...w.list('goals')[1], 'name': 'جديد'}));
      expect(w.list('goals').map((g) => g['name']), ['x', 'جديد', 'z']);
    });

    test('search ignores hamza, taa marbuta and digit shapes, and knows English names', () {
      final w = small();
      w.putTx(out('t1', 10, today, more: {'note': 'هدية أحمد ٢٥'}));
      w.putTx(out('t2', 10, today, more: {'note': 'x'}));
      List<dynamic> hits(String q) => w
          .filteredTransactions(today, today, options: {'query': q})
          .map((t) => t['id'])
          .toList();
      expect(hits('هديه احمد'), ['t1']);
      expect(hits('25'), ['t1']);
      expect(hits('transport'), isEmpty);
      w.s['lang'] = 'en';
      expect(hits('transport'), hasLength(2));
      expect(hits('غير موجود'), isEmpty);
    });
  });

  group('Files', () {
    test('a save cut off between its two renames is completed on the next start', () async {
      final dir = await Directory.systemTemp.createTemp('wallet_pending');
      addTearDown(() => dir.delete(recursive: true));
      final storage = Storage(dir), w = small();
      await storage.save(w);
      w.putTx(out('last', 10, today));
      await File('${dir.path}/wallet.pending').writeAsString(jsonEncode(w.s));
      await storage.file.rename(storage.backup.path);
      expect((await Storage(dir).load()).transactions.single['id'], 'last');
      expect(await storage.file.exists(), isTrue);
      // A half-written one is ignored; the previous copy is used.
      await storage.file.rename(storage.backup.path);
      await File('${dir.path}/wallet.pending').writeAsString('{"accs":[');
      expect((await Storage(dir).load()).transactions.single['id'], 'last');
    });

    test('a month of fallback gold prices adds to the kept history', () async {
      final dir = await Directory.systemTemp.createTemp('gold_history');
      addTearDown(() => dir.delete(recursive: true));
      Data bar(String d) => {
            'date': d, 'bar_start': '${d}T00:00:00Z', 'open': 4000.0,
            'high': 4000.0, 'low': 4000.0, 'close': 4000.0, 'is_closed': true
          };
      final market = GoldMarket(
          (url) async => {
                'symbol': 'XAU-USD-SPOT', 'interval': '1d',
                'bars': [bar(shiftDate(today, -2)), bar(shiftDate(today, -1))]
              },
          cacheDirectory: dir);
      await market.cache!.writeAsString(jsonEncode({
        'v': 2, 'bars': [bar('2024-01-02'), bar('2025-01-02')]
      }));
      final shown = await market.history(selection: 'gpbars');
      expect(rows(shown['bars']), hasLength(2));
      final kept = await market.cachedHistory();
      expect(rows(kept!['bars']).map((b) => b['date']),
          ['2024-01-02', '2025-01-02', shiftDate(today, -2), shiftDate(today, -1)]);
    });
  });

  group('Pages', () {
    testWidgets('an account needs no opening balance, and archiving keeps the edit',
        (tester) async {
      final h = await open(tester, small());
      h.accountForm();
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('form-name')), 'جديد');
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      Data named(String name) =>
          (h.w as Wallet).accounts.firstWhere((a) => a['name'] == name);
      expect(named('جديد')['open'], 0);
      h.accountForm(named('جديد'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('form-name')), 'معدّل');
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('أرشفة الحساب'));
      await tester.pumpAndSettle();
      expect(named('معدّل')['arch'], 1);
      await close(tester);
    });

    testWidgets('undoing a new account while its statement is open', (tester) async {
      final h = await open(tester, small());
      await h.change(() => (h.w as Wallet).putAccount(
          {'id': 'new', 'name': 'مؤقت', 'type': 'bank', 'cur': 'SAR', 'open': 0}));
      h.refreshView(() {
        h.tab = 2;
        h.detail = 'new';
      });
      await tester.pumpAndSettle();
      await tester.tap(find.text('تراجع'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(h.detail, isNull);
      await close(tester);
    });

    testWidgets('the shown month follows the calendar unless another was chosen',
        (tester) async {
      walletClock = () => DateTime(2026, 11, 30, 23, 50);
      final h = await open(tester, small());
      expect(h.month, '2026-11');
      walletClock = () => DateTime(2026, 12, 1, 0, 5);
      h.refreshView(() {});
      await tester.pumpAndSettle();
      expect(h.month, '2026-12');
      h.refreshView(() => h.month = '2026-05');
      walletClock = () => DateTime(2027, 1, 1, 8);
      h.refreshView(() {});
      await tester.pumpAndSettle();
      expect(h.month, '2026-05');
      await close(tester);
    });

    testWidgets('a recurring transfer names its accounts; a new date moves the day',
        (tester) async {
      walletClock = () => DateTime(2026, 12, 23, 12);
      final w = small();
      w.upsert('rec', {'id': 'r', 'type': 'tr', 'amt': 5000, 'cur': 'SAR', 'acc': 'a', 'to': 'b', 'cat': '', 'per': 'm', 'next': '2027-01-05', 'day': 5, 'on': 1, 'note': ''});
      final h = await open(tester, w);
      h.openDynamic('x', () => h.secondaryPage('rec') as List<Widget>);
      await tester.pumpAndSettle();
      expect(find.textContaining('تحويل · '), findsOneWidget);
      expect(find.textContaining('نقدي'), findsWidgets);
      h.recurringForm((h.w as Wallet).list('rec').single);
      await tester.pumpAndSettle();
      final date = tester.widget<TextField>(find.byKey(const ValueKey('form-next')));
      date.controller!.text = '2027-01-20';
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      final rule = (h.w as Wallet).list('rec').single;
      expect(rule['next'], '2027-01-20');
      expect(rule['day'], 20);
      await close(tester);
    });

    testWidgets('the installment plan page shows the state after a tap', (tester) async {
      walletClock = () => DateTime(2026, 12, 23, 12);
      final w = small();
      w.putAccount({...w.account('a')!, 'open': 1000000});
      w.putAccount({'id': 'p', 'name': 'إيجار', 'type': 'pre', 'cur': 'SAR', 'open': 0, 'pcat': 'إيجار'});
      w.putTx({'id': 'f', 'type': 'tr', 'amt': 120000, 'acc': 'a', 'to': 'p', 'date': '2026-12-01'});
      w.createPlan('p', 120000, 12, '2027-01-01');
      final h = await open(tester, w, height: 3000);
      h.openDynamic('x', () => h.secondaryPage('pe') as List<Widget>);
      await tester.pumpAndSettle();
      await tester.tap(find.text('إدارة'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('إيقاف'));
      await tester.pumpAndSettle();
      expect(find.text('استئناف'), findsOneWidget);
      expect(find.text('إيقاف'), findsNothing);
      await close(tester);
    });

    testWidgets('upcoming entries: nearest first, under the chosen filter', (tester) async {
      walletClock = () => DateTime(2026, 12, 23, 12);
      final w = small();
      w.putTx(out('far', 10, '2027-06-01', more: {'note': 'بعيدة'}));
      w.putTx(out('near', 10, '2027-01-02', more: {'note': 'قريبة'}));
      w.putTx(out('other', 10, '2027-01-03', more: {'note': 'أخرى', 'cat': 'أخرى'}));
      final h = await open(tester, w);
      h.refreshView(() => h.tab = 1);
      await tester.pumpAndSettle();
      double y(String text) => tester.getTopLeft(find.textContaining(text).first).dy;
      expect(y('قريبة'), lessThan(y('بعيدة')));
      h.refreshView(() => h.txOptions = {'period': 'm', 'cat': 'مواصلات'});
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('row-tx-other')), findsNothing);
      expect(find.byKey(const ValueKey('row-tx-near')), findsOneWidget);
      await close(tester);
    });

    testWidgets('amounts stay hidden in the account strip of the entry form', (tester) async {
      final w = small();
      w.putAccount({...w.account('a')!, 'open': 987654});
      w.s['hide'] = 1;
      final h = await open(tester, w);
      h.transactionForm();
      await tester.pumpAndSettle();
      expect(find.textContaining('9,876'), findsNothing);
      await close(tester);
    });

    testWidgets('a file picker that never opened does not keep the app unlocked',
        (tester) async {
      var now = DateTime(2026, 12, 23, 12);
      walletClock = () => now;
      await open(tester, small());
      final app = tester.state<WalletAppState>(find.byType(WalletApp));
      app.security = {'hash': 'x', 'len': 4, 'salt': '', 'delay': 0};
      app.allowExternalFlow();
      now = now.add(const Duration(minutes: 10));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      expect(app.locked, isTrue);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await close(tester);
    });
  });
}
