import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/reference_ui.dart';
import 'ui_sweep_test.dart' as sweep;

void main() {
  testWidgets('home and reports show the same chart with the same indicators',
      (tester) async {
    walletClock = () => DateTime(2026, 12, 22, 12);
    tester.view.physicalSize = const Size(393, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await sweep.loadFonts(tester);
    final w = sweep.sampleWallet('ar', 'light');
    await tester.pumpWidget(WalletApp(
        storageOverride: sweep.memoryStorage(w), testMode: true));
    await tester.pumpAndSettle();
    final dynamic h = tester.state(find.byType(WalletHome));
    ReferenceFlowChart chart() =>
        tester.widget<ReferenceFlowChart>(find.byType(ReferenceFlowChart));
    // The texts of the three indicators under the chart, and its box.
    List<String> indicators() {
      final card = find
          .ancestor(
              of: find.byType(ReferenceFlowChart),
              matching: find.byType(ReferenceCard))
          .first;
      final texts = tester
          .widgetList<Text>(
              find.descendant(of: card, matching: find.byType(Text)))
          .map((t) => t.data ?? t.textSpan?.toPlainText() ?? '')
          .toList();
      return texts.sublist(texts.indexOf('متوسط يومي'));
    }

    final home = chart(),
        homeSize = tester.getSize(find.byType(ReferenceFlowChart)),
        homeTexts = indicators();
    expect(home.budget, w.budget('2026-12')['plan']);
    expect(home.budget, greaterThan(0));
    expect(homeTexts, contains('المتوقع بنهاية الشهر'));
    expect(homeTexts, contains('مقابل الشهر السابق'));

    h.refreshView(() => h.tab = 4);
    await tester.pumpAndSettle();
    final report = chart();
    expect(tester.getSize(find.byType(ReferenceFlowChart)), homeSize);
    expect(indicators(), homeTexts);
    expect(report.budget, home.budget);
    expect(report.daily, home.daily);
    expect(report.forecast, home.forecast);
    expect(find.text('الموازنة'), findsWidgets);

    // Filters: a budget belongs to categories, not to accounts.
    final cat = w.list('bud').first['cat'];
    h.refreshView(() => h.reportOptions = {'cats': ['$cat']});
    await tester.pumpAndSettle();
    expect(chart().budget, w.budgetItem(w.list('bud').first, '2026-12')['plan']);
    h.refreshView(() => h.reportOptions = {'accs': ['${w.accounts.first['id']}']});
    await tester.pumpAndSettle();
    expect(chart().budget, 0);

    // A year: the budgets of its twelve months.
    h.refreshView(() => h.reportOptions = {'period': 'y'});
    await tester.pumpAndSettle();
    var year = 0.0;
    for (var m = 1; m <= 12; m++) {
      year += n(w.budget('2026-${m.toString().padLeft(2, '0')}')['plan']);
    }
    expect(chart().budget, closeTo(year, .01));
    // Part of a month has no budget of its own.
    h.refreshView(() => h.reportOptions = {'period': '7'});
    await tester.pumpAndSettle();
    expect(chart().budget, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
    walletClock = DateTime.now;
  });
}
