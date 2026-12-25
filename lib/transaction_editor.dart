import 'package:intl/intl.dart' show NumberFormat;
import 'zero_display.dart';
import 'package:material_ui/material_ui.dart';
import 'app_notice.dart';
import 'engine.dart';
import 'reference_ui.dart';
import 'reference_palette.dart';
import 'currency_display.dart';
import 'number_pad.dart';
import 'reference_forms.dart';
import 'entry_scroll.dart';

class TransactionEditor extends StatefulWidget {
  final Wallet wallet;
  final List<Data> fields;
  final String title;
  final String? retainedCategory;
  final Future<bool> Function()? onDelete;
  final String Function(String) categoryName;
  final Future<String?> Function(String)? onCreateCategory;
  const TransactionEditor(
      {super.key,
      required this.wallet,
      required this.fields,
      required this.title,
      required this.categoryName,
      this.onCreateCategory,
      this.retainedCategory,
      this.onDelete});
  @override
  State<TransactionEditor> createState() => _TransactionEditorState();
}

class _TransactionEditorState extends State<TransactionEditor> {
  final values = <String, dynamic>{};
  final controls = <String, TextEditingController>{};
  String? active = 'amt', error;
  bool replace = true;
  Wallet get w => widget.wallet;
  bool get en => w.s['lang'] == 'en';
  String tr(String ar, String english) => en ? english : ar;
  String get type => '${values['type']}';
  Data? get account => w.account(values['acc']);
  Data? get destination => w.account(values['to']);
  bool get foreign => type == 'tr' && account?['cur'] != destination?['cur'];
  Color get tint => type == 'out'
      ? ReferencePalette.of(context).expense
      : type == 'in'
          ? ReferencePalette.of(context).income
          : Theme.of(context).colorScheme.primary;
  @override
  void initState() {
    super.initState();
    for (final f in widget.fields) {
      final k = '${f['k']}';
      values[k] = f['value'] ?? '';
      if (k != 'cat' &&
          f['options'] is Map &&
          !(f['options'] as Map).containsKey('${values[k]}')) {
        values[k] = (f['options'] as Map).keys.firstOrNull ?? '';
      }
      controls[k] = TextEditingController(
          text: f['number'] == true &&
                  f['secret'] != true &&
                  double.tryParse('${values[k]}') != null
              ? formatEntryValue(values[k])
              : '${values[k]}');
    }
    sync(false);
  }

