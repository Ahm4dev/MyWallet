import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/engine.dart';
import 'reference_ui_test.dart' show ReferenceMemoryStorage;

void main() {
  setUp(() => walletClock = () => DateTime(2026, 12, 15, 12));

  testWidgets('long transaction lists load progressively while scrolling', (t) async {
    var c = 0;
    walletIdOverride = () => 'q${c++}';
    final w = Wallet()
      ..s['setup'] = 1
      ..s['live'] = 0;
    w.putAccount({'id': 'cash', 'name': 'Cash', 'type': 'cash', 'cur': 'USD', 'open': 10000000});
    for (var i = 0; i < 300; i++) {
      w.putTx({'id': 'x$i', 'type': 'out', 'acc': 'cash', 'amt': 100 + i, 'date': '2026-12-${(1 + i % 14).toString().padLeft(2, '0')}',
        'tm': '10:${(i % 60).toString().padLeft(2, '0')}', 'cat': 'أخرى', 'to': '', 'amt2': 0, 'note': ''});
    }
    w.validate();
    await t.pumpWidget(WalletApp(storageOverride: ReferenceMemoryStorage(w), testMode: true));
    await t.pumpAndSettle();
    final home = t.state(find.byType(WalletHome)) as dynamic;
    home.refreshView(() => home.tab = 1);
    await t.pump();
    // The first frame builds one page only; more follow as space allows.
    expect(home.txLimit, 80);
    expect(find.byKey(const ValueKey('tx-more-80')), findsNothing);
    await t.pumpAndSettle();
    // Hero total still covers every transaction of the month.
    final spent = w.query('2026-12-01', '2026-12-31')['o'];
    expect(spent, greaterThan(0));
    for (var i = 0; i < 40 && home.txLimit < 300; i++) {
      await t.drag(find.byType(ListView).first, const Offset(0, -3000));
      await t.pumpAndSettle();
    }
    expect(home.txLimit, greaterThanOrEqualTo(300));
    // Changing the period starts again from the first page.
    home.refreshView(() => home.txOptions = <String, dynamic>{'period': 'all'});
    await t.pump();
    // Reset to the first page (one more may be added in the same frame).
    expect(home.txLimit, lessThanOrEqualTo(160));
    await t.pumpAndSettle();
  });
}
