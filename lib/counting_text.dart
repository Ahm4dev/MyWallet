import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'currency_display.dart';
import 'original_metadata.dart';

/// Counting amounts, used by every amount shown in the app (see
/// DisplayText): when an amount on screen changes, it counts from the old
/// value to the new one, showing the real value at each frame.

/// How long a count takes: longer for a bigger change, so counting 1,000
/// takes longer than counting 10. [delta] is the change in whole units
/// (e.g. 400.75 for 400.75 \$): about 1 s for a change of 1, 1.3 s for
/// 10, 2.1 s for 1,000 and 3 s at most (100,000 and more).
Duration countDurationFor(double delta) {
  final d = delta.abs();
  final ms = 850 + 420 * (math.log(1 + d) / math.ln10);
  return Duration(milliseconds: ms.clamp(850, 3000).round());
}

/// Kept for code that needs one fixed length (a change of about 100).
final countDuration = countDurationFor(100);

/// Like a roulette wheel: fast at first, then slowing down more and more,
/// so the last digits tick over one by one, each a little slower than the
/// one before, and the final digit lands near the end (about 90 % of the
/// way through) instead of long before it. [steps] is how many of the
/// smallest units (cents, or whole units for whole amounts) the count goes
/// through; a long count needs a stronger slow-down for its last ticks to
/// stay slow.
class RouletteCurve extends Curve {
  final double power;
  const RouletteCurve([this.power = 5]);
  factory RouletteCurve.forSteps(double steps) =>
      RouletteCurve((math.log(steps.abs().clamp(2, 1e12)) / math.log(1 / .1))
          .clamp(1.6, 8.0));
  @override
  double transformInternal(double t) => 1 - math.pow(1 - t, power).toDouble();
}

const countCurve = RouletteCurve();

final _digit = RegExp('[0-9٠-٩]');
final _numberToken = RegExp(r'[0-9٠-٩][0-9٠-٩,.٬٫]*');
final _marks = RegExp('[\\u2066-\\u2069\\u200e\\u200f\\s()+\\-−%٪≈]');
Set<String>? _symbols;

/// Currency symbols and codes that may sit next to an amount.
Set<String> _currencySymbols() {
  if (_symbols != null) return _symbols!;
  final set = <String>{'⃁', '\$'};
  final codes = Map<String, dynamic>.from(OriginalData.values['currencies'] ?? {});
  for (final code in codes.keys) {
    set
      ..add(code)
      ..add(currencySymbol(code))
      ..add(currencySymbol(code, english: true));
  }
  return _symbols = set;
}

/// Whether [text] is an amount on its own: one number, with nothing around
/// it but a sign, brackets, a percent sign or a currency symbol. Labels,
/// dates and sentences are never counted.
bool isAmountText(String text) {
  if (!_digit.hasMatch(text)) {
    return text.replaceAll(_marks, '').isEmpty && text.contains('-');
  }
  final matches = _numberToken.allMatches(text);
  if (matches.length != 1) return false;
  final m = matches.first;
  final rest = (text.substring(0, m.start) + text.substring(m.end))
      .replaceAll(_marks, '');
  return rest.isEmpty || _currencySymbols().contains(rest);
}

/// A count between two displayed amounts: the real value at each moment,
/// written the way the amounts are written (digits, separators, decimals,
/// sign style and currency symbol). Only for texts that differ in their one
/// number; anything else (hidden amounts, another currency) is not counted.
class MoneyCount {
  final double from, to;
  final int decimals;
  final bool hindi, grouped;
  final String Function(double value) _affixes;
  final String source, target;
  MoneyCount._(this.from, this.to, this.decimals, this.hindi, this.grouped,
      this._affixes, this.source, this.target);

  static bool _isDash(String text) =>
      text.replaceAll(RegExp('[\\u2066-\\u2069\\s]'), '') == '-';

  static ({double value, String prefix, String suffix, int decimals,
      bool hindi, bool grouped})? _read(String text) {
    // A lone dash is how a zero amount is shown.
    if (_isDash(text)) {
      return (value: 0, prefix: '', suffix: '', decimals: 0, hindi: false,
          grouped: false);
    }
    final matches = _numberToken.allMatches(text).toList();
    if (matches.length != 1) return null;
    final m = matches.single;
    var token = m[0]!;
    final hindi = RegExp('[٠-٩]').hasMatch(token);
    final dot = hindi ? '٫' : '.', comma = hindi ? '٬' : ',';
    final grouped = token.contains(comma);
    token = token.replaceAll(comma, '');
    final western = String.fromCharCodes(token.runes.map((r) =>
        r >= 0x660 && r <= 0x669 ? r - 0x660 + 0x30 : r == 0x66b ? 0x2e : r));
    final value = double.tryParse(western.replaceAll(',', ''));
    if (value == null) return null;
    final point = token.indexOf(dot);
    var prefix = text.substring(0, m.start), suffix = text.substring(m.end);
    var negative = false;
    if (prefix.endsWith('(') && suffix.startsWith(')')) {
      negative = true;
      prefix = prefix.substring(0, prefix.length - 1);
      suffix = suffix.substring(1);
    } else if (prefix.endsWith('-') || prefix.endsWith('−')) {
      negative = true;
      prefix = prefix.substring(0, prefix.length - 1);
    }
    return (value: negative ? -value : value, prefix: prefix, suffix: suffix,
        decimals: point < 0 ? 0 : token.length - point - 1, hindi: hindi,
        grouped: grouped);
  }

