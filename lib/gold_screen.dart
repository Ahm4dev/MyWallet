import 'zero_display.dart';
import 'scrolling_page.dart';
import 'dart:math' as math;
import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'app_notice.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:flutter/foundation.dart';
import 'engine.dart';
import 'gold_engine.dart';
import 'market_data.dart';
import 'reference_ui.dart';
import 'reference_palette.dart';
import 'services.dart';
import 'source_panel.dart';
import 'gold_plot.dart';
import 'zakat.dart';
import 'currency_display.dart';

class GoldScreen extends StatefulWidget {
  final Wallet wallet;
  final Storage? storage;
  final Future<void> Function(void Function()) mutate;
  final Widget? navigation;
  final List<Data>? initialBars;
  const GoldScreen(
      {super.key,
      required this.wallet,
      required this.mutate,
      this.storage,
      this.navigation,
      this.initialBars});
  @override
  State<GoldScreen> createState() => _GoldScreenState();
}

class _GoldScreenState extends State<GoldScreen> {
  Wallet get w => widget.wallet;
  bool get english => w.s['lang'] == 'en';
  String t(String ar, String en) => english ? en : ar;
  late GoldMarket market;
  List<Data> bars = [], intraday = [];
  Data? historyInfo, forecast, backtest;
  String? error;
  bool loading = true, historyTab = false, refreshing = false, howOpen = false;
  Timer? refreshTimer;
  DateTime? lastLoad;
  int period = 1, horizon = 21, historyMonths = 12;
  String unit = 'usd';
  static const periods = [
    {
      'key': '1w',
      'ar': 'أسبوع',
      'en': '1W',
      'k': 5,
      'cfg': {
        'f': 5,
        's': 10,
        'r': 7,
        'm': [5, 13, 4],
        'roc': 5
      }
    },
    {
      'key': '1m',
      'ar': 'شهر',
      'en': '1M',
      'k': 21,
      'cfg': {
        'f': 20,
        's': 50,
        'r': 14,
        'm': [12, 26, 9],
        'roc': 10
      }
    },
    {
      'key': '3m',
      'ar': '3 أشهر',
      'en': '3M',
      'k': 63,
      'cfg': {
        'f': 50,
        's': 100,
        'r': 21,
        'm': [24, 52, 18],
        'roc': 21
      }
    },
    {
      'key': '1y',
      'ar': 'سنة',
      'en': '1Y',
      'k': 252,
      'cfg': {
        'f': 50,
        's': 200,
        'r': 28,
        'm': [36, 78, 27],
        'roc': 63
      }
    }
  ];
  @override
  void initState() {
    super.initState();
    unit = w.base == 'USD'
        ? 'usd'
        : w.base == 'EGP'
            ? '21'
            : '24';
    market = GoldMarket(getJson,
        cacheDirectory: widget.storage?.dir,
        enabled: w.s['goldSources'] is Map
            ? Map<String, dynamic>.from(w.s['goldSources'])
            : null);
    if (widget.initialBars != null) {
      bars = widget.initialBars!;
      loading = false;
      historyInfo = {'source': 'reference', 'stale': false};
      forecast = GoldEngine.forecast(bars, anchor);
    } else {
      load();
    }
    refreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      final interval = [15, 30, 60].contains(n(w.s['ghui']).toInt())
          ? n(w.s['ghui']).toInt()
          : 15;
      if (mounted &&
          !refreshing &&
          w.s['live'] != 0 &&
          ModalRoute.of(context)?.isCurrent != false &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
          lastLoad != null &&
          walletClock().difference(lastLoad!).inMinutes >= interval)
        load(silent: true);
    });
  }

  @override
  void dispose() {
    refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> load({bool silent = false}) async {
    if (refreshing) return;
    refreshing = true;
    lastLoad = walletClock();
    setState(() {
      if (!silent) loading = true;
      error = null;
    });
    try {
      final old = await market.cachedHistory();
      if (old != null && mounted) {
        bars = rows(old['bars']);
        historyInfo = old;
        setState(() {});
      }
      await Future.wait([
        () async {
          try {
            final q = await market.quote(selection: '${w.s['sg'] ?? 'auto'}');
            await widget.mutate(() => market.apply(w, q));
          } catch (e) {
            logQuiet('gold quote', e);
          }
        }(),
        () async {
          final h = await market.history(selection: '${w.s['ghs'] ?? 'auto'}');
          bars = rows(h['bars']);
          historyInfo = h;
          ZakatPrices.loadBars(bars);
        }(),
        () async {
          try {
            intraday = await market.intraday();
          } catch (e) {
            logQuiet('gold intraday', e);
          }
        }()
      ]);
      final analytics =
          await compute(goldAnalytics, {'bars': bars, 'anchor': anchor});
      forecast = Map<String, dynamic>.from(analytics['forecast']);
      backtest = analytics['backtest'] == null
          ? null
          : Map<String, dynamic>.from(analytics['backtest']);
    } catch (e) {
      error = cleanError(e, english: w.s['lang'] == 'en');
    }
    refreshing = false;
    if (mounted) setState(() => loading = false);
  }

  double? get quote =>
      n(w.s['gold']?['p']) > 0 ? n(w.s['gold']['p']) * 31.1034768 : null;
  double get last => bars.isEmpty ? 0 : n(bars.last['close']);
  bool get usingQuote =>
      quote != null &&
      w.s['gold']?['source'] != 'manual' &&
      n(w.s['gold']?['ts']) >=
          GoldMarket.stamp(bars.lastOrNull?['bar_start']) &&
      market.now - n(w.s['gold']?['ts']) <= 3600000 &&
      n(w.s['gold']?['ts']) <= market.now + 120000;
  double get anchor => usingQuote ? quote! : last;
  bool get blocked =>
      historyInfo?['stale'] == true ||
      bars.isEmpty ||
      (quote != null && last > 0 && (quote! / last - 1).abs() > .08);
  double? convert(dynamic v) {
    if (v is! num || !v.isFinite) return null;
    if (unit == 'usd') return v.toDouble();
    final fx = w.availableRate(w.base);
    return fx == null ? null : v / 31.1034768 * int.parse(unit) / 24 * fx;
  }

  List<Data> chartTail({bool includeIntraday = false}) {
    if (bars.isEmpty) return [];
    final lt = GoldMarket.stamp(
        bars.last['bar_start'] ?? '${bars.last['date']}T00:00:00Z');
    final result = <Data>[
      if (includeIntraday)
        ...intraday.where((p) => n(p['t']) > lt && n(p['t']) <= market.now)
    ]..sort((a, b) => n(a['t']).compareTo(n(b['t'])));
    final ts = n(w.s['gold']?['ts']);
    if (usingQuote && ts > lt && (result.isEmpty || ts > n(result.last['t'])))
      result.add({'t': ts, 'p': quote});
    return result;
  }

  String rawPrice(num x) {
    final rounded =
        x.abs() >= 100 ? x.roundToDouble() : (x * 100).round() / 100;
    final formatted = NumberFormat(
            '#,##0.##', !english && w.s['nfmt'] == 'hindi' ? 'ar_EG' : 'en_US')
        .format(rounded.abs());
    return rounded < 0 ? '($formatted)' : formatted;
  }

  String p(dynamic v) {
    final x = convert(v);
    return x == null ? '—' : rawPrice(x);
  }

  String axis(dynamic value) {
    final x = convert(value);
    if (x == null) return '—';
    final f = NumberFormat(
        x.abs() >= 100000
            ? '0.#a'
            : x.abs() >= 1000
                ? '#,##0'
                : '#,##0.#',
        !english && w.s['nfmt'] == 'hindi' ? 'ar_EG' : 'en_US');
    return f.format(x);
  }

  String pct(dynamic v, {bool fraction = false, int decimals = 2}) {
    if (v is! num || !v.isFinite) return '—';
    final formatted = NumberFormat(
            fraction ? '#,##0' : '#,##0.${'#' * decimals}',
            !english && w.s['nfmt'] == 'hindi' ? 'ar_EG' : 'en_US')
        .format(v.abs() * (fraction ? 100 : 1));
    return '${v < 0 ? '(' : v > 0 && !fraction ? '+' : ''}$formatted%${v < 0 ? ')' : ''}';
  }

  String get unitLabel => unit == 'usd'
      ? t('دولار / أونصة', 'USD / ounce')
      : '${currencySymbol(w.base, english: english)} / ${t('جرام عيار', 'gram, karat')} $unit';
  Widget title(String label) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DisplayText(label,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)));
  Widget metric(String label, String value, {Color? color}) =>
      indicatorBox(label, value, '', color: color, compact: true);

  /// Tiles side by side with equal gaps and the height of the tallest.
  Widget tileRow(List<Widget> tiles) => IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < tiles.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(child: tiles[i])
        ]
      ]));
  Widget pair(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(children: [
        Expanded(
            child: DisplayText(label, style: const TextStyle(fontSize: 12))),
        DisplayText(value,
            textDirection: TextDirection.ltr,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700))
      ]));
  Widget chips(List<String> labels, int selected, void Function(int) change) =>
      Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (var i = 0; i < labels.length; i++)
                  Padding(
                      padding: const EdgeInsetsDirectional.only(end: 6),
                      child: Material(
                          color: selected == i
                              ? ReferencePalette.of(context).primary
                              : ReferencePalette.of(context).panel,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(99),
                              side: BorderSide(
                                  color: selected == i
                                      ? ReferencePalette.of(context).primary
                                      : ReferencePalette.of(context).border)),
                          child: InkWell(
                              borderRadius: BorderRadius.circular(99),
                              onTap: () => setState(() => change(i)),
                              child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      vertical: 12, horizontal: 12),
                                  child: DisplayText(labels[i],
                                      style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: selected == i
                                              ? ReferencePalette.of(context)
                                                  .onPrimary
                                              : ReferencePalette.of(context)
                                                  .textSecondary))))))
              ])));

  List<Widget> historyWidgets() {
    final colors = ReferencePalette.of(context),
        selected = bars
            .where((b) =>
                historyMonths == 0 ||
                '${b['date']}'.compareTo(addMonths(today, -historyMonths)) >= 0)
            .toList(),
        values = selected.map((b) => n(b['close'])).toList(),
        annual = GoldEngine.annualReturns(bars)
            .reversed
            .take(6)
            .toList()
            .reversed
            .toList(),
        maxReturn = annual.fold(1.0, (v, r) => math.max(v, n(r['r']).abs())),
        oneYear = bars
            .where((b) =>
                '${b['date']}'.compareTo(
                    addMonths(bars.lastOrNull?['date'] ?? today, -12)) >=
                0)
            .toList(),
        stats = GoldEngine.indicators(oneYear);
    Widget note(String text) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: DisplayText(text,
            style:
                TextStyle(fontSize: 11.2, height: 1.7, color: colors.muted)));
    Widget cell(String label, String value) => Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
        decoration: BoxDecoration(
            color: colors.panel, borderRadius: BorderRadius.circular(12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          DisplayText(label,
              style: TextStyle(fontSize: 11.2, color: colors.muted)),
          DisplayText(value,
              textDirection: TextDirection.ltr,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700))
        ]));
    final change = values.length > 1 && values.first > 0
        ? (values.last / values.first - 1) * 100
        : null;
    return [
      _goldSection('', [
        Row(children: [
          Expanded(
              child: DisplayText(t('📈 الأداء التاريخي', '📈 Price history'),
                  style: const TextStyle(
                      fontSize: 14.4, fontWeight: FontWeight.w700))),
          Container(
              padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 10),
              decoration: BoxDecoration(
                  color: change == null
                      ? colors.panel
                      : (change >= 0 ? colors.income : colors.expense)
                          .withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(99)),
              child: DisplayText(pct(change, decimals: 1),
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                      fontSize: 11.52,
                      fontWeight: FontWeight.w800,
                      color: change == null
                          ? colors.muted
                          : change >= 0
                              ? colors.income
                              : colors.expense)))
        ]),
        const SizedBox(height: 4),
        chips([
          t('شهر', '1M'),
          t('3 أشهر', '3M'),
          t('6 أشهر', '6M'),
          t('سنة', '1Y'),
          t('5 سنوات', '5Y'),
          t('الكل', 'All')
        ], [1, 3, 6, 12, 60, 0].indexOf(historyMonths),
            (i) => historyMonths = [1, 3, 6, 12, 60, 0][i]),
        DisplayText(
            t('المس الرسم لعرض السعر والتاريخ',
                'Touch the chart for its price and date'),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11.5, height: 1.5, color: colors.muted)),
        if (selected.length > 1)
          GoldPriceChart(
              bars: selected,
              format: p,
              axisFormat: axis,
              tail: chartTail(includeIntraday: true))
        else
          note(t('لا تتوفر بيانات كافية للرسم بعد.',
              'Not enough observations to draw a chart yet.')),
        if (historyInfo?['partial'] == true)
          note(t(
              'التغطية المتاحة لا تكمل الفترة المختارة. تُعرض الأسعار اليومية المستلمة فقط.',
              'Available coverage does not fill the selected range; only received daily observations are shown.')),
        const SizedBox(height: 10),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
              child: cell(t('أعلى إغلاق', 'Highest close'),
                  p(values.isEmpty ? null : values.reduce(math.max)))),
          const SizedBox(width: 8),
          Expanded(
              child: cell(t('أدنى إغلاق', 'Lowest close'),
                  p(values.isEmpty ? null : values.reduce(math.min)))),
          const SizedBox(width: 8),
          Expanded(
              child: cell(
                  t('المتوسط', 'Average'),
                  p(values.isEmpty
                      ? null
                      : values.reduce((a, b) => a + b) / values.length)))
        ]),
        if (unit != 'usd')
          note(t('التحويل بسعر الصرف الحالي، وليس بأسعار صرف تاريخية.',
              'Converted at current FX, not historical FX.'))
      ]),
      _goldSection(t('📊 الأداء', '📊 Performance'), [
        LayoutBuilder(
            builder: (context, box) =>
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final row in GoldEngine.periodReturns(bars).where((r) =>
                      ['1w', '1m', '3m', '6m', '1y', '5y'].contains(r['k'])))
                    SizedBox(
                        width: (box.maxWidth - 12) / 3,
                        child: Column(children: [
                          DisplayText(
                              {
                                '1w': t('أسبوع', '1W'),
                                '1m': t('شهر', '1M'),
                                '3m': t('3 أشهر', '3M'),
                                '6m': t('6 أشهر', '6M'),
                                '1y': t('سنة', '1Y'),
                                '5y': t('5 سنوات', '5Y')
                              }[row['k']]!,
                              style: TextStyle(
                                  fontSize: 10.88, color: colors.muted)),
                          const SizedBox(height: 3),
                          Container(
                              height: 36,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                  color: (row['v'] == null
                                          ? colors.border
                                          : n(row['v']) >= 0
                                              ? colors.income
                                              : colors.expense)
                                      .withValues(alpha: row['v'] == null
                                          ? .2
                                          : math.min(.8,
                                              .18 + n(row['v']).abs() / 12)),
                                  borderRadius: BorderRadius.circular(10)),
                              child: DisplayText(pct(row['v']),
                                  textDirection: TextDirection.ltr,
                                  style: const TextStyle(
                                      fontSize: 12.48,
                                      fontWeight: FontWeight.w700)))
                        ]))
                ])),
        const SizedBox(height: 10),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
              child: cell(
                  t('التذبذب السنوي', 'Annualized volatility'),
                  stats['volNow'] == null
                      ? '—'
                      : '${n(stats['volNow']).toStringAsFixed(1)}%')),
          const SizedBox(width: 8),
          Expanded(
              child: cell(
                  t('أقصى هبوط (آخر سنة)', 'Max drawdown, 1Y'),
                  stats['drawdown'] == null
                      ? '—'
                      : '(${n(stats['drawdown']).abs().toStringAsFixed(1)}%)'))
        ]),
        if (annual.isNotEmpty) ...[
          const SizedBox(height: 12),
          DisplayText(t('التغير السنوي', 'Yearly change'),
              style:
                  const TextStyle(fontSize: 14.4, fontWeight: FontWeight.w700)),
          for (final row in annual)
            Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  SizedBox(
                      width: 44,
                      child: DisplayText(
                          '${row['y']}${row['y'] == walletClock().year ? ' *' : ''}',
                          style: const TextStyle(fontSize: 12.48))),
                  const SizedBox(width: 8),
                  Expanded(
                      child: Directionality(
                          textDirection: TextDirection.ltr,
                          child: ClipRRect(
                              borderRadius: BorderRadius.circular(99),
                              child: ReferenceProgress(
                                  value: math.max(
                                      .02, n(row['r']).abs() / maxReturn),
                                  minHeight: 8,
                                  backgroundColor: colors.panel,
                                  color: n(row['r']) >= 0
                                      ? colors.income
                                      : colors.expense)))),
                  const SizedBox(width: 8),
                  SizedBox(
                      width: 62,
                      child: DisplayText(pct(row['r'], decimals: 1),
                          textAlign: TextAlign.end,
                          textDirection: TextDirection.ltr,
                          style: TextStyle(
                              fontSize: 12.48,
                              fontWeight: FontWeight.w700,
                              color: n(row['r']) >= 0
                                  ? colors.income
                                  : colors.expense)))
                ])),
          note(t('* سنة غير مكتملة.', '* incomplete year.'))
        ]
      ])
    ];
  }

  Widget _goldSection(String label, List<Widget> children) => ReferenceCard(
      padding: const EdgeInsets.all(12),
      radius: 14,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (label.isNotEmpty)
          DisplayText(label,
              textAlign: label.startsWith('الاتجاه العام') ||
                      label.startsWith('Overall trend')
                  ? TextAlign.center
                  : TextAlign.start,
              style:
                  const TextStyle(fontSize: 14.4, fontWeight: FontWeight.w700)),
        if (label.isNotEmpty) const SizedBox(height: 10),
        ...children
      ]));
  Widget _goldMetric(String label, String value, {Color? color}) => Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.center, children: [
        DisplayText(label,
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 11.2, color: ReferencePalette.of(context).muted)),
        DisplayText(value,
            textAlign: TextAlign.center,
            textDirection: TextDirection.ltr,
            style: TextStyle(
                fontSize: 16, fontWeight: FontWeight.w700, color: color))
      ]));
  /// One tile of the analysis cards: the label at the top, the value in a
  /// slot of fixed height (one line, scaled down if needed) and the
  /// description at the bottom, so tiles in a row line up.
  Widget indicatorBox(String label, String value, String description,
      {Color? color, bool word = false, double? rsi, bool compact = false}) {
    final colors = ReferencePalette.of(context);
    return Container(
        constraints: BoxConstraints(minHeight: compact ? 0 : 100),
        padding: EdgeInsets.symmetric(
            vertical: 10, horizontal: compact ? 8 : 12),
        decoration: BoxDecoration(
            color: colors.panel, borderRadius: BorderRadius.circular(14)),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          DisplayText(label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.52, color: colors.muted)),
          const SizedBox(height: 3),
          SizedBox(
              height: 30,
              child: Center(
                  child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: ReferenceMoneyText(value,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: word ? 15 : 18.4,
                              fontWeight: FontWeight.w700,
                              color: color))))),
          if (!compact) const Spacer(),
          if (rsi != null) ...[
            const SizedBox(height: 8),
            SizedBox(
                height: 10,
                child: LayoutBuilder(
                    builder: (ctx, b) => Directionality(
                        textDirection: TextDirection.ltr,
                        child: Stack(clipBehavior: Clip.none, children: [
                          Row(children: [
                            Expanded(
                                flex: 30,
                                child: Container(
                                    height: 6,
                                    decoration: BoxDecoration(
                                        color: colors.income.withValues(alpha: .55),
                                        borderRadius:
                                            BorderRadius.circular(99)))),
                            const SizedBox(width: 3),
                            Expanded(
                                flex: 40,
                                child:
                                    Container(height: 6, color: colors.border)),
                            const SizedBox(width: 3),
                            Expanded(
                                flex: 30,
                                child: Container(
                                    height: 6,
                                    decoration: BoxDecoration(
                                        color: colors.expense.withValues(alpha: .55),
                                        borderRadius:
                                            BorderRadius.circular(99))))
                          ]),
                          Positioned(
                              left:
                                  (rsi.clamp(0, 100) / 100 * (b.maxWidth - 4)),
                              top: -2,
                              child: Container(
                                  width: 4,
                                  height: 10,
                                  decoration: BoxDecoration(
                                      color: colors.gold,
                                      borderRadius: BorderRadius.circular(2))))
                        ]))))
          ],
          if (description.isNotEmpty) ...[
            const SizedBox(height: 3),
            DisplayText(description,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 11.52, height: 1.5, color: color ?? colors.muted))
          ]
        ]));
  }

  Widget technicalIndicators(Data tr, Data cfg) {
    final colors = ReferencePalette.of(context),
        up = n(tr['mf']) > n(tr['ms']),
        rsi = n(tr['rsi']),
        positive = n(tr['hist']) > 0;
    return _goldSection(t('📐 المؤشرات الفنية', '📐 Technical indicators'), [
      tileRow([
        indicatorBox(
                '${t('المتوسطات', 'SMAs')} ${cfg['f']} / ${cfg['s']}',
                up
                    ? t('المتوسط ${cfg['f']} فوق ${cfg['s']}',
                        '${cfg['f']} above ${cfg['s']}')
                    : t('المتوسط ${cfg['f']} تحت ${cfg['s']}',
                        '${cfg['f']} below ${cfg['s']}'),
                up
                    ? t('اتجاه صاعد قائم', 'Established uptrend')
                    : t('اتجاه هابط قائم', 'Established downtrend'),
                color: up ? colors.income : colors.expense,
                word: true),
        indicatorBox(
                'RSI (${cfg['r']})',
                rsi.toStringAsFixed(0),
                rsi >= 70
                    ? t('تشبع شرائي', 'Overbought')
                    : rsi <= 30
                        ? t('تشبع بيعي', 'Oversold')
                        : t('معتدل', 'Moderate'),
                color: rsi >= 70
                    ? colors.expense
                    : rsi <= 30
                        ? colors.income
                        : null,
                rsi: rsi)
      ]),
      const SizedBox(height: 8),
      tileRow([
        indicatorBox(
                t('معدل التغير', 'Rate of change'),
                pct(tr['roc10']),
                t('آخر ${cfg['roc']} جلسات', 'Last ${cfg['roc']} sessions'),
                color: n(tr['roc10']) >= 0 ? colors.income : colors.expense),
        indicatorBox(
                t('الزخم MACD', 'MACD momentum'),
                positive ? t('إيجابي', 'Positive') : t('سلبي', 'Negative'),
                tr['histAccel'] == true
                    ? t('يتسارع', 'Accelerating')
                    : t('يتباطأ', 'Slowing'),
                color: positive ? colors.income : colors.expense,
                word: true)
      ])
    ]);
  }

  Widget rangeMeter(double fraction) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: LayoutBuilder(builder: (ctx, b) {
        final c = ReferencePalette.of(ctx), f = fraction.clamp(0.0, 1.0);
        return Directionality(
            textDirection: TextDirection.ltr,
            child: SizedBox(
                height: 12,
                child: Stack(clipBehavior: Clip.none, children: [
                  Positioned(
                      top: 2,
                      left: 0,
                      right: 0,
                      child: ReferenceProgress(
                          value: f,
                          minHeight: 8,
                          color: c.gold.withValues(alpha: .45),
                          backgroundColor: c.panel)),
                  Positioned(
                      top: -3,
                      left: (b.maxWidth * f - 9).clamp(-4, b.maxWidth - 14),
                      child: Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                              color: c.gold,
                              shape: BoxShape.circle,
                              border: Border.all(color: c.surface, width: 3))))
                ])));
      }));
  @override
  Widget build(BuildContext context) {
    final colors = ReferencePalette.of(context),
        cfg = Map<String, dynamic>.from(periods[period]['cfg'] as Map),
        tr = anchor > 0
            ? GoldEngine.trend(bars, anchor, periods[period]['k'] as int, cfg)
            : null;
    final stamp = n(w.s['gold']?['ts']).toInt(),
        quality = w.s['gold']?['quality'];
    final units = ['24', '22', '21', '18', 'usd'];
    return ScrollingPageScaffold(
        extendBody: true,
        appBar: AppBar(
            primary: false,
            toolbarHeight: 60,
            titleSpacing: 12,
            automaticallyImplyLeading: false,
            title: DisplayText(
                t('تحليلات وتوقعات الذهب', 'Gold analysis and outlook'),
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            actions: [
              Padding(
                  padding: const EdgeInsetsDirectional.only(end: 12),
                  child: ReferenceButton(
                      minHeight: 40,
                      onPressed: () => Navigator.pop(context),
                      child: DisplayText(t('رجوع', 'Back'))))
            ]),
        bottomNavigationBar: widget.navigation,
        onRefresh: load,
        // Same swipe as the accounts page: a quick sideways flick moves to
        // the next tab in reading order (Analysis ⇄ History).
        onHorizontalDragEnd: (d) {
          final v = d.primaryVelocity ?? 0;
          if (v.abs() < 180) return;
          final next = english ? v < 0 : v > 0;
          if (next != historyTab) setState(() => historyTab = next);
        },
        children: [
          Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                  gradient: LinearGradient(
                      begin: const Alignment(-.34, -.94),
                      end: const Alignment(.34, .94),
                      colors: [colors.goldSoft, colors.panel],
                      stops: const [0, .9]),
                  border: Border.all(color: colors.border),
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: const [
                    BoxShadow(
                        color: Color(0x0f0f172a),
                        blurRadius: 3,
                        offset: Offset(0, 1))
                  ]),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(children: [
                      Expanded(
                          child: DisplayText(
                              t('🥇 سعر الذهب الآن', '🥇 Gold now'),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                  fontSize: 14.4,
                                  fontWeight: FontWeight.w700))),
                      // Change since the last close only means something
                      // for a live quote, not a manually entered price.
                      if (usingQuote && last > 0)
                      Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(
                              color: colors.panel,
                              borderRadius: BorderRadius.circular(99)),
                          child: DisplayText(
                              pct((quote! / last - 1) * 100, decimals: 1),
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(
                                  fontSize: 11, fontWeight: FontWeight.w800)))
                    ]),
                    Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Row(
                            textDirection: TextDirection.ltr,
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              DisplayText(p(quote ?? last),
                                  style: TextStyle(
                                      fontSize: 32,
                                      fontWeight: FontWeight.w800,
                                      color: colors.gold)),
                              const SizedBox(width: 4),
                              Flexible(
                                  child: DisplayText(unitLabel,
                                      textDirection: TextDirection.ltr,
                                      style: TextStyle(
                                          fontSize: 11.2,
                                          fontWeight: FontWeight.w700,
                                          color: colors.muted)))
                            ])),
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                              color: quality == 'live'
                                  ? colors.income
                                  : colors.muted,
                              shape: BoxShape.circle)),
                      const SizedBox(width: 6),
                      Flexible(
                          child: DisplayText(
                              '${quality == 'manual' || w.s['gold']?['source'] == 'manual' ? t('سعر محدد يدويًا', 'Manual price') : quality == 'daily' ? t('سعر مرجعي يومي', 'Daily reference') : quality == 'delayed' ? t('متأخر 15 دقيقة', '15-minute delay') : stamp > 0 && market.now - stamp <= 120000 ? t('مباشر', 'Live') : t('آخر سعر متاح', 'Latest price')}${stamp > 0 ? ' · ${DateFormat('HH:mm').format(DateTime.fromMillisecondsSinceEpoch(stamp))}' : ''}',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  fontSize: 11.2, color: colors.muted)))
                    ]),
                    const SizedBox(height: 10),
                    Row(children: [
                      for (final u in units) ...[
                        if (u != '24') const SizedBox(width: 4),
                        Expanded(
                            child: InkWell(
                                onTap: () => setState(() => unit = u),
                                child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 9, horizontal: 2),
                                    decoration: BoxDecoration(
                                        color: unit == u
                                            ? colors.goldSoft
                                            : colors.panel,
                                        border: Border.all(
                                            color: unit == u
                                                ? colors.gold
                                                : Colors.transparent),
                                        borderRadius:
                                            BorderRadius.circular(14)),
                                    child: Column(children: [
                                      DisplayText(
                                          u == 'usd'
                                              ? t('أونصة', 'Ounce')
                                              : '${t('عيار', 'K')} $u',
                                          style: TextStyle(
                                              fontSize: 10.56,
                                              color: unit == u
                                                  ? colors.gold
                                                  : colors.muted,
                                              fontWeight: unit == u
                                                  ? FontWeight.w800
                                                  : FontWeight.w400)),
                                      DisplayText(
                                          u != 'usd' &&
                                                  w.availableRate(w.base) ==
                                                      null
                                              ? '—'
                                              : rawPrice(u == 'usd'
                                                  ? (quote ?? last)
                                                  : (quote ?? last) /
                                                      31.1034768 *
                                                      int.parse(u) /
                                                      24 *
                                                      w.availableRate(
                                                          w.base)!),
                                          style: const TextStyle(
                                              fontSize: 12.8,
                                              fontWeight: FontWeight.w700))
                                    ]))))
                      ]
                    ]),
                    if (blocked && !loading)
                      Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: DisplayText(
                              t('التوقع معلّق حتى تحديث السجل أو معالجة اختلاف الأسعار.',
                                  'Outlook paused until history is updated or discrepancies are resolved.'),
                              style: TextStyle(
                                  fontSize: 12, color: colors.expense))),
                    if (historyInfo?['fromCache'] == true)
                      DisplayText(
                          t('يعرض آخر سجل محفوظ؛ اسحب للتحديث.',
                              'Showing cached history; pull to refresh.'),
                          style: TextStyle(fontSize: 11.2, color: colors.muted))
                  ])),
          if (loading) const LinearProgressIndicator(),
          if (error != null)
            _goldSection(t('بيانات الأسعار', 'Price data'), [
              DisplayText(error!,
                  style: TextStyle(fontSize: 12, color: colors.expense)),
              TextButton(
                  onPressed: load,
                  child: DisplayText(t('إعادة المحاولة', 'Retry')))
            ]),
          Container(
              padding: const EdgeInsets.all(4),
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                  color: colors.panel,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: const [
                    BoxShadow(
                        color: Color(0x1f000000),
                        blurRadius: 10,
                        offset: Offset(0, 2))
                  ]),
              child: Row(children: [
                for (var i = 0; i < 2; i++)
                  Expanded(
                      child: Material(
                          color: historyTab == (i == 1)
                              ? colors.gold
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                          child: InkWell(
                              onTap: () => setState(() => historyTab = i == 1),
                              child: Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 10),
                                  child: DisplayText(
                                      i == 0
                                          ? t('التحليل', 'Analysis')
                                          : t('السجل', 'History'),
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w800,
                                          color: historyTab == (i == 1)
                                              ? colors.onPrimary
                                              : colors.muted))))))
              ])),
          if (!historyTab) ...[
            chips(periods.map((x) => '${x[english ? 'en' : 'ar']}').toList(),
                period, (i) => period = i),
            const SizedBox(height: 8),
            if (tr == null)
              _goldSection(t('الاتجاه العام', 'Overall trend'), [
                DisplayText(
                    t('السجل المتاح لا يكفي لمؤشرات هذه الفترة؛ جرّب فترة أقصر.',
                        'Insufficient history for this period; try a shorter period.'),
                    style: TextStyle(fontSize: 12, color: colors.muted))
              ])
            else ...[
              _goldSection(
                  '${t('الاتجاه العام خلال', 'Overall trend over')} ${periods[period][english ? 'en' : 'ar']}',
                  [
                    Center(
                        child: SizedBox(
                            width: 300,
                            height: 146,
                            child: CustomPaint(
                                painter: GoldGaugePainter(
                                    (n(tr['score']) + 1) / 2, colors)))),
                    DisplayText(
                        (english
                            ? [
                                'Strongly bearish',
                                'Bearish',
                                'Neutral',
                                'Bullish',
                                'Strongly bullish'
                              ]
                            : [
                                'هابط بقوة',
                                'هابط',
                                'محايد',
                                'صاعد',
                                'صاعد بقوة'
                              ])[n(tr['level']).toInt() + 2],
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 27.2,
                            fontWeight: FontWeight.w800,
                            color: n(tr['level']) > 0
                                ? colors.income
                                : n(tr['level']) < 0
                                    ? colors.expense
                                    : colors.muted)),
                    DisplayText(
                        '${tr['pos']} ${t('من', 'of')} ${(tr['items'] as List?)?.length ?? 0} ${t('مؤشرات إيجابية', 'positive indicators')}',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12.8, color: colors.muted)),
                    const SizedBox(height: 6),
                    DisplayText(
                        n(tr['level']) > 0
                            ? t('أغلب المؤشرات تشير إلى قوة في حركة السعر خلال الفترة.',
                                'Most indicators suggest strength during the period.')
                            : n(tr['level']) < 0
                                ? t('أغلب المؤشرات تشير إلى ضعف في حركة السعر خلال الفترة.',
                                    'Most indicators suggest weakness during the period.')
                                : t('المؤشرات متباينة خلال الفترة.',
                                    'Indicators are mixed during the period.'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 13.6, height: 1.6)),
                    Center(
                        child: TextButton(
                            key: const Key('gold-trend-how'),
                            onPressed: () => setState(() => howOpen = !howOpen),
                            child:
                                Row(mainAxisSize: MainAxisSize.min, children: [
                              Icon(Icons.info_outline,
                                  size: 14, color: colors.gold),
                              const SizedBox(width: 5),
                              Flexible(
                                  child: DisplayText(
                                      t('كيف حسبنا الاتجاه؟',
                                          'How did we calculate the trend?'),
                                      style: TextStyle(
                                          fontSize: 13.12,
                                          fontWeight: FontWeight.w700,
                                          color: colors.gold)))
                            ]))),
                    if (howOpen)
                      for (final item in rows(tr['items']))
                        pair(
                            checkName('${item['id']}', cfg),
                            n(item['value']) > 0
                                ? '✓'
                                : n(item['value']) < 0
                                    ? '✕'
                                    : '—')
                  ]),
              _goldSection('', [
                Row(children: [
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                        DisplayText(t('السعر الآن', 'Price now'),
                            style:
                                TextStyle(fontSize: 11.2, color: colors.muted)),
                        Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              DisplayText(p(anchor),
                                  style: TextStyle(
                                      fontSize: 23.2,
                                      fontWeight: FontWeight.w800,
                                      color: colors.gold)),
                              DisplayText(' $unitLabel',
                                  textDirection: TextDirection.ltr,
                                  style: TextStyle(
                                      fontSize: 11.2,
                                      fontWeight: FontWeight.w700,
                                      color: colors.muted))
                            ])
                      ])),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                        DisplayText(
                            '${convert(anchor) == null || convert(tr['start']) == null ? '—' : rawPrice(convert(anchor)! - convert(tr['start'])!)} · ${pct(tr['changePct'])}',
                            textDirection: TextDirection.ltr,
                            style: TextStyle(
                                fontSize: 15.2,
                                fontWeight: FontWeight.w700,
                                color: n(tr['changePct']) >= 0
                                    ? colors.income
                                    : colors.expense)),
                        DisplayText(t('عن بداية الفترة', 'since period start'),
                            style:
                                TextStyle(fontSize: 11.2, color: colors.muted))
                      ]))
                ]),
                DisplayText(
                    t('المس الرسم لعرض السعر والمتوسطات',
                        'Touch the chart for price and averages'),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11.52, color: colors.muted)),
                GoldPriceChart(
                    bars: bars
                        .skip(math.max(
                            0, bars.length - 1 - (periods[period]['k'] as int)))
                        .toList(),
                    history: bars,
                    tail: chartTail(),
                    support: tr['support'],
                    resistance: tr['resistance'],
                    averageFast: n(cfg['f']).toInt(),
                    averageSlow: n(cfg['s']).toInt(),
                    format: p,
                    axisFormat: axis),
                Wrap(spacing: 10, runSpacing: 4, children: [
                  for (final item in [
                    [t('السعر', 'Price'), colors.gold],
                    [t('مقاومة', 'Resistance'), colors.expense],
                    [t('دعم', 'Support'), colors.income],
                    ['${t('متوسط', 'SMA')} ${cfg['f']}', colors.muted],
                    ['${t('متوسط', 'SMA')} ${cfg['s']}', colors.info]
                  ])
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Container(
                          width: 16,
                          height: 3,
                          decoration: BoxDecoration(
                              color: item[1] as Color,
                              borderRadius: BorderRadius.circular(99))),
                      const SizedBox(width: 4),
                      DisplayText('${item[0]}',
                          style: TextStyle(fontSize: 11.2, color: colors.muted))
                    ])
                ]),
                if (unit != 'usd')
                  DisplayText(
                      t('التحويل بسعر الصرف الحالي، وليس بأسعار صرف تاريخية.',
                          'Converted at current FX rates, not historical FX.'),
                      style: TextStyle(
                          fontSize: 11.2, height: 1.7, color: colors.muted),
                      textAlign: TextAlign.center)
              ]),
              _goldSection(t('🎯 مستويات مهمة', '🎯 Key levels'), [
                Row(children: [
                  _goldMetric(t('أعلى سعر', 'Highest'), p(tr['hi'])),
                  _goldMetric(t('أقل سعر', 'Lowest'), p(tr['lo']))
                ]),
                const SizedBox(height: 10),
                rangeMeter(n(tr['rangePos']) / 100),
                const SizedBox(height: 8),
                DisplayText(
                    '${t('السعر عند', 'Price at')} ${n(tr['rangePos']).toStringAsFixed(1)}% ${t('من مدى الفترة', 'of the period range')}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 13)),
                const SizedBox(height: 12),
                tileRow([
                  metric(t('مقاومة', 'Resistance'), p(tr['resistance']),
                      color: colors.expense),
                  metric(t('ارتكاز آخر جلسة', 'Last-session pivot'),
                      p(tr['pivot'])),
                  metric(t('دعم', 'Support'), p(tr['support']),
                      color: colors.income)
                ]),
                const SizedBox(height: 8),
                DisplayText(
                    t('مستويات تقريبية يراقبها المتداولون، وليست حدودًا مضمونة.',
                        'Approximate market levels, not guaranteed boundaries.'),
                    style: TextStyle(fontSize: 11.2, color: colors.muted))
              ]),
              technicalIndicators(tr, cfg)
            ],
            ...outlook()
          ] else ...[
            ...historyWidgets()
          ],
          Center(
              child: ReferenceButton(
                  onPressed: sources,
                  minHeight: 40,
                  child: DisplayText(t('إعدادات المصادر والتحديث',
                      'Sources and refresh settings'))))
        ]);
  }

  String checkName(String key, Data cf) {
    final names = {
      'p20': [
        "السعر أعلى من المتوسط المتحرك ${cf['f']}",
        "Price above the ${cf['f']}-session average"
      ],
      'p50': [
        "السعر أعلى من المتوسط المتحرك ${cf['s']}",
        "Price above the ${cf['s']}-session average"
      ],
      'x': [
        "المتوسط ${cf['f']} أعلى من المتوسط ${cf['s']}",
        "${cf['f']}-session average above the ${cf['s']}"
      ],
      'r20': [
        "المتوسط ${cf['f']} في صعود",
        "${cf['f']}-session average is rising"
      ],
      'rsi': ['مؤشر القوة أعلى من 50', 'RSI above 50'],
      'sig': ['خط MACD أعلى من خط الإشارة', 'MACD above signal'],
      'm0': ['MACD أعلى من الصفر', 'MACD above zero'],
      'roc': ['الزخم إيجابي', 'Positive momentum'],
      'start': ['السعر أعلى من بداية الفترة', 'Price above period start']
    };
    return names[key]?[english ? 1 : 0] ?? key;
  }

  List<Widget> outlook() {
    final fc = forecast,
        rs = rows(fc?['rows']),
        row = rs.where((r) => r['sessions'] == horizon).firstOrNull,
        bt = backtest?['$horizon'];
    if (blocked || row == null) {
      return [
        ReferenceCard(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
              title(t('🔭 توقعات اتجاه السعر', '🔭 Price outlook')),
              DisplayText(blocked
                  ? t('التوقع معلّق حتى تحديث السجل أو معالجة اختلاف الأسعار.',
                      'Outlook paused until history is refreshed or price discrepancies are resolved.')
                  : t('يلزم 60 إغلاقًا يوميًا صحيحًا على الأقل لحساب التوقعات.',
                      'At least 60 valid daily closes are required for the outlook.'))
            ]))
      ];
    }
    return [
      ReferenceCard(
          padding: const EdgeInsets.all(12),
          radius: 14,
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            title(t('🔭 توقعات اتجاه السعر', '🔭 Price outlook')),
            chips([
              t('أسبوع', '1 week'),
              t('شهر', '1 month'),
              t('3 أشهر', '3 months')
            ], [5, 21, 63].indexOf(horizon), (i) => horizon = [5, 21, 63][i]),
            Directionality(
                textDirection: TextDirection.ltr,
                child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      DisplayText(p(row['center']),
                          style: TextStyle(
                              fontSize: 23.2,
                              fontWeight: FontWeight.w800,
                              color: ReferencePalette.of(context).gold)),
                      DisplayText(' $unitLabel',
                          textDirection: TextDirection.ltr,
                          style: TextStyle(
                              fontSize: 11.2,
                              fontWeight: FontWeight.w700,
                              color: ReferencePalette.of(context).muted))
                    ])),
            DisplayText(
                '${t('التقدير المركزي بعد', 'Median estimate after')} $horizon ${t('جلسة', 'sessions')} · ${pct(row['change'], decimals: 1)}',
                style: TextStyle(
                    fontSize: 12, color: ReferencePalette.of(context).muted)),
            Container(
                margin: const EdgeInsets.symmetric(vertical: 10),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                    color: ReferencePalette.of(context).panel,
                    borderRadius: BorderRadius.circular(12)),
                child: Column(children: [
                  DisplayText(t('نطاق تقديري (80%)', 'Estimated range (80%)'),
                      style: TextStyle(
                          fontSize: 11,
                          color: ReferencePalette.of(context).muted)),
                  ReferenceMoneyText('${p(row['low'])} — ${p(row['high'])}',
                      style: const TextStyle(
                          fontSize: 12.8, fontWeight: FontWeight.w700))
                ])),
            if (row['probUp'] != null) ...[
              Directionality(
                  textDirection: TextDirection.ltr,
                  child: ReferenceProgress(
                      value: n(row['probUp']).clamp(0.0, 1.0),
                      color: ReferencePalette.of(context).income,
                      backgroundColor: ReferencePalette.of(context).expense,
                      minHeight: 10)),
              pair(t('▲ صعود', '▲ Up'), pct(row['probUp'], fraction: true)),
              pair(t('▼ ثبات أو هبوط', '▼ Flat or down'),
                  pct(1 - n(row['probUp']), fraction: true))
            ],
            DisplayText(
                t('المس الرسم لعرض النطاق في أي تاريخ',
                    'Touch the chart for the range at any date'),
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 11.52,
                    color: ReferencePalette.of(context).muted)),
            GoldPriceChart(
                bars: bars.skip(math.max(0, bars.length - 90)).toList(),
                fan: rows(fc?['path']),
                horizon: horizon,
                anchorTime: usingQuote
                    ? n(w.s['gold']?['ts']).toInt()
                    : GoldMarket.stamp(bars.lastOrNull?['bar_start']),
                anchor: anchor,
                format: p,
                axisFormat: axis),
            if (bt is Map) ...[
              DisplayText(
                  '${t('في', 'In')} ${bt['n']} ${t('اختبارًا سابقًا، وقع السعر داخل نطاق 80% في', 'past tests, actual prices fell within the 80% band in')} ${pct(bt['cov80'], fraction: true)} ${t('من الحالات.', 'of cases.')}',
                  style: const TextStyle(fontSize: 12)),
              pair(
                  t('تحسن الوسيط مقابل ثبات السعر',
                      'Median gain vs unchanged price'),
                  pct(bt['maeGain'], fraction: true)),
              if (n(bt['cov80']) < .65)
                DisplayText(
                    t('النطاقات كانت ضيقة مؤخرًا؛ اعتبر احتمال الحركات الكبيرة أعلى مما يظهر.',
                        'Bands have recently been too narrow; larger moves may be more likely than shown.'),
                    style: TextStyle(
                        fontSize: 11,
                        color: ReferencePalette.of(context).expense))
            ],
            ExpansionTile(
                title: DisplayText(
                    t('عن التوقع وطريقة الحساب', 'About this outlook')),
                children: [
                  pair(t('سعر الأساس', 'Anchor price'), p(anchor)),
                  DisplayText(t(
                      'نموذج إحصائي للتذبذب والعوائد مع ميل زخم محدود، ولا يحلل الأخبار. التواريخ تقريبية تستبعد عطلة نهاية الأسبوع ولا تراعي جميع العطلات الرسمية.',
                      'Statistical volatility and return model with a limited momentum tilt; it does not analyze news. Approximate dates skip weekends, not all market holidays.')),
                  if (row['empirical'] != true)
                    DisplayText(t(
                        'تقدير أولي محدود البيانات؛ احتمالات الصعود والهبوط غير متاحة.',
                        'Provisional estimate; empirical up/down probabilities are unavailable.'))
                ]),
            DisplayText(
                t('احتمالات إحصائية من تذبذب السوق وتاريخه، وليست أسعارًا مضمونة ولا توصية.',
                    'Statistical odds from market volatility and history; not guaranteed prices or advice.'),
                style: TextStyle(
                    fontSize: 11.2, color: ReferencePalette.of(context).muted))
          ]))
    ];
  }

  Future<void> sources() async {
    await showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        showDragHandle: false,
        builder: (ctx) => SafeArea(
            child: Padding(
                padding: const EdgeInsets.all(16),
                child: ConstrainedBox(
                    constraints: BoxConstraints(
                        maxHeight: MediaQuery.sizeOf(ctx).height * .90),
                    child: SingleChildScrollView(
                        child: ReferenceSourcePanel(
                            wallet: () => w,
                            english: english,
                            mutate: widget.mutate,
                            money: (value, cur) {
                              final num = moneyRound(n(value), cur) / 100;
                              final symbol =
                                  currencySymbol(cur, english: english);
                              final formatter = NumberFormat(
                                  '#,##0.${'#' * digits(cur)}',
                                  !english && w.s['nfmt'] == 'hindi'
                                      ? 'ar_EG'
                                      : 'en_US');
                              return w.s['hide'] == 1
                                  ? '•••• $symbol'
                                  : '${num < 0 ? '(' : ''}${formatter.format(num.abs())}${num < 0 ? ')' : ''} $symbol';
                            },
                            refresh: () => load(),
                            clearHistory: () async {
                              final file = market.cache;
                              if (file != null && await file.exists())
                                await file.delete();
                              if (mounted)
                                setState(() {
                                  bars = [];
                                  forecast = null;
                                  backtest = null;
                                  historyInfo = {};
                                });
                            }))))));
    if (mounted) setState(() {});
  }
}

