import 'zero_display.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'engine.dart';
import 'original_metadata.dart';
import 'reference_ui.dart';
import 'reference_palette.dart';
import 'account_icon_data.dart';

/// A colour channel (0–1) as an 8-bit value (0–255).
int channel8(double v) => (v * 255).round().clamp(0, 255);

String cleanAccountSymbol(String value) {
  if (value.startsWith('bank:'))
    return bankIconAssets.containsKey(value.substring(5)) ||
            rows(OriginalData.values['banks'])
                .any((b) => b['k'] == value.substring(5))
        ? value
        : '';
  final text = value.replaceAll(RegExp('[<>&"\'`]'), '').trim();
  if (RegExp('[🐖🐗🐷🐽🍷🍸🍹🍺🍻🍾🥂🥃🍶🎰🎲]', unicode: true).hasMatch(text))
    return '';
  return text.characters.take(3).toString();
}

String cleanAccountColor(String value) =>
    RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(value.trim())
        ? value.trim().toLowerCase()
        : '';

class AccountAppearanceEditor extends StatefulWidget {
  final Data account;
  final List<String> recentColors;
  final bool english;
  const AccountAppearanceEditor(
      {super.key,
      required this.account,
      this.recentColors = const [],
      this.english = false});
  @override
  State<AccountAppearanceEditor> createState() =>
      _AccountAppearanceEditorState();
}

class _AccountAppearanceEditorState extends State<AccountAppearanceEditor> {
  late final TextEditingController custom, color;
  late String selected;
  String? error;
  String t(String ar, String en) => widget.english ? en : ar;
  @override
  void initState() {
    super.initState();
    selected = '${widget.account['ic'] ?? ''}';
    custom = TextEditingController(
        text: selected.startsWith('bank:') ? '' : selected);
    color = TextEditingController(
        text: cleanAccountColor('${widget.account['icc'] ?? ''}'));
  }

  @override
  void dispose() {
    custom.dispose();
    color.dispose();
    super.dispose();
  }

