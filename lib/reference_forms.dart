import 'zero_display.dart';
import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'engine.dart';
import 'reference_palette.dart';
import 'reference_ui.dart';
import 'currency_display.dart';
import 'account_appearance.dart';
import 'original_metadata.dart';
import 'reference_text_scale.dart';

class EntryMetrics {
  final double width, height, scale;
  final TextScaler textScaler;
  EntryMetrics(BuildContext c)
      : width = MediaQuery.sizeOf(c).width,
        height = MediaQuery.sizeOf(c).height,
        scale = referenceTextFactor(MediaQuery.sizeOf(c).width),
        textScaler = MediaQuery.textScalerOf(c);
  double get inset => (width * .037).clamp(12, 20).toDouble();
  double get gap => (height * .0055).clamp(3, 6).toDouble();
  double get field => math.max((height * .056).clamp(44, 50).toDouble(),
      textScaler.scale(14) * 1.4 + 14);
  double get amountField => math.max(field, textScaler.scale(26) * 1.4);
  double get top => (height * .012).clamp(8, 12).toDouble();
  double get label => (height * .015).clamp(11.52 * scale, 13 * scale) / scale;
  double get keyHeight => height <= 520
      ? (height * .076).clamp(32, 42).toDouble()
      : (height * .076).clamp(46, 68).toDouble();
  double get keyGap =>
      height <= 520 ? 6 : (height * .013).clamp(6, 10).toDouble();
  double get keyRadius =>
      height <= 520 ? 12 : (height * .026).clamp(14, 20).toDouble();
  double get keyFont => height <= 520
      ? 20 / scale
      : math.min(height * .036, width * .074).clamp(22 * scale, 30 * scale) /
          scale;
}

Widget entryCaption(BuildContext c, String text,
        {FontWeight weight = FontWeight.w700}) =>
    Padding(
        padding: EdgeInsets.fromLTRB(2, EntryMetrics(c).gap, 2, 3),
        child: DisplayText(text,
            style: TextStyle(
                fontSize: EntryMetrics(c).label,
                height: 1.4,
                fontWeight: weight,
                color: ReferencePalette.of(c).muted)));
Widget entryRow(BuildContext c, String label, Widget child,
        {bool bold = true}) =>
    Padding(
        padding: EdgeInsets.symmetric(vertical: EntryMetrics(c).gap / 2),
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          SizedBox(
              width: math.max(76, MediaQuery.textScalerOf(c).scale(64)),
              child: Text(label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: EntryMetrics(c).label,
                      height: 1.4,
                      fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
                      color: ReferencePalette.of(c).muted))),
          const SizedBox(width: 8),
          Expanded(child: child)
        ]));
InputDecoration entryDecoration(BuildContext c,
    {String? hint, Widget? suffix}) {
  final p = ReferencePalette.of(c);
  return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(
          color: p.muted.withValues(alpha: .55),
          fontSize: 13,
          fontWeight: FontWeight.w400),
      filled: true,
      fillColor: p.surface,
      isDense: false,
      suffixIconConstraints:
          BoxConstraints(minWidth: 30, minHeight: EntryMetrics(c).field),
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      constraints: BoxConstraints(minHeight: EntryMetrics(c).field),
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: p.border)),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: p.border)),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: p.primary, width: 2)),
      suffixIcon: suffix);
}

class EntryAmountBox extends StatelessWidget {
  final Widget child;
  final String currency;
  final Color? tint;
  final bool english;
  const EntryAmountBox(
      {super.key,
      required this.child,
      required this.currency,
      this.tint,
      this.english = false});
  @override
  Widget build(BuildContext c) {
    final p = ReferencePalette.of(c);
    return Container(
        constraints: BoxConstraints(minHeight: EntryMetrics(c).field + 4),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        margin: const EdgeInsets.symmetric(vertical: 3),
        decoration: BoxDecoration(
            color: p.panel,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: tint == null ? p.border : tint!.withValues(alpha: .18),
                width: 2)),
        child: LayoutBuilder(builder: (context, box) {
          final side = box.maxWidth < 180 ? 24.0 : 32.0;
          return Stack(alignment: Alignment.center, children: [
            Padding(
                padding: EdgeInsets.symmetric(horizontal: side), child: child),
            PositionedDirectional(
                start: 0,
                top: 0,
                bottom: 0,
                width: side - 4,
                child: IgnorePointer(
                    child: Center(
                        child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: DisplayText(
                                currencySymbol(currency, english: english),
                                style: TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w800,
                                    color: p.muted))))))
          ]);
        }));
  }
}