class GoldGaugePainter extends CustomPainter {
  final double fraction;
  final ReferencePalette colors;
  GoldGaugePainter(this.fraction, this.colors);
  @override
  void paint(Canvas c, Size s) {
    final scale = math.min(s.width / 300, s.height / 146);
    c.save();
    c.translate((s.width - 300 * scale) / 2, 0);
    c.scale(scale);
    final r = Rect.fromCircle(center: const Offset(150, 128), radius: 104);
    for (final item in [
      [0.0, .315, colors.expense],
      [.35, .65, colors.border],
      [.685, 1.0, colors.income]
    ]) {
      c.drawArc(
          r,
          math.pi + (item[0] as double) * math.pi,
          ((item[1] as double) - (item[0] as double)) * math.pi,
          false,
          Paint()
            ..color = item[2] as Color
            ..strokeWidth = 20
            ..style = PaintingStyle.stroke);
    }
    final a = math.pi * (1 - fraction.clamp(0.0, 1.0));
    c.drawLine(
        const Offset(150, 128),
        Offset(150 + 98 * math.cos(a), 128 - 98 * math.sin(a)),
        Paint()
          ..color = colors.gold
          ..strokeWidth = 3.5
          ..strokeCap = StrokeCap.round);
    c.drawCircle(const Offset(150, 128), 8, Paint()..color = colors.gold);
    c.restore();
  }

