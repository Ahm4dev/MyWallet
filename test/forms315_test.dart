import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/number_pad.dart';
import 'reference_ui_test.dart' show ReferenceMemoryStorage;

void main() {
  testWidgets(
      'All add/edit and secondary input routes fit Android sizes and cancel without financial mutations',
      (t) async {
    walletClock = () => DateTime(2026, 12, 11, 12);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetViewInsets);
    for (final weight in [400, 600, 700, 800]) {
      final f = FontLoader('Cairo')
        ..addFont(rootBundle.load('assets/Cairo-$weight.ttf'));
      await t.runAsync(f.load);
    }
    for (final e in {
      'MaterialIcons':
          '../toolchain/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      'Noto Color Emoji': '/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf'
    }.entries) {
      final f = FontLoader(e.key)
        ..addFont(Future.value(
            ByteData.sublistView(File(e.value).readAsBytesSync())));
      await t.runAsync(f.load);
    }
    Directory('../inspection/audit315').createSync(recursive:true);
    final results = <Map<String, dynamic>>[];
    for (final width in [320.0, 393.0, 430.0])
      for (final english in [false, true])
        for (final dark in [false, true]) {
          t.view.physicalSize = Size(width, 852);
          await t.binding.setSurfaceSize(Size(width, 852));
          final w = Wallet.decode(Map<String, dynamic>.from(jsonDecode(
              File('test/audit308_fixture.json').readAsStringSync())));
          w.s['lang'] = english ? 'en' : 'ar';
          w.s['theme'] = dark ? 'dark' : 'light';
          w.s['live'] = 0;
          await t.pumpWidget(RepaintBoundary(
              key: const Key('forms315-frame'),
              child: WalletApp(
                  storageOverride: ReferenceMemoryStorage(w), testMode: true)));
          await t.pumpAndSettle();
          final dynamic home = t.state(find.byType(WalletHome));
          final Wallet live = home.w;
          final a = live.account('a')!,
              pre = live.account('pre')!,
              acr = live.account('acr')!,
              goal = live.list('goals').first,
              debt = live.list('debts').first,
              lot = rows(live.account('g')!['lots']).first;
          final cases = <String, void Function()>{
            'expense-add': () => home.transactionForm(),
            'income-add': () => home.transactionForm(type: 'in'),
            'transfer-add': () => home.transactionForm(type: 'tr'),
            'expense-edit': () => home.transactionForm(
                existing:
                    live.transactions.firstWhere((t) => t['id'] == 'expense')),
            'income-edit': () => home.transactionForm(
                existing:
                    live.transactions.firstWhere((t) => t['id'] == 'income')),
            'transfer-edit': () => home.transactionForm(
                existing:
                    live.transactions.firstWhere((t) => t['id'] == 'transfer')),
            'account-add': () => home.accountForm(),
            'account-edit': () => home.accountForm(a),
            'savings': () => home.savingsForm(a),
            'budget-add': () => home.budgetForm(),
            'budget-edit': () => home.budgetForm(live.list('bud').first),
            'goal-add': () => home.goalForm(),
            'goal-edit': () => home.goalForm(goal),
            'allocation': () => home.allocateForm(goal),
            'distribution': () => home.goalDistribution(focus: goal['id']),
            'gold-add': () => home.goldBuyForm(),
            'gold-sale': () => home.goldSellForm(lot),
            'gold-price': () => home.manualGoldPrice(),
            'debt-add': () => home.debtForm(),
            'debt-edit': () => home.debtForm(debt),
            'debt-external-payment': () => home.externalPaymentForm(
                debt, {'id': 'external', 'amt': 100, 'date': '2026-12-11'}),
            'prepaid-add': () => home.prepaidAccountForm(),
            'prepaid-edit': () => home.prepaidAccountForm(a: pre),
            'accrued-add': () => home.prepaidAccountForm(kind: 'acr'),
            'accrued-edit': () => home.prepaidAccountForm(a: acr, kind: 'acr'),
            'prepaid-fund': () => home.prepaidFunding(pre),
            'prepaid-use': () => home.expenseRecognition(pre),
            'accrued-more': () => home.expenseRecognition(acr),
            'accrued-settle': () => home.prepaidFunding(acr),
            'plan-add': () => home.amortForm(pre),
            'plan-reschedule': () => home.amortForm(pre, reschedule: true),
            'recurring-add': () => home.recurringForm(),
            'recurring-edit': () => home.recurringForm(live.list('rec').first),
            'reconcile-add': () => home.reconcileForm(a),
            'reconcile-edit': () =>
                home.reconcileForm(a, record: live.list('rcn').first),
            'category-add': () => home.categoryForm(),
            'category-edit': () => home.categoryForm(live.list('cat').first),
            'task-add': () => home.taskForm(),
            'task-edit': () => home.taskForm(live.list('tasks').first),
            'rates': () => home.manualRate(),
            'pin-setup': () => home.setupPin(),
            'pin-verify': () => home.form('تحقق من الرمز الحالي', <Data>[
                  {
                    'k': 'pin',
                    'label': 'الرمز الحالي',
                    'secret': true,
                    'max': 6,
                    'number': true
                  }
                ]),
            'filters': () => home.transactionFilters()
          };
          final before = jsonEncode(live.copy());
          for (final test in cases.entries) {
            File('../inspection/audit315/current-form.txt')
                .writeAsStringSync('$width/$english/$dark/${test.key}');
            test.value();
            await t.pumpAndSettle();
            expect(t.takeException(), isNull,
                reason: '$width/$english/$dark/${test.key}');
            // The Save action must remain inside the viewport when the custom keypad is shown.
            final save = find.text(english ? 'Save' : 'حفظ');
            if (save.evaluate().isNotEmpty &&
                find.byType(ReferenceNumberPad).evaluate().isNotEmpty) {
              expect(t.getRect(save.last).bottom, lessThanOrEqualTo(852),
                  reason: test.key);
            }
            if (width == 393 && !english) {
              await t.runAsync(() async {
                final boundary = t.renderObject<RenderRepaintBoundary>(
                        find.byKey(const Key('forms315-frame'))),
                    img = await boundary.toImage(pixelRatio: 1),
                    data = await img.toByteData(format: ui.ImageByteFormat.png);
                File('../inspection/audit315/native-${test.key}-${dark ? 'dark' : 'light'}.png')
                    .writeAsBytesSync(data!.buffer.asUint8List());
                img.dispose();
              });
            }
            results.add({
              'form': test.key,
              'width': width,
              'lang': english ? 'en' : 'ar',
              'dark': dark,
              'passed': true
            });
            Navigator.of(t.element(find.byType(Scaffold).last)).pop();
            await t.pumpAndSettle();
            expect(t.takeException(), isNull, reason: 'cancel ${test.key}');
            expect(jsonEncode(live.copy()), before,
                reason: 'cancel ${test.key} changed wallet');
          }
          await t.pumpWidget(const SizedBox());
          await t.pumpAndSettle();
        }
    File('../inspection/audit315/form-matrix-results.json')
        .writeAsStringSync(jsonEncode(results));
  });
  testWidgets(
      'Task quick dates and save/add another persist one task and start a clean draft',
      (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(393, 852);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    await t.binding.setSurfaceSize(const Size(393, 852));
    final w = Wallet()..s['setup'] = 1;
    w.s['live'] = 0;
    await t.pumpWidget(
        WalletApp(storageOverride: ReferenceMemoryStorage(w), testMode: true));
    await t.pumpAndSettle();
    final dynamic home = t.state(find.byType(WalletHome));
    home.taskForm();
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('form-t')), 'مهمة اختبار');
    await t.tap(find.text('غدًا'));
    await t.pumpAndSettle();
    expect(
        t.widget<TextField>(find.byKey(const Key('form-due'))).controller!.text,
        '2026-12-12');
    await t.ensureVisible(find.text('حفظ وإضافة أخرى'));
    await t.tap(find.text('حفظ وإضافة أخرى'));
    await t.pumpAndSettle();
    expect((home.w as Wallet).list('tasks').single['t'], 'مهمة اختبار');
    expect((home.w as Wallet).list('tasks').single.containsKey('__addAnother'),
        isFalse);
    expect(
        t.widget<TextField>(find.byKey(const Key('form-t'))).controller!.text,
        isEmpty);
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
  });
}
