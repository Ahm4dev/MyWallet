part of 'main.dart';

// Transactions page: list, tiles, filters and row actions. Split out of main.dart.
extension _TransactionsPageSections on _HomeState {
  Map<String, String> transactionFilterLabels() {
    final labels = <String, String>{};
    final period = '${txOptions['period'] ?? 'm'}';
    if (period != 'm')
      labels['period'] = {
            'all': tr('الكل', 'All'),
            'c': tr('مخصص', 'Custom'),
            '7': tr('آخر ٧ أيام', 'Last 7 days'),
            '30': tr('آخر ٣٠ يومًا', 'Last 30 days'),
            'y': tr('هذه السنة', 'This year')
          }[period] ??
          period;
    if (period == 'c')
      labels['period'] =
          '${labels['period']}: ${txOptions['from'] ?? '…'} → ${txOptions['to'] ?? '…'}';
    if (accFilter.isNotEmpty) labels['acc'] = aName(accFilter);
    for (final key in ['accs', 'cats', 'curs']) {
      final list = List<String>.from(txOptions[key] ?? []);
      if (list.isNotEmpty)
        labels[key] = list
            .map((v) => key == 'accs'
                ? aName(v)
                : key == 'cats'
                    ? catName(v)
                    : symbol(v))
            .join('، ');
    }
    if ('${txOptions['txid'] ?? ''}'.isNotEmpty)
      labels['txid'] = tr('مصروف محدد', 'Selected expense');
    if (txOptions['excludePrepaid'] == true || txOptions['excludePrepaid'] == 1)
      labels['excludePrepaid'] =
          tr('استبعاد المصروف المقدم', 'Prepaid excluded');
    final flow = '${txOptions['cashFlow'] ?? ''}';
    if (flow.isNotEmpty)
      labels['cashFlow'] = {
            'in': tr('المقبوضات', 'Receipts'),
            'out': tr('المدفوعات', 'Payments'),
            'adjust': tr('التسويات', 'Adjustments'),
            'deferred': tr('إيراد محمّل على الشهر التالي',
                'Income for next month')
          }[flow] ??
          flow;
    if ('${txOptions['cat'] ?? ''}'.isNotEmpty)
      labels['cat'] =
          '${catIcon('${txOptions['cat']}', filter == 'in' ? 'in' : 'out')} ${catName('${txOptions['cat']}')}';
    if ('${txOptions['min'] ?? ''}'.isNotEmpty ||
        '${txOptions['max'] ?? ''}'.isNotEmpty)
      labels['amt'] =
          '${'${txOptions['min'] ?? ''}'.isEmpty ? '-' : txOptions['min']} – ${'${txOptions['max'] ?? ''}'.isEmpty ? '∞' : txOptions['max']} ${symbol(w.base)}';
    if (txOptions['sort'] != null && txOptions['sort'] != 'new')
      labels['sort'] = {
            'old': tr('الأقدم', 'Oldest'),
            'big': tr('الأعلى مبلغًا', 'Largest'),
            'small': tr('الأقل مبلغًا', 'Smallest')
          }[txOptions['sort']] ??
          '${txOptions['sort']}';
    if (query.trim().isNotEmpty)
      labels['query'] = '${tr('بحث', 'Search')}: ${query.trim()}';
    return labels;
  }

