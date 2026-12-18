import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/gold_engine.dart';
import 'package:mywallet_flutter/gold_plot.dart';
import 'package:mywallet_flutter/gold_screen.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/entry_sheet.dart';
import 'package:mywallet_flutter/number_pad.dart';
import 'package:mywallet_flutter/reference_ui.dart';
import 'package:mywallet_flutter/reference_forms.dart';
import 'package:mywallet_flutter/reference_palette.dart';
import 'package:mywallet_flutter/currency_display.dart';
import 'package:mywallet_flutter/hijri_date.dart';
import 'package:mywallet_flutter/transaction_editor.dart';
import 'reference_ui_test.dart' show ReferenceMemoryStorage;

Data reference() => Map<String, dynamic>.from(
    jsonDecode(File('test/visual310_reference.json').readAsStringSync()));
Wallet wallet() => Wallet.decode(Map<String, dynamic>.from(
    jsonDecode(File('test/audit308_fixture.json').readAsStringSync())));
void main() {
  setUp(() => walletClock = () => DateTime(2026, 12, 10, 12));
  test(
      'Gold chart matches original SVG points with moving averages and support/resistance',
      () {
    final bars = rows(jsonDecode(
            File('test/gold_visual_fixture.json').readAsStringSync())),
        slice = bars.skip(bars.length - 22).toList(),
        anchor = n(bars.last['close']);
    final tr = GoldEngine.trend(bars, anchor, 21, {
      'f': 20,
      's': 50,
      'r': 14,
      'm': [12, 26, 9],
      'roc': 10
    })!;
    final extra = <double>[
      n(tr['support']),
      n(tr['resistance']),
      for (final count in [20, 50])
        ...GoldEngine.movingAvg(GoldEngine.closes(bars), count)
            .skip(bars.length - 22)
            .whereType<double>()
    ];
    final g = GoldPlotLayout(slice, extra: extra),
        expected = reference()['pricePoints'];
    expect(g.times.length, expected.length);
    for (var i = 0; i < g.times.length; i++) {
      expect(g.x(g.times[i]), closeTo(n(expected[i][0]), .051));
      expect(g.y(g.values[i]), closeTo(n(expected[i][1]), .051));
    }
  });
  test(
      'Gold fan uses original business dates, gold bands and full forecast horizon geometry',
      () {
    final bars = rows(jsonDecode(
            File('test/gold_visual_fixture.json').readAsStringSync())),
        anchor = n(bars.last['close']),
        fc = GoldEngine.forecast(bars, anchor),
        fan = rows(fc['path']);
    final g = GoldPlotLayout(bars.skip(bars.length - 90).toList(),
            fan: fan, anchor: anchor),
        expected = reference()['fanPoints'];
    expect(expected.length, fan.length + 1);
    expect(g.x(g.times.last), closeTo(n(expected[0][0]), .06));
    for (var i = 0; i < fan.length; i++) {
      expect(g.x(g.futureTimes[i]), closeTo(n(expected[i + 1][0]), .06));
      expect(g.y(n(fan[i]['q50'])), closeTo(n(expected[i + 1][1]), .06));
      final d = DateTime.fromMillisecondsSinceEpoch(g.futureTimes[i].toInt(),
          isUtc: true);
      expect(d.weekday, lessThan(6));
    }
  });
  test(
      'Hijri subtitles agree with original Umm al-Qura Intl results and support both numeral options',
      () {
    for (final row in reference()['hijri'])
      expect(referenceHijriDate(row['date'], hindi: true), row['hijri']);
    expect(referenceHijriDate('2026-12-10'), '1 رجب');
  });
  test(
      'Currency display never changes stored ISO identifiers; calculator integers keep their representation',
      () {
    expect(currencySymbol('EGP'), 'ج.م');
    expect(currencySymbol('SAR'), '⃁');
    expect(currencySymbol('EGP', english: true), 'E£');
    expect(evaluateEntryNumber('3×10+1'), '31');
    expect(evaluateEntryNumber('10÷4'), '2.5');
  });
  testWidgets(
      'Transactions show Hijri subtitles and open Edit directly; account negatives have one pair of parentheses',
      (t) async {
    final w = wallet(), storage = ReferenceMemoryStorage(w);
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(393, 852);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.binding.setSurfaceSize(const Size(393, 852));
    await t.pumpWidget(WalletApp(storageOverride: storage, testMode: true));
    await t.pumpAndSettle();
    final dynamic h = t.state(find.byType(WalletHome));
    h.refreshView(() {
      h.tab = 1;
      h.month = '2026-12';
      h.query = 'أخرى';
    });
    await t.pumpAndSettle();
    expect(find.text(referenceHijriDate('2026-12-01')), findsWidgets);
    final item = find.text('أخرى').last;
    await t.drag(find.byType(ListView).first, const Offset(0, -500));
    await t.pumpAndSettle();
    await t.ensureVisible(item);
    await t.pumpAndSettle();
    await t.tap(item);
    await t.pumpAndSettle();
    expect(find.byType(TransactionEditor), findsOneWidget);
    expect(t.widget<TransactionEditor>(find.byType(TransactionEditor)).title,
        'تعديل الحركة');
    Navigator.of(t.element(find.byType(TransactionEditor))).pop();
    await t.pumpAndSettle();
    h.refreshView(() {
      h.tab = 2;
    });
    await t.pumpAndSettle();
    final strings =
        t.widgetList<Text>(find.byType(Text)).map((x) => x.data ?? '');
    expect(strings.where((x) => x.contains('((') || x.contains('))')), isEmpty);
    expect(storage.saved['tx'], w.s['tx']);
  });
  testWidgets(
      'Budget categories carry their icons and numeric pad stays inside the same editor with Save visible',
      (t) async {
    final w = wallet();
    Data? saved;
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(393, 852);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.binding.setSurfaceSize(const Size(393, 852));
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: ReferenceEntrySheet(
                kind: EntryKind.budget,
                wallet: () => w,
                month: '2026-12',
                english: false,
                inlineCalculator: true,
                currencies: const {'USD': r'$', 'EGP': 'ج.م', 'SAR': '⃁'},
                categoryName: (x) => x,
                money: (v, c) => '$v $c',
                calculator: (s) async =>
                    throw StateError('A nested calculator must never open'),
                initial: {'cat': 'أخرى', 'amt': 2000, 'cur': 'USD', 'per': 'm'},
                commit: (r) async {
                  saved = r;
                  return 'captured';
                }))));
    await t.pumpAndSettle();
    final choice =
        t.widget<EntryChoice>(find.byKey(const Key('choice-cat-أخرى')));
    expect(choice.leading, isA<Text>());
    final field = find.byKey(const Key('form-amt'));
    await t.ensureVisible(field);
    await t.tap(field);
    await t.pumpAndSettle();
    expect(find.byType(ReferenceNumberPad), findsOneWidget);
    expect(find.byType(CalculatorSheet), findsNothing);
    await t.tap(find.byKey(const Key('number-key-3')));
    await t.tap(find.byKey(const Key('number-key-+')));
    await t.tap(find.byKey(const Key('number-key-7')));
    await t.pumpAndSettle();
    expect(t.getRect(find.text('حفظ')).bottom,
        lessThan(t.getRect(find.byType(ReferenceNumberPad)).top));
    await t.tap(find.text('حفظ'));
    await t.pumpAndSettle();
    expect(saved?['amt'], '10');
    expect(saved?['cur'], 'USD');
    expect(t.takeException(), isNull);
  });
  testWidgets(
      'Transaction currency chips display Arabic symbols while switching accounts by ISO codes',
      (t) async {
    final w = wallet();
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(393, 852);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.binding.setSurfaceSize(const Size(393, 852));
    await t.pumpWidget(
        WalletApp(storageOverride: ReferenceMemoryStorage(w), testMode: true));
    await t.pumpAndSettle();
    final dynamic h = t.state(find.byType(WalletHome));
    h.transactionForm();
    await t.pumpAndSettle();
    expect(find.byType(TransactionEditor), findsOneWidget);
    expect(find.text('ج.م'), findsWidgets);
    await t.ensureVisible(find.text('ج.م').first);
    await t.tap(find.text('ج.م').first);
    await t.pumpAndSettle();
    final editor = t.widget<TransactionEditor>(find.byType(TransactionEditor));
    expect(editor.wallet.account('eg')?['cur'], 'EGP');
    expect(t.takeException(), isNull);
  });
  test('Live quote tail matches the original blue dashed SVG connection', () {
    final bars = rows(jsonDecode(
            File('test/gold_visual_fixture.json').readAsStringSync())),
        slice = bars.skip(bars.length - 22).toList(),
        live = reference()['live'],
        price = n(live['anchor']);
    final trend = GoldEngine.trend(bars, price, 21, {
      'f': 20,
      's': 50,
      'r': 14,
      'm': [12, 26, 9],
      'roc': 10
    })!;
    final extra = <double>[
      if (trend['support'] != null) n(trend['support']),
      if (trend['resistance'] != null) n(trend['resistance']),
      for (final count in [20, 50])
        ...GoldEngine.movingAvg(GoldEngine.closes(bars), count)
            .skip(bars.length - 22)
            .whereType<double>()
    ];
    final g = GoldPlotLayout(slice,
            tail: [
              {'t': live['time'], 'p': price}
            ],
            extra: extra),
        expected = live['points'];
    expect(expected.length, 2);
    for (var j = 0; j < 2; j++) {
      final i = g.times.length - 2 + j;
      expect(g.x(g.times[i]), closeTo(n(expected[j][0]), .1));
      expect(g.y(g.values[i]), closeTo(n(expected[j][1]), .1));
    }
  });
  testWidgets('Live quote stays separate from daily bars in the native chart',
      (t) async {
    final w = wallet(),
        bars = rows(jsonDecode(
            File('test/gold_visual_fixture.json').readAsStringSync())),
        live = reference()['live'];
    walletClock =
        () => DateTime.fromMillisecondsSinceEpoch(n(live['time']).toInt());
    w.s['gold'] = {
      'p': n(live['anchor']) / 31.1034768,
      'c': 'USD',
      'source': 'xaus.com',
      'quality': 'live',
      'ts': live['time']
    };
    final saved = jsonEncode(bars);
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(393, 852);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.binding.setSurfaceSize(const Size(393, 852));
    await t.pumpWidget(MaterialApp(
        home: GoldScreen(
            wallet: w, initialBars: bars, mutate: (fn) async => fn())));
    await t.pumpAndSettle();
    expect(
        t
            .widgetList<GoldPriceChart>(find.byType(GoldPriceChart))
            .where((c) => c.fan.isEmpty && c.tail.isNotEmpty),
        isNotEmpty);
    expect(jsonEncode(bars), saved);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets(
      'Expense comparison keeps red fills and category rows share the donut palette',
      (t) async {
    final w = wallet();
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(393, 852);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    await t.binding.setSurfaceSize(const Size(393, 852));
    await t.pumpWidget(
        WalletApp(storageOverride: ReferenceMemoryStorage(w), testMode: true));
    await t.pumpAndSettle();
    final dynamic h = t.state(find.byType(WalletHome));
    h.refreshView(() {
      h.tab = 4;
      h.reportTab = 0;
      h.month = '2026-12';
    });
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.text('المقارنة'), 400,
        scrollable: find.byType(Scrollable).first);
    await t.pumpAndSettle();
    final colors = ReferencePalette.of(t.element(find.byType(WalletHome)));
    expect(
        t
            .widgetList<ReferenceProgress>(find.byType(ReferenceProgress))
            .where((p) =>
                p.minHeight == 6 &&
                (p.color == colors.expense ||
                    p.color == colors.expense.withValues(alpha: .5)))
            .length,
        2);
    await t.scrollUntilVisible(
        find.byKey(const Key('category-dot-فواتير')), 400,
        scrollable: find.byType(Scrollable).first);
    await t.pumpAndSettle();
    final dot =
        t.widget<Container>(find.byKey(const Key('category-dot-فواتير')));
    expect((dot.decoration as BoxDecoration).color, referenceCategoryColors[1]);

    expect(t.takeException(), isNull);
  });
}