  static MoneyCount? between(String from, String to) {
    final a = _read(from), b = _read(to);
    if (a == null || b == null || a.value == b.value) return null;
    String bare(String s) => s.replaceAll(RegExp('[+\\s]'), '');
    final aZero = _isDash(from), bZero = _isDash(to);
    if (aZero && bZero) return null;
    if (!aZero && !bZero &&
        (bare(a.prefix) != bare(b.prefix) || bare(a.suffix) != bare(b.suffix))) {
      return null;
    }
    // The way a negative amount is written: brackets as in the app.
    final negativeStyle = from.contains('(') || to.contains('(');
    final base = bZero ? a : b;
    final plus = a.prefix.contains('+') || b.prefix.contains('+');
    String affixes(double v) => v < 0
        ? negativeStyle
            ? '${base.prefix.replaceAll('+', '')}(\u0000)${base.suffix}'
            : '${base.prefix.replaceAll('+', '')}-\u0000${base.suffix}'
        : '${plus ? base.prefix : base.prefix.replaceAll('+', '')}\u0000${base.suffix}';
    return MoneyCount._(
        a.value,
        b.value,
        // The decimals of the amount it lands on, so the number keeps the
        // same width all the way to the end (a whole amount counts in whole
        // units; one with cents counts in cents).
        bZero ? a.decimals : b.decimals,
        a.hindi || b.hindi,
        a.grouped || b.grouped,
        affixes,
        from,
        to);
  }

  /// How many of the smallest shown units the count passes through.
  double get steps => (to - from).abs() * math.pow(10, decimals);

  /// How many smallest units (cents, or whole units) are still left to
  /// count at [t].
  double remainingAt(double t) {
    if (t >= 1) return 0;
    final unit = math.pow(10, decimals).toDouble();
    final moved = ((to - from) * t * unit).roundToDouble();
    return ((to - from) * unit - moved).abs();
  }

  /// The amount at [t] (0 to 1) of the count, as text, in whole smallest
  /// units: each digit clicks over in turn, like the slots of a wheel.
  String at(double t) {
    if (t >= 1) return target;
    final unit = math.pow(10, decimals).toDouble();
    final moved = ((to - from) * t * unit).roundToDouble() / unit;
    final v = from + moved;
    final digits = v.abs().toStringAsFixed(decimals);
    var whole = digits, fraction = '';
    final point = digits.indexOf('.');
    if (point >= 0) {
      whole = digits.substring(0, point);
      fraction = digits.substring(point + 1);
    }
    if (grouped) {
      final b = StringBuffer();
      for (var i = 0; i < whole.length; i++) {
        if (i > 0 && (whole.length - i) % 3 == 0) b.write(',');
        b.write(whole[i]);
      }
      whole = b.toString();
    }
    var number = fraction.isEmpty ? whole : '$whole.$fraction';
    if (hindi) {
      number = String.fromCharCodes(number.runes.map((r) => r >= 0x30 &&
              r <= 0x39
          ? r - 0x30 + 0x660
          : r == 0x2c
              ? 0x66c
              : r == 0x2e
                  ? 0x66b
                  : r));
    }
    final rounded = double.parse(v.toStringAsFixed(decimals));
    return _affixes(rounded == 0 ? 0 : v).replaceFirst('\u0000', number);
  }
}

/// Shows [text] and, when it changes to another amount, counts to it.
class CountingText extends StatefulWidget {
  final String text;
  final Widget Function(String text) builder;

  /// Builds the text from spans (Arabic-Indic digits in slots, see _slots).
  final Widget Function(InlineSpan span)? spanBuilder;

  /// The text's style and alignment, to measure and place a counting amount.
  final TextStyle? style;
  final TextAlign? textAlign;
  const CountingText(this.text,
      {super.key,
      required this.builder,
      this.spanBuilder,
      this.style,
      this.textAlign});
  @override
  State<CountingText> createState() => _CountingTextState();
}

