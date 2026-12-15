import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/integrity.dart';
import 'package:mywallet_flutter/alerts.dart';
import 'package:mywallet_flutter/debt_plan.dart';
import 'package:mywallet_flutter/domain_updates.dart';
import 'package:mywallet_flutter/excel_wallet.dart';
import 'package:mywallet_flutter/number_pad.dart';
import 'reference_ui_test.dart' show ReferenceMemoryStorage;

Wallet base() {
  var c = 0;
  walletIdOverride = () => 'h${c++}';
  final w = Wallet()
    ..s['setup'] = 1
    ..s['live'] = 0;
  w.putAccount({'id': 'cash', 'name': 'Cash', 'type': 'cash', 'cur': 'USD', 'open': 500000});
  return w;
}

Data lent(Wallet w) {
  w.newDebt({'id': 'd1', 'who': 'Ali', 'dir': 'out', 'amt': 100000, 'cur': 'USD',
    'date': '2026-11-01', 'due': '', 'note': ''}, 'cash');
  final d = w.list('debts').first;
  d['plan'] = w.debtPlanFrom({'inst': '1', 'count': '4', 'first': '2026-12-01', 'every': 'm'}, '2026-11-01');
  w.upsert('debts', d);
  w.reconcileRecords();
  w.validate();
  w.validateFinancialIntegrity();
  return w.list('debts').first;
}

