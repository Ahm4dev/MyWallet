import 'zero_display.dart';
export 'counting_text.dart' show MoneyCount, isAmountText, countDuration, countDurationFor, countCurve, RouletteCurve;
import 'counting_text.dart';
import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_svg/flutter_svg.dart';
import 'engine.dart';
import 'flow_series.dart';
import 'original_metadata.dart';
import 'reference_palette.dart';
import 'account_icon_data.dart';

String walletIconText(String value) =>
    value.replaceAll(RegExp('[🐷🐖🐽🐗]', unicode: true), '💰');

class ReferenceStyle {
  static const background = Color(0xfff1f5f9),
      text = Color(0xff0f172a),
      muted = Color(0xff566275),
      border = Color(0xffe2e8f0),
      soft = Color(0xfff8fafc),
      primary = Color(0xff0f766e),
      primaryEnd = Color(0xff115e59),
      primarySoft = Color(0xffccfbf1),
      income = Color(0xff047857),
      expense = Color(0xffb91c1c),
      gold = Color(0xffb45309);
  static Color surface(BuildContext c) => ReferencePalette.of(c).surface;
  static Color panel(BuildContext c) => ReferencePalette.of(c).panel;
  static Color line(BuildContext c) => ReferencePalette.of(c).border;
}

class ReferenceIcon extends StatelessWidget {
  final String name;
  final double size;
  final Color? color;
  const ReferenceIcon(this.name, {super.key, this.size = 21, this.color});
  @override
  Widget build(BuildContext c) {
    final data = OriginalData.values['icons'][name] ??
        OriginalData.values['icons']['plus'];
    final tint = color ?? IconTheme.of(c).color ?? ReferencePalette.of(c).text;
    return SvgPicture.string(
        '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="${'#${(tint.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, '0')}'}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="$data"/></svg>',
        width: size,
        height: size);
  }
}

class ReferenceCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool hero;
  final double? radius;
  final List<Color>? gradient;

  /// The main card of the home page: soft light shapes and a gloss over
  /// the gradient. Other green cards stay plainer so the pages differ.
  final bool feature;
  const ReferenceCard(
      {super.key,
      required this.child,
      this.padding = const EdgeInsets.all(12),
      this.hero = false,
      this.radius,
      this.gradient,
      this.feature = false});
  @override
  Widget build(BuildContext c) {
    final r = radius ?? (hero ? 18 : 14);
    final palette = ReferencePalette.of(c);
    final colors = gradient ?? [palette.heroStart, palette.heroEnd];
    final inner = Padding(
        padding: hero && padding == const EdgeInsets.all(12)
            ? const EdgeInsets.all(16)
            : padding,
        // Its own transparent Material: list tiles and ink splashes inside
        // paint on the card instead of under its background. It keeps the
        // inherited text style (Material would otherwise reset it).
        child: Material(
            type: MaterialType.transparency,
            textStyle: DefaultTextStyle.of(c).style,
            child: hero
                ? ReferenceHeroScope(
                    child: DefaultTextStyle.merge(
                        style: const TextStyle(color: Colors.white),
                        child: IconTheme(
                            data: const IconThemeData(
                                color: Colors.white, size: 21),
                            child: child)))
                : child));
    final card = Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
            color: hero ? null : palette.surface,
            gradient: hero
                ? LinearGradient(
                    begin: AlignmentDirectional.topStart,
                    end: AlignmentDirectional.bottomEnd,
                    colors: [
                      colors.first,
                      Color.lerp(colors.first, colors.last, .55)!,
                      Color.lerp(colors.last, const Color(0xff000000),
                          feature ? .18 : .08)!
                    ],
                    stops: const [0, .55, 1])
                : null,
            border: hero ? null : Border.all(color: palette.border),
            borderRadius: BorderRadius.circular(r),
            boxShadow: hero
                ? [
                    BoxShadow(
                        color: colors.last.withValues(alpha: feature ? .32 : .18),
                        blurRadius: 22,
                        spreadRadius: -6,
                        offset: const Offset(0, 12)),
                    const BoxShadow(
                        color: Color(0x0d0f172a),
                        blurRadius: 10,
                        spreadRadius: -6,
                        offset: Offset(0, 8))
                  ]
                : const [
                    BoxShadow(
                        color: Color(0x0f0f172a),
                        blurRadius: 3,
                        offset: Offset(0, 1)),
                    BoxShadow(
                        color: Color(0x0a0f172a),
                        blurRadius: 2,
                        offset: Offset(0, 1))
                  ]),
        child: hero
            ? CustomPaint(
                painter: _HeroBackdropPainter(r,
                    feature: feature,
                    rtl: Directionality.of(c) == TextDirection.rtl),
                child: inner)
            : inner);
    // The gradient and its blurred shadow are painted once, not on every
    // scroll frame.
    return hero ? RepaintBoundary(child: card) : card;
  }
}

/// Light shapes behind the content of a green card.
class _HeroBackdropPainter extends CustomPainter {
  final double radius;
  final bool feature, rtl;
  const _HeroBackdropPainter(this.radius,
      {required this.feature, required this.rtl});
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)));
    final start = rtl ? size.width : 0.0, end = size.width - start;
    // Gloss along the top edge.
    canvas.drawRect(
        Rect.fromLTWH(0, 0, size.width, size.height * .5),
        Paint()
          ..shader = LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.white.withValues(alpha: feature ? .10 : .06),
                    Colors.white.withValues(alpha: 0)
                  ])
              .createShader(Rect.fromLTWH(0, 0, size.width, size.height * .5)));
    final ring = Paint()..color = Colors.white.withValues(alpha: .07);
    canvas.drawCircle(Offset(end, -size.height * .05), size.width * .32, ring);
    if (feature) {
      canvas.drawCircle(Offset(end + (rtl ? 30 : -30), size.height * .1),
          size.width * .18, Paint()..color = Colors.white.withValues(alpha: .05));
      canvas.drawCircle(Offset(start, size.height * 1.05), size.width * .26,
          Paint()..color = Colors.black.withValues(alpha: .07));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HeroBackdropPainter old) =>
      old.radius != radius || old.feature != feature || old.rtl != rtl;
}

