import 'dart:async';
import 'zero_display.dart';
import 'package:material_ui/material_ui.dart';
import 'engine.dart';
import 'reference_ui.dart';
import 'reference_palette.dart';
import 'review_queries.dart';
import 'number_pad.dart';

class TransactionFilters extends StatefulWidget {
  final Wallet wallet;
  final Data initial;
  final bool english;
  final String type;
  final String baseSymbol;
  final String Function(String) categoryName;
  final Future<String?> Function(String) calculator;

  /// Inline mode: shown as a card inside the transactions page (like the
  /// reports filter). Every change is applied at once through [onChanged];
  /// there is no Apply button and no separate window.
  final bool inline;
  final ValueChanged<Data>? onChanged;
  final VoidCallback? onReset;
  const TransactionFilters(
      {super.key,
      required this.wallet,
      required this.initial,
      required this.english,
      required this.type,
      required this.baseSymbol,
      required this.categoryName,
      required this.calculator,
      this.inline = false,
      this.onChanged,
      this.onReset});
  @override
  State<TransactionFilters> createState() => _TransactionFiltersState();
}

class _TransactionFiltersState extends State<TransactionFilters> {
  late Data values;
  final controllers = <String, TextEditingController>{};
  String? error, activeNumber;
  bool replaceNumber = true;
  String tr(String ar, String en) => widget.english ? en : ar;
  @override
  void initState() {
    super.initState();
    values = {...widget.initial};
    for (final k in ['query', 'from', 'to', 'min', 'max'])
      controllers[k] = TextEditingController(text: '${values[k] ?? ''}');
  }

  @override
  void dispose() {
    _typing?.cancel();
    for (final c in controllers.values) c.dispose();
    super.dispose();
  }

