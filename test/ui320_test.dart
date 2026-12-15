import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/review_queries.dart';
import 'package:mywallet_flutter/domain_updates.dart';
import 'package:mywallet_flutter/transaction_editor.dart';
import 'package:mywallet_flutter/transaction_filters.dart';
import 'package:mywallet_flutter/number_pad.dart';
import 'package:mywallet_flutter/entry_scroll.dart';
import 'package:mywallet_flutter/zero_display.dart';
import 'ui319_test.dart' show launch;

List<String> selected(dynamic h) {
  final r = h.selectedRange(report: false);
  return (h.w as Wallet).filteredTransactions('${r['from']}', '${r['to']}', options: {
    ...h.txOptions as Data, 'type': h.filter, 'acc': h.accFilter, 'query': h.query,
  }).map((t) => '${t['id']}').toList();
}
Future<void> dispose(WidgetTester t) async {
  await t.pumpWidget(const SizedBox()); await t.pumpAndSettle();
}
void seed(dynamic h) {
  final w = h.w as Wallet;
  w.s['tx'] = [
    {'id':'prior','type':'in','date':'2026-11-20','acc':'a','amt':200,'av':200,'cur':'USD','cat':'أخرى'},
    {'id':'income','type':'in','date':'2026-12-01','acc':'a','amt':1000,'av':1000,'cur':'USD','cat':'أخرى'},
    {'id':'expense','type':'out','date':'2026-12-02','acc':'a','amt':2000,'av':2000,'cur':'USD','cat':'أخرى'},
    {'id':'transfer-in','type':'tr','date':'2026-12-03','acc':'b','to':'a','amt':300,'av':300,'amt2':300,'cur':'USD','cat':''},
    {'id':'transfer-out','type':'tr','date':'2026-12-04','acc':'a','to':'b','amt':400,'av':400,'amt2':400,'cur':'USD','cat':''},
  ];
  w.saveReconciliation('a', w.balance(w.account('a')!, '2026-12-05') + 500, '2026-12-05', 'stocktake');
}
void main() {
  test('Zero display handles amounts, percentages and counts without changing nonzero digits or dates', () {
    for (final s in ['0','0.00','٠','٠٫٠٠','۰','(0.00)','0%','-0.00','+0.0']) {
      expect(zeroAsDash(s), '-', reason:s);
    }
    expect(zeroAsDash('دخل 0 · صرف ٠'), 'دخل - · صرف -');
    for (final s in ['100','0.01','٠٫٠١','2026-10-10','10:00','00:00','USD0','0123','1,000']) {
      expect(zeroAsDash(s), s, reason:s);
    }
  });
  testWidgets('Add-category action shares prepaid and accrued horizontal choices, with no bottom row', (t) async {
    final dynamic h = await launch(t);
    for (final accrued in [false, true]) {
      h.prepaidAccountForm(kind: accrued ? 'acr' : 'pre');
      await t.pumpAndSettle();
      final add = find.text('+ تصنيف');
      final strip = find.ancestor(of:add, matching:find.byType(SingleChildScrollView)).first;
      expect(t.widget<SingleChildScrollView>(strip).scrollDirection, Axis.horizontal);
      expect(find.descendant(of:strip, matching:find.byKey(const Key('choice-pcat-أخرى'))), findsOneWidget);
      expect(t.widget<TextField>(find.byKey(const Key('form-amt'))).controller!.text, isEmpty);
      Navigator.pop(t.element(add)); await t.pumpAndSettle();
    }
    await dispose(t);
  });
  testWidgets('Creating a prepaid category retains the draft and selects the new category', (t) async {
    final dynamic h = await launch(t);
    h.prepaidAccountForm(); await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('form-name')), 'Retained draft');
    final add = find.text('+ تصنيف');
    await t.ensureVisible(add); await t.tap(add); await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('form-n')), 'New prepaid category');
    await t.tap(find.text('حفظ').last); await t.pumpAndSettle();
    expect(t.widget<TextField>(find.byKey(const Key('form-name'))).controller!.text, 'Retained draft');
    final choice = find.byKey(const Key('choice-pcat-New prepaid category'));
    expect(choice, findsOneWidget);
    final dynamic button = t.widget(choice);
    expect(button.selected, isTrue);
    expect((h.w as Wallet).list('cat').any((c)=>c['n']=='New prepaid category' && c['t']=='out'), isTrue);
    await dispose(t);
  });
  testWidgets('Transfer received and savings inputs start empty and preserve real exchange arithmetic', (t) async {
    final dynamic h = await launch(t);
    h.transactionForm(type:'tr'); await t.pumpAndSettle();
    final dynamic e = t.state(find.byType(TransactionEditor));
    expect(e.controls['amt2'].text, isEmpty);
    final pad = t.widget<ReferenceNumberPad>(find.byType(ReferenceNumberPad));
    pad.onKey('2'); await t.pump(); expect(e.controls['amt2'].text, '2');
    pad.onClear!(); await t.pump(); expect(e.controls['amt2'].text, isEmpty);
    expect(find.text('0'), findsOneWidget); // the keypad digit is still available
    Navigator.pop(t.element(find.byType(TransactionEditor))); await t.pumpAndSettle();
    h.savingsForm((h.w as Wallet).account('a')!); await t.pumpAndSettle();
    expect(t.widget<TextField>(find.byKey(const Key('form-amt'))).controller!.text, isEmpty);
    expect(t.widget<TextField>(find.byKey(const Key('form-amt'))).decoration!.hintText, '-');
    await dispose(t);
  });
  testWidgets('Downward drag closes all three entry types without saving or modifying financial data', (t) async {
    final dynamic h = await launch(t);
    final before = jsonEncode((h.w as Wallet).s);
    for (final type in ['out','in','tr']) {
      h.transactionForm(type:type); await t.pumpAndSettle();
      final scroll = find.descendant(of:find.byType(EntryScrollView), matching:find.byType(SingleChildScrollView)).first;
      await t.dragFrom(t.getRect(scroll).topCenter + const Offset(0,30), const Offset(0,180));
      await t.pumpAndSettle();
      expect(find.byType(TransactionEditor), findsNothing, reason:type);
      expect(jsonEncode((h.w as Wallet).s), before, reason:type);
    }
    await dispose(t);
  });
  testWidgets('Account stat taps drill into opening, receipts, payments and conditional reconciliations', (t) async {
    final dynamic h = await launch(t); seed(h);
    final w = h.w as Wallet;
    final before = jsonEncode(w.s);
    final recon = '${w.transactions.firstWhere((t)=>t['recon']!=null)['id']}';
    for (final e in <String,List<String>>{'open':['prior'], 'in':['transfer-in','income'], 'out':['transfer-out','expense'], 'adjust':[recon]}.entries) {
      h.refreshView(() {h.tab=2;h.detail=null;}); await t.pumpAndSettle();
      final target = find.byKey(Key('account-flow-a-${e.key}'));
      await t.ensureVisible(target); await t.tap(target); await t.pumpAndSettle();
      expect(h.tab,1);expect(h.detail,isNull);expect(selected(h),e.value);
      expect(find.byKey(const Key('active-transaction-filters')),findsOneWidget);
      expect(find.byKey(const Key('tx-filter-acc')),findsOneWidget);
      if(e.key!='open') expect(find.byKey(const Key('tx-filter-cashFlow')),findsOneWidget);
    }
    h.refreshView(() {h.tab=2;h.detail=null;}); await t.pumpAndSettle();
    expect(find.byKey(const Key('account-flow-b-adjust')), findsNothing);
    expect(jsonEncode(w.s),before);
    await dispose(t);
  });
  testWidgets('Visible filter chips remove individual conditions, preserve drill conditions on Apply and clear on exit', (t) async {
    final dynamic h = await launch(t); seed(h);
    h.accountFlowTransactions((h.w as Wallet).account('a')!,'in'); await t.pumpAndSettle();
    h.transactionFilters(); await t.pumpAndSettle();
    expect(find.byType(TransactionFilters),findsOneWidget);
    expect(find.text('تطبيق'),findsNothing);
    h.transactionFilters(); await t.pumpAndSettle();
    expect(h.txOptions['cashFlow'],'in');expect(selected(h),['transfer-in','income']);
    final chip = t.widget<InputChip>(find.byKey(const Key('tx-filter-cashFlow')));
    chip.onDeleted!(); await t.pumpAndSettle();
    expect(selected(h).length,5);expect(h.accFilter,'a');
    h.refreshView(() {h.tab=0;}); await t.pumpAndSettle();
    h.refreshView(() {h.tab=1;}); await t.pumpAndSettle();
    expect(h.txOptions,{'period':'m'});expect(h.accFilter,'');expect(h.filter,'all');
    expect(find.byKey(const Key('active-transaction-filters')),findsNothing);
    await dispose(t);
  });
  testWidgets('Report count, largest expense and highest spending day open the matching movements', (t) async {
    final dynamic h = await launch(t); seed(h);
    for(final index in [2,4,5]) {
      h.refreshView(() {h.tab=4;h.reportTab=0;h.month='2026-12';}); await t.pumpAndSettle();
      final target=find.byKey(Key('report-metric-$index'));
      await Scrollable.ensureVisible(t.element(target), alignment: .25);await t.pumpAndSettle();await t.tap(target);await t.pumpAndSettle();
      expect(h.tab,1);expect(h.detail,isNull);
      expect(selected(h), index==2 ? ['expense','income'] : ['expense']);
      expect(find.byKey(const Key('active-transaction-filters')),findsOneWidget);
    }
    await dispose(t);
  });
}