class EntryGlyph extends StatelessWidget {
  final Data account;
  final double size;
  const EntryGlyph(this.account, {super.key, this.size = 13});
  @override
  Widget build(BuildContext c) {
    final ic = '${account['ic'] ?? ''}';
    if (ic.isEmpty && '${account['icc'] ?? ''}'.isEmpty)
      return DisplayText(
          account['type'] == 'cash'
              ? '💵'
              : account['type'] == 'bank'
                  ? '🏦'
                  : account['type'] == 'pre'
                      ? '📦'
                      : account['type'] == 'gold'
                          ? '🥇'
                          : '🧾',
          style: TextStyle(fontSize: size, fontWeight: FontWeight.w400));
    return ReferenceAccountIcon(account, size: size + 4);
  }
}

class EntryChoice extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget? leading, subtitle;
  final bool account, currency;
  final Key? actionKey;
  const EntryChoice(
      {super.key,
      required this.label,
      required this.selected,
      required this.onTap,
      this.leading,
      this.subtitle,
      this.account = false,
      this.currency = false,
      this.actionKey});
  @override
  Widget build(BuildContext c) {
    final p = ReferencePalette.of(c);
    return Material(
        color: selected
            ? p.primarySoft
            : account
                ? p.surface
                : p.panel,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(account ? 12 : 21),
            side: BorderSide(
                color: selected
                    ? p.primary
                    : account
                        ? p.border
                        : Colors.transparent,
                width: 2)),
        child: InkWell(
            key: actionKey,
            borderRadius: BorderRadius.circular(account ? 12 : 21),
            onTap: onTap,
            child: Container(
                constraints: BoxConstraints(
                    minHeight: account ? 48 : 44, minWidth: account ? 100 : 0),
                padding: EdgeInsets.symmetric(
                    horizontal: 10, vertical: account ? 5 : 3),
                child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        if (leading != null) ...[
                          leading!,
                          const SizedBox(width: 5)
                        ],
                        Flexible(
                            child: Text(label,
                                style: TextStyle(
                                    fontSize: currency ? 16 : 13,
                                    fontWeight: FontWeight.w700,
                                    height: 1.35,
                                    color:
                                        selected ? p.primary : p.textSecondary),
                                overflow: TextOverflow.ellipsis))
                      ]),
                      if (subtitle != null)
                        DefaultTextStyle(
                            style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 11,
                                height: 1.3,
                                color: p.muted),
                            child: subtitle!)
                    ]))));
  }
}

Widget entryStrip(List<Widget> children) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(children: [
      for (final child in children)
        Padding(padding: const EdgeInsetsDirectional.only(end: 6), child: child)
    ]));

class EntrySegments extends StatelessWidget {
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;
  final List<Color>? colors;
  final List<Color>? fills;
  final List<Key>? itemKeys;
  final List<Widget>? leading;
  const EntrySegments(
      {super.key,
      required this.labels,
      required this.selected,
      required this.onChanged,
      this.colors,
      this.fills,
      this.itemKeys,
      this.leading});
  @override
  Widget build(BuildContext c) {
    final p = ReferencePalette.of(c);
    return Container(
        margin: EdgeInsets.only(bottom: EntryMetrics(c).gap),
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
            color: p.panel,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: p.border)),
        child: Row(children: [
          for (var i = 0; i < labels.length; i++) ...[
            if (i > 0) const SizedBox(width: 5),
            Expanded(
                child: Material(
                    color: i == selected
                        ? (fills?[i] ?? p.primarySoft)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(11),
                    child: InkWell(
                        key: itemKeys?[i],
                        onTap: () => onChanged(i),
                        borderRadius: BorderRadius.circular(11),
                        child: Container(
                            constraints: const BoxConstraints(minHeight: 44),
                            alignment: Alignment.center,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 4),
                            child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  if (leading != null) ...[
                                    IconTheme(
                                        data: IconThemeData(
                                            color: i == selected
                                                ? (colors?[i] ?? p.primary)
                                                : p.textSecondary,
                                            size: 16),
                                        child: leading![i]),
                                    const SizedBox(width: 4)
                                  ],
                                  Flexible(
                                      child: DisplayText(labels[i],
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                              height: 1.55,
                                              color: i == selected
                                                  ? (colors?[i] ?? p.primary)
                                                  : p.textSecondary)))
                                ])))))
          ]
        ]));
  }
}