class ReferenceButton extends StatelessWidget {
  final Widget child;
  final VoidCallback? onPressed;
  final bool primary;
  final EdgeInsetsGeometry padding;
  final double minHeight;
  const ReferenceButton(
      {super.key,
      required this.child,
      this.onPressed,
      this.primary = false,
      this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      this.minHeight = 32});
  @override
  Widget build(BuildContext c) => Material(
      color:
          primary ? Theme.of(c).colorScheme.primary : ReferenceStyle.surface(c),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
              color: primary ? Colors.transparent : ReferenceStyle.line(c))),
      child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onPressed,
          child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: minHeight),
              child: Padding(
                  padding: padding,
                  child: DefaultTextStyle.merge(
                      style: TextStyle(
                          fontSize: 12,
                          // The theme's own colour on its primary: dark on
                          // the light accents of dark mode.
                          color: primary
                              ? Theme.of(c).colorScheme.onPrimary
                              : Theme.of(c).colorScheme.onSurface,
                          fontWeight: FontWeight.w600),
                      child: Center(
                          widthFactor: 1, heightFactor: 1, child: child))))));
}

/// Tiles side by side, all as tall as the tallest.
class EqualRow extends StatelessWidget {
  final List<Widget> children;
  const EqualRow({super.key, required this.children});
  @override
  Widget build(BuildContext context) => IntrinsicHeight(
      child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch, children: children));
}

class ReferenceSegments extends StatelessWidget {
  final List<Widget> labels;
  final int selected;
  final double fontSize;
  final ValueChanged<int> onChanged;
  const ReferenceSegments(
      {super.key,
      required this.labels,
      required this.selected,
      required this.onChanged,
      this.fontSize = 12});
  @override
  Widget build(BuildContext c) {
    final palette = ReferencePalette.of(c), count = labels.length;
    return Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
            color: palette.panel,
            border: Border.all(color: palette.border),
            borderRadius: BorderRadius.circular(12)),
        child: Stack(children: [
          // One raised tile that slides to the chosen segment.
          if (selected >= 0 && selected < count)
            Positioned.fill(
                child: AnimatedAlign(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    alignment: AlignmentDirectional(
                        count < 2 ? 0 : 2 * selected / (count - 1) - 1, 0),
                    child: FractionallySizedBox(
                        widthFactor: 1 / count,
                        heightFactor: 1,
                        child: DecoratedBox(
                            decoration: BoxDecoration(
                                color: palette.surface,
                                borderRadius: BorderRadius.circular(8),
                                boxShadow: [
                              BoxShadow(
                                  color: Colors.black.withValues(alpha: .07),
                                  blurRadius: 4,
                                  offset: const Offset(0, 1))
                            ]))))),
          // Its own Material, so the touch ripple shows over the tile.
          Material(
              type: MaterialType.transparency,
              textStyle: DefaultTextStyle.of(c).style,
              child: Row(children: [
                for (var i = 0; i < count; i++)
                  Expanded(
                      child: Semantics(
                          button: true,
                          selected: selected == i,
                          child: InkWell(
                              onTap: () {
                                if (i != selected) {
                                  HapticFeedback.selectionClick();
                                }
                                onChanged(i);
                              },
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                  constraints: BoxConstraints(
                                      minHeight: fontSize <= 12 ? 36 : 40),
                                  alignment: Alignment.center,
                                  padding: const EdgeInsets.symmetric(
                                      vertical: 8, horizontal: 2),
                                  child: _segmentLabel(c, i)))))
              ]))
        ]));
  }

  Widget _segmentLabel(BuildContext c, int i) {
    final color = selected == i
        ? ReferencePalette.of(c).primary
        : Theme.of(c).colorScheme.onSurfaceVariant;
    return IconTheme.merge(
        data: IconThemeData(size: fontSize + 3, color: color),
        child: DefaultTextStyle.merge(
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: fontSize,
                fontWeight: selected == i ? FontWeight.w700 : FontWeight.w600,
                color: color),
            child: labels[i]));
  }
}

class ReferenceReportIcon extends StatelessWidget {
  final int index;
  const ReferenceReportIcon(this.index, {super.key});
  @override
  Widget build(BuildContext c) =>
      SvgPicture.asset('assets/reference/report-tab-$index.svg',
          width: 15, height: 15);
}