  Widget label(String ar, String en) => Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: DisplayText(tr(ar, en),
          style: TextStyle(
              fontSize: 12.8,
              height: 1.55,
              color: ReferencePalette.of(context).textSecondary)));
  Widget choices(String key, Map<String, String> options,
          {bool accounts = false, bool categories = false}) =>
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final e in options.entries)
          ReferenceChoice(
              label: e.value,
              selected: values[key] == e.key ||
                  e.key.isNotEmpty &&
                      (values[accounts ? 'accs' : 'cats'] is List) &&
                      (values[accounts ? 'accs' : 'cats'] as List)
                          .contains(e.key),
              weight: FontWeight.w600,
              minHeight: 44,
              horizontalPadding: 14,
              onTap: () {
                setState(() {
                  values[key] = e.key;
                  values.remove(key == 'acc' ? 'accs' : 'cats');
                });
                emit();
              },
              leading: e.key.isEmpty
                  ? null
                  : accounts
                      ? ReferenceAccountIcon(widget.wallet.account(e.key)!,
                          size: 22)
                      : categories
                          ? DisplayText(
                              '${widget.wallet.list('cat').where((c) => c['n'] == e.key).firstOrNull?['i'] ?? '🏷️'}',
                              style: const TextStyle(fontSize: 16))
                          : null)
      ]);
  Widget input(String key,
          {String? hint, bool numeric = false, bool date = false}) =>
      TextField(
          key: ValueKey('form-$key'),
          controller: controllers[key],
          autofocus: key == 'query' && !widget.inline,
          readOnly: date || numeric && !widget.inline,
          keyboardType: numeric && widget.inline
              ? const TextInputType.numberWithOptions(decimal: true)
              : null,
          onChanged: widget.inline
              ? (_) => key == 'query' ? emitSoon() : emit()
              : null,
          maxLength: key == 'query' ? 200 : null,
          style: const TextStyle(fontSize: 14, height: 1.4),
          decoration: InputDecoration(
              hintText: hint,
              suffixIcon: date
                  ? const Icon(Icons.calendar_today_outlined, size: 18)
                  : null,
              counterText: '',
              isDense: true,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
          onTap: numeric && !widget.inline
              ? () {
                  FocusScope.of(context).unfocus();
                  setState(() {
                    activeNumber = key;
                    replaceNumber = true;
                  });
                }
              : date
                  ? () async {
                      FocusScope.of(context).unfocus();
                      setState(() => activeNumber = null);
                      final result = await showDatePicker(
                          context: context,
                          initialDate:
                              DateTime.tryParse(controllers[key]!.text) ??
                                  walletClock(),
                          firstDate: DateTime(1900),
                          lastDate: DateTime(2150));
                      if (result != null && mounted) {
                        controllers[key]!.text = dateKey(result);
                        emit();
                      }
                    }
                  : () => setState(() => activeNumber = null));
  bool finishNumber() {
    if (activeNumber == null) return true;
    try {
      final c = controllers[activeNumber]!;
      if (c.text.trim().isNotEmpty) c.text = evaluateEntryNumber(c.text);
      setState(() => activeNumber = null);
      return true;
    } catch (_) {
      setState(
          () => error = tr('راجع العملية الحسابية', 'Check the expression'));
      return false;
    }
  }

  /// Also with Arabic digits, as an Arabic keyboard types them.
  static bool isAmount(String text) {
    try {
      amount(text);
      return true;
    } catch (_) {
      return false;
    }
  }

  Timer? _typing;

  /// Search text is applied a moment after typing stops, so the whole
  /// list is not filtered again on every letter.
  void emitSoon() {
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 250), () {
      if (mounted) emit();
    });
  }

  /// Inline mode: validate and hand the current values to the page.
  void emit() {
    _typing?.cancel();
    if (!widget.inline) return;
    final next = {...values};
    for (final e in controllers.entries) next[e.key] = e.value.text.trim();
    for (final key in ['min', 'max']) {
      final v = '${next[key] ?? ''}';
      if (v.isNotEmpty && !isAmount(v)) {
        setState(() => error =
            tr('أدخل حدود مبالغ صحيحة لا تقل عن صفر', 'Enter valid nonnegative limits'));
        return;
      }
    }
    final issue = transactionFilterIssue(next);
    setState(() => error = issue == null
        ? null
        : issue == 'dates'
            ? tr('تحقق من ترتيب تاريخي البداية والنهاية', 'Check the date range')
            : issue == 'limits'
                ? tr('الحد الأدنى للمبلغ أكبر من الحد الأقصى',
                    'Minimum amount exceeds maximum')
                : tr('أدخل حدود مبالغ صحيحة لا تقل عن صفر',
                    'Enter valid nonnegative limits'));
    if (issue != null) return;
    values = next;
    widget.onChanged?.call(next);
  }

  void apply() {
    if (activeNumber != null && !finishNumber()) return;
    try {
      for (final key in ['min', 'max']) {
        final c = controllers[key];
        if (c != null && c.text.trim().isNotEmpty)
          c.text = evaluateEntryNumber(c.text);
      }
    } catch (_) {
      setState(
          () => error = tr('راجع العملية الحسابية', 'Check the expression'));
      return;
    }
    for (final e in controllers.entries) values[e.key] = e.value.text.trim();
    final issue = transactionFilterIssue(values);
    if (issue != null) {
      setState(() => error = issue == 'dates'
          ? tr('تحقق من ترتيب تاريخي البداية والنهاية', 'Check the date range')
          : issue == 'limits'
              ? tr('الحد الأدنى للمبلغ أكبر من الحد الأقصى',
                  'Minimum amount exceeds maximum')
              : tr('أدخل حدود مبالغ صحيحة لا تقل عن صفر',
                  'Enter valid nonnegative limits'));
      return;
    }
    if (values['period'] == 'c' && values['from'] == '' && values['to'] == '')
      values['period'] = 'all';
    Navigator.pop(context, values);
  }

  @override
  Widget build(BuildContext context) {
    final accounts = {
      for (final a in widget.wallet.accounts.where((a) => a['type'] != 'gold'))
        '${a['id']}': '${a['name']}'
    };
    final categories = {
      for (final c in widget.wallet.list('cat').where((c) =>
          widget.type == 'all' || widget.type == 'tr' || c['t'] == widget.type))
        '${c['n']}': widget.categoryName('${c['n']}')
    };
    final body = <Widget>[
      label('بحث', 'Search'),
      input('query',
          hint: tr('ابحث بالتصنيف أو الملاحظة أو الحساب…',
              'Search category, note or account…')),
      label('الفترة', 'Period'),
      choices('period', {
        '7': tr('آخر 7 أيام', 'Last 7 days'),
        '30': tr('آخر 30 يومًا', 'Last 30 days'),
        'm': tr('هذا الشهر', 'This month'),
        'y': tr('هذه السنة', 'This year'),
        'all': tr('الكل', 'All'),
        'c': tr('مخصص', 'Custom')
      }),
      if (values['period'] == 'c')
        Row(children: [
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [label('من', 'From'), input('from', date: true)])),
          const SizedBox(width: 8),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [label('إلى', 'To'), input('to', date: true)]))
        ]),
      label('الحساب', 'Account'),
      choices('acc', {'': tr('الكل', 'All'), ...accounts}, accounts: true),
      label('التصنيف', 'Category'),
      choices('cat', {'': tr('الكل', 'All'), ...categories}, categories: true),
      label('المبلغ (${widget.baseSymbol})', 'Amount (${widget.wallet.base})'),
      Row(children: [
        Expanded(child: input('min', hint: tr('من', 'From'), numeric: true)),
        const SizedBox(width: 8),
        Expanded(child: input('max', hint: tr('إلى', 'To'), numeric: true))
      ]),
      label('الترتيب', 'Sort'),
      choices('sort', {
        'new': tr('الأحدث', 'Newest'),
        'old': tr('الأقدم', 'Oldest'),
        'big': tr('الأعلى مبلغًا', 'Highest amount'),
        'small': tr('الأقل مبلغًا', 'Lowest amount')
      }),
      const SizedBox(height: 8)
    ];
    if (widget.inline) {
      return Column(
          key: const Key('transaction-filter-card'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...body,
            if (error != null)
              Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: DisplayText(error!,
                      key: const Key('form-error'),
                      style: TextStyle(
                          fontSize: 12,
                          color: ReferencePalette.of(context).expense))),
            ReferenceButton(
                onPressed: () {
                  FocusScope.of(context).unfocus();
                  widget.onReset?.call();
                },
                child: DisplayText(tr('إعادة ضبط الفلاتر', 'Reset filters'),
                    style: const TextStyle(fontSize: 13)))
          ]);
    }
    return SafeArea(
        top: false,
        child: Padding(
            padding: EdgeInsets.fromLTRB(
                0, 12, 0, MediaQuery.viewInsetsOf(context).bottom + 8),
            child: ConstrainedBox(
                constraints: BoxConstraints(
                    maxHeight: (MediaQuery.sizeOf(context).height -
                            MediaQuery.viewInsetsOf(context).bottom -
                            MediaQuery.paddingOf(context).top -
                            40)
                        .clamp(180.0, MediaQuery.sizeOf(context).height * .94)),
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: insetEntryChildren([
                      DisplayText(tr('🔎 فلاتر الحركات', '🔎 Transaction filters'),
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w800)),
                      Flexible(
                          child: SingleChildScrollView(
                              child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: body))),
                      if (error != null)
                        DisplayText(error!,
                            key: const Key('form-error'),
                            style: TextStyle(
                                fontSize: 12,
                                color: ReferencePalette.of(context).expense)),
                      Row(children: [
                        Expanded(
                            flex: 2,
                            child: ReferenceButton(
                                primary: true,
                                onPressed: apply,
                                child: DisplayText(tr('تطبيق', 'Apply'),
                                    style: const TextStyle(fontSize: 13)))),
                        const SizedBox(width: 8),
                        Expanded(
                            child: ReferenceButton(
                                onPressed: () =>
                                    Navigator.pop(context, <String, dynamic>{
                                      'period': 'm',
                                      'query': '',
                                      'acc': '',
                                      'cat': '',
                                      'min': '',
                                      'max': '',
                                      'sort': 'new'
                                    }),
                                child: DisplayText(tr('إعادة ضبط', 'Reset'),
                                    style: const TextStyle(fontSize: 13))))
                      ]),
                      if (activeNumber != null &&
                          MediaQuery.viewInsetsOf(context).bottom == 0)
                        ReferenceNumberPad(
                            onClear: () => setState(() {
                                  controllers[activeNumber]!.clear();
                                  replaceNumber = true;
                                }),
                            english: widget.english,
                            value: controllers[activeNumber]?.text,
                            onDone: finishNumber,
                            onKey: (key) {
                              final c = controllers[activeNumber]!;
                              var v = c.text;
                              if (key == '⌫') {
                                if (v.isNotEmpty)
                                  v = v.substring(0, v.length - 1);
                              } else {
                                if (replaceNumber &&
                                    RegExp(r'[0-9.]').hasMatch(key)) v = '';
                                v += key;
                              }
                              setState(() {
                                replaceNumber = false;
                                c.text = v;
                              });
                            })
                    ], 15)))));
  }
}