class InlineAccountAppearance extends StatefulWidget {
  final Data account;
  final bool english;
  final ValueChanged<Data> onChange;
  const InlineAccountAppearance(
      {super.key,
      required this.account,
      required this.english,
      required this.onChange});
  @override
  State<InlineAccountAppearance> createState() => _InlineAppearanceState();
}

class _InlineAppearanceState extends State<InlineAccountAppearance> {
  late final custom = TextEditingController(
      text: '${widget.account['ic'] ?? ''}'.startsWith('bank:')
          ? ''
          : '${widget.account['ic'] ?? ''}');
  late final hex =
      TextEditingController(text: '${widget.account['icc'] ?? ''}');
  Data get account => widget.account;
  bool get english => widget.english;
  void onChange(Data data) => widget.onChange(data);
  @override
  void didUpdateWidget(covariant InlineAccountAppearance old) {
    super.didUpdateWidget(old);
    if (old.account['ic'] != account['ic']) {
      final text = '${account['ic'] ?? ''}'.startsWith('bank:')
          ? ''
          : '${account['ic'] ?? ''}';
      if (custom.text != text) custom.text = text;
    }
    if (old.account['icc'] != account['icc'] &&
        hex.text != '${account['icc'] ?? ''}')
      hex.text = '${account['icc'] ?? ''}';
  }

  @override
  void dispose() {
    custom.dispose();
    hex.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) {
    final p = ReferencePalette.of(c),
        banks = rows(OriginalData.values['banks']);
    final icons = List<String>.from(OriginalData.values['emoji'])
        .where((s) => cleanAccountSymbol(s).isNotEmpty)
        .toList();
    void select(String ic) => onChange({'ic': ic, 'icc': account['icc'] ?? ''});
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
          height: 132,
          child: GridView.builder(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 48,
                  mainAxisExtent: 44,
                  crossAxisSpacing: 4,
                  mainAxisSpacing: 4),
              itemCount: icons.length,
              itemBuilder: (c, i) => InkWell(
                  onTap: () => select(icons[i]),
                  child: Center(
                      child: ReferenceAccountIcon({...account, 'ic': icons[i]},
                          size: 32))))),
      ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: DisplayText(english ? 'Bank symbols' : 'رموز البنوك',
              style: const TextStyle(fontSize: 13)),
          children: [
            SizedBox(
                height: 176,
                child: ListView(children: [
                  for (final bank in banks)
                    ListTile(
                        dense: true,
                        leading: ReferenceAccountIcon(
                            {'type': 'bank', 'ic': 'bank:${bank['k']}'},
                            size: 28),
                        title: DisplayText('${bank[english ? 'en' : 'ar']}',
                            style: const TextStyle(fontSize: 13)),
                        onTap: () => select('bank:${bank['k']}'))
                ]))
          ]),
      TextField(
          key: const Key('custom-account-symbol'),
          controller: custom,
          maxLength: 3,
          decoration: entryDecoration(c,
              hint: english ? 'Custom symbol or name' : 'رمز أو اسم مخصص'),
          style: const TextStyle(fontSize: 14),
          onChanged: (v) => select(cleanAccountSymbol(v))),
      Wrap(spacing: 4, children: [
        for (final color in [
          '',
          '#ccfbf1',
          '#dbeafe',
          '#fef3c7',
          '#fce7f3',
          '#e2e8f0',
          '#dcfce7',
          '#ede9fe',
          '#0f766e',
          '#1d4ed8'
        ])
          InkWell(
              onTap: () => onChange({'ic': account['ic'] ?? '', 'icc': color}),
              child: Container(
                  width: 44,
                  height: 44,
                  padding: const EdgeInsets.all(7),
                  child: DecoratedBox(
                      decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: color.isEmpty
                              ? p.panel
                              : Color(int.parse(color.substring(1), radix: 16) |
                                  0xff000000),
                          border: Border.all(color: p.border)))))
      ]),
      TextField(
          key: const Key('custom-account-color'),
          controller: hex,
          decoration: entryDecoration(c,
              hint: english ? 'Custom color #RRGGBB' : 'لون مخصص #RRGGBB'),
          textDirection: TextDirection.ltr,
          style: const TextStyle(fontSize: 14),
          onChanged: (v) {
            if (cleanAccountColor(v).isNotEmpty || v.isEmpty)
              onChange(
                  {'ic': account['ic'] ?? '', 'icc': cleanAccountColor(v)});
          })
    ]);
  }
}