class ReferenceNavigation extends StatelessWidget {
  final int index;
  final ValueChanged<int> onChanged;
  final VoidCallback onAdd;
  final VoidCallback? onVoice;
  final bool english;
  const ReferenceNavigation(
      {super.key,
      required this.index,
      required this.onChanged,
      required this.onAdd,
      this.onVoice,
      this.english = false});
  @override
  Widget build(BuildContext c) {
    final colors = ReferencePalette.of(c);
    const icons = ['home', 'tx', 'acc', 'bud', 'rep', 'more'];
    final labels = english
        ? ['Home', 'Transactions', 'Accounts', 'Budget', 'Reports', 'More']
        : ['الرئيسية', 'الحركات', 'الحسابات', 'الموازنة', 'التقارير', 'المزيد'];
    final bar = DecoratedBox(
        decoration: BoxDecoration(
            color: colors.surface,
            border: Border(top: BorderSide(color: colors.border))),
        child: SafeArea(
            top: false,
            child: SizedBox(
                height: 67,
                child: Stack(clipBehavior: Clip.none, children: [
                  Positioned.fill(
                      child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Row(children: [
                            for (var i = 0; i < 6; i++) ...[
                              if (i == 3) const SizedBox(width: 64),
                              Expanded(
                                  child: Semantics(
                                      label: labels[i],
                                      button: true,
                                      selected: index == i,
                                      child: Material(
                                          color: index == i
                                              ? colors.primarySoft
                                              : Colors.transparent,
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          child: InkWell(
                                              onTap: () => onChanged(i),
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                              child: Padding(
                                                  padding: const EdgeInsets
                                                      .symmetric(vertical: 6),
                                                  child: Column(
                                                      mainAxisAlignment:
                                                          MainAxisAlignment
                                                              .center,
                                                      children: [
                                                        ReferenceIcon(icons[i],
                                                            size: 23.6,
                                                            color: index == i
                                                                ? colors.primary
                                                                : colors
                                                                    .textSecondary),
                                                        const SizedBox(
                                                            height: 2),
                                                        FittedBox(
                                                            fit: BoxFit
                                                                .scaleDown,
                                                            child: DisplayText(
                                                                labels[i],
                                                                maxLines: 1,
                                                                style: TextStyle(
                                                                    fontSize:
                                                                        11.4,
                                                                    height:
                                                                        1.25,
                                                                    fontWeight: index ==
                                                                            i
                                                                        ? FontWeight
                                                                            .w700
                                                                        : FontWeight
                                                                            .w600,
                                                                    color: index ==
                                                                            i
                                                                        ? colors
                                                                            .primary
                                                                        : colors
                                                                            .textSecondary)))
                                                      ]))))))
                            ]
                          ])))
                ]))));
    // The + button sticks out 23 px above the bar. Children outside a box's
    // bounds normally get no touches, so taps on its upper part fell through
    // to whatever was behind it. This stack hit-tests that overflow too.
    return OverflowHitStack(clipBehavior: Clip.none, children: [
      bar,
                  Positioned(
                      top: -23,
                      left: 0,
                      right: 0,
                      child: Center(
                          // The white ring around the button counts as the
                          // button too (the inner InkWell wins on the circle).
                          child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: onAdd,
                              onLongPress: onVoice,
                              child: Container(
                              width: 58,
                              height: 58,
                              padding: const EdgeInsets.all(5),
                              decoration: BoxDecoration(
                                  color: colors.surface,
                                  shape: BoxShape.circle),
                              child: Material(
                                  color: colors.primary,
                                  shape:
                                      const CircleBorder(side: BorderSide.none),
                                  elevation: 0,
                                  child: InkWell(
                                      customBorder: const CircleBorder(),
                                      onTap: onAdd,
                                      onLongPress: onVoice,
                                      child: Center(
                                          child: ReferenceIcon('plus',
                                              size: 28,
                                              color: colors.onPrimary))))))))
    ]);
  }
}

/// A [Stack] whose positioned children receive touches even where they
/// extend outside the stack's own bounds.
class OverflowHitStack extends Stack {
  const OverflowHitStack(
      {super.key, super.clipBehavior, super.children = const []});
  @override
  RenderStack createRenderObject(BuildContext context) => _OverflowHitRender(
      alignment: alignment,
      textDirection: textDirection ?? Directionality.maybeOf(context),
      fit: fit,
      clipBehavior: clipBehavior);
}

class _OverflowHitRender extends RenderStack {
  _OverflowHitRender(
      {super.alignment, super.textDirection, super.fit, super.clipBehavior});
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (hitTestChildren(result, position: position) ||
        (size.contains(position) && hitTestSelf(position))) {
      result.add(BoxHitTestEntry(this, position));
      return true;
    }
    return false;
  }
}

class ReferenceAccountIcon extends StatelessWidget {
  final Data account;
  final double size;
  const ReferenceAccountIcon(this.account, {super.key, this.size = 36});
  @override
  Widget build(BuildContext c) {
    final icon = '${account['ic'] ?? ''}',
        banks = rows(OriginalData.values['banks']);
    var bank =
        icon.startsWith('bank:') ? icon.substring(5) : '${account['bk'] ?? ''}';
    if (bank.isEmpty && icon.isEmpty && account['type'] == 'bank') {
      final name = '${account['name'] ?? ''}'
          .toLowerCase()
          .replaceAll(RegExp('[إأآٱ]'), 'ا')
          .replaceAll('ى', 'ي');
      for (final b in banks) {
        try {
          if (RegExp('${b['r']}', caseSensitive: false).hasMatch(name)) {
            bank = '${b['k']}';
            break;
          }
        } catch (_) {}
      }
    }
    if (bank.isNotEmpty && banks.any((b) => b['k'] == bank)) {
      final path = bankIconAssets[bank];
      if (path != null)
        return Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(size * .22)),
            clipBehavior: Clip.antiAlias,
            child: path.endsWith('.svg')
                ? SvgPicture.asset(path, fit: BoxFit.contain)
                : Image.asset(path, fit: BoxFit.contain));
      final entry = banks.firstWhere((b) => b['k'] == bank),
          hex = '${entry['c'] ?? '#1d4ed8'}',
          color = Color(0xff000000 | int.parse(hex.substring(1), radix: 16));
      return Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
              color: color, borderRadius: BorderRadius.circular(size * .22)),
          child: FittedBox(
              child: DisplayText('${entry['ab'] ?? entry['en']}',
                  style: TextStyle(
                      fontSize: size * .4,
                      fontWeight: FontWeight.w700,
                      color: Colors.white))));
    }
    var glyph = walletIconText(icon);
    if (glyph.isEmpty)
      glyph = account['type'] == 'bank'
          ? '🏦'
          : account['type'] == 'cash'
              ? '💵'
              : account['type'] == 'pre'
                  ? '📦'
                  : account['type'] == 'gold'
                      ? '🥇'
                      : '🧾';
    Color? custom;
    if (RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch('${account['icc']}'))
      custom = Color(
          0xff000000 | int.parse('${account['icc']}'.substring(1), radix: 16));
    final currency = currencyIconAliases[glyph],
        luminance = custom == null
            ? 0.0
            : (.299 * custom.r + .587 * custom.g + .114 * custom.b),
        textColor = luminance > .62 ? const Color(0xff111827) : Colors.white;
    if (currency != null)
      return SizedBox(
          width: size,
          height: size,
          child: custom == null
              ? SvgPicture.asset('assets/reference/currency-$currency-full.svg')
              : Container(
                  decoration: BoxDecoration(
                      color: custom,
                      borderRadius: BorderRadius.circular(size * .27)),
                  child: SvgPicture.asset(
                      'assets/reference/currency-$currency-glyph.svg',
                      colorFilter:
                          ColorFilter.mode(textColor, BlendMode.srcIn))));
    final length = glyph.characters.length,
        isEmoji = glyph.runes.any((r) => r > 0x2000),
        scale = isEmoji
            ? .6
            : length <= 1
                ? .55
                : length == 2
                    ? .44
                    : .34;
    return Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
            color: custom ??
                (account['type'] == 'cash'
                    ? const Color(0xffe2e8f0)
                    : ReferenceStyle.panel(c)),
            borderRadius: BorderRadius.circular(size * .27)),
        child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(glyph,
                textDirection: TextDirection.ltr,
                style: TextStyle(
                    fontSize:
                        isEmoji && size > 24 && size <= 40 ? 16 : size * scale,
                    fontWeight: FontWeight.w800,
                    color: custom == null ? null : textColor))));
  }
}

