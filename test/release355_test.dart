import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/engine.dart';
import 'reference_ui_test.dart' show ReferenceMemoryStorage;

/// "Balance after remaining budget" = cash available − the budget remaining
/// shown on the home card and the budget page.
void main() {
  setUp(() => walletClock = () => DateTime(2026, 12, 15, 12));

  Future<(Wallet, dynamic)> start(WidgetTester t, int restaurants) async {
    var c = 0;
    walletIdOverride = () => 'b${c++}';
    final w = Wallet()
      ..s['setup'] = 1
      ..s['live'] = 0;
    w.putAccount({'id': 'cash', 'name': 'Cash', 'type': 'cash', 'cur': 'USD', 'open': 500000});
    w.s['bud'] = [
      {'id': 'b1', 'cat': 'بقالة', 'amt': 100000, 'cur': 'USD', 'per': 'm'},
      {'id': 'b2', 'cat': 'مطاعم', 'amt': 30000, 'cur': 'USD', 'per': 'm'},
    ];
    var i = 0;
    void out(String cat, int amt) => w.putTx({'id': 'o${i++}', 'type': 'out', 'acc': 'cash', 'amt': amt,
        'date': '2026-12-05', 'tm': '10:00', 'cat': cat, 'to': '', 'amt2': 0, 'note': ''});
    out('بقالة', 40000);
    out('مطاعم', restaurants);
    w.validate();
    await t.pumpWidget(WalletApp(storageOverride: ReferenceMemoryStorage(w), testMode: true));
    await t.pumpAndSettle();
    return (w, t.state(find.byType(WalletHome)) as dynamic);
  }

  String after(WidgetTester t) {
    final row = find.ancestor(
        of: find.text('الرصيد بعد إنفاق متبقي الموازنة'), matching: find.byType(Row)).first;
    return find
        .descendant(of: row, matching: find.byType(RichText))
        .evaluate()
        .map((e) => (e.widget as RichText).text.toPlainText())
        .join(' ')
        .replaceAll(RegExp('[\\u2066-\\u2069]'), '');
  }

  testWidgets('an overspent item reduces the remaining, as displayed', (t) async {
    final (w, home) = await start(t, 35000); // groceries 600 left, restaurants 50 over
    final budget = w.budget('2026-12');
    expect(budget['remaining'], 55000); // 600 − 50, the figure shown
    expect(w.available(), 425000);
    expect(after(t), contains('3,700')); // 4,250 − 550 (it was 3,650 before)
    expect(home, isNotNull);
  });

  testWidgets('an overspent budget as a whole subtracts nothing', (t) async {
    await start(t, 150000); // restaurants 1,200 over: remaining −600
    expect(after(t), contains('3,100')); // cash 3,100, nothing added back
  });
}