void main() {
  setUp(() => walletClock = () => DateTime(2026, 12, 15, 12));

  group('Installments for receivables and payables', () {
    test('schedule, settlement in order, validation', () {
      final w = base();
      var d = lent(w);
      final s = w.debtSchedule(d);
      expect(s.map((e) => e['date']), ['2026-12-01', '2027-01-01', '2027-02-01', '2027-03-01']);
      expect(s.map((e) => e['amt']), [25000, 25000, 25000, 25000]);
      expect(w.nextDebtInstallment(d)!['i'], 0);
      w.repay(d, 30000, 'cash', '2026-12-02');
      w.reconcileRecords();
      w.validateFinancialIntegrity();
      d = w.list('debts').first;
      final after = w.debtSchedule(d);
      expect(after[0]['left'], 0);
      expect(after[1]['paid'], 5000);
      expect(w.nextDebtInstallment(d)!['i'], 1);
      expect(addDebtPeriods('2026-01-31', 'm', 1), '2026-02-28');
      expect(addDebtPeriods('2026-01-31', 'q', 1), '2026-04-30');
      expect(addDebtPeriods('2026-01-01', 'w', 2), '2026-01-15');
      expect(() => w.debtPlanFrom({'inst': '1', 'count': '1', 'first': '2026-12-01'}, '2026-11-01'),
          throwsStateError);
      // An older loan: the first installment may be before the record date.
      expect(w.debtPlanFrom({'inst': '1', 'count': '3', 'first': '2026-10-01', 'every': 'm'}, '2026-11-01'),
          {'n': 3, 'start': '2026-10-01', 'every': 'm'});
      expect(() => w.debtPlanFrom({'inst': '1', 'count': '3', 'first': '2026-13-40'}, '2026-11-01'),
          throwsStateError);
      expect(w.debtPlanFrom({'inst': '0'}, '2026-11-01'), isNull);
      expect(w.debtPlanFrom({'inst': '1', 'count': '3', 'first': '', 'every': 'w'}, '2026-11-01'),
          {'n': 3, 'start': '2026-11-08', 'every': 'w'});
    });

    test('alerts for an overdue or near installment, Excel keeps the plan', () {
      final w = base();
      lent(w);
      expect(w.alertList().any((a) => '${a['k']}'.startsWith('dinstover:d1:0')), isTrue);
      final x = WalletExcel.decode(WalletExcel.encode(w));
      final plan = x.debtPlan(x.list('debts').first);
      expect(plan, {'n': 4, 'start': '2026-12-01', 'every': 'm'});
    });

    testWidgets('debt page lists installments; tapping one pre-fills its amount; edit form has no extra fields',
        (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(393, 1400);
      addTearDown(t.view.reset);
      final w = base();
      lent(w);
      await t.pumpWidget(WalletApp(storageOverride: ReferenceMemoryStorage(w), testMode: true));
      await t.pumpAndSettle();
      final home = t.state(find.byType(WalletHome)) as dynamic;
      home.openDynamic('الحقوق والالتزامات', () => home.secondaryPage('debt') as List<Widget>);
      await t.pumpAndSettle();
      expect(find.textContaining('🤝 الحقوق والالتزامات'), findsOneWidget);
      expect(find.textContaining('القسط 1/4'), findsOneWidget);
      await t.tap(find.text('Ali').first);
      await t.pumpAndSettle();
      final schedule = find.byKey(const ValueKey('debt-schedule-d1'));
      expect(schedule, findsOneWidget);
      expect(find.descendant(of: schedule, matching: find.byType(InkWell)), findsNWidgets(4));
      await t.tap(find.descendant(of: schedule, matching: find.byType(InkWell)).first);
      await t.pumpAndSettle();
      expect(find.text('تسجيل دفعة'), findsOneWidget);
      expect(find.text('250'), findsWidgets);
      Navigator.of(t.element(find.text('تسجيل دفعة'))).pop();
      await t.pumpAndSettle();
      home.debtForm(w.list('debts').first);
      await t.pumpAndSettle();
      expect(find.text('تعديل حق أو التزام'), findsOneWidget);
      expect(find.textContaining('مسدد سابق'), findsNothing);
      expect(find.textContaining('سعر تحويل'), findsNothing);
      // No debt date when editing; an installment debt shows only its
      // optional first-installment date under "more details".
      expect(find.text('التاريخ'), findsNothing);
      expect(find.text('تفاصيل إضافية'), findsOneWidget);
      await t.tap(find.text('حفظ').last);
      await t.pumpAndSettle();
      expect((home.w as Wallet).list('debts').first['date'], '2026-11-01');
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 30));
    });
  });

  testWidgets('new receivable in installments: no date fields, first one a period after today',
      (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(393, 1000);
    addTearDown(t.view.reset);
    final w = base();
    await t.pumpWidget(WalletApp(storageOverride: ReferenceMemoryStorage(w), testMode: true));
    await t.pumpAndSettle();
    final home = t.state(find.byType(WalletHome)) as dynamic;
    home.debtForm();
    await t.pumpAndSettle();
    expect(find.text('تفاصيل إضافية'), findsNothing);
    expect(find.text('التاريخ'), findsNothing);
    expect(find.text('تاريخ أول قسط (اختياري)'), findsNothing);
    // Single payment: due date shown, installment fields hidden.
    expect(find.text('تاريخ الاستحقاق'), findsOneWidget);
    expect(find.text('عدد الأقساط'), findsNothing);
    await t.enterText(find.byType(TextField).first, 'Sara');
    await t.tap(find.byType(TextField).at(1));
    await t.pump();
    for (final k in ['1', '2', '0', '0']) {
      await t.tap(find.text(k).last);
      await t.pump();
    }
    await t.ensureVisible(find.text('على أقساط'));
    await t.tap(find.text('على أقساط'));
    await t.pumpAndSettle();
    expect(find.text('تاريخ الاستحقاق'), findsNothing);
    expect(find.text('عدد الأقساط'), findsOneWidget);
    // The optional first-installment date sits under "more details".
    expect(find.text('تفاصيل إضافية'), findsOneWidget);
    await t.ensureVisible(find.text('عدد الأقساط'));
    await t.tap(find.descendant(
        of: find.ancestor(of: find.text('عدد الأقساط'), matching: find.byType(Row)).first,
        matching: find.byType(TextField)));
    await t.pump();
    await t.tap(find.text('4').last);
    await t.pump();
    await t.ensureVisible(find.text('أسبوعيًا'));
    await t.tap(find.text('أسبوعيًا'));
    await t.pumpAndSettle();
    await t.tap(find.text('حفظ').last);
    await t.pumpAndSettle();
    final d = (home.w as Wallet).list('debts').single;
    expect(d['who'], 'Sara');
    expect(d['date'], '2026-12-15');
    expect(d['plan'], {'n': 4, 'start': '2026-12-22', 'every': 'w'});
    expect(d['due'], '2027-01-12');
    final first = (home.w as Wallet).alertList();
    expect(first, isEmpty); // first installment is a week away
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
  });

  testWidgets('a chosen first installment date starts the schedule; editing keeps it',
      (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(393, 1000);
    addTearDown(t.view.reset);
    final w = base();
    w.newDebt({'id': 'd9', 'who': 'Mona', 'dir': 'in', 'amt': 60000, 'cur': 'USD',
      'date': '2026-12-15', 'due': '', 'note': ''}, null);
    final d = w.list('debts').first;
    d['plan'] = {'n': 3, 'start': '2027-01-10', 'every': 'm'};
    d['due'] = '2027-03-10';
    w.upsert('debts', d);
    await t.pumpWidget(WalletApp(storageOverride: ReferenceMemoryStorage(w), testMode: true));
    await t.pumpAndSettle();
    final home = t.state(find.byType(WalletHome)) as dynamic;
    home.debtForm((home.w as Wallet).list('debts').first);
    await t.pumpAndSettle();
    expect(find.text('تفاصيل إضافية'), findsOneWidget);
    await t.tap(find.text('حفظ').last);
    await t.pumpAndSettle();
    var saved = (home.w as Wallet).list('debts').first;
    expect(saved['plan'], {'n': 3, 'start': '2027-01-10', 'every': 'm'});
    expect(saved['due'], '2027-03-10');
    expect((home.w as Wallet).debtSchedule(saved).map((e) => e['date']),
        ['2027-01-10', '2027-02-10', '2027-03-10']);
    // Same schedule through the form logic with an explicit date.
    expect((home.w as Wallet).debtPlanFrom(
        {'inst': '1', 'count': '3', 'first': '2027-02-01', 'every': 'q'}, '2026-12-15'),
        {'n': 3, 'start': '2027-02-01', 'every': 'q'});
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
  });

  test('calculator result shown above the keypad only for expressions', () {
    expect(entryCalcPreview('12+30'), '42');
    expect(entryCalcPreview('10×3-5'), '25');
    expect(entryCalcPreview('12'), isNull);
    expect(entryCalcPreview('12+'), isNull);
    expect(entryCalcPreview('-5'), isNull);
  });

  testWidgets('top notice and bell alerts can be swiped away', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(393, 900);
    addTearDown(t.view.reset);
    final w = base();
    lent(w);
    await t.pumpWidget(WalletApp(storageOverride: ReferenceMemoryStorage(w), testMode: true));
    await t.pumpAndSettle();
    final app = t.state(find.byType(WalletApp)) as dynamic;
    app.notices.show('رسالة تجريبية');
    await t.pump();
    expect(find.text('رسالة تجريبية'), findsOneWidget);
    await t.drag(find.text('رسالة تجريبية'), const Offset(300, 0));
    await t.pumpAndSettle();
    expect(find.text('رسالة تجريبية'), findsNothing);
    expect(app.notices.message, isNull);
    final home = t.state(find.byType(WalletHome)) as dynamic;
    home.openDynamic('التنبيهات', () => home.notifications() as List<Widget>);
    await t.pumpAndSettle();
    final alert = find.textContaining('القسط 1/4');
    expect(alert, findsOneWidget);
    await t.drag(alert, const Offset(-300, 0));
    await t.pumpAndSettle();
    expect(find.textContaining('القسط 1/4'), findsNothing);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
  });
}
