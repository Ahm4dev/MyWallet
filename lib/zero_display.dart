import 'package:material_ui/material_ui.dart';
import 'counting_text.dart';

/// Display-only substitution. Stored amounts, editable text and keypad keys are
/// never rewritten. Digit boundaries protect 100, 0.01, dates and clock times.
const _zero = r'[0٠۰](?:[.٫][0٠۰]+)?';
final _zeroPattern = RegExp(
      r'(?<![0-9٠-٩۰-۹A-Za-z\u0600-\u06ff.,٫٬:/−-])'
      '(?:\\([+−-]?$_zero[%٪]?\\)|[+−-]?$_zero[%٪]?)'
      r'(?![0-9٠-٩۰-۹A-Za-z\u0600-\u06ff.,٫٬:/−-])');
String zeroAsDash(String value) {
  // Most labels contain no zero digit at all; skip the regex for them.
  for (final c in value.codeUnits) {
    if (c == 0x30 || c == 0x660 || c == 0x6f0) {
      return value.replaceAll(_zeroPattern, '-');
    }
  }
  return value;
}

final _otherDirection = RegExp(r'[0-9٠-٩۰-۹A-Za-z\u00c0-\u024f]');

/// [part] kept together when it is joined with other texts in one line
/// (note · bank · time). Without it, Latin letters and digits of neighbouring
/// parts merge into one left-to-right run and the parts change places.
String isolateText(String part) => part.contains(_otherDirection)
    ? '\u2068$part\u2069'
    : part;

class DisplayText extends StatelessWidget {
  final String data;
  final TextStyle? style;
  final TextAlign? textAlign;
  final TextDirection? textDirection;
  final bool? softWrap;
  final TextOverflow? overflow;
  final int? maxLines;
  final String? semanticsLabel;
  final StrutStyle? strutStyle;
  final TextScaler? textScaler;
  final Locale? locale;
  final TextWidthBasis? textWidthBasis;
  final TextHeightBehavior? textHeightBehavior;
  final Color? selectionColor;
  /// An amount that changes on screen counts to its new value. Off for text
  /// that is already being counted elsewhere.
  final bool count;
  const DisplayText(this.data, {super.key, this.style, this.textAlign,
    this.textDirection, this.softWrap, this.overflow, this.maxLines,
    this.semanticsLabel, this.strutStyle, this.textScaler, this.locale,
    this.textWidthBasis, this.textHeightBehavior, this.selectionColor,
    this.count = true});
  Widget _text(String shown) => Text(shown, style: style,
    textAlign: textAlign, textDirection: textDirection, softWrap: softWrap,
    overflow: overflow, maxLines: maxLines, semanticsLabel: semanticsLabel == null ? null : zeroAsDash(semanticsLabel!),
    strutStyle: strutStyle, textScaler: textScaler, locale: locale,
    textWidthBasis: textWidthBasis, textHeightBehavior: textHeightBehavior,
    selectionColor: selectionColor);
  @override
  Widget build(BuildContext context) {
    final shown = zeroAsDash(data);
    // Amounts (and only amounts) count when they change; every other text
    // is a plain Text as before.
    if (count && isAmountText(shown)) {
      return CountingText(shown,
          builder: (s) => _text(zeroAsDash(s)),
          spanBuilder: (span) => Text.rich(span, style: style,
              textAlign: textAlign, textDirection: textDirection,
              softWrap: softWrap, overflow: overflow, maxLines: maxLines,
              strutStyle: strutStyle, textScaler: textScaler, locale: locale,
              textWidthBasis: textWidthBasis,
              textHeightBehavior: textHeightBehavior),
          style: style,
          textAlign: textAlign);
    }
    return _text(shown);
  }
}
