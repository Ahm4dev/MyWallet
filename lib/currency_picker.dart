import 'package:material_ui/material_ui.dart';
import 'zero_display.dart';
import 'engine.dart';
import 'currency_display.dart';
import 'original_metadata.dart';
import 'reference_ui.dart';
import 'reference_palette.dart';

/// Currency chooser in the same style as the first-launch screen: a search
/// box and a two-column grid of flag, symbol and name, with the current
/// choice highlighted. Returns the chosen ISO code, or null if dismissed.
Future<String?> showCurrencyPicker(BuildContext context,
    {required String title,
    String? subtitle,
    String? selected,
    required bool english,
    List<String> options = currencies,
    Set<String> disabled = const {}}) {
  return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      constraints:
          BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .9),
      builder: (_) => CurrencyPickerSheet(
          title: title,
          subtitle: subtitle,
          selected: selected,
          english: english,
          options: options,
          disabled: disabled));
}

class CurrencyPickerSheet extends StatefulWidget {
  final String title;
  final String? subtitle, selected;
  final bool english;
  final List<String> options;
  final Set<String> disabled;
  const CurrencyPickerSheet(
      {super.key,
      required this.title,
      this.subtitle,
      this.selected,
      required this.english,
      this.options = currencies,
      this.disabled = const {}});
  @override
  State<CurrencyPickerSheet> createState() => _CurrencyPickerSheetState();
}

class _CurrencyPickerSheetState extends State<CurrencyPickerSheet> {
  String query = '';
  String t(String ar, String en) => widget.english ? en : ar;
  String name(String c) =>
      '${OriginalData.values['currencies'][c]?[0] ?? c}';

  @override
  Widget build(BuildContext context) {
    final colors = ReferencePalette.of(context);
    final q = query.trim().toLowerCase();
    final filtered = widget.options
        .where((c) =>
            q.isEmpty ||
            c.toLowerCase().contains(q) ||
            name(c).contains(query.trim()) ||
            currencySymbol(c, english: widget.english).toLowerCase().contains(q))
        .toList();
    return Padding(
        padding: EdgeInsets.fromLTRB(
            16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DisplayText(widget.title,
                  style: const TextStyle(
                      fontSize: 22, fontWeight: FontWeight.w800)),
              if (widget.subtitle != null)
                DisplayText(widget.subtitle!,
                    style: TextStyle(fontSize: 13, color: colors.muted)),
              const SizedBox(height: 14),
              TextField(
                  key: const ValueKey('currency-picker-search'),
                  decoration: InputDecoration(
                      hintText: t('ابحث عن عملة…', 'Search currencies…'),
                      prefixIcon: const Icon(Icons.search)),
                  onChanged: (v) => setState(() => query = v)),
              const SizedBox(height: 12),
              Flexible(
                  child: GridView.count(
                      shrinkWrap: true,
                      crossAxisCount: 2,
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      childAspectRatio: 1.7,
                      children: [
                    for (final c in filtered)
                      Opacity(
                          opacity: widget.disabled.contains(c) ? .4 : 1,
                          child: InkWell(
                              key: ValueKey('currency-option-$c'),
                              borderRadius: BorderRadius.circular(12),
                              onTap: widget.disabled.contains(c)
                                  ? null
                                  : () => Navigator.pop(context, c),
                              child: Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                      color: widget.selected == c
                                          ? colors.primarySoft
                                          : ReferenceStyle.surface(context),
                                      border: Border.all(
                                          color: widget.selected == c
                                              ? colors.primary
                                              : ReferenceStyle.line(context)),
                                      borderRadius: BorderRadius.circular(12)),
                                  child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        DisplayText(
                                            '${OriginalData.values['flags'][c] ?? '💱'} ${currencySymbol(c, english: widget.english)}',
                                            style: const TextStyle(
                                                fontSize: 16,
                                                fontWeight: FontWeight.w800)),
                                        DisplayText(
                                            widget.english ? c : name(c),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                                fontSize: 10,
                                                color: colors.muted))
                                      ]))))
                  ])),
              if (filtered.isEmpty)
                Padding(
                    padding: const EdgeInsets.all(20),
                    child: DisplayText(t('لا توجد نتائج', 'No results'),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: colors.muted)))
            ]));
  }
}