/// Keep the Saudi symbol to the physical left in both Arabic and English.
/// Cairo bundles the same outline at U+20C1 so Android system font support is irrelevant.
String normalizeRiyalText(String value) {
  final amount = RegExp(
      r'([+−-]?(?:\([0-9٠-٩۰-۹][0-9٠-٩۰-۹,.٬٫\u00a0\u202f]*\)|[0-9٠-٩۰-۹][0-9٠-٩۰-۹,.٬٫\u00a0\u202f]*)|[•●]{2,}|—)\s*⃁');
  final normalized =
      value.replaceAllMapped(amount, (m) => '\u2066⃁ ${m[1]}\u2069');
  return normalized.replaceAllMapped(
      RegExp(r'([+−-])\u2066⃁ ([^\u2069]+)\u2069'),
      (m) => '\u2066⃁ ${m[1]}${m[2]}\u2069');
}

final _plainNumber = RegExp(r'^[+−-]?[0-9٠-٩۰-۹,.٬٫()%٪]+$');

class ReferenceMoneyText extends StatelessWidget {
  final String value;
  final TextStyle? style;
  final TextAlign? textAlign;

  /// An amount that changes counts to its new value (see DisplayText).
  /// Off for text that is already being counted.
  final bool count;

  /// Always on one line, also when the text is more than an amount.
  final bool oneLine;
  const ReferenceMoneyText(this.value,
      {super.key,
      this.style,
      this.textAlign,
      this.count = true,
      this.oneLine = false});
  @override
  Widget build(BuildContext c) {
    final plain = _plainNumber.hasMatch(value);
    final single = oneLine || plain || isAmountText(value);
    final text = DisplayText(
        plain ? '\u2066$value\u2069' : normalizeRiyalText(value),
        // Tightened letters are measured a little too narrow, which broke
        // the currency symbol and the amount over two lines.
        style: (style?.letterSpacing ?? 0) < 0
            ? style!.copyWith(letterSpacing: 0)
            : style,
        textAlign: textAlign,
        softWrap: single ? false : null,
        count: count);
    // One amount is never broken over two lines: with large text or in a
    // narrow tile it is drawn a little smaller instead.
    if (!single) return text;
    return FittedBox(
        fit: BoxFit.scaleDown,
        alignment: switch (textAlign) {
          TextAlign.center => Alignment.center,
          TextAlign.left => Alignment.centerLeft,
          TextAlign.right => Alignment.centerRight,
          TextAlign.end => AlignmentDirectional.centerEnd,
          _ => AlignmentDirectional.centerStart
        },
        child: text);
  }
}

class ReferenceFlowChart extends StatefulWidget {
  final List<Data> daily;
  final bool cumulative;
  final bool hidden, hindi;
  final double budget;
  final VoidCallback? onAdd;
  final List<Data> forecast;
  final ValueChanged<String>? onDay;
  final String Function(double) format;
  final bool english;
  const ReferenceFlowChart(
      {super.key,
      required this.daily,
      required this.cumulative,
      required this.format,
      this.forecast = const [],
      this.hidden = false,
      this.hindi = false,
      this.budget = 0,
      this.onAdd,
      this.onDay,
      this.english = false});
  @override
  State<ReferenceFlowChart> createState() => _ReferenceFlowChartState();
}

class _ReferenceFlowChartState extends State<ReferenceFlowChart> {
  int? selected;

  @override
  void didUpdateWidget(ReferenceFlowChart old) {
    super.didUpdateWidget(old);
    // Another period: the selected day belongs to the old one.
    if (old.daily.length != widget.daily.length ||
        old.daily.firstOrNull?['date'] != widget.daily.firstOrNull?['date']) {
      selected = null;
    }
  }

  void pick(Offset at) {
    if (widget.daily.isEmpty) return;
    final width = (context.findRenderObject() as RenderBox).size.width;
    setState(() => selected =
        ((at.dx / width * 340 - 38) / 294 * widget.daily.length)
            .floor()
            .clamp(0, widget.daily.length - 1));
  }

  /// "05/12/2026", "12/2026" or "2026", as the point covers.
  static String dayText(String key) => key.split('-').reversed.join('/');