class _CountingTextState extends State<CountingText>
    with SingleTickerProviderStateMixin {
  AnimationController? _c;
  Animation<double>? _t;
  MoneyCount? _count;
  bool _waiting = false;
  // Amounts in sheets and dialogs (forms, the calculator) follow typing
  // directly and never count.
  bool _inPopup = false;

  @override
  void didUpdateWidget(CountingText old) {
    super.didUpdateWidget(old);
    if (old.text == widget.text || _inPopup) return;
    // From what is on screen now if a count is still running.
    final from = _count != null && (_c?.isAnimating ?? false)
        ? _count!.at(_t!.value)
        : old.text;
    final next = MoneyCount.between(from, widget.text);
    if (next == null || MediaQuery.maybeDisableAnimationsOf(context) == true) {
      _count = null;
      _c?.stop();
      return;
    }
    _count = next;
    _targetWidth = null;
    _charWidths.clear();
    final c = _c ??= AnimationController(vsync: this);
    _t = CurvedAnimation(
        parent: c, curve: RouletteCurve.forSteps(next.steps));
    c.duration = countDurationFor(next.to - next.from);
    c.value = 0;
    _waiting = true;
    // Starts on the frame after the page has finished rebuilding.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_waiting) return;
      _waiting = false;
      c.forward(from: 0);
    });
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  // Natural width of the amount the count lands on, measured once per count.
  double? _targetWidth;
  TextStyle? _measureStyle;

  double _width(String text, BuildContext context) => (TextPainter(
          text: TextSpan(text: text, style: _measureStyle),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1)
        ..layout())
      .width;

  /// How far to move a counting amount sideways so its leading digits stay
  /// where they will end up. Arabic-Indic digits are not all equally wide in
  /// the app's font, so the width of a counting number changes as its last
  /// digits turn; without this the whole number would wobble. The text keeps
  /// its own size and shape: it is only shifted, never stretched or spaced.
  double _shift(String text, BuildContext context) {
    final target = _targetWidth;
    if (target == null) return 0;
    final delta = _width(text, context) - target;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final align = widget.textAlign ?? TextAlign.start;
    final right = switch (align) {
      TextAlign.right => true,
      TextAlign.left => false,
      TextAlign.center => null,
      TextAlign.end => !rtl,
      _ => rtl,
    };
    // Right-aligned text grows to the left: move it right by the extra width
    // so its left (leading) edge stays put. Centred text: half of that.
    return right == null ? delta / 2 : right ? delta : 0;
  }

  // Unscaled width of each character in this text's style (the paragraph
  // scales inline cells with the rest of the text).
  final _charWidths = <String, double>{};
  double _charWidth(String ch) => _charWidths[ch] ??= (TextPainter(
          text: TextSpan(text: ch, style: _measureStyle),
          textDirection: TextDirection.ltr)
        ..layout())
      .width;
  static final _hindiDigit = RegExp('[٠-٩]');

  /// A counting amount with Arabic-Indic digits, laid out like an odometer:
  /// every digit sits in a slot exactly as wide as the digit of the final
  /// amount in that place (counted from the end), so the whole number keeps
  /// the width it will finish with. A digit wider than its slot is narrowed
  /// a little to fit while it passes through; its height and size never
  /// change. Commas, the decimal point and the currency symbol are ordinary
  /// text.
  InlineSpan _slots(String text, double remaining) {
    final style = _measureStyle!;
    final m = _numberToken.firstMatch(text),
        tm = _numberToken.firstMatch(widget.text);
    if (m == null || tm == null) return TextSpan(text: text);
    final digits = m[0]!.characters.toList();
    final target = tm[0]!.characters.toList();
    // The digits together always take exactly the width the digits of the
    // final amount take, so the number never moves while counting.
    //
    // A digit that already shows its final value and can no longer change
    // (what is left to count is smaller than its place) keeps its own shape
    // and width, exactly as after the count. Only the digits still turning
    // share the difference in width: each a little narrower (horizontally
    // only) or with a little space around it. If that would narrow them too
    // much, the nearest settled digits help share it, so no digit is ever
    // squeezed hard.
    final slots = <int, double>{}; // index in [digits] -> slot width
    final turning = <int>[], settled = <int>[]; // indexes, right to left
    var place = 1.0;
    for (var i = digits.length - 1; i >= 0; i--) {
      final ch = digits[i];
      if (!_hindiDigit.hasMatch(ch)) continue;
      final j = target.length - (digits.length - i);
      final same = j >= 0 && target[j] == ch;
      (same && remaining < place ? settled : turning).add(i);
      place *= 10;
    }
    final goal = target
        .where((c) => _hindiDigit.hasMatch(c))
        .fold(0.0, (v, c) => v + _charWidth(c));
    // Share among the turning digits plus, if needed, the settled digits
    // closest to them (settled is ordered right to left, so the nearest
    // come first).
    var shared = [...turning];
    var extra = 0;
    double squeeze = 1, pad = 0;
    while (true) {
      final fixed = [
        for (final i in settled.skip(extra)) _charWidth(digits[i])
      ].fold(0.0, (a, b) => a + b);
      final room = goal - fixed;
      final own = shared.fold(0.0, (a, i) => a + _charWidth(digits[i]));
      squeeze = own > room && own > 0 ? room / own : 1;
      pad = own < room && shared.isNotEmpty ? (room - own) / shared.length : 0;
      final avg = shared.isEmpty ? 0 : own / shared.length;
      final gentle = squeeze >= .9 && pad <= avg * .06;
      if (gentle || extra >= settled.length) break;
      shared.add(settled[extra]);
      extra++;
    }
    for (final i in shared) {
      slots[i] = _charWidth(digits[i]) * squeeze + pad;
    }
    // Only the number itself is wrapped as left-to-right (its slots carry no
    // direction of their own); the sign, brackets and currency symbol keep
    // exactly the order they have when the count stops.
    final spans = <InlineSpan>[
      TextSpan(text: '${text.substring(0, m.start)}\u2066')
    ];
    for (var i = 0; i < digits.length; i++) {
      final ch = digits[i];
      if (!_hindiDigit.hasMatch(ch)) {
        spans.add(TextSpan(text: ch));
        continue;
      }
      final own = _charWidth(ch);
      final slot = slots[i] ?? own;
      final glyph = Text(ch,
          textScaler: TextScaler.noScaling,
          style: style,
          softWrap: false,
          maxLines: 1);
      spans.add(WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          child: _FitWidth(width: slot, natural: own, child: glyph)));
      // A left-to-right mark after each slot: the slots themselves are
      // neutral, and between the Arabic separators (٬ ٫) they would
      // otherwise be read right-to-left and a group like ١١٣ shown as ٣١١.
      spans.add(const TextSpan(text: '\u200e'));
    }
    spans.add(TextSpan(text: '\u2069${text.substring(m.end)}'));
    return TextSpan(children: spans);
  }

  @override
  Widget build(BuildContext context) {
    _inPopup = ModalRoute.of(context) is PopupRoute;
    final count = _count, controller = _c;
    if (count == null || controller == null) return widget.builder(widget.text);
    if (count.hindi && _targetWidth == null) {
      _measureStyle = DefaultTextStyle.of(context).style.merge(widget.style);
      _targetWidth = _width(widget.text, context);
    }
    return AnimatedBuilder(
        animation: controller,
        builder: (context, _) {
          final counting = _waiting || controller.isAnimating;
          final text = _waiting
              ? count.at(0)
              : controller.isAnimating
                  ? count.at(_t!.value)
                  : widget.text;
          if (counting && count.hindi) {
            final spans = widget.spanBuilder;
            if (spans != null) {
              return spans(_slots(
                  text, _waiting ? count.steps : count.remainingAt(_t!.value)));
            }
            final dx = _shift(text, context);
            if (dx.abs() > .01) {
              return Transform.translate(
                  offset: Offset(dx, 0), child: widget.builder(text));
            }
          }
          return widget.builder(text);
        });
  }
}