List<Widget> pairEntryFields(List<Data> spec, List<Widget> children,
    {bool english = false}) {
  // A field the form hid for the current choice is an empty SizedBox.
  bool hidden(int i) =>
      i >= 0 &&
      i < children.length &&
      children[i] is SizedBox &&
      (children[i] as SizedBox).child == null &&
      (children[i] as SizedBox).width == 0 &&
      (children[i] as SizedBox).height == 0;
  final debt = spec.any((f) => f['k'] == 'who'),
      dates = debt ? ['due'] : ['date', 'due', 'next'];
  var date = spec.indexWhere((f) => dates.contains(f['k']));
  if (hidden(date)) date = -1;
  final note = spec.indexWhere((f) => f['k'] == 'note' && f['multiline'] != true);
  final advanced = [
    for (var i = 0; i < spec.length; i++)
      if (debt &&
          ['date', 'unlinked', 'factor', 'first'].contains(spec[i]['k']))
        i
  ];
  final shownAdvanced = advanced.where((i) => !hidden(i)).toList();
  return [
    for (var i = 0; i < children.length; i++)
      if (!advanced.contains(i))
        if (i == date && note >= 0)
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: children[date]),
            const SizedBox(width: 8),
            Expanded(child: children[note])
          ])
        else if (!(i == note && date >= 0))
          children[i],
    if (shownAdvanced.isNotEmpty)
      ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: DisplayText(english ? 'More details' : 'تفاصيل إضافية',
              style: TextStyle(fontSize: 12)),
          children: [for (final i in shownAdvanced) children[i]])
  ];
}

bool entryIsAmount(String key) => const {
      'amt',
      'actual',
      'open',
      'total',
      'unlinked',
      'saved',
      'price',
      'amount',
      'reserve'
    }.contains(key);

class EntryFooter extends StatelessWidget {
  final Widget child;
  const EntryFooter({super.key, required this.child});
  @override
  Widget build(BuildContext c) => Container(
      padding: EdgeInsets.fromLTRB(
          EntryMetrics(c).inset, 6, EntryMetrics(c).inset, 6),
      decoration: BoxDecoration(
          color: ReferencePalette.of(c).surface,
          border:
              Border(top: BorderSide(color: ReferencePalette.of(c).border))),
      child: child);
}

/// Original .acts .btn.danger: 44px high, 32.4vw, 10px radius, 13px/600.
class EntryDeleteButton extends StatefulWidget {
  final Future<void> Function() onDelete;
  final bool english, disabled;
  const EntryDeleteButton(
      {super.key,
      required this.onDelete,
      this.english = false,
      this.disabled = false});
  @override
  State<EntryDeleteButton> createState() => _EntryDeleteButtonState();
}

class _EntryDeleteButtonState extends State<EntryDeleteButton> {
  bool busy = false;
  @override
  Widget build(BuildContext context) {
    final p = ReferencePalette.of(context);
    return SizedBox(
        width: (MediaQuery.sizeOf(context).width * .324).clamp(96.0, 160.0),
        height: 44,
        child: TextButton(
            key: const Key('entry-delete'),
            style: TextButton.styleFrom(
                backgroundColor: p.expenseSoft,
                foregroundColor: p.dark ? p.expense : const Color(0xffb91c1c),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                textStyle: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    height: 1.4)),
            onPressed: widget.disabled || busy
                ? null
                : () async {
                    setState(() => busy = true);
                    try {
                      await widget.onDelete();
                    } finally {
                      if (mounted) setState(() => busy = false);
                    }
                  },
            child: DisplayText(widget.english ? 'Delete' : 'حذف')));
  }
}