  void choose(String value) => setState(() {
        selected = value;
        custom.text = value.startsWith('bank:') ? '' : value;
        error = null;
      });
  Future<void> pickColor() async {
    var value = Color(0xff000000 |
        int.parse(
            cleanAccountColor(color.text).replaceAll('#', '').isEmpty
                ? '1d4ed8'
                : cleanAccountColor(color.text).substring(1),
            radix: 16));
    final result = await showDialog<Color>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, update) => AlertDialog(
                    title: DisplayText(t('لون مخصص', 'Custom color')),
                    content: Column(mainAxisSize: MainAxisSize.min, children: [
                      Container(height: 48, color: value),
                      for (var channel = 0; channel < 3; channel++)
                        Row(children: [
                          DisplayText(['R', 'G', 'B'][channel]),
                          Expanded(
                              child: Slider(
                                  value: [
                                    channel8(value.r),
                                    channel8(value.g),
                                    channel8(value.b)
                                  ][channel]
                                      .toDouble(),
                                  min: 0,
                                  max: 255,
                                  divisions: 255,
                                  onChanged: (v) => update(() => value =
                                      Color.fromARGB(
                                          255,
                                          channel == 0
                                              ? v.round()
                                              : channel8(value.r),
                                          channel == 1
                                              ? v.round()
                                              : channel8(value.g),
                                          channel == 2
                                              ? v.round()
                                              : channel8(value.b)))))
                        ])
                    ]),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: DisplayText(t('إلغاء', 'Cancel'))),
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, value),
                          child: DisplayText(t('اختيار', 'Choose')))
                    ])));
    if (result != null && mounted)
      setState(() => color.text =
          '#${(result.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, '0')}');
  }

  @override
  Widget build(BuildContext context) {
    final colors = ReferencePalette.of(context),
        bank = rows(OriginalData.values['banks']),
        presets = <String>{
          ...widget.recentColors
              .map(cleanAccountColor)
              .where((c) => c.isNotEmpty),
          '#1d4ed8',
          '#0f766e',
          '#ccfbf1',
          '#dbeafe',
          '#fef3c7',
          '#fce7f3',
          '#e2e8f0',
          '#dcfce7',
          '#ede9fe'
        };
    Widget option(String value, String name) => Tooltip(
        message: name,
        child: Semantics(
            label: name,
            button: true,
            selected: selected == value,
            child: InkWell(
                key: ValueKey('account-icon-$value'),
                onTap: () => choose(value),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                        border: Border.all(
                            color: selected == value
                                ? colors.primary
                                : colors.border,
                            width: selected == value ? 2 : 1),
                        borderRadius: BorderRadius.circular(10)),
                    child: ReferenceAccountIcon({'type': 'bank', 'ic': value},
                        size: 32)))));
    return SafeArea(
        top: false,
        child: Padding(
            padding: EdgeInsets.fromLTRB(
                16, 0, 16, MediaQuery.viewInsetsOf(context).bottom + 12),
            child: ConstrainedBox(
                constraints: BoxConstraints(
                    maxHeight: (MediaQuery.sizeOf(context).height -
                            MediaQuery.viewInsetsOf(context).bottom -
                            MediaQuery.paddingOf(context).top -
                            60)
                        .clamp(180.0, MediaQuery.sizeOf(context).height * .85)),
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DisplayText(t('أيقونة الحساب ولونها', 'Account icon and color'),
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 8),
                      Row(children: [
                        ReferenceAccountIcon({
                          ...widget.account,
                          'ic': selected,
                          'bk': selected.startsWith('bank:')
                              ? selected.substring(5)
                              : '',
                          'icc': cleanAccountColor(color.text)
                        }, size: 48),
                        const SizedBox(width: 12),
                        Expanded(
                            child: DisplayText('${widget.account['name'] ?? ''}',
                                style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700))),
                        ReferenceButton(
                            onPressed: () => choose(''),
                            child: DisplayText(t('تلقائي', 'Automatic')))
                      ]),
                      const SizedBox(height: 8),
                      DisplayText(
                          t('رمز الحساب — اختر رمزًا أو اكتب حتى 3 أحرف',
                              'Account symbol — choose or type up to 3 characters'),
                          style: const TextStyle(
                              fontSize: 12.8, fontWeight: FontWeight.w600)),
                      TextField(
                          key: const Key('custom-account-symbol'),
                          autofocus: true,
                          controller: custom,
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(3)
                          ],
                          decoration: InputDecoration(
                              hintText:
                                  t('مثال: كاش، AB، ⃁', 'e.g. AB, cash, ⃁')),
                          style: const TextStyle(fontSize: 16),
                          onChanged: (v) => setState(() {
                                selected = v;
                                error = null;
                              })),
                      const SizedBox(height: 8),
                      Flexible(
                          child: SingleChildScrollView(
                              child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                            GridView.count(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                crossAxisCount: 6,
                                mainAxisSpacing: 6,
                                crossAxisSpacing: 6,
                                children: [
                                  for (final b in bank)
                                    option('bank:${b['k']}',
                                        '${b[widget.english ? 'en' : 'ar']}'),
                                  for (final symbol in accountSymbols)
                                    option(
                                        symbol,
                                        symbol == '💵'
                                            ? t('رمز الكاش', 'Cash symbol')
                                            : symbol == '⃁'
                                                ? t('رمز الريال السعودي',
                                                    'Saudi riyal symbol')
                                                : symbol)
                                ]),
                            const SizedBox(height: 12),
                            DisplayText(t('لون الرمز', 'Symbol color'),
                                style: const TextStyle(
                                    fontSize: 12.8,
                                    fontWeight: FontWeight.w600)),
                            Wrap(spacing: 9, runSpacing: 9, children: [
                              IconButton(
                                  key: const Key('clear-account-color'),
                                  tooltip: t('بدون لون', 'No color'),
                                  onPressed: () =>
                                      setState(() => color.clear()),
                                  icon: const Icon(Icons.close)),
                              for (final c in presets)
                                Semantics(
                                    label: c,
                                    button: true,
                                    child: InkWell(
                                        key: ValueKey('account-color-$c'),
                                        onTap: () =>
                                            setState(() => color.text = c),
                                        child: Container(
                                            width: 30,
                                            height: 30,
                                            decoration: BoxDecoration(
                                                color: Color(0xff000000 |
                                                    int.parse(c.substring(1),
                                                        radix: 16)),
                                                shape: BoxShape.circle,
                                                border: Border.all(
                                                    color: cleanAccountColor(
                                                                color.text) ==
                                                            c
                                                        ? colors.primary
                                                        : colors.border,
                                                    width:
                                                        cleanAccountColor(color.text) ==
                                                                c
                                                            ? 3
                                                            : 1))))),
                              IconButton(
                                  tooltip: t('لون مخصص', 'Custom color'),
                                  onPressed: pickColor,
                                  icon: const Icon(Icons.palette_outlined))
                            ]),
                            TextField(
                                key: const Key('custom-account-color'),
                                controller: color,
                                textDirection: TextDirection.ltr,
                                maxLength: 7,
                                decoration: InputDecoration(
                                    labelText: t('كود اللون', 'Color code'),
                                    hintText: '#1d4ed8',
                                    counterText: ''),
                                onChanged: (_) => setState(() => error = null)),
                            if (error != null)
                              DisplayText(error!,
                                  style: TextStyle(
                                      fontSize: 12, color: colors.expense))
                          ]))),
                      const SizedBox(height: 10),
                      ReferenceButton(
                          primary: true,
                          minHeight: 40,
                          onPressed: () {
                            final ic = cleanAccountSymbol(selected),
                                c = cleanAccountColor(color.text);
                            if (selected.trim().isNotEmpty && ic.isEmpty) {
                              setState(() => error = t('اختر رمزًا صالحًا',
                                  'Choose a valid symbol'));
                              return;
                            }
                            if (color.text.trim().isNotEmpty && c.isEmpty) {
                              setState(() => error = t(
                                  'أدخل كود لون صحيحًا مثل #1d4ed8',
                                  'Enter a valid color such as #1d4ed8'));
                              return;
                            }
                            Navigator.pop(
                                context, <String, dynamic>{'ic': ic, 'icc': c});
                          },
                          child: DisplayText(t(
                              'اعتماد الرمز واللون', 'Apply symbol and color')))
                    ]))));
  }
}
