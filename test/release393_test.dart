import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/alerts.dart';
import 'package:mywallet_flutter/domain_updates.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/excel_wallet.dart';
import 'package:mywallet_flutter/flow_series.dart';
import 'package:mywallet_flutter/hijri_date.dart';
import 'package:mywallet_flutter/integrity.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/reference_ui.dart';
import 'package:mywallet_flutter/services.dart';
import 'package:mywallet_flutter/zakat.dart';
import 'package:mywallet_flutter/zero_display.dart';
import 'support/test_paths.dart';

class MemoryStorage extends Storage {
  Data saved;
  MemoryStorage(Wallet wallet)
      : saved = wallet.copy(),
        super(Directory.systemTemp);
  @override
  Future<Wallet> load() async => Wallet.decode(saved);
  @override
  Future<void> save(Wallet w) async {
    w.validate();
    saved = w.copy();
  }

  @override
  Future<Data> security() async => {};
}

Data account(String id, String type, {num open = 0, String cur = 'SAR', Data? more}) =>
    {'id': id, 'name': id, 'type': type, 'cur': cur, 'open': open, ...?more};
var _seq = 0;
Data tx(String type, num amt, String date, {String acc = 'bank', Data? more}) => {
      'id': 't${_seq++}',
      'type': type,
      'amt': amt * 100,
      'av': amt * 100,
      'cur': 'SAR',
      'acc': acc,
      'cat': type == 'tr' ? '' : 'أخرى',
      'date': date,
      'tm': '10:00',
      'note': '',
      ...?more
    };

/// 24K gold at $100 a gram and 3.75 SAR: nisab = 85 × 375 = 31,875 SAR.
Wallet wallet(List<Data> txs, {List<Data>? accs, List<Data>? debts, Data? zakat}) {
  final w = Wallet();
  w.s.addAll({
    'setup': 1,
    'live': 0,
    'base': 'SAR',
    'on': ['USD', 'SAR'],
    'rates': {'USD': 1, 'SAR': 3.75},
    'gold': {'c': 'USD', 'p': 100},
    'accs': [account('bank', 'bank'), ...?accs],
    'tx': txs,
    'debts': debts ?? <Data>[],
    if (zakat != null) 'zakat': zakat
  });
  return Wallet.decode(w.copy());
}