  @override
  bool shouldRepaint(GoldGaugePainter old) =>
      old.fraction != fraction ||
      old.colors.name != colors.name ||
      old.colors.dark != colors.dark;
}

class GoldPriceChart extends StatefulWidget {
  final List<Data> bars, fan, history, tail;
  final double? anchor, support, resistance;
  final int? averageFast, averageSlow, anchorTime, horizon;
  final String Function(dynamic) format;
  final String Function(dynamic)? axisFormat;
  const GoldPriceChart(
      {super.key,
      required this.bars,
      required this.format,
      this.axisFormat,
      this.fan = const [],
      this.history = const [],
      this.tail = const [],
      this.anchor,
      this.support,
      this.resistance,
      this.averageFast,
      this.averageSlow,
      this.anchorTime,
      this.horizon});
  @override
  State<GoldPriceChart> createState() => _GoldPriceChartState();
}

class _GoldPriceChartState extends State<GoldPriceChart> {
  double? selectedTime;
  @override
  Widget build(BuildContext context) {
    final complete = widget.history.length >= widget.bars.length
            ? widget.history
            : widget.bars,
        extra = <double>[
          if (widget.support != null) widget.support!,
          if (widget.resistance != null) widget.resistance!,
          for (final n in [widget.averageFast, widget.averageSlow])
            if (n != null)
              ...GoldEngine.movingAvg(GoldEngine.closes(complete), n)
                  .skip(complete.length - widget.bars.length)
                  .whereType<double>()
        ];
    final geometry = GoldPlotLayout(widget.bars,
            fan: widget.fan,
            anchor: widget.anchor,
            anchorTime: widget.anchorTime,
            tail: widget.tail,
            extra: extra),
        en = Localizations.localeOf(context).languageCode == 'en';
    final obs = [
      for (var i = 0; i < geometry.times.length; i++)
        {'t': geometry.times[i], 'v': geometry.values[i]},
      for (var i = 0; i < geometry.futureTimes.length; i++)
        {
          't': geometry.futureTimes[i],
          'v': n(widget.fan[i]['q50']),
          'lo': n(widget.fan[i]['q10']),
          'hi': n(widget.fan[i]['q90'])
        }
    ];
    Data? selected;
    if (selectedTime != null && obs.isNotEmpty) {
      selected = obs.reduce((a, b) =>
          (n(a['t']) - selectedTime!).abs() < (n(b['t']) - selectedTime!).abs()
              ? a
              : b);
    }
    return Column(children: [
      if (selected != null)
        DisplayText(
            '${widget.format(selected['v'])} · ${DateFormat('d MMMM yyyy', en ? 'en' : 'ar').format(DateTime.fromMillisecondsSinceEpoch(n(selected['t']).toInt()))}${selected['lo'] == null ? '' : ' · 80%: ${widget.format(selected['lo'])} — ${widget.format(selected['hi'])}'}',
            style: TextStyle(
                fontSize: 11.52, color: ReferencePalette.of(context).muted),
            textAlign: TextAlign.center),
      LayoutBuilder(builder: (ctx, b) {
        void read(Offset at) => setState(() => selectedTime = geometry.first +
            ((at.dx / b.maxWidth * 360 - 6) / 304).clamp(0, 1) *
                (geometry.last - geometry.first));
        return GestureDetector(
            onTapDown: (d) => read(d.localPosition),
            onHorizontalDragUpdate: (d) => read(d.localPosition),
            child: AspectRatio(
                aspectRatio: 360 / 210,
                child: CustomPaint(
                    key: const Key('gold-price-chart'),
                    painter: _GoldChartPainter(
                        widget,
                        geometry,
                        selected == null ? null : n(selected['t']),
                        ReferencePalette.of(ctx),
                        en))));
      })
    ]);
  }
}