  @override
  Widget build(BuildContext c) {
    final palette = ReferencePalette.of(c);
    String tr(String ar, String en) => widget.english ? en : ar;
    if (widget.hidden ||
        !widget.daily.any((d) => n(d['i']) > 0 || n(d['o']) > 0))
      return Padding(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Column(children: [
            if (widget.hidden) const Icon(Icons.visibility_off_outlined),
            DisplayText(
                widget.hidden
                    ? tr('الرسم المالي مخفي لحماية الأرصدة',
                        'Financial chart hidden while amounts are hidden')
                    : tr('لا بيانات للرسم بعد', 'No chart data yet'),
                style:
                    const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
            if (!widget.hidden) ...[
              DisplayText(
                  tr('أضف إيرادًا أو مصروفًا ليظهر الرسم هنا.',
                      'Add income or an expense to see the chart here.'),
                  style: TextStyle(fontSize: 12, color: palette.muted)),
              if (widget.onAdd != null)
                ReferenceButton(
                    onPressed: widget.onAdd,
                    child: DisplayText(tr('إضافة حركة', 'Add transaction')))
            ]
          ]));
    final series = FlowSeries(widget.daily,
        cumulative: widget.cumulative,
        today: today,
        forecast: widget.forecast,
        budget: widget.budget);
    final i = selected != null && selected! < widget.daily.length
            ? selected
            : null,
        d = i == null ? null : widget.daily[i];
    Widget legend(Color color, String text, {bool dashed = false}) =>
        Row(mainAxisSize: MainAxisSize.min, children: [
          if (dashed)
            for (var k = 0; k < 2; k++)
              Container(
                  width: 5,
                  height: 2,
                  margin: const EdgeInsetsDirectional.only(end: 2),
                  color: color)
          else
            Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                    color: color, borderRadius: BorderRadius.circular(2))),
          const SizedBox(width: 5),
          DisplayText(text,
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w400,
                  color: palette.muted))
        ]);
    Widget amount(Color color, String label, double value) =>
        Row(mainAxisSize: MainAxisSize.min, children: [
          DisplayText('$label ', style: TextStyle(fontSize: 12, color: color)),
          ReferenceMoneyText(widget.format(value * 100),
              count: false,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700))
        ]);
    return Column(children: [
      GestureDetector(
          onHorizontalDragUpdate: (details) => pick(details.localPosition),
          onTapDown: (details) => pick(details.localPosition),
          child: AspectRatio(
              aspectRatio: 340 / _FlowPainter.height,
              child: CustomPaint(
                  painter: _FlowPainter(
                      widget.daily,
                      series,
                      widget.cumulative,
                      i,
                      palette,
                      widget.hindi,
                      widget.english,
                      widget.budget)))),
      const SizedBox(height: 6),
      Wrap(spacing: 14, runSpacing: 2, alignment: WrapAlignment.center,
          children: [
        legend(palette.income, tr('إيرادات', 'Income')),
        legend(palette.expense, tr('مصروفات', 'Expenses')),
        if (series.hasForecast)
          legend(palette.expense.withValues(alpha: .75),
              tr('مصروفات متوقعة', 'Expected expenses'),
              dashed: true),
        if (widget.cumulative && widget.budget > 0)
          legend(palette.gold, tr('الموازنة', 'Budget'), dashed: true)
      ]),
      Container(
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 40),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 10),
          margin: const EdgeInsets.only(top: 8),
          decoration: BoxDecoration(
              color: ReferenceStyle.panel(c),
              borderRadius: BorderRadius.circular(10)),
          child: d == null || i == null
              ? DisplayText(
                  widget.cumulative
                      ? tr('اضغط على الرسم لعرض التفاصيل',
                          'Tap the chart for details')
                      : tr('اضغط على عمود لعرض التفاصيل',
                          'Tap a bar for details'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: palette.muted))
              : Column(children: [
                  DisplayText(
                      '${widget.cumulative ? tr('حتى ', 'Up to ') : ''}'
                      '\u2066${dayText('${d['date']}')}\u2069',
                      style: const TextStyle(fontSize: 11)),
                  Wrap(spacing: 14, alignment: WrapAlignment.center, children: [
                    amount(palette.income, tr('إيرادات', 'Income'),
                        series.income[i]),
                    amount(
                        palette.expense,
                        series.expectedAt(i)
                            ? tr('مصروفات متوقعة', 'Expected expenses')
                            : tr('مصروفات', 'Expenses'),
                        series.outAt(i))
                  ]),
                  if (widget.onDay != null)
                    TextButton(
                        onPressed: () => widget.onDay!('${d['date']}'),
                        child: DisplayText(
                            tr('عرض الحركات', 'View transactions')))
                ]))
    ]);
  }
}

class _FlowPainter extends CustomPainter {
  final List<Data> daily;
  final FlowSeries series;
  final bool cumulative, hindi, english;
  final double budget;
  final ReferencePalette colors;
  final int? selected;

  /// Drawn on a canvas 340 wide and [height] high; the plot is between 10
  /// and [base], with the day numbers under it.
  static const height = 178.0, base = height - 24, plot = base - 10;
  _FlowPainter(this.daily, this.series, this.cumulative, this.selected,
      this.colors, this.hindi, this.english, this.budget);
  @override
  void paint(Canvas canvas, Size size) {
    if (daily.isEmpty) return;
    canvas.save();
    canvas.scale(size.width / 340, size.height / height);
    final top = series.top, dx = 294 / daily.length;
    double yOf(double v) => base - v / top * plot;
    double xOf(int i) => 38 + (i + .5) * dx;
    String local(String value) => hindi
        ? value.replaceAllMapped(
            RegExp(r'\d'), (m) => '٠١٢٣٤٥٦٧٨٩'[int.parse(m[0]!)])
        : value;
    String short(double value) {
      final factor = value.abs() >= 1e6
              ? 1e6
              : value.abs() >= 1000
                  ? 1000.0
                  : 1.0,
          // Grid values have at most two decimals (steps of 2.5 and so on).
          text = (value / factor)
              .toStringAsFixed(2)
              .replaceAll(RegExp(r'\.?0+$'), '');
      return local(text.isEmpty ? '0' : text) +
          (factor == 1e6
              ? (english ? 'M' : 'م')
              : factor == 1000
                  ? (english ? 'K' : 'ك')
                  : '');
    }

    void label(String t, double x, double y, {bool end = false}) {
      final p = TextPainter(
          text: TextSpan(
              text: zeroAsDash(local(t)),
              style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 9.5,
                  color: colors.dark ? const Color(0xffa8b5c9) : colors.muted)),
          textDirection: TextDirection.ltr)
        ..layout();
      p.paint(canvas,
          Offset(end ? x - p.width : x - p.width / 2, y - p.height / 2));
    }

