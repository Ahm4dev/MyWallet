import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/transaction_editor.dart';
import 'package:mywallet_flutter/reference_forms.dart';
import 'package:mywallet_flutter/reference_ui.dart';
import 'package:mywallet_flutter/zero_display.dart';
import 'package:mywallet_flutter/gold_screen.dart';
import 'release324_test.dart' as release;

void main() {
  testWidgets('Requested numeric rows occupy the physical left column',
      (t) async {
    final dynamic h = await release.start(t);
    for (final en in [false, true]) {
      h.w.s['lang'] = en ? 'en' : 'ar';
      final Widget row = h.kv('Label', '125 USD', valueOnLeft: true);
      await t.pumpWidget(MaterialApp(
          home: Directionality(
              textDirection: en ? TextDirection.ltr : TextDirection.rtl,
              child: Scaffold(body: SizedBox(width: 320, child: row)))));
      await t.pumpAndSettle();
      final value = find.byType(ReferenceMoneyText);
      expect((t.widget(value) as ReferenceMoneyText).textAlign, TextAlign.left);
      expect(
          t.getCenter(value).dx, lessThan(t.getCenter(find.text('Label')).dx));
      expect(t.takeException(), isNull);
    }
    await release.end(t);
  });
  testWidgets('New task form uses task date caption', (t) async {
    final dynamic h = await release.start(t);
    h.taskForm();
    await t.pumpAndSettle();
    expect(find.text('تاريخ المهمة'), findsOneWidget);
    expect(find.text('تاريخ الاستحقاق'), findsNothing);
    expect(t.takeException(), isNull);
    await release.end(t);
  });
  testWidgets('Technical indicator label value and description are centered',
      (t) async {
    await t.pumpWidget(MaterialApp(
        home: GoldScreen(
            wallet: Wallet(), initialBars: [], mutate: (fn) async => fn())));
    await t.pumpAndSettle();
    final dynamic state = t.state(find.byType(GoldScreen));
    final Widget box = state.indicatorBox('RSI', '55', 'Balanced');
    await t.pumpWidget(
        MaterialApp(home: Scaffold(body: SizedBox(width: 180, child: box))));
    await t.pumpAndSettle();
    expect(
        t
            .widget<DisplayText>(find
                .byWidgetPredicate((w) => w is DisplayText && w.data == 'RSI'))
            .textAlign,
        TextAlign.center);
    expect(
        t.widget<ReferenceMoneyText>(find.byType(ReferenceMoneyText)).textAlign,
        TextAlign.center);
    expect(
        t
            .widget<DisplayText>(find.byWidgetPredicate(
                (w) => w is DisplayText && w.data == 'Balanced'))
            .textAlign,
        TextAlign.center);
    expect(t.takeException(), isNull);
  });
  for (final en in [false, true]) {
    testWidgets(
        'Type swipe preserves draft and respects inner scrolling (${en ? "en" : "ar"})',
        (t) async {
      await t.binding.setSurfaceSize(const Size(393, 852));
      final w = Wallet();
      w.s['lang'] = en ? 'en' : 'ar';
      w.s['accs'] = [
        {
          'id': 'a',
          'name': 'Cash',
          'type': 'cash',
          'cur': 'USD',
          'open': 100000
        },
        {
          'id': 'b',
          'name': 'Bank',
          'type': 'bank',
          'cur': 'USD',
          'open': 100000
        }
      ];
      final before = jsonEncode(w.s);
      final fields = <Data>[
        {
          'k': 'type',
          'value': 'out',
          'options': {'out': 'out', 'in': 'in', 'tr': 'tr'}
        },
        {'k': 'amt', 'value': '125', 'number': true},
        {
          'k': 'acc',
          'value': 'a',
          'options': {'a': 'Cash', 'b': 'Bank'}
        },
        {
          'k': 'to',
          'value': 'b',
          'options': {'a': 'Cash', 'b': 'Bank'}
        },
        {'k': 'amt2', 'value': '', 'number': true},
        {
          'k': 'cat',
          'value': w.list('cat').firstWhere((c) => c['t'] == 'out')['n']
        },
        {'k': 'date', 'value': today},
        {'k': 'tm', 'value': '12:00'},
        {'k': 'note', 'value': 'draft'},
        {
          'k': 'incomeMonthOffset',
          'value': '0',
          'options': {'0': 'current', '1': 'next'}
        }
      ];
      await t.pumpWidget(MaterialApp(
          home: Directionality(
              textDirection: en ? TextDirection.ltr : TextDirection.rtl,
              child: Scaffold(
                  body: TransactionEditor(
                      wallet: w,
                      fields: fields,
                      title: '',
                      categoryName: (s) => s)))));
      await t.pumpAndSettle();
      final dynamic state = t.state(find.byType(TransactionEditor));
      final segment = find.byType(EntrySegments);
      Future<void> swipe(double dx) async {
        await t.dragFrom(t.getCenter(segment), Offset(dx, 0));
        await t.pumpAndSettle();
      }

      final forward = en ? -160.0 : 160.0;
      await swipe(-forward);
      expect(state.type, 'out');
      await swipe(forward);
      expect(state.type, 'in');
      expect(find.text(en ? 'Current month' : 'الشهر الحالي'), findsOneWidget);
      await swipe(forward);
      expect(state.type, 'tr');
      await swipe(forward);
      expect(state.type, 'tr');
      state.active = 'amt2';
      await swipe(-forward);
      expect(state.type, 'in');
      expect(state.active, 'amt');
      await swipe(-forward);
      expect(state.type, 'out');
      await swipe(forward / 8);
      expect(state.type, 'out');
      expect(state.controls['amt'].text, '125');
      expect(state.controls['note'].text, 'draft');
      expect(state.values['acc'], 'a');
      final strips = find.byType(SingleChildScrollView);
      final horizontal = strips.evaluate().where((e) =>
          (e.widget as SingleChildScrollView).scrollDirection ==
          Axis.horizontal);
      if (horizontal.isNotEmpty) {
        await t.drag(
            find.byWidget(horizontal.first.widget), Offset(forward, 0));
        await t.pumpAndSettle();
        expect(state.type, 'out');
      }
      expect(jsonEncode(w.s), before);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
  }
}