class _GoldChartPainter extends CustomPainter {
  final GoldPriceChart input;
  final GoldPlotLayout g;
  final double? selected;
  final ReferencePalette colors;
  final bool english;
  _GoldChartPainter(
      this.input, this.g, this.selected, this.colors, this.english);
  @override
  void paint(Canvas c, Size size) {
    if (g.times.isEmpty) return;
    c.save();
    c.scale(size.width / 360, size.height / 210);
    void line(double x1, double y1, double x2, double y2, Color color,
        {double width = 1, List<double>? dash}) {
      final p = Paint()
        ..color = color
        ..strokeWidth = width;
      if (dash == null) {
        c.drawLine(Offset(x1, y1), Offset(x2, y2), p);
        return;
      }
      final d = Offset(x2 - x1, y2 - y1), len = d.distance;
      for (double i = 0; i < len; i += dash[0] + dash[1]) {
        c.drawLine(Offset(x1, y1) + d * (i / len),
            Offset(x1, y1) + d * (math.min(len, i + dash[0]) / len), p);
      }
    }

    void text(String s, double x, double y,
        {double size = 8.5, Color? color, TextAlign align = TextAlign.left}) {
      final p = TextPainter(
          text: TextSpan(
              text: zeroAsDash(s),
              style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: size,
                  color: color ?? colors.muted)),
          textDirection: english ? TextDirection.ltr : TextDirection.rtl)
        ..layout();
      p.paint(
          c,
          Offset(
              x -
                  (align == TextAlign.center
                      ? p.width / 2
                      : align == TextAlign.right
                          ? p.width
                          : 0),
              y - p.height * .8));
    }