  @override
  void dispose() {
    for (final c in controls.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// How often each account was used in the last 180 days, so the most
  /// used accounts come first (prepaid expenses always stay last).
  late final Map<String, int> usage = () {
    final since = shiftDate(today, -180);
    final counts = <String, int>{};
    for (final t in w.transactions) {
      if ('${t['date']}'.compareTo(since) < 0) continue;
      counts.update('${t['acc']}', (v) => v + 1, ifAbsent: () => 1);
      if (t['type'] == 'tr') {
        counts.update('${t['to']}', (v) => v + 1, ifAbsent: () => 1);
      }
    }
    return counts;
  }();

  List<Data> get accounts {
    final list = w.accounts
        .where((a) =>
            a['type'] != 'pre' &&
            ((a['arch'] != 1 && w.liquid(a)) ||
                widget.fields.where((f) => ['acc', 'to'].contains(f['k'])).any(
                    (f) =>
                        f['value'] == a['id'] &&
                        (f['options'] as Map?)?.containsKey(a['id']) == true)))
        .toList();
    final order = {for (var i = 0; i < list.length; i++) list[i]['id']: i};
    return list
      ..sort((a, b) {
        final c = (usage['${b['id']}'] ?? 0).compareTo(usage['${a['id']}'] ?? 0);
        return c != 0 ? c : order[a['id']]!.compareTo(order[b['id']]!);
      });
  }

  /// Prepaid expenses recorded earlier, offered after the accounts so an
  /// expense can be consumed from them (or the one this entry already uses).
  List<Data> get prepaidAccounts => w.accounts
      .where((a) =>
          a['type'] == 'pre' &&
          (a['id'] == values['acc'] ||
              a['id'] ==
                  widget.fields
                      .where((f) => f['k'] == 'acc')
                      .firstOrNull?['value'] ||
              (a['arch'] != 1 && w.balance(a) > 0)))
      .toList();
  bool get fromPrepaid => account?['type'] == 'pre';

  /// How often each category was used in the last 180 days, by type.
  late final Map<String, int> categoryUsage = () {
    final since = shiftDate(today, -180), counts = <String, int>{};
    for (final t in w.txView) {
      if ('${t['date']}'.compareTo(since) < 0 || t['type'] == 'tr' || adj(t)) {
        continue;
      }
      counts.update('${t['type']}|${t['cat']}', (v) => v + 1, ifAbsent: () => 1);
    }
    return counts;
  }();

  /// Most used first; the rest in the order set on the categories page.
  List<Data> get cats {
    final list = w.list('cat').where((c) => c['t'] == type).toList(),
        order = {for (var i = 0; i < list.length; i++) list[i]['n']: i};
    int used(Data c) => categoryUsage['${c['t']}|${c['n']}'] ?? 0;
    return list
      ..sort((a, b) {
        final c = used(b).compareTo(used(a));
        return c != 0 ? c : order[a['n']]!.compareTo(order[b['n']]!);
      });
  }
  void sync([bool rate = true]) {
    // Consuming a prepaid expense is always an expense in its own category.
    if (fromPrepaid && type != 'out') {
      values['acc'] = accounts.firstOrNull?['id'] ?? '';
    }
    if (fromPrepaid && '${account?['pcat'] ?? ''}'.isNotEmpty) {
      values['cat'] = account!['pcat'];
    }
    final keepOriginalCategory = widget.retainedCategory != null &&
        values['cat'] == widget.retainedCategory &&
        type == widget.fields.firstWhere((f) => f['k'] == 'type')['value'];
    if (type != 'tr' &&
        !keepOriginalCategory &&
        !cats.any((c) => c['n'] == values['cat']) &&
        cats.isNotEmpty) values['cat'] = cats.first['n'];
    if (type == 'tr' &&
        (values['acc'] == values['to'] || destination == null)) {
      values['to'] =
          accounts.where((a) => a['id'] != values['acc']).firstOrNull?['id'] ??
              '';
    }
    if (rate && type == 'tr' && account != null && destination != null) {
      final r = w.transactionRate(
          null, '${account!['cur']}', '${destination!['cur']}');
      if (r != null) {
        try {
          final raw = controls['amt']!.text.trim();
          final received = raw.isEmpty ? 0.0 : calculate(raw) * r;
          controls['amt2']!.text = received == 0
              ? ''
              : evaluateEntryNumber(
                  received.toStringAsFixed(digits('${destination!['cur']}')));
        } catch (_) {
          /* Keep the last valid amount while an expression is incomplete. */
        }
      }
    }
  }

  void select(String key, dynamic value) {
    setState(() {
      values[key] = value;
      if (key == 'type' &&
          value != 'tr' &&
          (active == 'amt2' || active == 'fee')) {
        active = 'amt';
        replace = true;
      }
      sync();
    });
  }

  double swipeDistance = 0;
  void finishTypeSwipe(DragEndDetails details) {
    if (swipeDistance.abs() < 60) return;
    const types = ['out', 'in', 'tr'];
    final forward = en ? swipeDistance < 0 : swipeDistance > 0;
    final next = (types.indexOf(type) + (forward ? 1 : -1)).clamp(0, 2);
    if (types[next] != type) select('type', types[next]);
  }

  void key(String key) {
    if (active == null) return;
    final controller = controls[active]!;
    setState(() {
      error = null;
      var text = controller.text;
      if (key == '⌫') {
        if (text.isNotEmpty) text = text.substring(0, text.length - 1);
      } else if (key == '=') {
        try {
          text = evaluateEntryNumber(text);
        } catch (_) {
          error = tr('راجع العملية الحسابية', 'Check the expression');
        }
      } else {
        if (replace && RegExp(r'[0-9.]').hasMatch(key)) text = '';
        text += key;
      }
      controller.text = text;
      replace = false;
      if (active == 'amt') sync();
    });
  }

  /// Icon of an expense category; prepaid expenses use their category's icon.
  String categoryIcon(String name) => walletIconText(
      '${w.list('cat').where((c) => c['n'] == name && c['t'] == 'out').firstOrNull?['i'] ?? '📦'}');

  Widget chip(String label, bool selected, VoidCallback tap,
          {Widget? subtitle, Widget? leading, bool currency = false}) =>
      EntryChoice(
          label: label,
          selected: selected,
          onTap: tap,
          subtitle: subtitle,
          leading: leading,
          account: subtitle != null,
          currency: currency);

  Widget strip(List<Widget> children) => GestureDetector(
      onHorizontalDragUpdate: (_) {}, child: entryStrip(children));
  Widget row(String label, Widget child) => entryRow(context, label, child);

  /// The balance as the rest of the app writes it: grouped digits, brackets
  /// for a negative one.
  String balanceText(Data a) {
    if (w.s['hide'] == 1) return '••••••';
    final v = w.balance(a) / 100,
        text = NumberFormat('#,##0.##', 'en_US').format(v.abs());
    return '\u2066${v < 0 ? '($text)' : text}\u2069 '
        '${currencySymbol(a['cur'], english: en)}';
  }

  Widget accountStrip(String k, {bool filter = false}) => strip([
        for (final a in accounts.where((a) =>
            (k != 'to' || a['id'] != values['acc']) &&
            (!filter || a['cur'] == account?['cur'])))
          chip('${a['name']}', values[k] == a['id'], () => select(k, a['id']),
              leading: EntryGlyph(a),
              subtitle: DisplayText(
                  balanceText(a),
                  style: TextStyle(
                      fontSize: 11,
                      height: 1.3,
                      color: ReferencePalette.of(context).muted))),
        // Prepaid expenses come last in the same strip as the accounts, so an
        // expense can be consumed from one of them.
        // Like the accounts, only those in the selected currency.
        if (k == 'acc' && type == 'out')
          for (final a in prepaidAccounts.where(
              (a) => !filter || a['cur'] == account?['cur']))
            chip('${a['name']}', values[k] == a['id'], () => select(k, a['id']),
                leading: DisplayText(categoryIcon('${a['pcat'] ?? ''}'),
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w400)),
                subtitle: DisplayText(
                    '${widget.categoryName('${a['pcat'] ?? ''}')} · ${balanceText(a)}',
                    style: TextStyle(
                        fontSize: 11,
                        height: 1.3,
                        color: ReferencePalette.of(context).muted)))
      ]);
  Widget number(String k, {bool large = false}) => EntryAmountBox(
      currency: '${(k == 'amt2' ? destination : account)?['cur'] ?? w.base}',
      english: en,
      tint: large ? tint : null,
      child: TextField(
          key: ValueKey('transaction-$k'),
          controller: controls[k],
          readOnly: true,
          textAlign: TextAlign.center,
          textDirection: TextDirection.ltr,
          style: TextStyle(
              fontSize: 26,
              height: 1.4,
              fontWeight: FontWeight.w800,
              color: ReferencePalette.of(context).text),
          decoration: InputDecoration(
              hintText: '-',
              hintStyle: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: ReferencePalette.of(context).muted.withValues(alpha: .45)),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
              contentPadding: EdgeInsets.zero,
              constraints:
                  BoxConstraints(minHeight: EntryMetrics(context).field)),
          onTap: () => setState(() {
                FocusScope.of(context).unfocus();
                active = k;
                replace = true;
              })));

