import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/engine.dart';
import 'reference_ui_test.dart' show ReferenceMemoryStorage;

void main() {
  setUp(() => walletClock = () => DateTime(2026, 12, 15, 12));

  testWidgets('transactions card counts income in its reporting month like the reports', (t) async {
    var c = 0;
    walletIdOverride = () => 'r${c++}';
    final w = Wallet()
      ..s['setup'] = 1
      ..s['live'] = 0;
    w.putAccount({'id': 'cash', 'name': 'Cash', 'type': 'cash', 'cur': 'USD', 'open': 100000});
    void tx(String id, String type, int amt, String date, {int offset = 0}) => w.putTx({
          'id': id, 'type': type, 'acc': 'cash', 'amt': amt, 'date': date, 'tm': '10:00',
          'cat': type == 'in' ? 'راتب' : 'أخرى', 'to': '', 'amt2': 0, 'note': '',
          if (offset == 1) 'incomeMonthOffset': 1
        });
    tx('nov', 'in', 50000, '2026-11-28', offset: 1); // counts in December
    tx('dec', 'in', 30000, '2026-12-10', offset: 1); // counts in January
    tx('now', 'in', 10000, '2026-12-05');
    tx('out', 'out', 4000, '2026-12-06');
    w.validate();

    await t.pumpWidget(WalletApp(storageOverride: ReferenceMemoryStorage(w), testMode: true));
    await t.pumpAndSettle();
    final home = t.state(find.byType(WalletHome)) as dynamic;
    home.refreshView(() => home.tab = 1);
    await t.pumpAndSettle();

    final hero = find.byKey(const Key('transactions-hero'));
    expect(hero, findsOneWidget);
    String all() => find
        .descendant(of: hero, matching: find.byType(RichText))
        .evaluate()
        .map((e) => (e.widget as RichText).text.toPlainText())
        .join(' | ')
        .replaceAll(RegExp('[\u2066-\u2069]'), '');
    // Income = 500 (Nov, counted Dec) + 100; the 300 dated Dec goes to January.
    expect(all(), contains('600'));
    expect(all(), contains('560'));
    expect(all(), isNot(contains('+560')));
    expect(all(), isNot(contains('الشهر التالي')));
    final report = w.query('2026-12-01', '2026-12-31');
    expect(report['i'], 60000);
    expect(report['o'], 4000);
    // The list still shows the December-dated income.
    expect(find.text('راتب'), findsWidgets);
  });
}