    for (var k = 0; k <= series.grids; k++) {
      final y = base - k * plot / series.grids;
      final paint = Paint()
        ..color = colors.border
        ..strokeWidth = .6;
      for (var x = 38.0; x < 332; x += 5) {
        canvas.drawLine(Offset(x, y), Offset(x + 2, y), paint);
      }
      label(k == 0 ? '0' : short(series.step * k), 33, y, end: true);
    }
    if (selected != null) {
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(38 + selected! * dx, 10, dx, plot),
              const Radius.circular(4)),
          Paint()..color = colors.primary.withValues(alpha: .08));
    }
    RRect bar(int i, int side, double v) {
      // A small amount beside large ones still shows as a thin bar.
      final h = math.max(1.2, v / top * plot);
      return RRect.fromRectAndRadius(
          Rect.fromLTWH(
              38 + i * dx + dx * (side == 0 ? .08 : .52), base - h, dx * .38, h),
          const Radius.circular(1));
    }

    for (var side = 1; side >= 0; side--) {
      final color = side == 0 ? colors.income : colors.expense,
          values = side == 0 ? series.income : series.out,
          last = side == 0 ? series.lastIncome : series.lastOut;
      if (!cumulative) {
        for (var i = 0; i <= last; i++) {
          if (values[i] > 0) {
            canvas.drawRRect(bar(i, side, values[i]), Paint()..color = color);
          }
        }
        continue;
      }
      if (last < 0) continue;
      final path = Path()..moveTo(xOf(0), yOf(values[0]));
      for (var i = 1; i <= last; i++) {
        path.lineTo(xOf(i), yOf(values[i]));
      }
      final area = Path.from(path)
        ..lineTo(xOf(last), base)
        ..lineTo(xOf(0), base)
        ..close();
      canvas.drawPath(
          area,
          Paint()
                ..shader = LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      color.withValues(alpha: .34),
                      color.withValues(alpha: .02)
                    ]).createShader(const Rect.fromLTWH(38, 10, 294, plot)));
      canvas.drawPath(
          path,
          Paint()
            ..color = color
            ..strokeWidth = 2.2
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..style = PaintingStyle.stroke);
      // Where the line stands now. On the first day it is all there is.
      canvas.drawCircle(
          Offset(xOf(last), yOf(values[last])), 2.6, Paint()..color = color);
    }
    if (cumulative && budget > 0) {
      final y = yOf(budget / 100);
      for (var x = 38.0; x < 332; x += 5) {
        canvas.drawLine(
            Offset(x, y),
            Offset(math.min(x + 2, 332), y),
            Paint()
              ..color = colors.gold
              ..strokeWidth = 1.5);
      }
    }
    if (series.hasForecast) {
      final paint = Paint()
        ..color = colors.expense.withValues(alpha: .75)
        ..strokeWidth = cumulative ? 1.5 : .9
        ..style = PaintingStyle.stroke;
      for (var i = series.futureStart; i < daily.length; i++) {
        final v = series.projected[i];
        if (!cumulative) {
          if (v > 0) {
            canvas.drawRRect(
                bar(i, 1, v),
                Paint()..color = colors.expense.withValues(alpha: .16));
            canvas.drawRRect(bar(i, 1, v), paint);
          }
        } else if (i > 0) {
          final start = Offset(xOf(i - 1), yOf(series.projected[i - 1])),
              delta = Offset(xOf(i), yOf(v)) - start,
              len = delta.distance;
          for (var k = 0.0; len > 0 && k < len; k += 7) {
            canvas.drawLine(start + delta * (k / len),
                start + delta * (math.min(k + 4, len) / len), paint);
          }
        }
      }
    }
    for (var i = 0; i < daily.length; i++) {
      if (i % math.max(1, (daily.length / 7).ceil()) == 0) {
        label('${daily[i]['label'] ?? i + 1}', xOf(i), base + 15);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FlowPainter old) =>
      old.daily != daily ||
      old.series != series ||
      old.cumulative != cumulative ||
      old.selected != selected ||
      old.budget != budget ||
      old.hindi != hindi ||
      old.english != english ||
      old.colors.name != colors.name ||
      old.colors.dark != colors.dark;
}

class ReferenceChoice extends StatelessWidget {
  final String label;
  final bool selected;
  final FontWeight? weight;
  final VoidCallback onTap;
  final Widget? leading;
  final Color? foregroundColor, backgroundColor;
  final double fontSize, minHeight, horizontalPadding;
  const ReferenceChoice(
      {super.key,
      required this.label,
      required this.onTap,
      this.selected = false,
      this.weight,
      this.leading,
      this.foregroundColor,
      this.backgroundColor,
      this.fontSize = 13,
      this.minHeight = 30,
      this.horizontalPadding = 10});
  @override
  Widget build(BuildContext context) {
    final c = ReferencePalette.of(context);
    return Material(
        color: backgroundColor ?? (selected ? c.primary : c.panel),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(99),
            side: BorderSide(color: selected ? c.primary : c.border)),
        child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(99),
            child: Container(
                constraints: BoxConstraints(minHeight: minHeight),
                padding: EdgeInsets.symmetric(
                    vertical: 4, horizontal: horizontalPadding),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (leading != null) ...[leading!, const SizedBox(width: 5)],
                  Flexible(
                      child: Text(label,
                          style: TextStyle(
                              fontSize: fontSize,
                              height: 1.55,
                              fontWeight: weight ??
                                  (selected
                                      ? FontWeight.w700
                                      : FontWeight.w600),
                              color: foregroundColor ??
                                  (selected ? c.onPrimary : c.textSecondary))))
                ]))));
  }
}

