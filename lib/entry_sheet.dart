import 'zero_display.dart';
import 'entry_scroll.dart';
import 'package:material_ui/material_ui.dart';
import 'app_notice.dart';
import 'engine.dart';
import 'entry_rules.dart';
import 'reference_ui.dart';
import 'reference_palette.dart';
import 'number_pad.dart';
import 'reference_forms.dart';
import 'goal_templates.dart';
import 'gold_piece.dart';

enum EntryKind { goal, allocation, budget, gold, sale }

class ReferenceEntrySheet extends StatefulWidget {
  final EntryKind kind;
  final Wallet Function() wallet;
  final Data? initial, lot;
  final String month;
  final bool english, inlineCalculator;
  final Map<String, String> currencies;
  final String Function(String) categoryName;
  final String Function(dynamic, String) money;
  final Future<String?> Function(String) calculator;
  final Future<String?> Function(Data) commit;
  final Future<String?> Function()? newCategory;
  final VoidCallback? manageGoal;
  const ReferenceEntrySheet(
      {super.key,
      required this.kind,
      required this.wallet,
      required this.month,
      required this.english,
      required this.currencies,
      required this.categoryName,
      required this.money,
      required this.calculator,
      required this.commit,
      this.initial,
      this.lot,
      this.newCategory,
      this.manageGoal,
      this.inlineCalculator = false});
  @override
  State<ReferenceEntrySheet> createState() => _ReferenceEntrySheetState();
}

class _ReferenceEntrySheetState extends State<ReferenceEntrySheet> {
  final fields = <String, TextEditingController>{};
  late String currency, category, period, account;
  int karat = 21, sign = 1;
  bool noPrice = false, fixed = false, busy = false;
  String? error, activeNumber, numberReveal;
  bool replaceNumber = true;
  final anchors = <String, GlobalKey>{};
  Wallet get w => widget.wallet();
  String t(String ar, String en) => widget.english ? en : ar;
  ReferencePalette get colors => ReferencePalette.of(context);
  EntryKind get kind => widget.kind;
  String value(String key) => fields[key]?.text ?? '';
  void put(String key, dynamic val) => fields[key] = TextEditingController(
      text: val is num ? formatEntryValue(val) : '${val ?? ''}');
  /// Without the tails of binary fractions (3.3000000000000003).
  static String gramsText(double v) =>
      formatEntryValue(v.toStringAsFixed(8));
  String decimal(dynamic v) => n(v) == 0 ? '' : formatEntryValue(n(v) / 100);
  @override
  void initState() {
    super.initState();
    final a = widget.initial;
    currency = '${a?['cur'] ?? w.base}';
    category = '${a?['cat'] ?? ''}';
    period = '${a?['per'] ?? 'm'}';
    account = '${a?['acc'] ?? ''}';
    fixed = a?['fixed'] == true || a?['fixed'] == 1;
    if (kind == EntryKind.goal) {
      put('name', a?['name'] ?? a?['n']);
      put('ic', a?['ic']);
      put('target', a == null ? '' : decimal(a['target']));
      put(
          'saved',
          a == null
              ? ''
              : w.goalSaved(a) == null
                  ? ''
                  : decimal(w.goalSaved(a)));
      put('date', a?['date']);
      put('note', a?['note']);
    }
    if (kind == EntryKind.allocation) {
      put('amt', '');
      currency = '${a!['cur']}';
    }
    if (kind == EntryKind.budget) {
      put('amt', a == null ? '' : decimal(a['amt']));
      if (category.isEmpty) category = categories.keys.firstOrNull ?? '';
    }
    if (kind == EntryKind.gold) {
      final source = a?['oc'] is Map && n(a?['oc']?['p']) > 0
          ? a!['oc']
          : {'c': 'USD', 'p': a?['p'] ?? w.s['gold']?['p']};
      currency = '${source['c'] ?? w.base}';
      if (a == null) currency = w.base;
      karat = a == null ? 21 : n(a['k']).toInt();
      noPrice = a != null && n(a['p']) <= 0;
      put('n', a?['n']);
      put('g', a?['g']);
      put('d', a?['d'] ?? today);
      double price = n(source['p']);
      if (a == null && price > 0) {
        try {
          price = w.convert(price * 100, 'USD', currency) / 100;
        } catch (_) {
          price = 0;
        }
      }
      put('price', price > 0 ? formatEntryValue(price) : '');
      put('cost', '');
      final payers = w.accounts
          .where((a) => w.liquid(a) && a['arch'] != 1 && a['cur'] == w.base)
          .toList();
      account = a == null
          ? ((payers.where((x) => x['id'] == w.s['lastAcc']).firstOrNull ??
                  payers.firstOrNull)?['id'] ??
              '')
          : '${w.transactions.where((t) => t['lot'] == a['id']).firstOrNull?['acc'] ?? ''}';
    }
    if (kind == EntryKind.sale) {
      final lot = widget.lot!;
      currency = '${a?['cur'] ?? w.base}';
      account = '${a?['acc'] ?? liquidAccounts.keys.firstOrNull ?? ''}';
      put('g', a?['g'] ?? gramsText(w.remainingGold(lot)));
      put('amt', a == null ? '' : decimal(a['amt']));
      put('date', a?['date'] ?? today);
      put('note', a?['note']);
    }
    if (widget.inlineCalculator &&
        kind != EntryKind.goal &&
        kind != EntryKind.gold)
      activeNumber = kind == EntryKind.budget ||
              kind == EntryKind.allocation ||
              kind == EntryKind.sale
          ? 'amt'
          : 'g';
    for (final c in fields.values) c.addListener(changed);
  }

