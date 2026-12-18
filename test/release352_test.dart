import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/engine.dart';
import 'reference_ui_test.dart' show ReferenceMemoryStorage;

void main() {
  setUp(() => walletClock = () => DateTime(2026, 12, 15, 12));

  testWidgets('foreign-currency transactions also show the main-currency value', (t) async {
    var c = 0;
    walletIdOverride = () => 'f${c++}';
    final w = Wallet()
      ..s['setup'] = 1
      ..s['live'] = 0;
    w.s['rates'] = {...Map<String, dynamic>.from(w.s['rates'] ?? {}), 'USD': 1, 'EGP': 50};
    w.putAccount({'id': 'usd', 'name': 'Cash', 'type': 'cash', 'cur': 'USD', 'open': 100000});
    w.putAccount({'id': 'egp', 'name': 'BM', 'type': 'bank', 'cur': 'EGP', 'open': 10000000});
    Data tx(String id, String type, String acc, int amt) => {
          'id': id, 'type': type, 'acc': acc, 'amt': amt, 'date': '2026-12-05', 'tm': '10:00',
          'cat': type == 'in' ? 'راتب' : 'أخرى', 'to': '', 'amt2': 0, 'note': ''
        };
    w.putTx(tx('e1', 'out', 'egp', 20000)); // 200 EGP → 4 USD
    w.putTx(tx('e2', 'in', 'egp', 300000)); // 3,000 EGP → 60 USD
    w.putTx(tx('u1', 'out', 'usd', 2000)); // 20 USD: no second line
    w.validate();

    await t.pumpWidget(WalletApp(storageOverride: ReferenceMemoryStorage(w), testMode: true));
    await t.pumpAndSettle();
    final home = t.state(find.byType(WalletHome)) as dynamic;
    home.refreshView(() => home.tab = 1);
    await t.pumpAndSettle();

    String text(String id) => (t.widget(find.descendant(
                of: find.byKey(ValueKey('tx-base-$id')), matching: find.byType(RichText)).first) as RichText)
        .text
        .toPlainText()
        .replaceAll(RegExp('[\\u2066-\\u2069\\u200e\\u200f]'), '');
    expect(text('e1'), contains('≈'));
    expect(text('e1'), contains('(4'));
    expect(text('e2'), contains('60'));
    expect(text('e2'), isNot(contains('(')));
    expect(find.byKey(const ValueKey('tx-base-u1')), findsNothing);
  });
}
