import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/reference_ui.dart';
import 'package:mywallet_flutter/services.dart';
import 'package:mywallet_flutter/zakat.dart';
import 'support/test_paths.dart';

/// Opens every page in both languages and modes, on a narrow phone and with
/// large text: nothing may overflow. With MYWALLET_SWEEP=1 it also writes a
/// picture of each page.
class _Memory extends Storage {
  Data saved;
  _Memory(Wallet w)
      : saved = w.copy(),
        super(Directory.systemTemp);
  @override
  Future<Wallet> load() async => Wallet.decode(saved);
  @override
  Future<void> save(Wallet w) async => saved = w.copy();
  @override
  Future<Data> security() async => {};
}

Storage memoryStorage(Wallet w) => _Memory(w);

Wallet sampleWallet(String lang, String theme, {int entries = 0}) {
  var seq = 0;
  Data tx(String type, num amt, String date, {String acc = 'bank', Data? more}) => {
        'id': 't${seq++}', 'type': type, 'amt': amt * 100, 'av': amt * 100,
        'cur': 'SAR', 'acc': acc, 'cat': type == 'tr' ? '' : 'أخرى',
        'date': date, 'tm': '10:${(seq % 60).toString().padLeft(2, '0')}',
        'note': '', ...?more
      };
  String mm(int m) => m.toString().padLeft(2, '0');
  final r = math.Random(7);
  const cats = ['أخرى', 'مواصلات', 'زكاة وصدقات'];
  final w = Wallet();
  w.s.addAll({
    'setup': 1, 'live': 0, 'base': 'SAR', 'lang': lang, 'theme': theme,
    'on': ['USD', 'SAR', 'EGP', 'EUR'],
    'rates': {'USD': 1, 'SAR': 3.75, 'EGP': 50, 'EUR': .9, 'GBP': .78},
    'gold': {'c': 'USD', 'p': 130},
    'accs': [
      {'id': 'bank', 'name': lang == 'ar' ? 'مصرف الراجحي' : 'Al Rajhi Bank', 'type': 'bank', 'cur': 'SAR', 'open': 1250000},
      {'id': 'cash', 'name': lang == 'ar' ? 'محفظة الجيب' : 'Pocket cash', 'type': 'cash', 'cur': 'SAR', 'open': 85000},
      {'id': 'cib', 'name': 'CIB Current Account', 'type': 'bank', 'cur': 'EGP', 'open': 123456789},
      {'id': 'rent', 'name': lang == 'ar' ? 'إيجار السكن السنوي' : 'Yearly rent', 'type': 'pre', 'cur': 'SAR', 'open': 600000},
      {'id': 'elec', 'name': lang == 'ar' ? 'كهرباء مستحقة' : 'Accrued power', 'type': 'acr', 'cur': 'SAR', 'open': -45000},
      {'id': 'gold', 'name': lang == 'ar' ? 'الذهب' : 'Gold', 'type': 'gold', 'cur': 'SAR', 'open': 0, 'lots': [
        {'id': 'l1', 'n': 'سبيكة', 'g': 50, 'k': 24, 'p': 90, 'd': '2025-02-01'},
        {'id': 'l2', 'n': 'سوار', 'g': 20.35, 'k': 21, 'p': 80, 'd': '2026-02-01'}
      ]}
    ],
    'tx': [
      tx('in', 42000, '2025-01-01'),
      for (var m = 1; m <= 12; m++) ...[
        tx('in', 9000, '2026-${mm(m)}-01'),
        tx('out', 3400 + m * 77, '2026-${mm(m)}-14', more: {'cat': 'مواصلات'}),
        tx('out', 1890.75, '2026-${mm(m)}-09', acc: 'cash')
      ],
      tx('tr', 1500, '2026-12-10', more: {'to': 'cash', 'amt2': 150000}),
      tx('out', 45, '2026-12-22', more: {'note': 'Uber 25', 'cat': 'مواصلات'}),
      tx('out', 320.5, '2026-12-21', more: {'note': lang == 'ar' ? 'ملاحظة طويلة عن مشتريات البيت والأولاد من السوق المركزي نهاية الأسبوع' : 'A long note about shopping for the house and the children at the weekend'}),
      for (var i = 0; i < entries; i++)
        tx(i % 6 == 0 ? 'in' : 'out', 5 + r.nextInt(400),
            shiftDate('2024-01-01', r.nextInt(1080)),
            acc: i.isEven ? 'bank' : 'cash', more: {'cat': cats[i % 3]})
    ],
    'debts': [
      {'id': 'd1', 'who': lang == 'ar' ? 'أحمد عبدالرحمن' : 'Ahmed', 'dir': 'out', 'amt': 700000, 'cur': 'SAR', 'date': '2025-01-05', 'due': '2026-12-28', 'paid': 200000, 'txIds': [], 'payments': [{'id': 'p1', 'date': '2026-03-01', 'amt': 200000}]},
      {'id': 'd2', 'who': lang == 'ar' ? 'خالد' : 'Khaled', 'dir': 'in', 'amt': 1200000, 'cur': 'SAR', 'date': '2026-01-05', 'paid': 0, 'txIds': [], 'payments': [], 'plan': {'n': 12, 'start': '2026-10-01', 'every': 'm'}}
    ],
    'bud': [
      {'id': 'b1', 'cat': 'أخرى', 'amt': 250000, 'cur': 'SAR', 'per': 'm'},
      {'id': 'b2', 'cat': 'مواصلات', 'amt': 200000, 'cur': 'SAR', 'per': 'm'}
    ],
  });
  final d = Wallet.decode(w.copy());
  return d;
}

