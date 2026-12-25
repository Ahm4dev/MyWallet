import 'zero_display.dart';
import 'package:material_ui/material_ui.dart';
import 'app_notice.dart';
import 'engine.dart';
import 'market_data.dart';
import 'reference_ui.dart';
import 'reference_palette.dart';
import 'secondary_ui.dart';

double? displayedGoldPriceMinor(Wallet w) {
  final price = n(w.s['gold']?['p']);
  if (price <= 0 || w.availableRate(w.base) == null) return null;
  return w.convert(price * 100, 'USD', w.base);
}

/// Shared source controls mirror the original price/history source cards.
class ReferenceSourcePanel extends StatefulWidget {
  final Wallet Function() wallet;
  final Future<void> Function(void Function()) mutate;
  final Future<void> Function() refresh, clearHistory;
  final VoidCallback? analysis, manualPrice;
  final String Function(dynamic, String) money;
  final bool english;
  const ReferenceSourcePanel(
      {super.key,
      required this.wallet,
      required this.mutate,
      required this.refresh,
      required this.clearHistory,
      required this.money,
      this.analysis,
      this.manualPrice,
      this.english = false});
  @override
  State<ReferenceSourcePanel> createState() => _ReferenceSourcePanelState();
}

class _ReferenceSourcePanelState extends State<ReferenceSourcePanel> {
  Wallet get w => widget.wallet();
  ReferencePalette get c => ReferencePalette.of(context);
  int tab = 0;
  bool busy = false;
  String? error;
  String t(String a, String b) => widget.english ? b : a;
  Future<void> edit(void Function() action) async {
    try {
      await widget.mutate(action);
      if (mounted) setState(() => error = null);
    } catch (e) {
      if (mounted) setState(() => error = cleanError(e, english: widget.english));
    }
  }