    Path path(List<double> times, List<double?> values) {
      final p = Path();
      var open = false;
      for (var i = 0; i < times.length; i++) {
        final v = values[i];
        if (v == null) {
          open = false;
          continue;
        }
        final x = g.x(times[i]), y = g.y(v);
        if (open)
          p.lineTo(x, y);
        else
          p.moveTo(x, y);
        open = true;
      }
      return p;
    }

    void stroke(Path p, Color color,
        {double width = 1.8, bool dashed = false}) {
      final paint = Paint()
        ..color = color
        ..strokeWidth = width
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round;
      if (!dashed) {
        c.drawPath(p, paint);
        return;
      }
      for (final metric in p.computeMetrics()) {
        for (double start = 0; start < metric.length; start += 7) {
          c.drawPath(
              metric.extractPath(start, math.min(start + 4, metric.length)),
              paint);
        }
      }
    }

    for (var k = 0; k < 4; k++) {
      final v = g.minimum + (g.maximum - g.minimum) * k / 3, yy = g.y(v);
      line(6, yy, 310, yy, colors.border, dash: [2, 4]);
      text(input.axisFormat?.call(v) ?? input.format(v), 315, yy + 3);
    }
    if (input.fan.isEmpty) {
      final observedCount = input.bars.length,
          observedTimes = g.times.take(input.bars.length).toList(),
          observedValues = g.values.take(input.bars.length).toList();
      // Gold, so the price is never confused with the green support line.
      final priceColor = colors.gold;
      final p = path(observedTimes, observedValues);
      final area = Path.from(p)
        ..lineTo(g.x(observedTimes.last), 184)
        ..lineTo(6, 184)
        ..close();
      c.drawPath(
          area,
          Paint()
            ..shader = LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  priceColor.withValues(alpha: .22),
                  priceColor.withValues(alpha: 0)
                ]).createShader(const Rect.fromLTWH(6, 14, 304, 170)));
      final history = input.history.length >= input.bars.length
          ? input.history
          : input.bars;
      for (final ma in [
        [input.averageFast, colors.muted],
        [input.averageSlow, colors.info]
      ]) {
        final period = ma[0] as int?;
        if (period == null) continue;
        final values = GoldEngine.movingAvg(GoldEngine.closes(history), period)
            .skip(history.length - input.bars.length)
            .toList();
        stroke(path(observedTimes, values), ma[1] as Color, width: 1.2);
      }
      for (final level in [
        [input.resistance, colors.expense, english ? 'Resistance' : 'مقاومة'],
        [input.support, colors.income, english ? 'Support' : 'دعم']
      ]) {
        final value = level[0] as double?;
        if (value == null) continue;
        final y = g.y(value);
        line(6, y, 310, y, (level[1] as Color).withValues(alpha: .9));
        text('${input.format(value)} ${level[2]}', 8, y - 3,
            color: level[1] as Color);
      }
      stroke(p, priceColor);
      if (g.times.length > observedCount) {
        final times = g.times.skip(observedCount - 1).toList(),
            values = g.values.skip(observedCount - 1).toList();
        stroke(path(times, values), colors.info, width: 1.6, dashed: true);
        c.drawCircle(Offset(g.x(times.last), g.y(values.last)), 3.5,
            Paint()..color = colors.info);
        text(english ? 'Latest quote' : 'آخر سعر', g.x(times.last),
            math.max(12, g.y(values.last) - 9),
            color: colors.info, align: TextAlign.right);
      }
    } else {
      final at = g.times.last, base = input.anchor ?? g.values.last;
      for (final bounds in [
        ['q10', 'q90', .14],
        ['q25', 'q75', .28]
      ]) {
        final times = [at, ...g.futureTimes, ...g.futureTimes.reversed],
            vals = <double?>[
              base,
              ...input.fan.map((f) => n(f[bounds[1]])),
              ...input.fan.reversed.map((f) => n(f[bounds[0]]))
            ];
        c.drawPath(path(times, vals)..close(),
            Paint()..color = colors.gold.withValues(alpha: bounds[2] as double));
      }
      line(g.x(at), 14, g.x(at), 184, colors.muted, dash: [3, 3]);
      stroke(path(g.times, g.values), colors.info);
      stroke(
          path([at, ...g.futureTimes],
              [base, ...input.fan.map((f) => n(f['q50']))]),
          colors.gold,
          dashed: true);
      final index =
          math.min(g.futureTimes.length - 1, (input.horizon ?? 21) - 1);
      if (index >= 0)
        line(g.x(g.futureTimes[index]), 14, g.x(g.futureTimes[index]), 184,
            colors.gold.withValues(alpha: .55));
    }
    final datePattern =
        (g.last - g.first) < 100 * 86400000 ? 'd MMM' : 'MMM yy';
    final labels = input.fan.isEmpty
        ? [
            [g.first, 0],
            [((g.first + g.last) / 2), 1],
            [g.last, 2]
          ]
        : [
            [g.first, 0],
            [g.times.last, 1],
            [g.last, 2]
          ];
    for (final row in labels) {
      final stamp = row[0].toDouble(),
          anchor = input.fan.isNotEmpty && row[1] == 1;
      final label = anchor
          ? (english ? 'Base' : 'الأساس')
          : DateFormat(datePattern, english ? 'en' : 'ar')
              .format(DateTime.fromMillisecondsSinceEpoch(stamp.toInt()))
              // Same Latin digits as the axis and the rest of the app.
              .replaceAllMapped(RegExp('[٠-٩]'),
                  (m) => '${m[0]!.codeUnitAt(0) - 0x0660}');
      text(label, g.x(stamp), 202,
          size: 8,
          align: row[1] == 0
              ? TextAlign.left
              : row[1] == 1
                  ? TextAlign.center
                  : TextAlign.right);
    }
    if (selected != null)
      line(g.x(selected!), 14, g.x(selected!), 184, colors.textSecondary);
    c.restore();
  }

  @override
  bool shouldRepaint(_GoldChartPainter old) => true;
}

Data goldAnalytics(Data input) {
  final bars = rows(input['bars']);
  return {
    'forecast': GoldEngine.forecast(bars, n(input['anchor'])),
    'backtest': GoldEngine.backtest(bars)
  };
}