/// Page name → how to show it from the home state.
final pages = <String, void Function(dynamic)>{
  for (final (i, name) in ['home', 'tx', 'acc', 'bud', 'rep', 'more'].indexed)
    name: (h) => h.refreshView(() => h.tab = i),
  for (final i in [1, 2])
    'acc$i': (h) => h.refreshView(() {
          h.tab = 2;
          h.accTab = i;
        }),
  for (final i in [1, 2])
    'rep$i': (h) => h.refreshView(() {
          h.tab = 4;
          h.reportTab = i;
        }),
  'txfilters': (h) => h.refreshView(() {
        h.tab = 1;
        h.txFiltersOpen = true;
      }),
  'repfilters': (h) => h.refreshView(() {
        h.tab = 4;
        h.reportFiltersOpen = true;
      }),
  'statement': (h) => h.refreshView(() {
        h.tab = 2;
        h.detail = 'bank';
      }),
  for (final k in ['gen', 'home', 'cur', 'voice', 'sec', 'data', 'cat', 'debt', 'pe', 'rcn', 'rec', 'notes', 'zakat'])
    's-$k': (h) => h.openDynamic(k, () => h.secondaryPage(k) as List<Widget>),
  's-alerts': (h) => h.openDynamic('alerts', () => h.notifications() as List<Widget>),
  'f-tx': (h) => h.transactionForm(),
  'f-account': (h) => h.accountForm(),
  'f-budget': (h) => h.budgetForm(),
  'f-debt': (h) => h.debtForm(),
  'f-goal': (h) => h.goalForm(),
  'f-goldbuy': (h) => h.goldBuyForm(),
  'f-recurring': (h) => h.recurringForm(),
  'f-task': (h) => h.taskForm(),
  'f-prepaid': (h) => h.prepaidAccountForm(),
};

Future<void> loadFonts(WidgetTester tester) => tester.runAsync(() async {
      final cairo = FontLoader('Cairo');
      for (final k in [400, 600, 700, 800]) {
        cairo.addFont(rootBundle.load('assets/Cairo-$k.ttf'));
      }
      await cairo.load();
      for (final e in {
        'Noto Color Emoji': emojiFontPath,
        'MaterialIcons': materialIconsPath
      }.entries) {
        await (FontLoader(e.key)
              ..addFont(Future.value(
                  ByteData.sublistView(File(e.value).readAsBytesSync()))))
            .load();
      }
      await (FontLoader('WalletSymbols')
            ..addFont(rootBundle.load('assets/WalletSymbols-400.ttf')))
          .load();
    });

void main() {
  testWidgets('an amount with tightened letters stays on one line',
      (tester) async {
    await loadFonts(tester);
    Future<double> height(double? spacing) async {
      await tester.pumpWidget(MaterialApp(
          home: Center(
              child: ReferenceMoneyText('186,082.09 ⃁',
                  key: UniqueKey(),
                  style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 32,
                      height: 1.2,
                      letterSpacing: spacing)))));
      return tester.getSize(find.byType(RichText)).height;
    }

    expect(await height(-.3), await height(null));
  });

  final pictures = Platform.environment['MYWALLET_SWEEP'] == '1';
  setUp(() {
    walletClock = () => DateTime(2026, 12, 22, 12);
    ZakatPrices.clear();
  });
  tearDown(() => walletClock = DateTime.now);

  for (final (lang, theme, width, scale) in [
    ('ar', 'light', 393.0, 1.0),
    ('ar', 'dark', 393.0, 1.0),
    ('en', 'light', 393.0, 1.0),
    ('ar', 'light', 320.0, 1.0),
    ('en', 'dark', 360.0, 1.3),
    ('ar', 'light', 360.0, 1.5),
  ]) {
    for (final page in pages.entries) {
      testWidgets('${page.key} $lang $theme ${width.toInt()} x$scale',
          (tester) async {
        final tall = pictures && !page.key.startsWith('f-');
        // The view itself, so MediaQuery reports the phone's width too.
        tester.view.physicalSize = Size(width, tall ? 2600 : 852);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        addTearDown(tester.view.resetDevicePixelRatio);
        await loadFonts(tester);
        await tester.pumpWidget(RepaintBoundary(
            key: const Key('frame'),
            child: WalletApp(
                storageOverride: _Memory(sampleWallet(lang, theme)),
                testMode: true)));
        await tester.pumpAndSettle();
        page.value(tester.state(find.byType(WalletHome)));
        await tester.pumpAndSettle();
        if (pictures) {
          await tester.runAsync(() async {
            final b = tester.renderObject<RenderRepaintBoundary>(
                find.byKey(const Key('frame')));
            final image = await b.toImage(pixelRatio: 1.5),
                bytes = await image.toByteData(format: ui.ImageByteFormat.png);
            File('$inspectionDir/sweep/$lang-$theme-${width.toInt()}-$scale/${page.key}.png')
              ..createSync(recursive: true)
              ..writeAsBytesSync(bytes!.buffer.asUint8List());
            image.dispose();
          });
          // Cut-off texts, for the review.
          for (final e in find.byType(RichText).evaluate()) {
            final p = e.renderObject;
            if (p is RenderParagraph && p.didExceedMaxLines) {
              // ignore: avoid_print
              print('CUT ${page.key} $lang ${width.toInt()} x$scale: '
                  '${p.text.toPlainText()}');
            }
          }
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 10));
      });
    }
  }
}