class ReferenceInlineMoney extends StatelessWidget {
  final String value;
  final TextStyle style;
  const ReferenceInlineMoney(this.value, {super.key, required this.style});
  @override
  Widget build(BuildContext context) {
    final plain = value.replaceAll(RegExp('[\u2066-\u2069\u200e\u200f]'), ''),
        sar = plain.contains('⃁');
    return Directionality(
        textDirection: TextDirection.ltr,
        child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              if (sar) ...[
                DisplayText('⃁', style: style),
                SizedBox(width: (style.fontSize ?? 14) * .2)
              ],
              DisplayText(sar ? plain.replaceAll('⃁', '').trim() : plain,
                  softWrap: false, maxLines: 1, style: style)
            ]));
  }
}

const referenceCategoryColors = [
  Color(0xff0f766e),
  Color(0xff7c3aed),
  Color(0xffdc2626),
  Color(0xff2563eb),
  Color(0xffd97706),
  Color(0xff059669),
  Color(0xffdb2777),
  Color(0xff0891b2)
];

class ReferenceDonut extends StatelessWidget {
  final Map<String, dynamic> values;
  final String total;
  final bool english;
  final ValueChanged<String> onCategory;
  const ReferenceDonut(
      {super.key,
      required this.values,
      required this.total,
      required this.english,
      required this.onCategory});
  @override
  Widget build(BuildContext context) {
    final entries = values.entries.toList()
          ..sort((a, b) => n(b.value).compareTo(n(a.value))),
        sum = entries.fold(0.0, (v, e) => v + n(e.value));
    return Center(
        child: SizedBox(
            width: 180,
            height: 180,
            child: GestureDetector(
                onTapUp: (d) {
                  final offset = d.localPosition - const Offset(90, 90),
                      angle = (math.atan2(offset.dy, offset.dx) + math.pi / 2) %
                          (2 * math.pi);
                  var at = 0.0;
                  for (final e in entries) {
                    at += n(e.value) / sum * 2 * math.pi;
                    if (angle <= at) {
                      onCategory(e.key);
                      break;
                    }
                  }
                },
                child: Stack(alignment: Alignment.center, children: [
                  CustomPaint(
                      size: const Size.square(180),
                      painter: _ReferenceDonutPainter(
                          entries.map((e) => n(e.value)).toList(),
                          ReferencePalette.of(context).border)),
                  Padding(
                      padding: const EdgeInsets.all(35),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        DisplayText(english ? 'Total' : 'الإجمالي',
                            style: TextStyle(
                                fontSize: 11,
                                color: ReferencePalette.of(context).muted)),
                        DisplayText(total,
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w700))
                      ]))
                ]))));
  }
}

class _ReferenceDonutPainter extends CustomPainter {
  final List<double> values;
  final Color border;
  _ReferenceDonutPainter(this.values, this.border);
  @override
  void paint(Canvas c, Size s) {
    final radius = s.width * .42,
        total = values.fold(0.0, (a, b) => a + b),
        rect = Rect.fromCircle(center: s.center(Offset.zero), radius: radius),
        p = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = s.width * .13
          ..color = border;
    c.drawCircle(s.center(Offset.zero), radius, p);
    var angle = -math.pi / 2;
    for (var i = 0; i < values.length; i++) {
      final sweep = total > 0 ? values[i] / total * 2 * math.pi : 0.0;
      p.color = referenceCategoryColors[i % 8];
      if (sweep > 0)
        c.drawArc(rect, angle, math.max(0.0, sweep - .6 / 42), false, p);
      angle += sweep;
    }
  }

  @override
  bool shouldRepaint(_ReferenceDonutPainter old) =>
      old.values != values || old.border != border;
}

/// A continuous CSS-style meter. Unlike Material indicators this has no gaps,
/// stop marker or imposed inset, and fills from the inherited inline start.
class ReferenceProgress extends StatelessWidget {
  final double value;
  final double minHeight, radius, fillRadius;
  final Color? color, backgroundColor;
  const ReferenceProgress(
      {super.key,
      required this.value,
      this.minHeight = 8,
      this.radius = 99,
      this.fillRadius = 0,
      this.color,
      this.backgroundColor});
  @override
  Widget build(BuildContext context) {
    final fraction = value.isFinite ? value.clamp(0.0, 1.0) : 0.0;
    final palette = ReferencePalette.of(context);
    return Semantics(
        value: '${(fraction * 100).round()}%',
        child: SizedBox(
            height: minHeight,
            child: ClipRRect(
                borderRadius: BorderRadius.circular(radius),
                child: Stack(
                    alignment: AlignmentDirectional.centerStart,
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(color: backgroundColor ?? palette.color('s3')),
                      // Drawn at its value straight away (no refill when a
                      // page opens); slides only when the value changes.
                      TweenAnimationBuilder<double>(
                          tween: Tween(begin: fraction, end: fraction),
                          duration: const Duration(milliseconds: 700),
                          curve: Curves.easeOutCubic,
                          builder: (context, shown, _) => Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: FractionallySizedBox(
                                  widthFactor: shown,
                                  heightFactor: 1,
                                  child: DecoratedBox(
                                      decoration: BoxDecoration(
                                          color: color ?? palette.primary,
                                          borderRadius: BorderRadius.circular(
                                              fillRadius))))))
                    ]))));
  }
}

/// CSS 1px dashed border used above each budget forecast row.
class ReferenceDashedTop extends Decoration {
  final Color color;
  const ReferenceDashedTop({required this.color});
  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) =>
      _DashedTopPainter(color);
}

