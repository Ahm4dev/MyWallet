import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/entry_rules.dart';
import 'package:mywallet_flutter/entry_sheet.dart';
import 'package:mywallet_flutter/domain_updates.dart';
import 'package:mywallet_flutter/integrity.dart';

Wallet seed() => Wallet.decode(Map<String, dynamic>.from(jsonDecode(
    File('test/entry309_fixtures.json').readAsStringSync())['input']));
void main() {
  setUp(() => walletClock = () => DateTime(2026, 12, 10, 12));
  test(
      'Goal deposits and withdrawals preserve shared savings capacity and reject overdrafts',
      () {
    final w = seed(), g = w.list('goals').first;
    w.allocateGoal(g, goalEntryAllocation(w, g, '50', 1));
    expect(w.list('goals').first['saved'], 35000);
    w.allocateGoal(w.list('goals').first,
        goalEntryAllocation(w, w.list('goals').first, '25', -1));
    expect(w.list('goals').first['saved'], 32500);
    expect(() => goalEntryAllocation(w, w.list('goals').first, '1000', -1),
        throwsFormatException);
    final before = w.copy();
    expect(
        () => w.allocateGoal(w.list('goals').first,
            goalEntryAllocation(w, w.list('goals').first, '999999', 1)),
        throwsStateError);
    expect(w.s, before);
  });
  test(
      'Gold precision, funding, linked edits, no-price and cascade retain unrelated data',
      () {
    final w = seed(), other = w.list('goals');
    Data buy(String price) => {
          ...goldEntryValues(w,
              grams: '7.12345',
              karat: 21,
              currency: 'KWD',
              price: price,
              noPrice: false),
          'n': 'سبيكة',
          'd': '2026-10-01',
          'acc': 'a'
        };
    final x = buy('54.12345678');
    w.saveGoldEntry(x);
    w.reconcileRecords();
    w.validate();
    w.validateFinancialIntegrity();
    final lot =
        rows(w.accounts.firstWhere((a) => a['type'] == 'gold')['lots']).last;
    final lid = lot['id'];
    final tx = w.transactions.firstWhere((t) => t['lot'] == lid);
    expect(tx['amt'], moneyRound(7.12345 * 21 / 24 * n(x['p']) * 100, 'USD'));
    w.recordGoldSale(lid, {
      'g': '1',
      'amt': '150',
      'acc': 'a',
      'date': '2026-11-01',
      'note': 'sale'
    });
    w.reconcileRecords();
    var current = Map<String, dynamic>.from(w.goldLot(lid)!['lot']);
    final sales = jsonEncode(current['sales']);
    final tid = tx['id'];
    w.saveGoldEntry({...x, 'n': 'وصف جديد'}, existing: current);
    w.reconcileRecords();
    current = Map<String, dynamic>.from(w.goldLot(lid)!['lot']);
    expect(jsonEncode(current['sales']), sales);
    expect(w.transactions.where((t) => t['lot'] == lid).single['id'], tid);
    w.validateFinancialIntegrity();
    final unknown = {
      ...goldEntryValues(w,
          grams: '7.12345',
          karat: 21,
          currency: 'KWD',
          price: '',
          noPrice: true),
      'n': 'بدون سعر',
      'd': '2026-10-01',
      'acc': ''
    };
    w.saveGoldEntry(unknown, existing: current);
    w.reconcileRecords();
    expect(w.goldLot(lid)!['lot']['sales'], current['sales']);
    expect(w.transactions.where((t) => t['lot'] == lid), isEmpty);
    w.validateFinancialIntegrity();
    w.deleteGoldEntry(lid);
    w.reconcileRecords();
    w.validateFinancialIntegrity();
    expect(w.goldLot(lid), isNull);
    expect(w.transactions.where((t) => t['saleLot'] == lid), isEmpty);
    expect(w.list('goals'), other);
  });
  test(
      'JSON backup retains all persisted fields and adds compatible original metadata',
      () {
    final w = seed(), before = w.copy(), b = walletJsonBackup(w);
    expect(b['_app'], 'MyWallet');
    expect(b['_appVer'], '3.0.19');
    expect(b['_at'], walletClock().millisecondsSinceEpoch);
    final restored = Wallet.decode(jsonEncode(b));
    for (final k in before.keys) expect(restored.s[k], before[k], reason: k);
    expect(w.s, before);
  });
  Future<void> sheet(WidgetTester t, EntryKind kind,
      {Data? initial,
      Data? lot,
      String? Function(String)? calc,
      Future<String?> Function(Data)? commit}) async {
    await t.binding.setSurfaceSize(const Size(393, 852));
    final w = seed();
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: ReferenceEntrySheet(
                kind: kind,
                wallet: () => w,
                month: '2026-02',
                initial: initial,
                lot: lot,
                english: false,
                currencies: const {
                  'USD': r'$',
                  'SAR': 'ريال',
                  'JPY': 'ين',
                  'KWD': 'دينار',
                  'GBP': '£'
                },
                categoryName: (s) => s,
                money: (v, c) => '$v $c',
                calculator: (s) async => calc?.call(s),
                commit: commit ?? (r) async => null))));
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String key) async {
    final f = find.byKey(Key(key));
    await t.ensureVisible(f);
    await t.tap(f);
    await t.pumpAndSettle();
  }

  String field(WidgetTester t, String key) =>
      t.widget<TextField>(find.byKey(Key('form-$key'))).controller!.text;
  testWidgets(
      'Goal currency conversion updates both fields and missing FX leaves the draft intact',
      (t) async {
    await sheet(t, EntryKind.goal, initial: seed().list('goals').first);
    await tap(t, 'choice-cur-SAR');
    expect(field(t, 'target'), '3750');
    expect(field(t, 'saved'), '1125');
    await tap(t, 'choice-cur-GBP');
    expect(field(t, 'target'), '3750');
    expect(find.byKey(const Key('entry-error')), findsOneWidget);
  });
  testWidgets(
      'Budget suggestion, live day preview and monthly-only fixed control',
      (t) async {
    await sheet(t, EntryKind.budget, initial: {
      'cat': 'أخرى',
      'amt': 3100,
      'cur': 'USD',
      'per': 'm',
      'fixed': true
    });
    expect(find.byKey(const Key('budget-fixed')), findsOneWidget);
    await tap(t, 'budget-use-average');
    expect(field(t, 'amt'), '200.02');
    await tap(t, 'choice-per-d');
    expect(find.byKey(const Key('budget-fixed')), findsNothing);
    expect(find.textContaining('(28)'), findsOneWidget);
    await tap(t, 'choice-cur-KWD');
    expect(field(t, 'amt'), '61.406');
    expect(t.takeException(), isNull);
  });
  testWidgets(
      'Gold total input recalculates per-gram price, karat and no-price controls',
      (t) async {
    var call = 0;
    await sheet(t, EntryKind.gold, calc: (_) => ['10', '1000'][call++]);
    await tap(t, 'form-g');
    await tap(t, 'form-cost');
    expect(double.parse(field(t, 'price')), closeTo(114.28571429, 1e-8));
    await tap(t, 'choice-karat-24');
    expect(field(t, 'price'), '100');
    expect(find.byKey(const Key('choice-karat-14')), findsNothing);
    await tap(t, 'gold-no-price');
    expect(find.byKey(const Key('choice-acc-a')), findsNothing);
    await tap(t, 'gold-no-price');
    expect(find.byKey(const Key('choice-acc-a')), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets(
      'All entry types fit Arabic and English at 320 and 430 pixels in both themes',
      (t) async {
    final w = seed();
    for (final width in [320.0, 430.0])
      for (final en in [false, true])
        for (final dark in [false, true])
          for (final kind in EntryKind.values) {
            await t.binding.setSurfaceSize(Size(width, 852));
            await t.pumpWidget(MaterialApp(
                theme: ThemeData(
                    brightness: dark ? Brightness.dark : Brightness.light),
                home: Scaffold(
                    body: Directionality(
                        textDirection:
                            en ? TextDirection.ltr : TextDirection.rtl,
                        child: ReferenceEntrySheet(
                            kind: kind,
                            wallet: () => w,
                            initial: kind == EntryKind.allocation
                                ? w.list('goals').first
                                : null,
                            lot: kind == EntryKind.sale
                                ? Map<String, dynamic>.from(
                                    w.goldLot('lot')!['lot'])
                                : null,
                            month: '2026-12',
                            english: en,
                            currencies: const {'USD': 'USD', 'SAR': 'SAR'},
                            categoryName: (s) => s,
                            money: (v, c) => '$v $c',
                            calculator: (s) async => null,
                            commit: (r) async => 'Keep draft')))));
            await t.pumpAndSettle();
            final scroll = find.byType(Scrollable).first;
            await t.drag(scroll, const Offset(0, -1300));
            await t.pumpAndSettle();
            expect(t.takeException(), isNull, reason: '$width/$en/$dark/$kind');
          }
  });
}