  Widget title(String a, String b, IconData icon) => Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Row(children: [
        Icon(icon, size: 14, color: c.muted),
        const SizedBox(width: 6),
        Expanded(
            child: DisplayText(t(a, b),
                style:
                    const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)))
      ]));
  Widget note(String a, String b, {double size = 11}) => Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 6),
      child: DisplayText(t(a, b),
          style: TextStyle(fontSize: size, color: c.muted, height: 1.6)));
  Widget box(List<Widget> children, {Color? border}) => Container(
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.only(top: 10),
      decoration: BoxDecoration(
          color: c.panel,
          border: Border.all(color: border ?? c.border),
          borderRadius: BorderRadius.circular(14)),
      // Expansion tiles inside paint their ink on the panel, not under it.
      child: Material(
          type: MaterialType.transparency,
          textStyle: DefaultTextStyle.of(context).style,
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children)));
  Widget choice(String key, String name, String detail, bool selected,
          VoidCallback onTap, {double minHeight = 66, bool interval = false}) =>
      Semantics(
          selected: selected,
          button: true,
          child: InkWell(
              key: Key('source-$key'),
              onTap: onTap,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                  constraints: BoxConstraints(minHeight: minHeight),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
                  decoration: BoxDecoration(
                      color: selected ? c.primarySoft : c.surface,
                      border:
                          Border.all(color: selected ? c.primary : c.border),
                      borderRadius: BorderRadius.circular(12)),
                  child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (!interval)
                                Icon(
                                    selected
                                        ? Icons.check_circle
                                        : Icons.radio_button_unchecked,
                                    size: 14,
                                    color:
                                        selected ? c.primary : c.borderStrong),
                              if (!interval) const SizedBox(width: 5),
                              Flexible(
                                  child: DisplayText(name,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: interval
                                              ? (selected
                                                  ? FontWeight.w800
                                                  : FontWeight.w600)
                                              : FontWeight.w700,
                                          color: selected
                                              ? c.primary
                                              : interval
                                                  ? c.muted
                                                  : c.text)))
                            ]),
                        if (detail.isNotEmpty) const SizedBox(height: 4),
                        if (detail.isNotEmpty)
                          DisplayText(detail,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: c.muted,
                                  height: 1.5))
                      ]))));
  Widget grid(String key, Map<String, List<String>> opts,
          {bool lastFull = false}) =>
      LayoutBuilder(
          builder: (ctx, b) => Wrap(spacing: 8, runSpacing: 8, children: [
                for (var i = 0; i < opts.length; i++)
                  SizedBox(
                      width: lastFull && i == opts.length - 1
                          ? b.maxWidth
                          : (b.maxWidth - 8) / 2,
                      child: choice(
                          '$key-${opts.keys.elementAt(i)}',
                          opts.values.elementAt(i)[0],
                          opts.values.elementAt(i)[1],
                          '${w.s[key] ?? 'auto'}' == opts.keys.elementAt(i),
                          () => edit(() => w.s[key] = opts.keys.elementAt(i))))
              ]));
  Widget intervals(String key, Map<double, String> values, double fallback) =>
      Row(children: [
        for (final e in values.entries) ...[
          if (e.key != values.keys.first) const SizedBox(width: 6),
          Expanded(
              child: choice(
                  '$key-${e.key}',
                  e.value,
                  '',
                  n(w.s[key] ?? fallback) == e.key,
                  () => edit(() => w.s[key] = e.key),
                  minHeight: 42,
                  interval: true))
        ]
      ]);
  String intervalLabel(int min) => switch (min) {
        1 => t('دقيقة', '1 min'),
        5 => t('5 دقائق', '5 min'),
        60 => t('ساعة', '1 hour'),
        180 => t('3 ساعات', '3 hours'),
        360 => t('6 ساعات', '6 hours'),
        720 => t('12 ساعة', '12 hours'),
        1440 => t('يوم', '1 day'),
        _ => t('$min دقيقة', '$min min')
      };

  Future<void> refresh() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await widget.refresh();
    } catch (e) {
      if (mounted) setState(() => error = cleanError(e, english: widget.english));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final quote = {
      'auto': [
        t('تلقائي', 'Automatic'),
        t('بدائل عند التعذر', 'Fallback sources')
      ],
      'xauslive': ['xaus.com', t('موحّد مع السجل', 'Unified with history')],
      'goldapi': ['gold-api.com', t('سعر مباشر', 'Live quote')],
      'swissquote': ['Swissquote', t('سعر مباشر', 'Live quote')],
      'goldprice': ['goldprice.dev', t('متأخر 15 دقيقة', '15-minute delay')]
    };
    final history = {
      'auto': [
        t('تلقائي', 'Automatic'),
        t('السجل الكامل ثم المحفوظ', 'Full history, then cache')
      ],
      'xaus': ['xaus.com', t('السجل الرئيسي', 'Primary history')],
      'gpbars': ['goldprice.dev', t('آخر 30 يومًا فقط', 'Last 30 days')]
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      box([
        Row(children: [
          const Icon(Icons.sync_alt, size: 18),
          const SizedBox(width: 8),
          Expanded(
              child: DisplayText(t('التحديث التلقائي', 'Automatic updates'),
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w700))),
          ReferenceToggle(
              value: w.s['live'] != 0,
              onChanged: (v) => edit(() => w.s['live'] = v ? 1 : 0))
        ]),
        DisplayText(
            w.s['live'] == 0
                ? t('• متوقف، يمكنك التحديث يدويًا', '• Off; refresh manually')
                : t('• مفعّل', '• Enabled'),
            style: TextStyle(fontSize: 10, color: c.muted))
      ]),
      const SizedBox(height: 14),
      ReferenceSegments(labels: [
        DisplayText(t('🥇 الذهب', '🥇 Gold')),
        DisplayText(t('⇄ العملات', '⇄ Currencies'))
      ], selected: tab, onChanged: (v) => setState(() => tab = v)),
      if (tab == 0) ...[
        box([
          DisplayText(t('🥇 جرام الذهب · عيار 24', '🥇 Gold gram · 24K'),
              style: TextStyle(fontSize: 10.5, color: c.muted)),
          Row(children: [
            Expanded(
                child: ReferenceMoneyText(
                    displayedGoldPriceMinor(w) == null
                        ? '—'
                        : widget.money(displayedGoldPriceMinor(w), w.base),
                    style: const TextStyle(
                        fontSize: 24, fontWeight: FontWeight.w800))),
            DisplayText(
                '${w.s['gold']?['source'] ?? 'manual'}' == 'manual'
                    ? t('يدوي', 'Manual')
                    : '${w.s['gold']?['source']}',
                style: TextStyle(fontSize: 11, color: c.muted)),
            if (widget.manualPrice != null)
              IconButton(
                  key: const Key('source-manual-price'),
                  onPressed: widget.manualPrice,
                  icon: const Icon(Icons.edit_outlined, size: 18))
          ])
        ]),
        InkWell(
            key: const Key('source-unified-auto'),
            onTap: () => edit(() {
                  w.s['sg'] = 'auto';
                  w.s['ghs'] = 'auto';
                }),
            child: box([
              Row(children: [
                const Icon(Icons.sync_alt, size: 19),
                const SizedBox(width: 8),
                Expanded(
                    child: DisplayText(
                        t('إدارة تلقائية موحدة',
                            'Unified automatic management'),
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: c.primary))),
                DisplayText(t('تلقائي', 'Automatic'),
                    style: TextStyle(fontSize: 10.5, color: c.muted))
              ]),
              note(
                  'يُفضّل XAUS للسعر والسجل معًا، ويستخدم البدائل عند التعذر. يمكنك تخصيص كل مصدر.',
                  'Prefers XAUS for price and history, with fallback sources. Each source can be customized.',
                  size: 10)
            ], border: c.primary)),
        title('مزود سعر الذهب', 'Gold quote provider', Icons.language),
        grid('sg', quote, lastFull: true),
        title('فترة تحديث سعر الذهب', 'Gold quote interval', Icons.schedule),
        intervals(
            'gu',
            {
              .5: t('30 ثانية', '30 sec'),
              1: t('دقيقة', '1 min'),
              5: t('5 دقائق', '5 min'),
              15: t('15 دقيقة', '15 min')
            },
            5),
        note('يُستخدم السعر نفسه في الرئيسية وقيم الذهب والتحليل.',
            'The same quote is used for home, gold valuation and analysis.'),
        box([
          DisplayText(t('سجل أسعار الذهب', 'Gold price history'),
              style:
                  const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          note('يُحمّل السجل عند فتح تحليل الذهب.',
              'History loads when opening gold analysis.')
        ]),
        title(
            'مزود السجل التاريخي', 'Historical data provider', Icons.language),
        grid('ghs', history),
        title('فترة تحديث السجل اليومي', 'Daily history interval',
            Icons.schedule),
        intervals(
            'ghui',
            {
              15: t('15 دقيقة', '15 min'),
              30: t('30 دقيقة', '30 min'),
              60: t('ساعة', '1 hour')
            },
            15),
        note('يعمل التحديث التلقائي للسجل أثناء فتح تحليل الذهب.',
            'History auto-refresh runs while gold analysis is open.'),
        box([
          ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: EdgeInsets.zero,
              title: DisplayText(
                  t('إدارة المصادر والبدائل', 'Manage sources and fallbacks'),
                  style: const TextStyle(
                      fontSize: 11, fontWeight: FontWeight.w700)),
              children: [
                for (final key in [...GoldMarket.quoteOrder, 'xaus', 'gpbars'])
                  SwitchListTile(
                      key: Key('source-enable-$key'),
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: DisplayText((quote[key] ?? history[key] ?? [key])[0],
                          style: const TextStyle(fontSize: 11)),
                      value: w.s['goldSources']?[key] != 0 &&
                          w.s['goldSources']?[key] != false,
                      onChanged: (v) => edit(() => w.s['goldSources'] = {
                            ...?w.s['goldSources'],
                            key: v ? 1 : 0
                          }))
              ])
        ]),
        box([
          ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: DisplayText(t('إدارة السجل المحفوظ', 'Manage saved history'),
                  style: const TextStyle(
                      fontSize: 11, fontWeight: FontWeight.w700)),
              children: [
                ReferenceButton(
                    onPressed: () async {
                      await widget.clearHistory();
                      if (mounted) setState(() {});
                    },
                    child: DisplayText(
                        t('مسح سجل الذهب المؤقت', 'Clear cached gold history')))
              ])
        ])
      ] else ...[
        title('مصدر أسعار العملات', 'Exchange-rate provider', Icons.language),
        grid('sf', {
          'auto': [
            t('تلقائي', 'Automatic'),
            t('بدائل عند التعذر', 'Fallback sources')
          ],
          'api': ['currency-api', t('أسعار العملات', 'Currency rates')],
          'erapi': ['ExchangeRate-API', t('أسعار العملات', 'Currency rates')]
        }),
        title('فترة تحديث العملات', 'Exchange-rate interval', Icons.schedule),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final min in [1, 5, 15, 30, 60, 180, 360, 720, 1440])
            ReferenceChoice(
                key: Key('source-ui-$min'),
                label: intervalLabel(min),
                selected: n(w.s['ui']) == min,
                onTap: () => edit(() => w.s['ui'] = min))
        ])
      ],
      if (error != null)
        DisplayText(error!, style: TextStyle(fontSize: 11, color: c.expense)),
      const SizedBox(height: 14),
      Row(children: [
        Expanded(
            child: ReferenceButton(
                primary: true,
                onPressed: busy ? null : refresh,
                child: DisplayText(busy
                    ? t('جارٍ التحديث…', 'Refreshing…')
                    : t('⟳ تحديث الآن', '⟳ Refresh now')))),
        if (widget.analysis != null) ...[
          const SizedBox(width: 8),
          Expanded(
              child: ReferenceButton(
                  onPressed: widget.analysis,
                  child: DisplayText(t('تحليل الذهب', 'Gold analysis'))))
        ]
      ])
    ]);
  }
}
