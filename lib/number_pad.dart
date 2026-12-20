import 'entry_scroll.dart';
import 'package:material_ui/material_ui.dart';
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

/// The result of an arithmetic entry such as "12+30", or null when the text
/// is a plain number or not a complete expression yet.
String? entryCalcPreview(String raw) {
  final text = asciiDigits(raw).replaceAll(',', '').trim();
  if (!RegExp(r'[0-9.]\s*[+\-×÷*/]\s*[0-9.]').hasMatch(text)) return null;
  try {
    final v = calculate(text);
    if (!v.isFinite) return null;
    return evaluateEntryNumber(text);
  } catch (_) {
    return null;
  }
}

/// Shared transaction keypad. Swipe down to dismiss; Save stays in the form.
/// With [value] it shows the calculator result above the keys while an
/// arithmetic expression is being typed.
class ReferenceNumberPad extends StatelessWidget {
  final ValueChanged<String> onKey;
  final VoidCallback onDone;
  final VoidCallback? onClear;
  final bool english;
  final String? value;
  const ReferenceNumberPad(
      {super.key,
      required this.onKey,
      required this.onDone,
      this.onClear,
      this.english = false,
      this.value});
  @override
  Widget build(BuildContext context) {
    final c = ReferencePalette.of(context), m = EntryMetrics(context);
    final result = value == null ? null : entryCalcPreview(value!);
    // Inside an entry sheet the pad moves with the sheet: one drag down
    // closes both. Elsewhere a drag down only hides the pad.
    final sheet = EntrySheetDrag.hosts(context);
    return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragEnd: sheet
            ? null
            : (d) {
                if ((d.primaryVelocity ?? 0) > 100) onDone();
              },
        child: Directionality(
            textDirection: TextDirection.ltr,
            child: Padding(
                padding: EdgeInsets.fromLTRB(
                    (m.width * .03).clamp(10, 16),
                    result == null ? 8 : 2,
                    (m.width * .03).clamp(10, 16),
                    (m.height * .016).clamp(8, 16)),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  if (result != null)
                    SizedBox(
                        key: const ValueKey('number-pad-result'),
                        height: 24,
                        child: Align(
                            alignment: Alignment.center,
                            child: Text('= $result',
                                textDirection: TextDirection.ltr,
                                style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: c.primary)))),
                  LayoutBuilder(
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
                            ]))
                ]))));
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