  List<Widget> activeTransactionFilters() {
    final labels = transactionFilterLabels(),
        colors = ReferencePalette.of(context);
    if (labels.isEmpty) return [];
    return [
      Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Wrap(
              key: const ValueKey('active-transaction-filters'),
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final e in labels.entries)
                  InputChip(
                      key: ValueKey('tx-filter-${e.key}'),
                      label: DisplayText(e.value,
                          style:
                              TextStyle(fontSize: 12, color: colors.primary)),
                      backgroundColor: colors.primarySoft,
                      side: BorderSide.none,
                      shape: const StadiumBorder(),
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity:
                          const VisualDensity(horizontal: -4, vertical: -1),
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                      deleteIcon: const Icon(Icons.close, size: 14),
                      deleteIconColor: colors.primary,
                      onDeleted: () => removeTransactionFilter(e.key)),
                ActionChip(
                    key: const ValueKey('clear-transaction-filters'),
                    label: DisplayText(tr('مسح الكل', 'Clear all'),
                        style: TextStyle(fontSize: 12, color: colors.muted)),
                    shape: const StadiumBorder(),
                    backgroundColor: Colors.transparent,
                    side: BorderSide(color: colors.border),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity:
                        const VisualDensity(horizontal: -4, vertical: -1),
                    onPressed: () => refreshView(resetTransactionFilters)),
              ]))
    ];
  }

  /// Range text of a non-month transactions period, e.g. "1 Dec → 12 Dec".

  // Each row keeps its own identity, so a changed amount counts only within
  // the same record, never from the row that used to be in its place.
  Widget txTile(Data t, {bool last = false}) => KeyedSubtree(
      key: ValueKey('row-tx-${t['id']}'), child: _txTile(t, last));
  Widget _txTile(Data t, bool last) {
    final transfer = t['type'] == 'tr',
        income = t['type'] == 'in',
        color = transfer
            ? ReferencePalette.of(context).muted
            : income
                ? ReferencePalette.of(context).income
                : ReferencePalette.of(context).expense;
    return InkWell(
        onTap: () => transactionForm(existing: t),
        onLongPress: () => transactionActions(t),
        child: Container(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
            decoration: BoxDecoration(
                border: last
                    ? null
                    : Border(
                        bottom:
                            BorderSide(color: ReferenceStyle.line(context)))),
            child: Row(children: [
              Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                      color: transfer
                          ? ReferencePalette.of(context).color('s3')
                          : referenceCategoryColors[
                                  '${t['cat']}'.runes.fold(0, (a, c) => a + c) %
                                      8]
                              .withAlpha(0x22),
                      borderRadius: BorderRadius.circular(10)),
                  child: DisplayText(
                      transfer ? '⇄' : catIcon('${t['cat']}', '${t['type']}'),
                      style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          fontFamilyFallback: walletFontFallback))),
              const SizedBox(width: 10),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    DisplayText(
                        transfer
                            ? '${tr('من', 'From')} ${isolateText(aName(t['acc']))} ${tr('إلى حساب', 'to')} ${isolateText(aName(t['to']))}'
                            : catName('${t['cat']}'),
                        style: const TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w700)),
                    DisplayText(
                        [
                          if ('${t['note'] ?? ''}'.isNotEmpty)
                            isolateText('${t['note']}'),
                          transfer
                              ? tr('تحويل', 'Transfer')
                              : isolateText(aName(t['acc'])),
                          if ('${t['tm'] ?? ''}'.isNotEmpty)
                            isolateText('${t['tm']}')
                        ].join(' · '),
                        style: TextStyle(
                            fontSize: 11,
                            color: ReferencePalette.of(context).muted)),
                    if (income && t['incomeMonthOffset'] == 1)
                      DisplayText(
                          tr('يُحتسب ضمن إيراد ', 'Income for ') +
                              monthLabel(
                                  addMonths('${t['date']}', 1).substring(0, 7)),
                          style: TextStyle(
                              fontSize: 10.5,
                              color: ReferencePalette.of(context).muted))
                  ])),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                ReferenceMoneyText(
                    '${income ? '+' : ''}${fmt((income || transfer ? 1 : -1) * n(t['amt']), t['cur'])}',
                    style: TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w700, color: color)),
                // A foreign-currency entry also shows its value in the main
                // display currency, at the rate saved with the entry (the
                // same value the day net and the totals use).
                if (baseEquivalent(t) case final value?)
                  ReferenceMoneyText(
                      '≈ ${fmt((income || transfer ? 1 : -1) * value)}',
                      key: ValueKey('tx-base-${t['id']}'),
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: ReferencePalette.of(context).muted))
              ])
            ])));
  }

  /// Value of [t] in the main display currency when it was entered in
  /// another one; null for main-currency entries or a missing rate.
  double? baseEquivalent(Data t) {
    if ('${t['cur'] ?? w.base}' == w.base) return null;
    try {
      final value = w.txBase(t);
      return value.isFinite ? value : null;
    } catch (_) {
      return null;
    }
  }

  List<Widget> transactionGroups(List<Data> list, {bool header = true}) {
    final groups = <String, List<Data>>{};
    for (final t in list) {
      groups.putIfAbsent('${t['date']}', () => []).add(t);
    }
    return [
      for (final e in groups.entries) ...[
        if (header)
          Builder(builder: (c) {
            double net = 0;
            bool missing = false;
            for (final t in e.value) {
              if (t['type'] == 'tr' || adj(t)) continue;
              try {
                net += (t['type'] == 'in' ? 1 : -1) * w.txBase(t);
              } catch (_) {
                missing = true;
              }
            }
            return Container(
                padding:
                    const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                decoration: BoxDecoration(
                    // In dark mode the light-mode tint (a dark teal at 65 %)
                    // was barely different from the card, so the day strip
                    // uses a clearer tint of the theme colour there.
                    gradient: LinearGradient(
                        colors: ReferencePalette.of(context).dark
                            ? [
                                Color.alphaBlend(
                                    ReferencePalette.of(context)
                                        .primary
                                        .withValues(alpha: .30),
                                    ReferenceStyle.surface(context)),
                                Color.alphaBlend(
                                    ReferencePalette.of(context)
                                        .primary
                                        .withValues(alpha: .10),
                                    ReferenceStyle.surface(context))
                              ]
                            : [
                                ReferencePalette.of(context)
                                    .primarySoft
                                    .withValues(alpha: .65),
                                ReferenceStyle.surface(context)
                              ]),
                    border: BorderDirectional(
                        start: BorderSide(
                            color: ReferencePalette.of(context).primary,
                            width: 3))),
                child: Row(children: [
                  Expanded(child: dayLabel(e.key, weight: FontWeight.w700)),
                  Column(children: [
                    DisplayText(tr('صافي اليوم', 'Day net'),
                        style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: ReferencePalette.of(context).muted)),
                    ReferenceMoneyText(
                        missing ? '—' : '${net > 0 ? '+' : ''}${fmt(net)}',
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: net < 0
                                ? ReferencePalette.of(context).expense
                                : ReferencePalette.of(context).income))
                  ])
                ]));
          }),
        for (final t in e.value) txTile(t, last: identical(t, list.last))
      ],
      if (list.isEmpty)
        empty('لا توجد حركات للفترة', 'No transactions in this period',
            action: '+ إضافة حركة',
            actionEn: '+ Add transaction',
            onAction: () => transactionForm())
    ];
  }

  List<Widget> txPage() {
    final range = selectedRange(report: false),
        from = '${range['from']}',
        to = '${range['to']}',
        cat = '${txOptions['cat'] ?? ''}';
    final listOptions = {
      ...txOptions,
      'type': filter,
      'acc': accFilter,
      'cat': cat,
      'query': query
    };
    final list = w.filteredTransactions(from, to, options: listOptions);
    // Long lists are shown progressively (see the loader at the end); a new
    // period or filter starts from the first page again. A page always ends
    // at the end of a day so day totals stay whole.
    final limitKey = '$from|$to|$filter|$accFilter|$query|${jsonEncode(txOptions)}';
    if (limitKey != txLimitKey) {
      txLimitKey = limitKey;
      txLimit = _HomeState.txPageSize;
    }
    var shown = list;
    if (list.length > txLimit) {
      var end = txLimit;
      final lastDay = '${list[end - 1]['date']}';
      while (end < list.length && '${list[end]['date']}' == lastDay) end++;
      shown = list.sublist(0, end);
    }
    // Income counts in the month it is reported in, like the reports: an
    // income set to "next month" leaves this period and one from the month
    // before joins it. The list below still shows entries by their date.
    final wideFrom = from.startsWith('0001')
        ? from
        : '${addMonths(from, -1).substring(0, 7)}-01';
    // Period totals are kept until the data or the filters change, instead
    // of being added up again on every rebuild of the page.
    final q = w.remember('txq|$wideFrom|$limitKey', () {
      final recognized = wideFrom == from
          ? list
          : w.filteredTransactions(wideFrom, to, options: listOptions);
      double income = 0, expense = 0;
      bool invalid = false;
      for (final t in recognized) {
        if (t['type'] != 'in' || adj(t)) continue;
        final at = w.incomeDate(t);
        if (at.compareTo(from) < 0 || at.compareTo(to) > 0) continue;
        try {
          income += w.txBase(t);
        } catch (_) {
          invalid = true;
        }
      }
      for (final t in list) {
        if (t['type'] == 'tr' || t['type'] == 'in' || adj(t)) continue;
        try {
          expense += w.txBase(t);
        } catch (_) {
          invalid = true;
        }
      }
      return <String, Object?>{'i': income, 'o': expense, 'invalid': invalid};
    }),
        cash = w.cash(from, to,
            accounts: accFilter.isEmpty ? [] : [accFilter],
            future: true,
            includeSavings: txOptions['accountLedger'] == 1,
            incomePeriod: txOptions['incomePeriod'] == 1);
    final ledger =
        txOptions['accountLedger'] == 1 ? w.account(accFilter) : null;
    final ledgerRow = ledger == null
        ? null
        : rows(cash['rows'])
            .where((r) => r['a']['id'] == ledger['id'])
            .firstOrNull;
    final adjustOnly = txOptions['cashFlow'] == 'adjust';
    double receipts = 0, payments = 0, ledgerAdjustment = 0;
    if (ledger != null) {
      for (final t in list) {
        final delta = (t['acc'] == accFilter
                ? (t['type'] == 'in' ? n(t['av']) : -n(t['av']))
                : 0.0) +
            (t['type'] == 'tr' && t['to'] == accFilter ? n(t['amt2']) : 0.0);
        if (t['recon'] != null) ledgerAdjustment += delta;
        if (t['recon'] == null || adjustOnly) {
          if (delta > 0) {
            receipts += delta;
          } else {
            payments -= delta;
          }
        }
      }
    }
    final ledgerNet = receipts - payments + (adjustOnly ? 0 : ledgerAdjustment);
    final upcoming = txOptions['period'] == 'm' || txOptions['period'] == null
        // The nearest first, and under the same filters as the list.
        ? w.filteredTransactions(
            shiftDate(to.compareTo(today) > 0 ? to : today, 1), '9999-12-31',
            options: {...listOptions, 'sort': 'old'})
        : <Data>[];
    return [
      filterSlot(txFiltersOpen, transactionFilterCard),
      transactionHero(
          ledger: ledger,
          adjustOnly: adjustOnly,
          opening: ledger == null ? cash['open'] : ledgerRow?['open'] ?? 0,
          receipts: ledger == null
              ? (q['invalid'] == true ? null : q['i'])
              : receipts,
          payments: ledger == null
              ? (q['invalid'] == true ? null : q['o'])
              : payments,
          net: ledger == null
              ? (q['invalid'] == true ? null : n(q['i']) - n(q['o']))
              : ledgerNet,
          closing: ledger == null ? cash['close'] : ledgerRow?['close'] ?? 0,
          adjustment: ledgerAdjustment),
      const SizedBox(height: 10),
      ReferenceSegments(
          labels: [
            DisplayText(tr('🧾 الكل', '🧾 All')),
            DisplayText(tr('📥 إيراد', '📥 Income')),
            DisplayText(tr('📤 مصروف', '📤 Expense')),
            DisplayText(tr('⇄ تحويل', '⇄ Transfer'))
          ],
          selected: ['all', 'in', 'out', 'tr'].indexOf(filter),
          onChanged: (i) =>
              refreshView(() => filter = ['all', 'in', 'out', 'tr'][i])),
      const SizedBox(height: 10),
      ...activeTransactionFilters(),
      if (upcoming.isNotEmpty)
        ReferenceCard(
            child: Column(children: [
          sectionTitle(tr('⏳ حركات قادمة', '⏳ Upcoming transactions')),
          DisplayText(
              tr('لا تؤثر على الرصيد الحالي حتى يحل تاريخها',
                  'They do not affect the current balance until their date'),
              style: TextStyle(
                  fontSize: 11, color: ReferencePalette.of(context).muted)),
          for (final t in upcoming.take(15)) txTile(t)
        ])),
      ReferenceCard(child: Column(children: transactionGroups(shown))),
      if (shown.length < list.length)
        // Built only when it scrolls near the screen: then the next rows
        // are added, so long periods scroll smoothly.
        Builder(
            key: ValueKey('tx-more-${shown.length}'),
            builder: (context) {
              final at = txLimit;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted && txLimit == at) {
                  refreshView(() => txLimit += _HomeState.txPageSize);
                }
              });
              return const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(
                      child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2))));
            })
    ];
  }

  /// Rows of the transactions list shown so far; grows while scrolling.

  /// An ordinary entry on accounts still in use. Debts, gold, installments,
  /// adjustments and fees belong to their own records.
  bool copyable(Data t) {
    if (adj(t) ||
        ['lot', 'amortId', 'feeFor', 'peId'].any((k) => t[k] != null)) {
      return false;
    }
    final from = w.account(t['acc']), to = w.account(t['to']);
    if (from == null || from['arch'] == 1) return false;
    return t['type'] == 'tr'
        ? w.liquid(from) && to != null && w.liquid(to) && to['arch'] != 1
        : w.liquid(from) || from['type'] == 'pre';
  }

  Future<void> transactionActions(Data t) async {
    await showModalBottomSheet(
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              ListTile(
                  title: DisplayText(
                      '${typeName(t['type'])} · ${fmt(n(t['amt']), t['cur'])}'),
                  subtitle: DisplayText('${t['date']}\n${t['note'] ?? ''}')),
              ListTile(
                  leading: const Icon(Icons.edit_outlined),
                  title: DisplayText(tr('تعديل', 'Edit')),
                  onTap: () {
                    Navigator.pop(ctx);
                    transactionForm(existing: t);
                  }),
              if (copyable(t))
                ListTile(
                    leading: const Icon(Icons.copy_outlined),
                    title: DisplayText(tr('تكرار بتاريخ اليوم', 'Repeat today')),
                    onTap: () {
                      Navigator.pop(ctx);
                      transactionForm(copy: t);
                    }),
              // A gold purchase means nothing without its piece.
              if (w.linked(t) && t['lot'] == null)
                ListTile(
                    leading: const Icon(Icons.link_off),
                    title: DisplayText(tr('فصل الارتباط', 'Unlink')),
                    onTap: () async {
                      Navigator.pop(ctx);
                      if (await confirm(
                          tr('فصل الحركة؟', 'Unlink transaction?'),
                          tr('ستصبح الحركة مستقلة عن سجلها المرتبط.',
                              'The transaction becomes independent of its linked record.'))) {
                        await change(() => w.unlink(t['id']));
                      }
                    }),
              ListTile(
                  leading: Icon(Icons.delete_outline,
                      color: ReferencePalette.of(context).expense),
                  title: DisplayText(tr('حذف', 'Delete')),
                  onTap: () async {
                    Navigator.pop(ctx);
                    if (await confirm(
                        tr('حذف الحركة؟', 'Delete transaction?'),
                        tr('يمكن التراجع بعد الحذف مباشرة.',
                            'You can undo immediately after deletion.'))) {
                      await change(() => w.removeTx(t['id']));
                    }
                  })
            ])));
  }
}
