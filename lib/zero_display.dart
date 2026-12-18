import 'package:material_ui/material_ui.dart';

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
  const DisplayText(this.data, {super.key, this.style, this.textAlign,
    this.textDirection, this.softWrap, this.overflow, this.maxLines,
    this.semanticsLabel, this.strutStyle, this.textScaler, this.locale,
    this.textWidthBasis, this.textHeightBehavior, this.selectionColor});
  @override
  Widget build(BuildContext context) => Text(zeroAsDash(data), style: style,
    textAlign: textAlign, textDirection: textDirection, softWrap: softWrap,
    overflow: overflow, maxLines: maxLines, semanticsLabel: semanticsLabel == null ? null : zeroAsDash(semanticsLabel!),
    strutStyle: strutStyle, textScaler: textScaler, locale: locale,
    textWidthBasis: textWidthBasis, textHeightBehavior: textHeightBehavior,
    selectionColor: selectionColor);
}