  void changed() {
    if (mounted) setState(() => error = null);
  }

  @override
  void dispose() {
    for (final c in fields.values) {
      c.removeListener(changed);
      c.dispose();
    }
    super.dispose();
  }

  Map<String, String> get categories => {
        for (final c in w.list('cat').where((c) =>
            c['t'] == 'out' &&
            (c['n'] == category ||
                !w.list('bud').any((b) =>
                    b['id'] != widget.initial?['id'] && b['cat'] == c['n']))))
          '${c['n']}': widget.categoryName('${c['n']}')
      };
  Map<String, String> get liquidAccounts => {
        for (final a in w.accounts.where((a) => w.liquid(a) && a['arch'] != 1))
          '${a['id']}': '${a['name']}'
      };
  Widget label(String ar, String en) => entryCaption(context, t(ar, en));

  Widget input(String key,
          {bool number = false,
          bool date = false,
          bool readOnly = false,
          int lines = 1,
          String? hint,
          double size = 14}) =>
      KeyedSubtree(
          key: anchors.putIfAbsent(key, () => GlobalKey()),
          child: SizedBox(
              height: lines == 1
                  ? (size >= 24
                      ? EntryMetrics(context).amountField
                      : EntryMetrics(context).field)
                  : null,
              child: TextField(
                  textAlignVertical: TextAlignVertical.center,
                  key: ValueKey('form-$key'),
                  controller: fields[key],
                  autofocus: kind == EntryKind.goal && key == 'name' ||
                      kind == EntryKind.gold && key == 'n',
                  readOnly: readOnly || number || date,
                  maxLines: lines,
                  textAlign: number ? TextAlign.center : TextAlign.start,
                  textDirection: number ? TextDirection.ltr : null,
                  style: TextStyle(
                      fontSize: size,
                      height: 1.4,
                      fontWeight:
                          size >= 24 ? FontWeight.w800 : FontWeight.w400),
                  decoration: number && size >= 24
                      ? InputDecoration(
                          isDense: true,
                          isCollapsed: true,
                          hintText: hint ?? '-',
                          hintStyle: TextStyle(
                              fontSize: size,
                              fontWeight: FontWeight.w800,
                              color: colors.muted.withValues(alpha: .45)),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          filled: false,
                          contentPadding: EdgeInsets.zero,
                          constraints: BoxConstraints(
                              minHeight: EntryMetrics(context).field))
                      : entryDecoration(context,
                          hint: hint,
                          suffix: date &&
                                  key == 'date' &&
                                  kind == EntryKind.goal &&
                                  value(key).isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear, size: 18),
                                  onPressed: () => fields[key]!.clear())
                              : date
                                  ? IconButton(
                                      icon: const Icon(
                                          Icons.calendar_today_outlined,
                                          size: 18),
                                      onPressed: () => pickDate(key))
                                  : null),
                  onTap: readOnly
                      ? null
                      : number
                          ? () async {
                              FocusScope.of(context).unfocus();
                              if (widget.inlineCalculator) {
                                setState(() {
                                  activeNumber = key;
                                  replaceNumber = true;
                                });
                                WidgetsBinding.instance
                                    .addPostFrameCallback((_) {
                                  final ctx = anchors[key]?.currentContext;
                                  if (ctx != null)
                                    Scrollable.ensureVisible(ctx,
                                        alignment: .5,
                                        duration:
                                            const Duration(milliseconds: 150));
                                });
                                return;
                              }
                              final v = await widget.calculator(value(key));
                              if (v != null && mounted) {
                                fields[key]!.text = v;
                                if (kind == EntryKind.gold) {
                                  if (key == 'cost' ||
                                      key == 'g' &&
                                          value('cost').trim().isNotEmpty)
                                    updateGoldTotal();
                                  else if (key == 'price')
                                    fields['cost']!.clear();
                                }
                              }
                            }
                          : date
                              ? () {
                                  FocusScope.of(context).unfocus();
                                  setState(() => activeNumber = null);
                                  pickDate(key);
                                }
                              : () => setState(() => activeNumber = null))));
  void numberKey(String key) {
    if (activeNumber == null) return;
    final controller = fields[activeNumber]!;
    var text = controller.text;
    if (key == '⌫') {
      if (text.isNotEmpty) text = text.substring(0, text.length - 1);
    } else {
      if (replaceNumber && RegExp(r'[0-9.]').hasMatch(key)) text = '';
      text += key;
    }
    replaceNumber = false;
    controller.text = text;
    if (kind == EntryKind.gold) {
      if (activeNumber == 'cost' ||
          activeNumber == 'g' && value('cost').isNotEmpty)
        updateGoldTotal();
      else if (activeNumber == 'price') fields['cost']!.clear();
    }
  }

  bool finishNumber() {
    if (activeNumber == null) return true;
    if (value(activeNumber!).trim().isEmpty) {
      setState(() => activeNumber = null);
      return true;
    }
    try {
      final key = activeNumber!,
          v = calculate(value(key).isEmpty ? '0' : value(key));
      fields[key]!.text = v
          .toStringAsFixed(8)
          .replaceFirst(RegExp(r'0+$'), '')
          .replaceFirst(RegExp(r'\.$'), '');
      if (kind == EntryKind.gold &&
          (key == 'cost' || key == 'g' && value('cost').isNotEmpty))
        updateGoldTotal();
      setState(() => activeNumber = null);
      return true;
    } catch (_) {
      setState(
          () => error = t('راجع العملية الحسابية', 'Check the expression'));
      return false;
    }
  }

  Future<void> pickDate(String key) async {
    FocusScope.of(context).unfocus();
    setState(() => activeNumber = null);
    final d = await showDatePicker(
        context: context,
        initialDate: DateTime.tryParse(value(key)) ?? walletClock(),
        firstDate: DateTime(1900),
        lastDate: DateTime(2150));
    if (d != null && mounted) fields[key]!.text = dateKey(d);
  }

  Widget chips(String name, Map<String, String> options, String selected,
      ValueChanged<String> select,
      {bool icons = false}) {
    if (name == 'per' || name == 'sign')
      return EntrySegments(
          itemKeys: [
            for (final key in options.keys) ValueKey('choice-$name-$key')
          ],
          labels: options.values.toList(),
          selected: options.keys.toList().indexOf(selected),
          onChanged: (i) => select(options.keys.elementAt(i)));
    return entryStrip([
      for (final e in options.entries)
        EntryChoice(
            key: ValueKey('choice-$name-${e.key}'),
            label: e.value,
            selected: selected == e.key,
            onTap: () => select(e.key),
            currency: name == 'cur',
            account: icons && e.key.isNotEmpty,
            leading: name == 'description'
                ? GoldPieceIcon(e.key, size: 22)
                : name == 'cat'
                ? Text(
                    walletIconText(
                        '${w.list('cat').where((c) => c['t'] == 'out' && c['n'] == e.key).firstOrNull?['i'] ?? '📦'}'),
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w400))
                : icons && e.key.isNotEmpty
                    ? EntryGlyph(w.account(e.key)!)
                    : null,
            subtitle: icons && e.key.isNotEmpty
                ? DisplayText(widget.money(w.balance(w.account(e.key)!),
                    '${w.account(e.key)!['cur']}'))
                : null),
      if (name == 'cat' && widget.newCategory != null)
        EntryChoice(
            label: t('+ تصنيف', '+ Category'),
            selected: false,
            onTap: () async {
              final v = await widget.newCategory!();
              if (v != null && mounted) setState(() => category = v);
            })
    ]);
  }

  Widget amountInput(String key, {bool readOnly = false}) => EntryAmountBox(
      currency: currency,
      english: widget.english,
      child: Theme(
          data: Theme.of(context).copyWith(
              inputDecorationTheme: const InputDecorationTheme(
                  border: InputBorder.none, filled: false)),
          child: input(key, number: true, readOnly: readOnly, size: 26)));

  void changeCurrency(String next) {
    if (next == currency) return;
    if (!finishNumber()) return;
    if (kind == EntryKind.gold) {
      final payers = w.accounts
          .where((a) => w.liquid(a) && a['arch'] != 1 && a['cur'] == next)
          .toList();
      setState(() {
        currency = next;
        account = (payers.where((a) => a['id'] == w.s['lastAcc']).firstOrNull ??
                payers.firstOrNull)?['id'] ??
            '';
      });
      return;
    }
    try {
      final keys = kind == EntryKind.goal
          ? ['target', 'saved']
          : kind == EntryKind.budget
              ? ['amt']
              : ['price'];
      final old = currency,
          converted = convertedEntryValues(w, old, next, {
            for (final key in keys)
              key: value(key).trim().isEmpty
                  ? ''
                  : evaluateEntryNumber(value(key))
          });
      for (final e in converted.entries)
        fields[e.key]!.text = e.value.isEmpty ? '' : formatEntryValue(e.value);
      if (kind == EntryKind.gold) {
        fields['cost']!.clear();
      }
      setState(() => currency = next);
    } catch (_) {
      setState(() =>
          error = t('حدّد سعر الصرف أولًا', 'Set the exchange rate first'));
    }
  }

  Widget currencies() => chips(
      'cur',
      {...widget.currencies, currency: widget.currencies[currency] ?? currency},
      currency,
      changeCurrency);
  Widget panel(List<Widget> children) => Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
          color: colors.panel,
          border: Border.all(color: colors.primary),
          borderRadius: BorderRadius.circular(12)),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch, children: children));
  Widget metric(String label, dynamic amount, String cur) => Row(children: [
        Expanded(
            child: DisplayText(label, style: const TextStyle(fontSize: 12))),
        Flexible(
            child: FittedBox(
                fit: BoxFit.scaleDown,
                child: ReferenceMoneyText(
                    amount == null ? '—' : widget.money(amount, cur),
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w800))))
      ]);
  void updateGoldTotal() {
    try {
      final g = amount(value('g')) / 100,
          total = entryAmount(value('cost'), currency);
      if (total > 0 && g > 0 && karat > 0)
        fields['price']!.text = evaluateEntryNumber(
            (total / 100 / (g * karat / 24)).toStringAsFixed(8));
    } catch (_) {}
  }

  Widget goalTemplateChoice(GoalTemplate g) {
    final icon = value('ic'),
        selected = icon.isNotEmpty
            ? g.icon == icon
            : goalTemplateOf(value('name'))?.key == g.key;
    return EntryChoice(
        key: ValueKey('goal-template-${g.key}'),
        label: g.name(widget.english),
        selected: selected,
        leading: Text(walletIconText(g.icon),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w400)),
        onTap: () => setState(() {
              fields['ic']!.text = g.icon;
              // A custom goal keeps the name the user typed, or starts empty.
              if (g.key == 'custom') {
                if (goalTemplates
                    .any((x) => x.name(widget.english) == value('name').trim()))
                  fields['name']!.clear();
              } else {
                fields['name']!.text = g.name(widget.english);
              }
            }));
  }

  bool get goalLocked =>
      widget.initial != null && w.goalLinked(widget.initial!);

  List<Widget> goalFields() => [
        label('اختر من الأهداف الجاهزة', 'Pick a ready-made goal'),
        // A sideways strip, like every choice list in the app.
        entryStrip([for (final g in goalTemplates) goalTemplateChoice(g)]),
        label('اسم الهدف', 'Goal name'),
        input('name'),
        entryRow(context, t('العملة', 'Currency'), currencies()),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                label('المبلغ المستهدف', 'Target amount'),
                input('target', number: true)
              ])),
          const SizedBox(width: 8),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                label('المخصص له الآن', 'Currently allocated'),
                // A linked goal's allocation follows the savings: shown, not
                // typed.
                goalLocked
                    ? Container(
                        key: const ValueKey('goal-saved-locked'),
                        height: EntryMetrics(context).field,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(
                            color: colors.panel,
                            borderRadius: BorderRadius.circular(10)),
                        child: Row(children: [
                          Icon(Icons.lock_outline,
                              size: 16, color: colors.muted),
                          const SizedBox(width: 6),
                          Expanded(
                              child: DisplayText(
                                  widget.money(
                                      w.goalSaved(widget.initial!) ?? 0,
                                      currency),
                                  textAlign: TextAlign.center,
                                  textDirection: TextDirection.ltr,
                                  style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: colors.muted)))
                        ]))
                    : input('saved', number: true)
              ]))
        ]),
        if (goalLocked)
          DisplayText(
              t('🔗 المخصص يتبع المدخرات المرتبطة ويتحدث تلقائيًا. لتغييره عدّل ربط المدخرات وتوزيعها.',
                  '🔗 The allocation follows the linked savings. To change it, edit the savings links.'),
              style: TextStyle(fontSize: 11, height: 1.5, color: colors.muted)),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                label('الموعد (اختياري)', 'Target date (optional)'),
                input('date', date: true)
              ])),
          const SizedBox(width: 8),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [label('ملاحظة', 'Note'), input('note')]))
        ]),
        if (widget.manageGoal != null)
          Padding(
              padding: const EdgeInsets.only(top: 10),
              child: ReferenceButton(
                  onPressed: widget.manageGoal,
                  child: DisplayText(t('إدارة ربط المدخرات وتوزيعها',
                      'Manage savings link and distribution'))))
      ];
  List<Widget> allocationFields() => [
        chips(
            'sign',
            {'1': t('+ إيداع', '+ Add'), '-1': t('- سحب', '− Withdraw')},
            '$sign',
            (v) => setState(() => sign = int.parse(v))),
        entryRow(context, t('المبلغ', 'Amount'), amountInput('amt')),
        DisplayText(
            '${t('المخصص حاليًا', 'Current allocation')}: ${widget.money(widget.initial?['saved'], currency)}',
            style: TextStyle(fontSize: 12, color: colors.muted)),
        if (widget.manageGoal != null)
          ReferenceButton(
              onPressed: widget.manageGoal,
              child: DisplayText(t('ربط بالمدخرات الفعلية / تقسيمها',
                  'Link to actual savings / distribute')))
      ];
  List<Widget> budgetFields() {
    Data suggestion = {};
    Data preview = {};
    try {
      suggestion = budgetEntrySuggestion(w, category, currency, period);
    } catch (_) {}
    try {
      if (value('amt').trim().isNotEmpty)
        preview =
            budgetEntryPreview(widget.month, period, value('amt'), currency);
    } catch (_) {}
    return [
      entryRow(
          context,
          t('التصنيف', 'Category'),
          chips('cat', categories, category,
              (v) => setState(() => category = v))),
      if (suggestion['available'] == true)
        panel([
          metric(
              t('💡 متوسط إنفاقك في هذا التصنيف آخر ٣ أشهر',
                  '💡 Average spending in the last three months'),
              suggestion['average'],
              w.base),
          ReferenceButton(
              key: const Key('budget-use-average'),
              onPressed: () => fields['amt']!.text = evaluateEntryNumber(
                  entryNumber(n(suggestion['amount']), currency)),
              child: DisplayText(t('استخدمه', 'Use it')))
        ]),
      const SizedBox(height: 8),
      chips('per', {'m': t('شهرية', 'Monthly'), 'd': t('يومية', 'Daily')},
          period, (v) => setState(() => period = v)),
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        label('مبلغ الموازنة', 'Budget amount'),
        amountInput('amt')
      ]),
      entryRow(context, t('العملة', 'Currency'), currencies()),
      if (period == 'm')
        CheckboxListTile(
            key: const Key('budget-fixed'),
            contentPadding: EdgeInsets.zero,
            value: fixed,
            onChanged: (v) => setState(() => fixed = v ?? false),
            title: DisplayText(t('مصروف شهري ثابت', 'Fixed monthly expense'),
                style: const TextStyle(fontSize: 13))),
      if (preview.isNotEmpty)
        panel([
          metric(
              period == 'd'
                  ? '${t('المخطط للشهر', 'Monthly plan')} (${preview['days']})'
                  : t('متوسط المخطط اليومي', 'Average daily plan'),
              preview['amount'],
              currency)
        ])
    ];
  }

  List<Widget> goldFields() {
    Data preview = {};
    try {
      preview = goldEntryValues(w,
          grams: value('g'),
          karat: karat,
          currency: currency,
          price: value('price'),
          noPrice: noPrice);
    } catch (_) {}
    const presets = goldPiecePresets;
    final payers = {
      '': t('بدون خصم', 'No deduction'),
      for (final a in w.accounts.where((a) =>
          w.liquid(a) &&
          a['arch'] != 1 &&
          (a['cur'] == currency || a['id'] == account)))
        '${a['id']}': '${a['name']}'
    };
    return [
      entryRow(
          context,
          t('القطعة', 'Item'),
          chips(
              'description',
              {
                for (final e in presets.entries)
                  e.key: widget.english ? e.value : e.key
              },
              value('n'),
              (v) => fields['n']!.text = value('n') == v ? '' : v)),
      input('n',
          hint: t('مثال: سبيكة، خاتم، حلق، سلسلة…',
              'For example: bar, ring, earrings, chain…')),
      Row(children: [
        Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
              label('الجرامات', 'Grams'),
              input('g', number: true)
            ])),
        const SizedBox(width: 8),
        Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [label('التاريخ', 'Date'), input('d', date: true)]))
      ]),
      entryRow(
          context,
          t('العيار', 'Karat'),
          chips(
              'karat',
              {
                for (final k in <int>{
                  24,
                  22,
                  21,
                  18,
                  if (widget.initial != null) karat
                })
                  '$k': '${t('عيار', 'Karat')} $k'
              },
              '$karat',
              (v) => setState(() {
                    karat = int.parse(v);
                    if (value('cost').isNotEmpty) updateGoldTotal();
                  }))),
      // Label at the start, the switch at the end, like the rows above; on
      // a narrow screen the switch moves under the label.
      Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          runSpacing: 4,
          children: [
            label('سعر الشراء', 'Purchase price'),
            EntryChoice(
                key: const Key('gold-no-price'),
                label: t('بدون سعر شراء', 'Unknown purchase price'),
                selected: noPrice,
                onTap: () => setState(() => noPrice = !noPrice))
          ]),
      IgnorePointer(
          ignoring: noPrice,
          child: Opacity(
              opacity: noPrice ? 0.4 : 1.0,
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    label('سعر جرام عيار 24', 'Price per 24K gram'),
                    input('price', number: true),
                    const SizedBox(height: 4),
                    Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: currencies()),
                    label('أو إجمالي المبلغ المدفوع', 'Or total amount paid'),
                    input('cost',
                        number: true,
                        hint: t('اختياري — يُحسب سعر الجرام تلقائيًا',
                            'Optional — calculates the gram price'))
                  ]))),
      if (preview.isNotEmpty)
        DisplayText(
            '${t('مكافئ عيار 24', '24K equivalent')}: ${n(preview['equivalent']).toStringAsFixed(3)} ${t('جم', 'g')} · ${noPrice ? t('قيمتها اليوم', 'Current value') : t('إجمالي التكلفة', 'Total cost')}: ${widget.money(noPrice ? _currentGoldValue(n(preview['equivalent'])) : preview['cost'], noPrice ? w.base : currency)}',
            style: TextStyle(fontSize: 11, height: 1.4, color: colors.muted)),
      if (!noPrice) ...[
        label('خصم قيمة الشراء من حساب', 'Deduct purchase from account'),
        chips('acc', payers, account, (v) => setState(() => account = v),
            icons: true)
      ]
    ];
  }

  double? _currentGoldValue(double grams) {
    try {
      return w.convert(grams * n(w.s['gold']?['p']) * 100, 'USD', w.base);
    } catch (_) {
      return null;
    }
  }

  List<Widget> saleFields() {
    Data preview = {};
    try {
      preview = goldSaleEntryPreview(
          w, widget.lot!, value('g'), value('amt'), account,
          previous: widget.initial);
    } catch (_) {}
    final cur = w.account(account)?['cur'] ?? w.base;
    return [
      entryRow(
          context,
          t('حصيلة البيع', 'Sale proceeds'),
          EntryAmountBox(
              currency: cur,
              english: widget.english,
              child: input('amt', number: true, size: 26))),
      label('القطعة', 'Lot'),
      panel([
        DisplayText('${widget.lot!['n'] ?? t('قطعة ذهب', 'Gold lot')}',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
        DisplayText(
            '${gramsText(w.remainingGold(widget.lot!))} ${t('جم · عيار', 'g · karat')} ${widget.lot!['k']}',
            style: TextStyle(fontSize: 11, color: colors.muted))
      ]),
      label('الجرامات المباعة', 'Grams sold'),
      input('g', number: true),
      ReferenceButton(
          onPressed: () => fields['g']!.text =
              gramsText(w.remainingGold(widget.lot!)),
          child: DisplayText(t('بيع كامل المتبقي', 'Sell all remaining'),
              style: const TextStyle(fontSize: 13))),
      label('حساب استلام المبلغ', 'Receiving account'),
      chips('acc', liquidAccounts, account, (v) => setState(() => account = v),
          icons: true),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
              label('تاريخ البيع', 'Sale date'),
              input('date', date: true)
            ])),
        const SizedBox(width: 8),
        Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [label('الملاحظة', 'Note'), input('note')]))
      ]),
      if (preview.isNotEmpty)
        panel([
          DisplayText(
              '${t('الوزن المتبقي', 'Remaining weight')} · ${gramsText(n(preview['remaining']))} ${t('جم', 'g')} | ${t('تكلفة الجزء المباع', 'Cost of sold portion')} · ${widget.money(preview['cost'], cur)} | ${t('الربح المحقق', 'Realized gain')} · ${widget.money(preview['gain'], cur)}',
              style: TextStyle(
                  fontSize: 12, height: 1.5, color: colors.textSecondary))
        ])
    ];
  }

  Future<void> save({bool delete = false}) async {
    if (busy) return;
    if (!delete && !finishNumber()) return;
    try {
      if (!delete) {
        for (final key in ['target', 'saved', 'amt', 'g', 'price', 'cost']) {
          final c = fields[key];
          if (c != null && c.text.trim().isNotEmpty)
            c.text = evaluateEntryNumber(c.text);
        }
        if (kind == EntryKind.gold && value('cost').isNotEmpty)
          updateGoldTotal();
      }
      final r = <String, dynamic>{
        for (final e in fields.entries) e.key: e.value.text.trim(),
        'cur': currency,
        'cat': category,
        'per': period,
        'acc': account,
        'k': karat,
        'fixed': period == 'm' && fixed,
        'sign': sign,
        '__delete': delete
      };
      if (!delete) {
        if (kind == EntryKind.goal) {
          if (value('name').trim().isEmpty ||
              entryAmount(value('target'), currency) <= 0 ||
              entryAmount(
                      value('saved').isEmpty ? '0' : value('saved'), currency) <
                  0)
            throw FormatException(t(
                'أكمل البيانات بصورة صحيحة', 'Complete the fields correctly'));
          if (value('date').isNotEmpty && !validDate(value('date')))
            throw FormatException(
                t('تاريخ الهدف غير صحيح', 'Invalid goal date'));
        }
        if (kind == EntryKind.budget) {
          if (category.isEmpty || entryAmount(value('amt'), currency) <= 0)
            throw FormatException(t('أدخل تصنيفًا ومبلغًا موجبًا',
                'Select a category and enter a positive amount'));
        }
        if (kind == EntryKind.allocation)
          goalEntryAllocation(w, widget.initial!, value('amt'), sign);
        if (kind == EntryKind.gold) {
          r.addAll(goldEntryValues(w,
              grams: value('g'),
              karat: karat,
              currency: currency,
              price: value('price'),
              noPrice: noPrice));
          r['acc'] = noPrice || n(r['p']) <= 0 ? '' : account;
          if (!validDate(value('d')))
            throw FormatException(
                t('تاريخ شراء الذهب غير صحيح', 'Invalid purchase date'));
        }
        if (kind == EntryKind.sale) {
          final cur = w.account(account)?['cur'];
          if (cur == null ||
              amount(value('g')) <= 0 ||
              entryAmount(value('amt'), cur) <= 0 ||
              !validDate(value('date')))
            throw FormatException(t('راجع الوزن والمبلغ والتاريخ والحساب',
                'Check weight, amount, date and account'));
        }
      }
      setState(() => busy = true);
      final result = await widget.commit(r);
      if (!mounted) return;
      if (result == null)
        Navigator.pop(context, true);
      else
        setState(() => error = result);
    } catch (e) {
      if (mounted)
        setState(() => error = cleanError(e, english: widget.english));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reveal = activeNumber == null
        ? null
        : '$activeNumber/${MediaQuery.viewInsetsOf(context).bottom}';
    if (reveal != numberReveal) {
      numberReveal = reveal;
      if (reveal != null)
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final target = anchors[activeNumber]?.currentContext;
          if (target != null && target.mounted)
            Scrollable.ensureVisible(target, alignment: 1);
        });
    }
    final edit = widget.initial != null,
        title = switch (kind) {
          EntryKind.goal => t(edit ? 'تعديل هدف ادخار' : 'هدف ادخار جديد',
              edit ? 'Edit savings goal' : 'New savings goal'),
          EntryKind.allocation => t('إيداع / سحب', 'Add / withdraw'),
          EntryKind.budget => t(edit ? 'تعديل بند موازنة' : 'بند موازنة جديد',
              edit ? 'Edit budget item' : 'New budget item'),
          EntryKind.gold => t(edit ? 'تعديل إضافة ذهب' : 'إضافة ذهب',
              edit ? 'Edit gold purchase' : 'Add gold'),
          EntryKind.sale => t(edit ? 'تعديل بيع الذهب' : 'بيع الذهب',
              edit ? 'Edit gold sale' : 'Sell gold')
        };
    return EntrySheetDrag(
        child: SafeArea(
            top: false,
            child: Padding(
                padding: EdgeInsets.fromLTRB(0, EntryMetrics(context).top, 0,
                    MediaQuery.viewInsetsOf(context).bottom + 6),
                child: ConstrainedBox(
                    constraints: BoxConstraints(
                        maxHeight: (MediaQuery.sizeOf(context).height -
                                MediaQuery.viewInsetsOf(context).bottom -
                                MediaQuery.paddingOf(context).top -
                                40)
                            .clamp(180.0,
                                MediaQuery.sizeOf(context).height * .94)),
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: insetEntryChildren([
                          DisplayText(title,
                              style: const TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w800)),
                          SizedBox(height: EntryMetrics(context).gap),
                          Flexible(
                              child: EntryScrollView(
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: switch (kind) {
                                        EntryKind.goal => goalFields(),
                                        EntryKind.allocation =>
                                          allocationFields(),
                                        EntryKind.budget => budgetFields(),
                                        EntryKind.gold => goldFields(),
                                        EntryKind.sale => saleFields()
                                      }))),
                          if (error != null)
                            DisplayText(error!,
                                key: const Key('entry-error'),
                                style: TextStyle(
                                    fontSize: 12, color: colors.expense)),
                          const SizedBox(height: 6),
                          EntryFooter(
                              child: Row(children: [
                            Expanded(
                                child: ReferenceButton(
                                    primary: true,
                                    minHeight: 44,
                                    onPressed: busy ? null : () => save(),
                                    child: DisplayText(t('حفظ', 'Save'),
                                        style: const TextStyle(
                                            fontFamily: 'Cairo',
                                            fontSize: 13)))),
                            if (edit && kind != EntryKind.allocation) ...[
                              const SizedBox(width: 8),
                              EntryDeleteButton(
                                  english: widget.english,
                                  disabled: busy,
                                  onDelete: () => save(delete: true))
                            ]
                          ])),
                          if (activeNumber != null &&
                              MediaQuery.viewInsetsOf(context).bottom == 0)
                            ReferenceNumberPad(
                                onClear: () => setState(() {
                                      fields[activeNumber]!.clear();
                                      replaceNumber = true;
                                      if (kind == EntryKind.gold) {
                                        if (activeNumber == 'price')
                                          fields['cost']!.clear();
                                        else if (value('cost').isNotEmpty)
                                          updateGoldTotal();
                                      }
                                    }),
                                onKey: numberKey,
                                onDone: finishNumber,
                                value: fields[activeNumber]?.text,
                                english: widget.english)
                        ], EntryMetrics(context).inset))))));
  }
}
