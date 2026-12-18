import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/reference_ui.dart';
import 'release324_test.dart' as release;

void main() {
  for (final en in [false, true]) {
    testWidgets(
        'Blank reserve clears existing savings, preserves balances (${en ? "en" : "ar"})',
        (t) async {
      final dynamic h = await release.start(t);
      h.w.s['lang'] = en ? 'en' : 'ar';
      h.w.setSavings(h.w.account('a'), 25000.0, '2026-12-11');
      final balance = h.w.balance(h.w.account('a'));
      final movements = jsonEncode(h.w.transactions);
      h.savingsForm(h.w.account('a'));
      await t.pumpAndSettle();
      final field = find.byType(TextField).first;
      final c = t.widget<TextField>(field).controller!;
      c.clear();
      t.widget<TextField>(field).onChanged?.call('');
      await t.pumpAndSettle();
      await t.tap(find.text(en ? 'Save' : 'حفظ').last);
      await t.pumpAndSettle();
      expect(h.w.reserved(h.w.account('a')), 0);
      expect(h.w.balance(h.w.account('a')), balance);
      expect(jsonEncode(h.w.transactions), movements);
      expect(t.takeException(), isNull);
      // Saving a newly empty reserve also succeeds, without a compulsory zero.
      h.savingsForm(h.w.account('a'));
      await t.pumpAndSettle();
      expect(t.widget<TextField>(find.byType(TextField).first).controller!.text,
          '');
      await t.tap(find.text(en ? 'Save' : 'حفظ').last);
      await t.pumpAndSettle();
      expect(h.w.reserved(h.w.account('a')), 0);
      expect(find.text(en ? 'Reserve savings' : 'تخصيص مبلغ للادخار'),
          findsNothing);
      expect(t.takeException(), isNull);
      await release.end(t);
    });
    testWidgets(
        'Home account subtitle shows exactly one currency with and without reserve (${en ? "en" : "ar"})',
        (t) async {
      for (final sample in [
        for (final cur in ['USD', 'SAR', 'EGP'])
          for (final hidden in [false, true])
            for (final reserve in [0.0, 25000.0]) (cur, hidden, reserve)
      ]) {
        final dynamic h = await release.start(t);
        h.w.s['lang'] = en ? 'en' : 'ar';
        final (cur, hidden, reserve) = sample;
        h.w.s['hide'] = hidden ? 1 : 0;
        final a = h.w.account('a');
        a['cur'] = cur;
        a['savingsReserve'] = reserve;
        a.remove('savingsHistory');
        final Widget tile = h.accountTile(a);
        await t.pumpWidget(MaterialApp(
            home: Directionality(
                textDirection: en ? TextDirection.ltr : TextDirection.rtl,
                child: Scaffold(body: SizedBox(width: 320, child: tile)))));
        await t.pumpAndSettle();
        final texts = t
            .widgetList<ReferenceMoneyText>(find.byType(ReferenceMoneyText))
            .map((w) => w.value)
            .toList();
        final line = texts.firstWhere(
            (v) =>
                v.contains(en ? 'Cash' : 'نقدي') ||
                v.contains(en ? 'Reserved savings' : 'مجنب للادخار'),
            orElse: () => texts.first);
        final symbol = h.symbol(a['cur']) as String;
        expect(RegExp(RegExp.escape(symbol)).allMatches(line).length, 1,
            reason: line);
        expect(line.contains(en ? 'Reserved savings' : 'مجنب للادخار'),
            reserve > 0);
        expect(t.takeException(), isNull);
      }
      await release.end(t);
    });
  }
}