class _DashedTopPainter extends BoxPainter {
  final Color color;
  _DashedTopPainter(this.color);
  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final width = configuration.size?.width ?? 0;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (double x = 0; x < width; x += 6) {
      canvas.drawLine(offset + Offset(x, .5),
          offset + Offset((x + 3).clamp(0, width), .5), paint);
    }
  }
}

double referenceHeroAmountSize(BuildContext context) {
  final m = MediaQuery.of(context);
  return (m.size.width * .072 / m.textScaler.scale(1)).clamp(24.0, 32.0);
}

/// An amount that counts from its previous value to the new one when it
/// changes (after adding or editing a transaction). The first value is
/// shown at once.
class CountUpMoney extends StatefulWidget {
  final double? value;
  final String Function(double value) format;

  /// Shown instead of the number (hidden balances, unknown values).
  final String? fallback;
  final TextStyle? style;
  const CountUpMoney(
      {super.key,
      required this.value,
      required this.format,
      this.fallback,
      this.style});
  @override
  State<CountUpMoney> createState() => _CountUpMoneyState();
}

class _CountUpMoneyState extends State<CountUpMoney> {
  // The count itself is the app-wide one (see CountingText): fixed decimals
  // while counting, so the width of the number does not jump.
  @override
  Widget build(BuildContext context) {
    final target = widget.value;
    final style = widget.style;
    // A fixed-height box: the changing number re-lays out and repaints only
    // itself, not the whole green card, on each frame.
    final height = MediaQuery.textScalerOf(context)
            .scale(style?.fontSize ?? 14) *
        (style?.height ?? 1.2);
    return ConstrainedBox(
        constraints: BoxConstraints(minHeight: height + 1),
        child: RepaintBoundary(
            child: Align(
                alignment: AlignmentDirectional.centerStart,
                heightFactor: 1,
                child: ReferenceMoneyText(
                    widget.fallback != null || target == null || !target.isFinite
                        ? widget.fallback ?? '—'
                        : widget.format(target),
                    style: style))));
  }
}

/// One of the small tiles inside a green card. Income and expense tiles get
/// an arrow and a tinted amount so they read at a glance.
class HeroStatTile extends StatelessWidget {
  final String label, value;

  /// 'in', 'out' or null.
  final String? kind;
  const HeroStatTile(this.label, this.value, {super.key, this.kind});

  static const incomeTint = Color(0xffbbf7d0), expenseTint = Color(0xfffecaca);

  /// Income/expense tiles by their label, for cards that pass plain pairs.
  static String? kindOf(String label) {
    const income = {'إيرادات', 'الإيرادات', 'إيراد', 'Income', 'المقبوضات', 'Receipts'};
    const expense = {'مصروفات', 'المصروفات', 'مصروف', 'Expenses', 'المدفوعات', 'Payments'};
    return income.contains(label)
        ? 'in'
        : expense.contains(label)
            ? 'out'
            : null;
  }

  @override
  Widget build(BuildContext c) {
    final tint = kind == 'in'
        ? incomeTint
        : kind == 'out'
            ? expenseTint
            : null;
    return Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .13),
            border: Border.all(color: Colors.white.withValues(alpha: .10)),
            borderRadius: BorderRadius.circular(12)),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            if (tint != null) ...[
              Container(
                  width: 15,
                  height: 15,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                      color: tint.withValues(alpha: .25),
                      shape: BoxShape.circle),
                  child: Icon(
                      kind == 'in'
                          ? Icons.south_rounded
                          : Icons.north_rounded,
                      size: 10,
                      color: tint)),
              const SizedBox(width: 4)
            ],
            Flexible(
                child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: DisplayText(label,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        style: TextStyle(
                            fontSize: 11,
                            height: 1.55,
                            color: Colors.white.withValues(alpha: .85)))))
          ]),
          ReferenceMoneyText(value,
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 12.5,
                  height: 1.35,
                  fontWeight: FontWeight.w700,
                  color: tint ?? Colors.white))
        ]));
  }
}


/// Shown while the encrypted wallet opens: grey shapes of the home page
/// with a light sweep across them, instead of a lone spinner.
class WalletLoadingSkeleton extends StatefulWidget {
  const WalletLoadingSkeleton({super.key});
  @override
  State<WalletLoadingSkeleton> createState() => _WalletLoadingSkeletonState();
}

class _WalletLoadingSkeletonState extends State<WalletLoadingSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1300))
    ..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = ReferencePalette.of(context);
    final base = palette.dark ? palette.surface : palette.color('s3');
    Widget block(double h, {double r = 14, Color? color}) => Container(
        height: h,
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
            color: color ?? base, borderRadius: BorderRadius.circular(r)));
    return Scaffold(
        body: SafeArea(
            child: Semantics(
                label: 'Loading',
                child: AnimatedBuilder(
                    animation: _c,
                    builder: (context, child) => ShaderMask(
                        blendMode: BlendMode.srcATop,
                        shaderCallback: (rect) => LinearGradient(
                                begin: Alignment(-1.6 + 3.2 * _c.value, -.3),
                                end: Alignment(-.6 + 3.2 * _c.value, .3),
                                colors: [
                                  Colors.white.withValues(alpha: 0),
                                  Colors.white.withValues(alpha: palette.dark ? .08 : .45),
                                  Colors.white.withValues(alpha: 0)
                                ])
                            .createShader(rect),
                        child: child),
                    // Clipped to the screen: short screens just show less.
                    child: ClipRect(
                        child: OverflowBox(
                            alignment: Alignment.topCenter,
                            maxHeight: double.infinity,
                            child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 18, 12, 0),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: SizedBox(
                                      width: 120, child: block(26, r: 8))),
                              block(190,
                                  r: 18,
                                  color: palette.heroStart
                                      .withValues(alpha: .55)),
                              block(150),
                              block(110),
                              block(90),
                            ]))))))));
  }
}
