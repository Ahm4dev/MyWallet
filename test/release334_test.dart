import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/domain_updates.dart';
import 'package:mywallet_flutter/currency_picker.dart';
import 'package:mywallet_flutter/transaction_editor.dart';
import 'reference_ui_test.dart' show ReferenceMemoryStorage;


Wallet seed() {
  var c = 0;
  walletIdOverride = () => 'gen${c++}';
  final w = Wallet()..s['setup'] = 1..s['live'] = 0..s['rates'] = {'USD': 1, 'EGP': 50};
  w.putAccount({'id': 'cash', 'name': 'الخزينة', 'type': 'cash', 'cur': 'USD', 'open': 500000});
  w.putAccount({'id': 'pre', 'name': 'إيجار مقدم', 'type': 'pre', 'cur': 'USD', 'open': 0, 'pcat': 'إيجار'});
  w.putAccount({'id': 'acr', 'name': 'فواتير مستحقة', 'type': 'acr', 'cur': 'USD', 'open': 0, 'pcat': 'فواتير'});
  w.putTx({'id': 'f1', 'type': 'tr', 'acc': 'cash', 'to': 'pre', 'amt': 60000, 'amt2': 0, 'date': '2026-10-01', 'tm': '09:00', 'cat': '', 'note': 'دفعة الإيجار'});
  w.createPlan('pre', 60000, 6, '2026-10-15');
  w.processPlans();
  w.putTx({'id': 'a1', 'type': 'out', 'acc': 'acr', 'amt': 20000, 'date': '2026-11-02', 'tm': '10:00', 'cat': 'فواتير', 'to': '', 'amt2': 0, 'note': 'كهرباء'});
  w.putTx({'id': 's1', 'type': 'tr', 'acc': 'cash', 'to': 'acr', 'amt': 15000, 'amt2': 0, 'date': '2026-11-20', 'tm': '10:00', 'cat': '', 'note': ''});
  w.newDebt({'id': 'd1', 'who': 'أحمد', 'dir': 'out', 'amt': 100000, 'cur': 'USD', 'date': '2026-09-01', 'due': '2027-03-01', 'note': 'سلفة'}, 'cash');
  w.repay(w.list('debts').first, 30000, 'cash', '2026-10-10');
  w.recordExternalPayment(w.list('debts').first, 10000, '2026-11-05');
  w.reconcileRecords();
  return w;
}

void main() {
  testWidgets('prepaid, accrued and debt pages list all transactions; currency picker', (t) async {
    walletClock = () => DateTime(2026, 12, 14, 12);
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(393, 1400);
    await t.pumpWidget(WalletApp(storageOverride: ReferenceMemoryStorage(seed()), testMode: true));
    await t.pumpAndSettle();
    final home = t.state(find.byType(WalletHome)) as dynamic;
    Wallet w() => home.w as Wallet;
    // prepaid page
    home.openDynamic('المقدم والمستحق', () => home.prepaidPage() as List<Widget>);
    await t.pumpAndSettle();
    await t.tap(find.text('إيجار مقدم').first); await t.pumpAndSettle();
    final preRows = find.descendant(of: find.byKey(const ValueKey('account-movements-pre')), matching: find.byType(InkWell));
    expect(preRows, findsNWidgets(w().transactions.where((x) => x['acc'] == 'pre' || x['to'] == 'pre').length));
    expect(preRows, findsNWidgets(3));
    await t.tap(preRows.first); await t.pumpAndSettle();
    expect(find.byType(TransactionEditor), findsOneWidget);
    Navigator.of(t.element(find.byType(TransactionEditor))).pop(); await t.pumpAndSettle();
    Navigator.of(t.element(find.byKey(const ValueKey('account-movements-pre')))).pop(); await t.pumpAndSettle();
    // accrued
    await t.ensureVisible(find.text('فواتير مستحقة').first);
    await t.tap(find.text('فواتير مستحقة').first); await t.pumpAndSettle();
    final acrRows = find.descendant(of: find.byKey(const ValueKey('account-movements-acr')), matching: find.byType(InkWell));
    expect(acrRows, findsNWidgets(2));
    Navigator.of(t.element(find.byKey(const ValueKey('account-movements-acr')))).popUntil((r) => r.isFirst); await t.pumpAndSettle();
    // debts
    home.openDynamic('الديون', () => home.secondaryPage('debt') as List<Widget>);
    await t.pumpAndSettle();
    await t.tap(find.text('أحمد').first); await t.pumpAndSettle();
    final debtRows = find.descendant(of: find.byKey(const ValueKey('debt-movements-d1')), matching: find.byType(InkWell));
    expect(debtRows, findsNWidgets(3));
    await t.tap(debtRows.first); await t.pumpAndSettle();

    t.state<NavigatorState>(find.byType(Navigator).first).popUntil((r) => r.isFirst); await t.pumpAndSettle();
    // currency picker
    home.openDynamic('العملات', () => home.currencySettings() as List<Widget>);
    await t.pumpAndSettle();
    await t.tap(find.textContaining('الدولار الأمريكي').first); await t.pumpAndSettle();
    expect(find.byType(CurrencyPickerSheet), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('currency-picker-search')), 'جنيه'); await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('currency-option-EGP')), findsOneWidget);
    expect(find.byKey(const ValueKey('currency-option-USD')), findsNothing);
    await t.tap(find.byKey(const ValueKey('currency-option-EGP'))); await t.pumpAndSettle();
    expect(w().base, 'EGP');
    await t.pumpWidget(const SizedBox()); await t.pump(const Duration(seconds: 30));
  });
}