  Future<void> date() async {
    FocusScope.of(context).unfocus();
    final d = await showDatePicker(
        context: context,
        initialDate: DateTime.tryParse('${values['date']}') ?? walletClock(),
        firstDate: DateTime(1900),
        lastDate: DateTime(2150));
    if (d != null && mounted) setState(() => values['date'] = dateKey(d));
  }

  Future<void> time() async {
    final bits = '${values['tm']}'.split(':');
    final t = await showTimePicker(
        context: context,
        initialTime: TimeOfDay(
            hour: int.tryParse(bits.first) ?? 0,
            minute: bits.length > 1 ? int.tryParse(bits[1]) ?? 0 : 0));
    if (t != null && mounted) {
      setState(() => values['tm'] =
          '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}');
    }
  }

  Widget extra(Data f) {
    final k = '${f['k']}';
    if (f['options'] is Map) {
      return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: '${values[k]}',
              decoration: InputDecoration(labelText: '${f['label']}'),
              items: (f['options'] as Map)
                  .entries
                  .map((e) => DropdownMenuItem(
                      value: '${e.key}', child: DisplayText('${e.value}')))
                  .toList(),
              onChanged: (v) => setState(() => values[k] = v)));
    }
    return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
            controller: controls[k],
            readOnly: f['number'] == true || f['type'] == 'date',
            decoration: InputDecoration(labelText: '${f['label']}'),
            onTap: () async {
              if (f['number'] == true) {
                FocusScope.of(context).unfocus();
                setState(() {
                  active = k;
                  replace = true;
                });
              } else if (f['type'] == 'date') {
                FocusScope.of(context).unfocus();
                setState(() => active = null);
                final d = await showDatePicker(
                    context: context,
                    initialDate:
                        DateTime.tryParse(controls[k]!.text) ?? walletClock(),
                    firstDate: DateTime(1900),
                    lastDate: DateTime(2150));
                if (d != null && mounted) controls[k]!.text = dateKey(d);
              } else {
                setState(() => active = null);
              }
            }));
  }

  void save() {
    try {
      final out = {...values};
      for (final f in widget.fields) {
        final k = '${f['k']}';
        if (!['type', 'cat', 'acc', 'to', 'date', 'tm', 'incomeMonthOffset']
                .contains(k) &&
            f['options'] is! Map) {
          out[k] = f['number'] == true
              ? (controls[k]!.text.isEmpty
                  ? ''
                  : calculate(controls[k]!.text).toString())
              : controls[k]!.text.trim();
        }
      }
      if (type != 'tr' && '${out['cat'] ?? ''}'.trim().isEmpty) {
        throw StateError(tr('أضف تصنيفًا أولًا', 'Add a category first'));
      }
      if (amount(out['amt']) <= 0) {
        throw StateError(tr('أدخل مبلغًا صحيحًا', 'Enter a valid amount'));
      }
      if (fromPrepaid) {
        final previous =
            widget.fields.where((f) => f['k'] == 'acc').firstOrNull?['value'] ==
                    values['acc']
                ? n(widget.fields
                        .where((f) => f['k'] == 'amt')
                        .firstOrNull?['value']) *
                    100
                : 0.0;
        if (amount(out['amt']) >
            w.balance(account!, '${out['date']}') + previous + 1e-6) {
          throw StateError(tr('المبلغ يتجاوز رصيد المصروف المقدم',
              'Amount exceeds prepaid balance'));
        }
      }
      Navigator.pop(context, out);
    } catch (e) {
      setState(() => error = cleanError(e, english: en));
    }
  }

  @override
  Widget build(BuildContext context) {
    final common = {
      'type',
      'amt',
      'acc',
      'to',
      'amt2',
      'cat',
      'date',
      'tm',
      'note',
      'incomeMonthOffset'
    };
    final extras = widget.fields
        .where((f) =>
            !common.contains(f['k']) && (f['k'] != 'fee' || type == 'tr'))
        .toList();
    return EntrySheetDrag(
        child: SafeArea(
            top: false,
            child: Padding(
                padding: EdgeInsets.only(
                    bottom: MediaQuery.viewInsetsOf(context).bottom),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Flexible(
                      child: GestureDetector(
                          key: const ValueKey('transaction-type-swipe'),
                          behavior: HitTestBehavior.translucent,
                          onHorizontalDragStart: (_) => swipeDistance = 0,
                          onHorizontalDragUpdate: (d) =>
                              swipeDistance += d.delta.dx,
                          onHorizontalDragEnd: finishTypeSwipe,
                          onHorizontalDragCancel: () => swipeDistance = 0,
                          child: EntryScrollView(
                              child: Padding(
                                  padding: EdgeInsets.fromLTRB(
                                      EntryMetrics(context).inset,
                                      EntryMetrics(context).top,
                                      EntryMetrics(context).inset,
                                      0),
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        EntrySegments(
                                            labels: [
                                              tr('↙ مصروف', '↙ Expense'),
                                              tr('↗ إيراد', '↗ Income'),
                                              tr('⇄ تحويل', '⇄ Transfer')
                                            ],
                                            selected: ['out', 'in', 'tr']
                                                .indexOf(type),
                                            onChanged: (i) => select(
                                                'type', ['out', 'in', 'tr'][i]),
                                            colors: [
                                              ReferencePalette.of(context)
                                                  .expense,
                                              ReferencePalette.of(context)
                                                  .income,
                                              ReferencePalette.of(context)
                                                  .primary
                                            ],
                                            fills: [
                                              ReferencePalette.of(context)
                                                  .expenseSoft,
                                              ReferencePalette.of(context)
                                                  .incomeSoft,
                                              ReferencePalette.of(context)
                                                  .primarySoft
                                            ]),
                                        row(tr('المبلغ', 'Amount'),
                                            number('amt', large: true)),
                                        row(
                                            tr('العملة', 'Currency'),
                                            strip([
                                              for (final c in [
                                                ...accounts,
                                                if (type == 'out')
                                                  ...prepaidAccounts
                                              ]
                                                  .map((a) => '${a['cur']}')
                                                  .toSet())
                                                chip(
                                                    currencySymbol(c,
                                                        english: en),
                                                    account?['cur'] == c,
                                                    () => select(
                                                        'acc',
                                                        [
                                                          ...accounts,
                                                          ...prepaidAccounts
                                                        ].firstWhere(
                                                            (a) =>
                                                                a['cur'] ==
                                                                c)['id']),
                                                    currency: true)
                                            ])),
                                        row(
                                            type == 'tr'
                                                ? tr('من حساب', 'From')
                                                : tr('الحساب', 'Account'),
                                            accountStrip('acc', filter: true)),
                                        if (type == 'tr')
                                          row(tr('إلى حساب', 'To'),
                                              accountStrip('to')),
                                        if (foreign)
                                          row(tr('المستلم', 'Received'),
                                              number('amt2')),
                                        if (type != 'tr' && fromPrepaid)
                                          row(
                                              tr('التصنيف', 'Category'),
                                              strip([
                                                chip(
                                                    '${categoryIcon('${values['cat'] ?? ''}')} ${widget.categoryName('${values['cat'] ?? ''}')}',
                                                    true,
                                                    () {})
                                              ])),
                                        if (type != 'tr' && !fromPrepaid)
                                          row(
                                              tr('التصنيف', 'Category'),
                                              strip([
                                                if ('${values['cat'] ?? ''}'
                                                        .isNotEmpty &&
                                                    !cats.any((c) =>
                                                        c['n'] ==
                                                        values['cat']))
                                                  chip(
                                                      widget.categoryName(
                                                          '${values['cat']}'),
                                                      true,
                                                      () {}),
                                                for (final c in cats)
                                                  chip(
                                                      '${c['i'] ?? ''} ${widget.categoryName(c['n'])}',
                                                      values['cat'] == c['n'],
                                                      () => select(
                                                          'cat', c['n'])),
                                                if (widget.onCreateCategory !=
                                                    null)
                                                  chip(
                                                      tr('+ تصنيف',
                                                          '+ Category'),
                                                      false, () async {
                                                    final name = await widget
                                                            .onCreateCategory!(
                                                        type);
                                                    if (name != null && mounted)
                                                      select('cat', name);
                                                  })
                                              ])),
                                        Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Expanded(
                                                  child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .stretch,
                                                      children: [
                                                    entryCaption(
                                                        context,
                                                        tr('تاريخ الحركة',
                                                            'Transaction date')),
                                                    SizedBox(
                                                        height: EntryMetrics(context).field,
                                                        child: OutlinedButton.icon(
                                                            onPressed: date,
                                                            icon:
                                                                const Icon(Icons.calendar_today_outlined,
                                                                    size: 18),
                                                            label: FittedBox(fit: BoxFit.scaleDown, child: DisplayText(
                                                                '${values['date']}',
                                                                style: const TextStyle(
                                                                    fontSize:
                                                                        14,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w400))),
                                                            style: OutlinedButton.styleFrom(
                                                                shape: RoundedRectangleBorder(
                                                                    borderRadius:
                                                                        BorderRadius.circular(10)),
                                                                side: BorderSide(color: ReferencePalette.of(context).border))))
                                                  ])),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                  child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .stretch,
                                                      children: [
                                                    entryCaption(
                                                        context,
                                                        tr('وقت الحركة',
                                                            'Transaction time')),
                                                    SizedBox(
                                                        height: EntryMetrics(context).field,
                                                        child: OutlinedButton.icon(
                                                            onPressed: time,
                                                            icon:
                                                                const Icon(Icons.schedule_outlined,
                                                                    size: 18),
                                                            label: FittedBox(fit: BoxFit.scaleDown, child: DisplayText(
                                                                '${values['tm']}',
                                                                style: const TextStyle(
                                                                    fontSize:
                                                                        14,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w400))),
                                                            style: OutlinedButton.styleFrom(
                                                                shape: RoundedRectangleBorder(
                                                                    borderRadius:
                                                                        BorderRadius.circular(10)),
                                                                side: BorderSide(color: ReferencePalette.of(context).border))))
                                                  ]))
                                            ]),
                                        if (type == 'in')
                                          row(
                                              tr('الاحتساب', 'Reporting'),
                                              strip([
                                                for (final o in ['0', '1'])
                                                  chip(
                                                      o == '0'
                                                          ? tr('الشهر الحالي',
                                                              'Current month')
                                                          : tr('الشهر التالي',
                                                              'Next month'),
                                                      '${values['incomeMonthOffset']}' ==
                                                          o,
                                                      () => select(
                                                          'incomeMonthOffset',
                                                          o))
                                              ])),
                                        row(
                                            tr('الملاحظة', 'Note'),
                                            SizedBox(
                                                height:
                                                    EntryMetrics(context).field,
                                                child: TextField(
                                                    textAlignVertical:
                                                        TextAlignVertical
                                                            .center,
                                                    controller:
                                                        controls['note'],
                                                    style: const TextStyle(
                                                        fontSize: 14,
                                                        height: 1.4),
                                                    decoration: entryDecoration(
                                                        context,
                                                        hint: tr(
                                                            'ملاحظة (اختياري)',
                                                            'Note (optional)')),
                                                    onTap: () => setState(
                                                        () => active = null)))),
                                        if (extras.isNotEmpty)
                                          ExpansionTile(
                                              title: DisplayText(
                                                  tr('تفاصيل إضافية',
                                                      'Additional details'),
                                                  style: const TextStyle(
                                                      fontSize: 12)),
                                              children: [
                                                for (final f in extras) extra(f)
                                              ]),
                                      ]))))),
                  if (error != null)
                    DisplayText(error!,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error)),
                  EntryFooter(
                      child: Row(children: [
                    Expanded(
                        child: ReferenceButton(
                            primary: true,
                            minHeight: 44,
                            onPressed: save,
                            child: DisplayText(tr('حفظ', 'Save'),
                                style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600)))),
                    if (widget.onDelete != null) ...[
                      const SizedBox(width: 8),
                      EntryDeleteButton(
                          english: en,
                          onDelete: () async {
                            if (await widget.onDelete!() && mounted)
                              Navigator.pop(context);
                          })
                    ]
                  ])),
                  if (active != null &&
                      MediaQuery.viewInsetsOf(context).bottom == 0)
                    ReferenceNumberPad(
                        english: en,
                        value: controls[active]?.text,
                        onKey: key,
                        onDone: () => setState(() => active = null),
                        onClear: () => setState(() {
                              controls[active]!.clear();
                              if (active == 'amt') sync();
                            })),
                ]))));
  }
}

class VoiceNumber {
  static String format(double n) =>
      (n / 100).toStringAsFixed(n % 100 == 0 ? 0 : 2);
}
