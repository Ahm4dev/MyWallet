import 'package:flutter/material.dart';
import 'reference_palette.dart';
import 'engine.dart';
import 'reference_forms.dart';

/// Format an existing value without rounding its significant decimal digits.
String formatEntryValue(dynamic value) {
  final text = '${value ?? ''}';
  if (!RegExp(r'^[+-]?[0-9]+(?:\.[0-9]+)?$').hasMatch(text) ||
      !text.contains('.')) return text;
  return text.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
}

String evaluateEntryNumber(String raw) {
  final n = calculate(raw.isEmpty ? '0' : raw);
  return n == n.roundToDouble()
      ? '${n.toInt()}'
      : n
          .toStringAsFixed(8)
          .replaceFirst(RegExp(r'0+$'), '')
          .replaceFirst(RegExp(r'\.$'), '');
}

/// Shared transaction keypad. Swipe down to dismiss; Save stays in the form.
class ReferenceNumberPad extends StatelessWidget {
  final ValueChanged<String> onKey;
  final VoidCallback onDone;
  final VoidCallback? onClear;
  final bool english;
  const ReferenceNumberPad(
      {super.key,
      required this.onKey,
      required this.onDone,
      this.onClear,
      this.english = false});
  @override
  Widget build(BuildContext context) {
    final c = ReferencePalette.of(context), m = EntryMetrics(context);
    return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragEnd: (d) {
          if ((d.primaryVelocity ?? 0) > 100) onDone();
        },
        child: Directionality(
            textDirection: TextDirection.ltr,
            child: Padding(
                padding: EdgeInsets.fromLTRB(
                    (m.width * .03).clamp(10, 16),
                    26,
                    (m.width * .03).clamp(10, 16),
                    (m.height * .016).clamp(8, 16)),
                child: LayoutBuilder(
                    builder: (context, box) => Wrap(
                            spacing: m.keyGap,
                            runSpacing: m.keyGap,
                            children: [
                              for (final k in const [
                                '1',
                                '2',
                                '3',
                                '÷',
                                '4',
                                '5',
                                '6',
                                '×',
                                '7',
                                '8',
                                '9',
                                '-',
                                '.',
                                '0',
                                '⌫',
                                '+'
                              ])
                                SizedBox(
                                    width: (box.maxWidth - m.keyGap * 3) / 4,
                                    height: m.keyHeight,
                                    child: Material(
                                        color: ['÷', '×', '-', '+'].contains(k)
                                            ? c.primarySoft
                                            : k == '⌫'
                                                ? c.expenseSoft
                                                : c.panel,
                                        shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                                m.keyRadius),
                                            side: BorderSide(color: c.border)),
                                        child: InkWell(
                                            key: Key('number-key-$k'),
                                            borderRadius: BorderRadius.circular(
                                                m.keyRadius),
                                            onTap: () => onKey(k),
                                            onLongPress:
                                                k == '⌫' ? onClear : null,
                                            child: Center(
                                                child: k == '⌫'
                                                    ? Icon(
                                                        Icons
                                                            .backspace_outlined,
                                                        size: m.keyFont,
                                                        color: c.expense)
                                                    : Text(k,
                                                        style: TextStyle(
                                                            fontSize: m.keyFont,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            color: [
                                                              '÷',
                                                              '×',
                                                              '-',
                                                              '+'
                                                            ].contains(k)
                                                                ? c.primary
                                                                : c.text))))))
                            ])))));
  }
}

/// Keep field margins while letting the shared keyboard use the whole sheet.
List<Widget> insetEntryChildren(List<Widget> children, double inset) =>
    children.map((child) {
      if (child is ReferenceNumberPad || child is EntryFooter) return child;
      final padding = EdgeInsets.symmetric(horizontal: inset);
      if (child is Flexible)
        return Flexible(
            flex: child.flex,
            fit: child.fit,
            child: Padding(padding: padding, child: child.child));
      return Padding(padding: padding, child: child);
    }).toList();