/// Gives its child exactly [width]: a narrower child is centred, a wider one
/// is narrowed (horizontally only, keeping its height and baseline) to fit.
class _FitWidth extends SingleChildRenderObjectWidget {
  final double width, natural;
  const _FitWidth(
      {required this.width, required this.natural, required super.child});
  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderFitWidth(width, natural);
  @override
  void updateRenderObject(BuildContext context, _RenderFitWidth r) => r
    ..slot = width
    ..natural = natural;
}

class _RenderFitWidth extends RenderProxyBox {
  _RenderFitWidth(this._slot, this._natural);
  double _slot, _natural;
  set slot(double v) {
    if (v == _slot) return;
    _slot = v;
    markNeedsLayout();
  }

  set natural(double v) {
    if (v == _natural) return;
    _natural = v;
    markNeedsLayout();
  }

  double get _scale => _natural > _slot && _natural > 0 ? _slot / _natural : 1;

  @override
  void performLayout() {
    final c = child!;
    c.layout(BoxConstraints(maxHeight: constraints.maxHeight),
        parentUsesSize: true);
    size = constraints.constrain(Size(_slot, c.size.height));
  }

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) =>
      child?.getDistanceToActualBaseline(baseline);

  Matrix4 get _transform {
    final c = child!;
    final scale = _scale;
    final dx = (_slot - c.size.width * scale) / 2;
    return Matrix4.translationValues(dx, 0, 0)
      ..multiply(Matrix4.diagonal3Values(scale, 1, 1));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null) return;
    context.pushTransform(needsCompositing, offset, _transform,
        (context, offset) => context.paintChild(child!, offset));
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) =>
      transform.multiply(_transform);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      false;
}
