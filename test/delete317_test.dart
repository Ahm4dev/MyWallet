import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/reference_forms.dart';
import 'audit312_test.dart' show clean;
import 'reference_ui_test.dart' show ReferenceMemoryStorage;

Future<dynamic> launch(WidgetTester t,
    {bool english = false,
    bool dark = false,
    double width = 393,
    Wallet? source}) async {
  walletClock = () => DateTime(2026, 12, 11, 12);
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = Size(width, 852);
  await t.binding.setSurfaceSize(Size(width, 852));
  final w = source ??
      Wallet.decode(Map<String, dynamic>.from(
          jsonDecode(File('test/audit308_fixture.json').readAsStringSync())));
  w.s['live'] = 0;
  w.s['lang'] = english ? 'en' : 'ar';
  w.s['theme'] = dark ? 'dark' : 'light';
  await t.pumpWidget(
      WalletApp(storageOverride: ReferenceMemoryStorage(w), testMode: true));
  await t.pumpAndSettle();
  return t.state(find.byType(WalletHome));
}

Future<void> pressDelete(WidgetTester t, {bool confirm = false}) async {
  await t.tap(find.byKey(const Key('entry-delete')));
  await t.pumpAndSettle();
  expect(find.byType(AlertDialog), findsOneWidget);
  await t.tap(find.text(confirm ? 'متابعة' : 'إلغاء').last);
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
      'All existing edit forms restore original red delete footer; cancel preserves records',
      (t) async {
    final dynamic h = await launch(t);
    final Wallet w = h.w;
    final a = w.account('a')!,
        pre = w.account('pre')!,
        acr = w.account('acr')!,
        goal = w.list('goals').first,
        debt = w.list('debts').first,
        lot = rows(w.account('g')!['lots']).first;
    final cases = <String, void Function()>{
      'transaction': () => h.transactionForm(
          existing: w.transactions.firstWhere((x) => x['id'] == 'expense')),
      'account': () => h.accountForm(a),
      'prepaid': () => h.prepaidAccountForm(a: pre),
      'accrued': () => h.prepaidAccountForm(a: acr, kind: 'acr'),
      'debt': () => h.debtForm(debt),
      'recurring': () => h.recurringForm(w.list('rec').first),
      'reconcile': () => h.reconcileForm(a, record: w.list('rcn').first),
      'task': () => h.taskForm(w.list('tasks').first),
      'category': () => h.categoryForm(w.list('cat').first),
      'budget': () => h.budgetForm(w.list('bud').first),
      'goal': () => h.goalForm(goal),
      'gold-edit': () => h.goldEdit(lot),
      'gold-sale-edit': () =>
          h.goldSellForm(lot, sale: rows(lot['sales']).first),
      'external-payment': () => h.externalPaymentForm(
          debt, {'id': 'external', 'amt': 100, 'date': '2026-12-11'})
    };
    final before = jsonEncode(w.copy());
    for (final e in cases.entries) {
      e.value();
      await t.pumpAndSettle();
      expect(find.byType(EntryDeleteButton), findsOneWidget, reason: e.key);
      final box = t.getRect(find.byType(EntryDeleteButton));
      expect(box.height, closeTo(44, .01));
      expect(box.width, closeTo(393 * .324, .01));
      await pressDelete(t);
      expect(find.byType(EntryDeleteButton), findsOneWidget, reason: e.key);
      expect(jsonEncode(w.copy()), before, reason: e.key);
      Navigator.of(t.element(find.byType(Scaffold).last)).pop();
      await t.pumpAndSettle();
      expect(t.takeException(), isNull, reason: e.key);
    }
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
  });
  testWidgets(
      'Confirmed deletes preserve unrelated records; recurring history and funded accounts remain safe',
      (t) async {
    final source = clean();
    source.upsert('rec', {
      'id': 'rec',
      'type': 'out',
      'acc': 'a',
      'cur': 'USD',
      'amt': 1000,
      'next': '2027-01-05',
      'day': 5,
      'per': 'm',
      'cat': 'أخرى',
      'note': 'subscription',
      'on': 1
    });
    for (final type in ['out', 'in'])
      source.putTx({
        'id': type == 'out' ? 'expense' : 'income',
        'type': type,
        'acc': 'a',
        'cur': 'USD',
        'amt': 1000,
        'date': '2026-12-11',
        'cat': type == 'out' ? 'أخرى' : 'راتب',
        'note': ''
      });
    source.upsert('goals', {
      'id': 'goal1',
      'name': 'Goal',
      'cur': 'USD',
      'target': 10000,
      'saved': 0,
      'date': '',
      'note': ''
    });
    final dynamic h = await launch(t, source: source);
    final Wallet w = h.w;
    final rec = w.list('rec').first;
    final history = jsonEncode(w.transactions);
    h.recurringForm(rec);
    await t.pumpAndSettle();
    await pressDelete(t, confirm: true);
    expect(w.list('rec'), isEmpty);
    expect(jsonEncode(w.transactions), history);
    final tx = w.transactions.firstWhere((x) => x['id'] == 'expense');
    final oldIds = w.transactions.map((x) => x['id']).toSet();
    h.transactionForm(existing: tx);
    await t.pumpAndSettle();
    await pressDelete(t, confirm: true);
    expect(
        w.transactions.map((x) => x['id']).toSet(), oldIds..remove(tx['id']));
    final account = w.account('a')!, beforeBalance = w.balance(account);
    final beforeTx = jsonEncode(w.transactions);
    h.accountForm(account);
    await t.pumpAndSettle();
    await pressDelete(t, confirm: true);
    expect(w.account('a')!['arch'], 1);
    expect(w.balance(w.account('a')!), beforeBalance);
    expect(jsonEncode(w.transactions), beforeTx);
    final goal = w.list('goals').first;
    h.goalForm(goal);
    await t.pumpAndSettle();
    await pressDelete(t, confirm: true);
    expect(w.list('goals'), isEmpty);
    expect(jsonEncode(w.transactions), beforeTx);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
  });
  testWidgets(
      'New records do not show delete; edit footer fits Arabic English and both themes',
      (t) async {
    for (final en in [false, true])
      for (final dark in [false, true])
        for (final width in [320.0, 430.0]) {
          final dynamic h =
              await launch(t, english: en, dark: dark, width: width);
          h.recurringForm();
          await t.pumpAndSettle();
          expect(find.byType(EntryDeleteButton), findsNothing);
          Navigator.of(t.element(find.byType(Scaffold).last)).pop();
          await t.pumpAndSettle();
          h.recurringForm((h.w as Wallet).list('rec').first);
          await t.pumpAndSettle();
          expect(find.byType(EntryDeleteButton), findsOneWidget);
          expect(t.getRect(find.byKey(const Key('entry-delete'))).bottom,
              lessThanOrEqualTo(852));
          expect(t.takeException(), isNull);
          await t.pumpWidget(const SizedBox());
          await t.pumpAndSettle();
        }
  });
}
