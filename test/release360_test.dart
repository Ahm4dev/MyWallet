import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/engine.dart';
import 'reference_ui_test.dart' show ReferenceMemoryStorage;

Wallet month({String? to}) {
  var c = 0;
  walletIdOverride = () => 'r${c++}';
  final w = Wallet()
    ..s['setup'] = 1
    ..s['live'] = 0;
  w.putAccount({'id': 'bank', 'name': 'Bank', 'type': 'bank', 'cur': 'USD', 'open': 0});
  var i = 0;
  void tx(String type, String cat, int amt, String date) => w.putTx({
        'id': 't${i++}', 'type': type, 'acc': 'bank', 'amt': amt, 'date': date, 'tm': '10:00',
        'cat': cat, 'to': '', 'amt2': 0, 'note': ''
      });
  tx('in', 'راتب', 310000, '2026-12-01');
  tx('out', 'مواصلات', 10000, '2026-12-02'); // recorded first, but small
  tx('out', 'بقالة وسوبر ماركت', 90000, '2026-12-05');
  w.validate();
  return w;
}

Future<String> reportsText(WidgetTester t, Wallet w) async {
  await t.pumpWidget(WalletApp(storageOverride: ReferenceMemoryStorage(w), testMode: true));
  await t.pumpAndSettle();
  final home = t.state(find.byType(WalletHome)) as dynamic;
  home.refreshView(() => home.tab = 4);
  await t.pumpAndSettle();
  final texts = <String>[];
  for (var k = 0; k < 12; k++) {
    for (final e in find.byWidgetPredicate((w) => w is RichText).evaluate()) {
      texts.add((e.widget as RichText).text.toPlainText().replaceAll(RegExp('[\\u2066-\\u2069]'), ''));
    }
    await t.drag(find.byType(Scrollable).first, const Offset(0, -300));
    await t.pumpAndSettle();
  }
  return texts.join('\n');
}

void main() {
  testWidgets('surplus ratio counts the income of the days passed; Highest is the largest category', (t) async {
    walletClock = () => DateTime(2026, 12, 15, 12);
    final all = await reportsText(t, month());
    // 3,100 × 15/31 = 1,500 earned so far; (1,500 − 1,000) / 1,500 = 33.33%.
    expect(all, contains('33.33%'));
    expect(all, isNot(contains('67.74%'))); // the old whole-income ratio
    // Income versus expenses on the same basis: 1,000 / 1,500 = 67%; the bar
    // 1,500 : 1,000 = 60% / 40%.
    expect(all, contains('المصروفات = 67% من الإيرادات'));
    expect(all, contains('إيرادات 60%'));
    expect(all, contains('مصروفات 40%'));
    final highest = all.indexOf('الأعلى');
    expect(highest, isNot(-1));
    expect(all.substring(highest, highest + 40), contains('بقالة'));
  });

  testWidgets('a finished month counts all its income', (t) async {
    walletClock = () => DateTime(2027, 1, 10, 12);
    final w = month();
    final home = await () async {
      await t.pumpWidget(WalletApp(storageOverride: ReferenceMemoryStorage(w), testMode: true));
      await t.pumpAndSettle();
      return t.state(find.byType(WalletHome)) as dynamic;
    }();
    // December, chosen from the month chip.
    home.refreshView(() {
      home.tab = 4;
      home.month = '2026-12';
    });
    await t.pumpAndSettle();
    final texts = [
      for (final e in find.byWidgetPredicate((w) => w is RichText).evaluate())
        (e.widget as RichText).text.toPlainText().replaceAll(RegExp('[\\u2066-\\u2069]'), '')
    ].join('\n');
    // (3,100 − 1,000) / 3,100 = 67.74%; 1,000 / 3,100 = 32%.
    expect(texts, contains('67.74%'));
    expect(texts, contains('المصروفات = 32% من الإيرادات'));
  });
}