void main() {
  setUp(() {
    walletClock = () => DateTime(2026, 12, 22, 12);
    ZakatPrices.clear();
  });
  tearDown(() => walletClock = DateTime.now);

  group('Hijri year', () {
    test('the same Hijri day and month a year later', () {
      expect(hijriParts('2025-03-01'), [1446, 9, 1]);
      expect(addHijriYears('2025-03-01', 1), '2026-02-18');
      expect(hijriParts('2026-02-18'), [1447, 9, 1]);
      for (var i = 0; i < 1500; i++) {
        final d = shiftDate('2020-01-01', i), next = addHijriYears(d, 1);
        final a = hijriParts(d)!, b = hijriParts(next)!;
        expect(daysBetween(d, next), inInclusiveRange(353, 356), reason: d);
        expect([b[0], b[1]], [a[0] + 1, a[1]], reason: d);
        expect(b[2], a[2] == 30 ? anyOf(29, 30) : a[2], reason: d);
      }
    });
  });

  group('Zakat', () {
    // 1 Rajab 1446 = 1 Jan 2025 → 1 Rajab 1447 = 21 Dec 2025
    //                          → 1 Rajab 1448 = 10 Dec 2026.
    test('2.5% on each completed lunar year; earlier zakat is a due debt', () {
      final z = wallet([tx('in', 40000, '2025-01-01')]).zakat();
      final years = rows(z['years']);
      expect(years.map((y) => y['due']), ['2025-12-21', '2026-12-10']);
      expect(years[0]['nisab'], closeTo(3187500, 1));
      expect(years[0]['zakat'], 100000);
      expect(years[1]['zakat'], 97500);
      expect(z['outstanding'], 197500);
      expect(z['start'], '2026-12-10');
      expect(hijriParts('${z['due']}'), [1449, 7, 1]);
    });

    test('below the nisab nothing starts; reaching it does', () {
      final z = wallet([
        tx('in', 31000, '2026-01-01'),
        tx('in', 1000, '2026-10-01')
      ]).zakat();
      expect(z['years'], isEmpty);
      expect(z['start'], '2026-10-01');
      expect(wallet([tx('in', 31000, '2026-01-01')]).zakat()['due'], isNull);
    });

    test('falling below restarts the year, or not under the other view', () {
      final list = [
        tx('in', 40000, '2025-01-01'),
        tx('out', 20000, '2025-06-01'),
        tx('in', 30000, '2025-06-10')
      ];
      final z = wallet(list).zakat();
      expect(rows(z['stops']).single['date'], '2025-06-01');
      expect(rows(z['years']).single['start'], '2025-06-10');
      expect(rows(z['years']).single['due'], addHijriYears('2025-06-10', 1));
      final ends = wallet(list, zakat: {'drop': 'ends'}).zakat();
      expect(ends['stops'], isEmpty);
      expect(rows(ends['years']).first['due'], '2025-12-21');
      expect(rows(ends['years']).first['zakat'], 125000);
    });

    test('money and gold complete one nisab; worn pieces can be left out', () {
      final gold = account('g', 'gold', more: {
        'lots': [
          {'id': 'l1', 'n': '', 'g': 60, 'k': 21, 'p': 90, 'd': '2025-01-01'},
          {'id': 'l2', 'n': '', 'g': 10, 'k': 24, 'p': 90, 'd': '2025-01-01'}
        ]
      });
      // 52.5 + 10 g pure = 23,437.50 SAR, with 10,000 cash.
      final w = wallet([tx('in', 10000, '2025-01-01')], accs: [gold]);
      final y = rows(w.zakat()['years']).first;
      expect(y['grams'], closeTo(62.5, 1e-9));
      expect(y['base'], closeTo(3343750, 1));
      expect(y['zakat'], closeTo(83594, 1));
      expect(n(y['zakatGold']) + n(y['zakatCash']), closeTo(n(y['zakat']), .01));
      expect(y['zakatGrams'], closeTo(62.5 * .025, 1e-3));
      w.toggleZakatItem('worn', 'l1', true);
      expect(w.zakat()['years'], isEmpty);
      expect(w.zakat()['wornGrams'], closeTo(52.5, 1e-9));
    });

    test('21K nisab lowers the threshold', () {
      final list = [tx('in', 30000, '2026-01-01')];
      expect(wallet(list).zakat()['start'], isNull);
      expect(rows(wallet(list, zakat: {'karat': 21}).zakat()['years']).single['start'],
          '2026-01-01');
    });

    test('receivables count unless doubtful; prepaid does not', () {
      final debts = [
        {
          'id': 'd1', 'who': 'A', 'dir': 'out', 'amt': 1000000, 'cur': 'SAR',
          'date': '2025-01-01', 'paid': 0, 'payments': [], 'txIds': []
        }
      ];
      final accs = [account('rent', 'pre')];
      final list = [
        tx('in', 45000, '2025-01-01'),
        tx('tr', 5000, '2025-01-01',
            more: {'to': 'rent', 'amt2': 500000})
      ];
      final w = wallet(list, debts: debts, accs: accs);
      expect(rows(w.zakat()['years']).first['base'], 5000000);
      expect(w.zakat()['prepaid'], 500000);
      w.toggleZakatItem('doubt', 'd1', true);
      expect(rows(w.zakat()['years']).first['base'], 4000000);
      expect((w.zakat()['now'] as Map)['doubtful'], 1000000);
    });

    test('debts: only what fell due, all, or none', () {
      List<Data> debts() => [
            {
              'id': 'd1', 'who': 'B', 'dir': 'in', 'amt': 1200000, 'cur': 'SAR',
              'date': '2025-01-01', 'paid': 0, 'payments': [], 'txIds': [],
              // Twelve instalments of 1,000 from 1 Oct 2025.
              'plan': {'n': 12, 'start': '2025-10-01', 'every': 'm'}
            },
            {
              'id': 'd2', 'who': 'C', 'dir': 'in', 'amt': 200000, 'cur': 'SAR',
              'date': '2025-01-01', 'paid': 0, 'payments': [], 'txIds': []
            }
          ];
      double first(String mode) => n(rows(wallet(
              [tx('in', 60000, '2025-01-01')],
              debts: debts(), zakat: {'debts': mode}).zakat()['years'])
          .first['base']);
      // On 21 Dec 2025 three instalments have fallen due, and the open loan.
      expect(first('due'), 6000000 - 300000 - 200000);
      expect(first('all'), 6000000 - 1200000 - 200000);
      expect(first('none'), 6000000);
    });

    test('a debt repaid earlier is not deducted; accrued expenses are', () {
      final w = wallet([
        tx('in', 60000, '2025-01-01'),
        tx('out', 3000, '2025-02-01', acc: 'due')
      ], accs: [
        account('due', 'acr')
      ], debts: [
        {
          'id': 'd1', 'who': 'B', 'dir': 'in', 'amt': 500000, 'cur': 'SAR',
          'date': '2025-01-01', 'paid': 500000, 'txIds': [],
          'payments': [
            {'id': 'p1', 'date': '2025-05-01', 'amt': 500000}
          ]
        }
      ]);
      expect(rows(w.zakat()['years']).first['base'], 5700000);
    });

    test('paying on the day, or ahead, does not lower what is due', () {
      final w = wallet([tx('in', 40000, '2025-01-01')]);
      Data pay(num v, String date) {
        final t = tx('out', v, date, more: {'cat': 'زكاة وصدقات'});
        w.putTx(t);
        w.addZakatPayment(amt: v * 100.0, date: date, txId: '${t['id']}');
        return t;
      }

      pay(600, '2025-11-01');
      pay(400, '2025-12-21');
      var years = rows(w.zakat()['years']);
      expect(years[0]['zakat'], 100000);
      expect(years[0]['left'], 0);
      expect(years[1]['base'], 3900000);
      expect(w.zakat()['outstanding'], 97500);
      final t = pay(975, '2026-12-15');
      expect(w.zakat()['outstanding'], 0);
      // Editing the expense follows; deleting it brings the zakat back.
      final edited = w.transactions.firstWhere((x) => x['id'] == t['id'])
        ..['amt'] = 50000
        ..['av'] = 50000;
      w.putTx(edited);
      expect(w.zakat()['outstanding'], 47500);
      w.removeTx('${t['id']}');
      expect(w.zakat()['outstanding'], 97500);
      expect(w.zakatPayments(), hasLength(2));
      w.validateFinancialIntegrity();
    });

    test('charity is only suggested, never counted by itself', () {
      final w = wallet([
        tx('in', 40000, '2025-01-01'),
        tx('out', 1000, '2025-12-25', more: {'cat': 'زكاة وصدقات'})
      ]);
      expect(rows(w.zakat()['years']).first['paid'], 0);
      expect(w.zakatCandidates(), hasLength(1));
    });

    test('a chosen start replaces the earlier years', () {
      final w = wallet([tx('in', 40000, '2023-01-01')]);
      expect(rows(w.zakat()['years']), hasLength(4));
      final last = '${rows(w.zakat()['years']).last['due']}';
      w.setZakat({'from': last});
      expect(w.zakat()['years'], isEmpty);
      expect(w.zakat()['start'], last);
      expect(w.zakat()['outstanding'], 0);
    });

    test('past days use their own gold price and exchange rate', () {
      // Gold was $50 until mid 2025: 20,000 SAR was above the nisab then.
      ZakatPrices.load({
        for (var i = 0; i < 720; i++)
          shiftDate('2025-01-01', i):
              (i < 180 ? 50.0 : 100.0) * 31.1034768
      });
      final z = wallet([tx('in', 20000, '2025-01-01')]).zakat();
      expect(rows(z['stops']).single['start'], '2025-01-01');
      expect(rows(z['stops']).single['date'], shiftDate('2025-01-01', 180));
      expect(z['estimated'], isFalse);
      ZakatPrices.clear();
      final rough = wallet([tx('in', 20000, '2025-01-01')]).zakat();
      expect(rough['stops'], isEmpty);
      expect(rough['estimated'], isTrue);
      // The pound: 30 per dollar in 2025, 50 now. 200,000 EGP was $6,667.
      final w = Wallet();
      w.s.addAll({
        'base': 'EGP',
        'rates': {'USD': 1, 'EGP': 50},
        'gold': {'c': 'USD', 'p': 70},
        'accs': [account('bank', 'bank', cur: 'EGP')],
        'tx': [
          tx('in', 200000, '2025-01-01', more: {
            'cur': 'EGP',
            'x': {
              'b': 'EGP', 'r': 1, 'u': 1 / 30,
              't': DateTime(2025, 1, 1, 12).millisecondsSinceEpoch,
              'rates': {'USD': 1, 'EGP': 30}
            }
          })
        ]
      });
      final e = Wallet.decode(w.copy()).zakat();
      expect(rows(e['years']).first['nisab'], closeTo(85 * 70 * 30 * 100, 1));
    });

    test('an opening balance counts from the account, not a moving today', () {
      final created = DateTime(2026, 5, 1, 9)
          .microsecondsSinceEpoch
          .toRadixString(36);
      final w = wallet([], accs: [account('${created}abc', 'bank', open: 9000000)]);
      expect(w.zakat()['start'], '2026-05-01');
    });

    test('missing prices are reported, not guessed', () {
      final w = wallet([tx('in', 40000, '2025-01-01')])
        ..s['gold'] = {'c': 'USD', 'p': 0};
      expect(w.zakat()['missing'], ['gold']);
      expect(w.alertList().any((a) => '${a['k']}'.startsWith('zk')), isFalse);
    });

    test('today matches the wealth report', () {
      final w = wallet([
        tx('in', 80000, '2025-01-01'),
        tx('out', 1234.56, '2025-03-01'),
        tx('out', 500, '2025-03-01', acc: 'due')
      ], accs: [
        account('due', 'acr'),
        account('usd', 'cash', cur: 'USD', open: 123456),
        account('g', 'gold', more: {
          'lots': [
            {
              'id': 'l1', 'n': '', 'g': 40, 'k': 21, 'p': 90,
              'd': '2025-02-01',
              'sales': [
                {'id': 's1', 'g': 5, 'date': '2025-04-01', 'amt': 1, 'cur': 'SAR', 'acc': 'bank'}
              ]
            }
          ]
        })
      ], debts: [
        {
          'id': 'd1', 'who': 'A', 'dir': 'out', 'amt': 700000, 'cur': 'SAR',
          'date': '2025-01-05', 'paid': 100000, 'txIds': [],
          'payments': [{'id': 'p', 'date': '2025-02-01', 'amt': 100000}]
        }
      ]);
      final now = w.zakat()['now'] as Map, parts = w.wealthParts(today);
      expect(now['cash'], closeTo(n(parts['cash']) + n(parts['saved']), 1));
      expect(now['gold'], closeTo(n(parts['gold']), 1));
      expect(now['owed'], closeTo(n(parts['owed']), 1));
      expect(now['accrued'], closeTo(n(parts['acr']), 1));
    });

    test('alerts and reminders carry the date and the amount', () {
      final w = wallet([tx('in', 40000, '2025-01-01')]);
      final due = w.alertList().firstWhere((a) => '${a['k']}'.startsWith('zkdue:'));
      expect(due['k'], 'zkdue:2026-12-10');
      expect(due['x'], contains('1 رجب 1448'));
      expect(due['x'], contains('1975.00 SAR'));
      expect(due['sp'], 'zakat');
      // Twenty days before the first year ends.
      walletClock = () => DateTime(2025, 12, 1, 12);
      final early = wallet([tx('in', 40000, '2025-01-01')]);
      final soon = early.alertList().firstWhere((a) => '${a['k']}'.startsWith('zksoon:'));
      expect(soon['x'], contains('20 يومًا'));
      final r = Reminders.zakatReminders(early, DateTime(2025, 12, 1, 12));
      expect(r.map((e) => e.value), [
        DateTime(2025, 12, 14, 9),
        DateTime(2025, 12, 20, 9),
        DateTime(2025, 12, 21, 9)
      ]);
      expect(r.last.key['t'], contains('1000 SAR'));
      early.setZakat({'on': 0});
      expect(Reminders.zakatReminders(early), isEmpty);
      expect(early.alertList().any((a) => '${a['k']}'.startsWith('zk')), isFalse);
    });

    test('options and payments survive JSON and Excel', () {
      final w = wallet([
        tx('in', 90000, '2025-01-01'),
        tx('out', 1000, '2025-12-25', more: {'cat': 'زكاة وصدقات'})
      ], accs: [
        account('trust', 'cash', open: 5000),
        account('g', 'gold', more: {
          'lots': [
            {'id': 'l1', 'n': 'سوار', 'g': 20, 'k': 21, 'p': 90, 'd': '2025-02-01'}
          ]
        })
      ], debts: [
        {
          'id': 'd1', 'who': 'A', 'dir': 'out', 'amt': 700000, 'cur': 'SAR',
          'date': '2025-01-05', 'paid': 0, 'txIds': [], 'payments': []
        }
      ]);
      w.setZakat({'karat': 21, 'debts': 'all', 'drop': 'ends'});
      w.toggleZakatItem('skip', 'trust', true);
      w.toggleZakatItem('worn', 'l1', true);
      w.toggleZakatItem('doubt', 'd1', true);
      w.addZakatPayment(
          amt: 100000, date: '2025-12-25', txId: '${w.transactions.last['id']}');
      w.addZakatPayment(amt: 25000, date: '2026-01-01');
      final before = w.zakat();
      final json = Wallet.decode(w.copy());
      expect(json.zakat()['outstanding'], before['outstanding']);
      final excel = WalletExcel.decode(WalletExcel.encode(w));
      final cfg = excel.zakatSettings;
      expect([cfg['karat'], cfg['debts'], cfg['drop']], [21, 'all', 'ends']);
      expect(excel.zakat()['outstanding'], closeTo(n(before['outstanding']), 1));
      expect(excel.zakat()['wornGrams'], closeTo(17.5, 1e-9));
      expect(excel.zakatPayments().map((p) => p['inside']), [true, false]);
    });

    test('ten years of entries are counted quickly', () {
      final r = math.Random(1);
      final w = wallet([
        for (var i = 0; i < 6000; i++)
          tx(i % 5 == 0 ? 'in' : 'out', 10 + r.nextInt(900),
              shiftDate('2016-12-22', r.nextInt(3650)))
      ]);
      final watch = Stopwatch()..start();
      w.zakat();
      // ignore: avoid_print
      print('zakat over ten years: ${watch.elapsedMilliseconds} ms');
      expect(watch.elapsedMilliseconds, lessThan(1500));
    });
  });

  group('Calendar arithmetic', () {
    test('no date is skipped or repeated across summer time', () {
      // Run also with TZ=Africa/Cairo (see VALIDATION_AR.md).
      var d = '2026-01-01';
      for (var i = 0; i < 730; i++) {
        final next = shiftDate(d, 1);
        expect(next.compareTo(d), greaterThan(0));
        expect(daysBetween(d, next), 1);
        d = next;
      }
      expect(d, '2028-01-01');
      expect(daysBetween('2026-04-01', '2026-04-30'), 29);
      expect(daysBetween('2026-10-01', '2026-10-31'), 30);
    });
  });

  group('Income and expense chart', () {
    List<Data> month(Map<int, List<num>> v) => [
          for (var i = 1; i <= 31; i++)
            {
              'date': '2026-12-${i.toString().padLeft(2, '0')}',
              'i': (v[i]?[0] ?? 0) * 100,
              'o': (v[i]?[1] ?? 0) * 100
            }
        ];
    test('running totals, forecast after today and its scale', () {
      final s = FlowSeries(month({1: [5000, 100], 10: [0, 900]}),
          cumulative: true,
          today: '2026-12-22',
          budget: 800000,
          forecast: [
            for (var i = 1; i <= 31; i++)
              {'date': '2026-12-${i.toString().padLeft(2, '0')}', 'value': i > 22 ? 10000 : 0}
          ]);
      expect(s.income[21], 5000);
      expect(s.out[21], 1000);
      expect([s.lastIncome, s.lastOut, s.futureStart], [21, 21, 22]);
      expect(s.outAt(21), 1000);
      expect(s.outAt(30), 1000 + 9 * 100);
      expect(s.top, 8000);
    });
    test('without a forecast nothing is called expected', () {
      final s = FlowSeries(month({1: [10, 5]}), cumulative: false, today: '2026-12-22');
      expect(s.hasForecast, isFalse);
      expect(s.expectedAt(30), isFalse);
    });
    test('income moved to the next month shows on its day', () {
      final s = FlowSeries([
        for (var i = 1; i <= 31; i++)
          {'date': '2027-01-${i.toString().padLeft(2, '0')}', 'i': i == 1 ? 500000 : 0, 'o': 0}
      ], cumulative: true, today: '2026-12-22');
      expect(s.lastIncome, 0);
      expect(s.lastOut, -1);
    });
    test('grid steps are round numbers covering the data', () {
      for (final v in [0.4, 3, 70, 999, 1250, 4800, 5001, 98000, 1.2e6, 7.7e8]) {
        for (final grids in [2, 4]) {
          final step = FlowSeries.roundStep(v / grids);
          expect(step * grids, greaterThanOrEqualTo(v * .999999));
          final m = step / math.pow(10, (math.log(step) / math.ln10 + 1e-9).floor());
          expect([1.0, 2.0, 2.5, 5.0].any((x) => (x - m).abs() < 1e-6), isTrue,
              reason: '$v/$grids → $step');
        }
      }
    });
  });

  group('Screens', () {
    Future<void> fonts(WidgetTester tester) async {
      await tester.runAsync(() async {
        final cairo = FontLoader('Cairo');
        for (final k in [400, 600, 700, 800]) {
          cairo.addFont(rootBundle.load('assets/Cairo-$k.ttf'));
        }
        await cairo.load();
        await (FontLoader('Noto Color Emoji')
              ..addFont(Future.value(ByteData.sublistView(
                  File(emojiFontPath).readAsBytesSync()))))
            .load();
        await (FontLoader('MaterialIcons')
              ..addFont(Future.value(ByteData.sublistView(
                  File(materialIconsPath).readAsBytesSync()))))
            .load();
        await (FontLoader('WalletSymbols')
              ..addFont(rootBundle.load('assets/WalletSymbols-400.ttf')))
            .load();
      });
    }

    Future<dynamic> open(WidgetTester tester, Wallet w, {double height = 852}) async {
      await tester.binding.setSurfaceSize(Size(393, height));
      tester.view.devicePixelRatio = 1;
      addTearDown(() => tester.view.resetDevicePixelRatio());
      await fonts(tester);
      await tester.pumpWidget(RepaintBoundary(
          key: const Key('frame'),
          child: WalletApp(storageOverride: MemoryStorage(w), testMode: true)));
      await tester.pumpAndSettle();
      return tester.state(find.byType(WalletHome));
    }

    Future<void> shot(WidgetTester tester, String name) => tester.runAsync(() async {
          final b = tester.renderObject<RenderRepaintBoundary>(
              find.byKey(const Key('frame')));
          final image = await b.toImage(pixelRatio: 2),
              bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          Directory('$inspectionDir/zakat').createSync(recursive: true);
          File('$inspectionDir/zakat/$name.png')
              .writeAsBytesSync(bytes!.buffer.asUint8List());
          image.dispose();
        });
    Future<void> close(WidgetTester tester) async {
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    }

    Wallet rich(String lang, String theme) {
      final w = wallet([
        tx('in', 42000, '2025-01-01'),
        for (var m = 1; m <= 11; m++) ...[
          tx('in', 9000, '2026-${m.toString().padLeft(2, '0')}-01'),
          tx('out', 7400, '2026-${m.toString().padLeft(2, '0')}-14')
        ],
        tx('in', 9000, '2026-12-01'),
        tx('out', 320.5, '2026-12-03', more: {'note': 'Netflix 25'}),
        tx('out', 45, '2026-12-22', acc: 'CIB', more: {'note': 'Uber 25', 'cat': 'مواصلات'}),
        tx('out', 45, '2026-12-22', more: {'note': '25 Uber'}),
        tx('out', 45, '2026-12-22', more: {'note': 'قهوة 3'}),
        tx('out', 2100, '2026-12-08'),
        tx('out', 1500, '2026-12-15')
      ], accs: [
        account('CIB', 'bank', open: 500000),
        account('rent', 'pre', open: 600000),
        account('gold', 'gold', more: {
          'lots': [
            {'id': 'l1', 'n': 'سبيكة', 'g': 50, 'k': 24, 'p': 90, 'd': '2025-02-01'},
            {'id': 'l2', 'n': 'سوار', 'g': 20, 'k': 21, 'p': 80, 'd': '2025-02-01'}
          ]
        })
      ], debts: [
        {
          'id': 'd1', 'who': 'Ahmed', 'dir': 'out', 'amt': 700000, 'cur': 'SAR',
          'date': '2025-01-05', 'paid': 0, 'txIds': [], 'payments': []
        },
        {
          'id': 'd2', 'who': 'خالد', 'dir': 'in', 'amt': 1200000, 'cur': 'SAR',
          'date': '2026-01-05', 'paid': 0, 'txIds': [], 'payments': [],
          'plan': {'n': 12, 'start': '2026-10-01', 'every': 'm'}
        }
      ]);
      w.s['lang'] = lang;
      w.s['theme'] = theme;
      w.s['bud'] = [
        {'id': 'b1', 'cat': 'أخرى', 'amt': 700000, 'cur': 'SAR', 'per': 'm'}
      ];
      return Wallet.decode(w.copy());
    }

    for (final lang in ['ar', 'en']) {
      for (final theme in ['light', 'dark']) {
        testWidgets('zakat page, $lang $theme', (tester) async {
          final h = await open(tester, rich(lang, theme), height: 2900);
          h.refreshView(() => h.tab = 5);
          await tester.pumpAndSettle();
          await shot(tester, 'more-$lang-$theme');
          await tester.tap(find.text(lang == 'ar' ? 'الزكاة' : 'Zakat'));
          await tester.pumpAndSettle();
          expect(find.byKey(const ValueKey('zakat-hero')), findsOneWidget);
          expect(find.byKey(const ValueKey('zakat-years')), findsOneWidget);
          await shot(tester, 'zakat-$lang-$theme');
          await close(tester);
        });
      }
    }

    testWidgets('paying from the page settles the zakat', (tester) async {
      final h = await open(tester, wallet([tx('in', 40000, '2025-01-01')]));
      expect((h.w as Wallet).zakat()['outstanding'], 197500);
      h.openDynamic('x', () => h.secondaryPage('zakat') as List<Widget>);
      await tester.pumpAndSettle();
      await tester.tap(find.text('تسجيل إخراج زكاة'));
      await tester.pumpAndSettle();
      await shot(tester, 'pay-form');
      await tester.tap(find.text('حفظ').last);
      await tester.pumpAndSettle();
      expect((h.w as Wallet).zakat()['outstanding'], 0);
      expect(h.w.transactions.last['cat'], 'زكاة وصدقات');
      expect(h.w.balance(h.w.account('bank')), 4000000 - 197500);
      await tester.pump(const Duration(seconds: 10));
      await close(tester);
    });

    testWidgets('today\'s gold price is display only', (tester) async {
      final h = await open(tester, rich('ar', 'light'));
      h.refreshView(() {
        h.tab = 2;
        h.accTab = 2;
      });
      await tester.pumpAndSettle();
      final price = find.text('السعر الآن · عيار ٢٤');
      expect(price, findsOneWidget);
      expect(find.ancestor(of: price, matching: find.byType(InkWell)), findsNothing);
      await tester.tap(price, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      await shot(tester, 'gold');
      await close(tester);
    });

    testWidgets('the reconciliation history hides while empty', (tester) async {
      final w = rich('ar', 'light');
      final h = await open(tester, w);
      h.openDynamic('x', () => h.secondaryPage('rcn') as List<Widget>);
      await tester.pumpAndSettle();
      expect(find.text('🧾 سجل تسويات الأرصدة', skipOffstage: false), findsNothing);
      await shot(tester, 'reconcile-empty');
      (h.w as Wallet).saveReconciliation('bank', 5000000.0, today, '');
      h.widget.app.revision.value++;
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('🧾 سجل تسويات الأرصدة'), 200,
          scrollable: find.byType(Scrollable).last);
      expect(find.text('🧾 سجل تسويات الأرصدة'), findsOneWidget);
      await close(tester);
    });

    testWidgets('English notes with numbers keep their place', (tester) async {
      final h = await open(tester, rich('ar', 'light'));
      h.refreshView(() => h.tab = 1);
      await tester.pumpAndSettle();
      await shot(tester, 'notes');
      // Right to left: note, bank, time; each part whole.
      for (final row in [
        ['Uber 25', 'CIB', '10:00'],
        ['25 Uber', 'bank', '10:00']
      ]) {
        final text = row.map(isolateText).join(' · ');
        final box = tester.renderObject<RenderParagraph>(find.descendant(
            of: find.text(text), matching: find.byType(RichText)));
        Rect at(String part) {
          final i = text.indexOf(part);
          return box
              .getBoxesForSelection(TextSelection(
                  baseOffset: i, extentOffset: i + part.length))
              .map((b) => b.toRect())
              .reduce((a, b) => a.expandToInclude(b));
        }

        expect(at(row[0]).left, greaterThan(at(row[1]).right - 1));
        expect(at(row[1]).left, greaterThan(at(row[2]).right - 1));
        // Inside the note the first word stays on its left.
        final words = row[0].split(' ');
        expect(at(words[0]).left, lessThan(at(words[1]).left));
      }
      await close(tester);
    });

    testWidgets('chart on the home and reports pages', (tester) async {
      final h = await open(tester, rich('ar', 'light'), height: 2600);
      await shot(tester, 'home-cumulative');
      h.refreshView(() => h.flowCumulative = false);
      await tester.pumpAndSettle();
      await shot(tester, 'home-daily');
      h.refreshView(() => h.tab = 4);
      await tester.pumpAndSettle();
      final chart = find.byType(ReferenceFlowChart);
      await tester.tapAt(tester.getTopLeft(chart) + const Offset(180, 80));
      await tester.pumpAndSettle();
      await shot(tester, 'report-cumulative');
      h.refreshView(() => h.flowCumulative = false);
      await tester.pumpAndSettle();
      await shot(tester, 'report-daily');
      h.refreshView(() => h.reportOptions = {'period': 'y'});
      await tester.pumpAndSettle();
      await shot(tester, 'report-year');
      await close(tester);
    });

    testWidgets('income for next month does not end this month early',
        (tester) async {
      final w = wallet([
        tx('in', 3100, '2026-12-01'),
        tx('out', 2200, '2026-12-05'),
        tx('in', 9000, '2026-12-20', more: {'incomeMonthOffset': 1})
      ]);
      final h = await open(tester, w);
      h.refreshView(() => h.tab = 4);
      await tester.pumpAndSettle();
      expect(h.selectedRange(report: true)['eff'], 22);
      h.refreshView(() => h.month = '2027-01');
      await tester.pumpAndSettle();
      expect(h.selectedRange(report: true)['eff'], 0);
      await close(tester);
    });
  });
}
