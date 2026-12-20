part of 'main.dart';

// Accounts page, account panels and details, and debt actions. Split out of main.dart.
extension _AccountsPageSections on _HomeState {
  List<Widget> accountsPage() {
    final totals = <String, double>{}, saved = <String, double>{};
    for (final a in w.accounts.where(w.liquid)) {
      final c = '${a['cur']}';
      totals[c] = (totals[c] ?? 0) + w.balance(a) - w.reserved(a);
      saved[c] = (saved[c] ?? 0) + w.reserved(a);
    }
    final reserve = known(() => w.accounts
            .where(w.liquid)
            .fold(0.0, (v, a) => v + w.toBase(w.reserved(a), a['cur']))),
        actual = known(() => w.savings(today)),
        gold = known(() => w.accounts
            .where((a) => a['type'] == 'gold')
            .fold(0.0, (v, a) => v + w.goldValue(a, today))),
        total = known(() => w.accounts
            .where(w.liquid)
            .fold(0.0, (v, a) => v + w.toBase(w.balance(a), a['cur'])));
    // Currency totals in the green card: largest value first (compared in
    // the base currency), and a currency whose total is zero is not shown.
    // Gold stays last, on its own line below.
    double inBase(MapEntry<String, double> e) {
      try {
        return w.toBase(e.value, e.key);
      } catch (_) {
        return e.value;
      }
    }

    final currencyTotals = totals.entries
        .where((e) => e.value.abs() >= .005)
        .toList()
      ..sort((a, b) => inBase(b).compareTo(inBase(a)));
    final hasSavings = w.accounts.where(w.liquid).any((a) => w.reserved(a) > 0),
        hasCurrent = w.accounts
            .where(w.liquid)
            .any((a) => w.balance(a) - w.reserved(a) != 0),
        allSavings = hasSavings && !hasCurrent,
        mixed = hasSavings && hasCurrent;
    return [
      ReferenceCard(
          hero: true,
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            heroHeader(tr(
                allSavings
                    ? 'المبالغ المجنبة للادخار'
                    : 'إجمالي النقدية والبنوك',
                allSavings ? 'Reserved savings' : 'Cash and bank accounts')),
            heroAmount(allSavings ? money(reserve) : safeMoney(w.available),
                bottom: 0),
            if (mixed)
              heroTotal(tr('المبالغ المجنبة للادخار', 'Reserved savings'),
                  money(reserve)),
            if (hasSavings && (!allSavings || n(gold) > 0))
              heroTotal(tr('إجمالي المدخرات الفعلية', 'Actual savings total'),
                  money(actual)),
            if (mixed || (n(gold) > 0 && !allSavings))
              heroTotal(
                  tr(
                      n(gold) > 0
                          ? 'إجمالي الحسابات والذهب'
                          : 'إجمالي الحسابات',
                      n(gold) > 0
                          ? 'Total accounts and gold'
                          : 'Total accounts'),
                  total == null || gold == null ? '—' : money(total + gold)),
            if (totals.length > 1 && currencyTotals.isNotEmpty)
              Row(children: [
                for (final e in currencyTotals)
                  Expanded(
                      key: ValueKey('acc-hero-cur-${e.key}'),
                      child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: smallMetric('',
                              '${OriginalData.values['flags'][e.key] ?? ''} ${fmt(e.value, e.key)}')))
              ]),
            if (n(gold) > 0)
              Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: smallMetric(
                      tr('🥇 قيمة الذهب التقديرية', '🥇 Estimated gold value'),
                      money(gold),
                      labelWeight: FontWeight.w400,
                      valueSize: 12.5,
                      valueWeight: FontWeight.w700))
          ])),
      ReferenceSegments(
          fontSize: 12,
          labels: [
            DisplayText(tr('🏦 الحسابات', '🏦 Accounts')),
            DisplayText(tr('🎯 الأهداف', '🎯 Goals')),
            DisplayText(tr('🥇 الذهب', '🥇 Gold'))
          ],
          selected: accTab,
          onChanged: (i) => refreshView(() => accTab = i)),
      const SizedBox(height: 10),
      if (accTab == 0) ...[
        sectionTitle(tr('الحسابات حسب العملة', 'Accounts by currency'),
            action: tr('+ حساب', '+ Account'), onPressed: () => accountForm()),
        ...currencyGroups(),
        if (w.accounts.any((a) => a['arch'] == 1))
          SwitchListTile(
              title: DisplayText(tr('إظهار المؤرشف', 'Show archived')),
              value: archived,
              onChanged: (v) => refreshView(() => archived = v))
      ],
      if (accTab == 1) ...goals(),
      if (accTab == 2) ...goldPage()
    ];
  }

  List<Widget> currencyGroups() {
    final grouped = <String, List<Data>>{};
    for (final a in sortedAccounts()) {
      grouped.putIfAbsent('${a['cur']}', () => []).add(a);
    }
    return [
      for (final group in grouped.entries)
        ReferenceCard(
            padding: const EdgeInsets.all(13),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (grouped.length > 1)
                    Row(children: [
                      Expanded(
                          child: DisplayText(
                              '${OriginalData.values['flags'][group.key] ?? ''} ${en ? group.key : OriginalData.values['currencies'][group.key]?[0] ?? group.key}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 15, fontWeight: FontWeight.w800))),
                      ReferenceMoneyText(symbol(group.key),
                          style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: ReferencePalette.of(context).muted))
                    ]),
                  if (grouped.length > 1)
                    Divider(height: 10, color: ReferenceStyle.line(context)),
                  if (group.value.any((a) => w.reserved(a) > 0))
                    // Numbers only: the currency is in the group heading.
                    purposeTotals(
                        plain(
                            group.value.fold(0.0,
                                (v, a) => v + w.balance(a) - w.reserved(a)),
                            group.key),
                        plain(group.value.fold(0.0, (v, a) => v + w.reserved(a)),
                            group.key)),
                  for (final a in group.value) accountPanel(a)
                ]))
    ];
  }

  Widget purposeTotals(String available, String reserved) =>
      LayoutBuilder(builder: (context, box) {
        double width(String label, String value) {
          final lp = TextPainter(
                  text: TextSpan(
                      text: label,
                      style:
                          const TextStyle(fontFamily: 'Cairo', fontSize: 11)),
                  textDirection: TextDirection.rtl)
                ..layout(),
              mp = TextPainter(
                  text: TextSpan(
                      text: value,
                      style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 14,
                          fontWeight: FontWeight.w800)),
                  textDirection: TextDirection.ltr)
                ..layout();
          return (lp.width + mp.width + 8) *
                  MediaQuery.textScalerOf(context).scale(1) +
              22;
        }

        final a = tr('متاح', 'Available'),
            b = tr('مجنب للادخار', 'Reserved savings'),
            aw = width(a, available),
            bw = width(b, reserved),
            together = aw + bw + 8 <= box.maxWidth,
            extra = together ? (box.maxWidth - aw - bw - 8) / 2 : 0.0;
        return Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              SizedBox(
                  width: together ? aw + extra : box.maxWidth,
                  child: purposeTotal(a, available)),
              SizedBox(
                  width: together ? bw + extra : box.maxWidth,
                  child: purposeTotal(b, reserved))
            ]));
      });

  Widget accountPanel(Data a) => KeyedSubtree(
      key: ValueKey('row-acc-${a['id']}'), child: _accountPanel(a));
  Widget _accountPanel(Data a) {
    final bal = w.balance(a),
        reserved = w.reserved(a),
        first = '$monthNow-01',
        before =
            dateKey(DateTime.parse(first).subtract(const Duration(days: 1)));
    // Same figures for every account card, so one cash() call per build.
    final flow = rows(w.cash(first, today,
                includeSavings: true, incomePeriod: true)['rows'])
        .where((r) => r['a']['id'] == a['id'])
        .firstOrNull;
    final incoming = n(flow?['in']),
        outgoing = n(flow?['out']),
        adjustments = n(flow?['adjust']),
        deferred = n(flow?['deferred']);
    final hasAdjustments = w.list('rcn').any((r) =>
            r['acc'] == a['id'] &&
            '${r['date']}'.compareTo(first) >= 0 &&
            '${r['date']}'.compareTo(today) <= 0) ||
        w.txView.any((t) =>
            t['recon'] != null &&
            t['acc'] == a['id'] &&
            '${t['date']}'.compareTo(first) >= 0 &&
            '${t['date']}'.compareTo(today) <= 0);
    return InkWell(
        onTap: () => refreshView(() {
              detail = '${a['id']}';
              statementAll = false;
              month = monthNow;
            }),
        child: Container(
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
                color: ReferenceStyle.panel(context),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: ReferenceStyle.line(context))),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    ReferenceAccountIcon(a, size: 36),
                    const SizedBox(width: 8),
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Text('${a['name']}',
                              style: const TextStyle(
                                  fontSize: 15, fontWeight: FontWeight.w700)),
                          DisplayText(
                              '${typeName('${a['type']}')} · ${symbol('${a['cur']}')}',
                              style: TextStyle(
                                  fontSize: 11,
                                  color: ReferencePalette.of(context).muted))
                        ])),
                    Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          DisplayText(tr('الرصيد الحالي', 'Current balance'),
                              style: TextStyle(
                                  fontSize: 11,
                                  color: ReferencePalette.of(context).muted)),
                          DisplayText(plain(bal, a['cur']),
                              style: const TextStyle(
                                  fontSize: 17, fontWeight: FontWeight.w800)),
                        ])
                  ]),
                  if (reserved > 0)
                    purposeTotals(plain(bal - reserved, a['cur']),
                        plain(reserved, a['cur'])),
                  if (incoming + outgoing > 0) const SizedBox(height: 11),
                  if (incoming + outgoing > 0)
                    Row(children: [
                          if (incoming > 0)
                            Expanded(
                                flex: max(1, incoming.round()),
                                child: Container(
                                    height: 6,
                                    decoration: BoxDecoration(
                                        color: ReferencePalette.of(context).income,
                                        borderRadius: BorderRadius.circular(99)))),
                          if (incoming > 0 && outgoing > 0)
                            const SizedBox(width: 3),
                          if (outgoing > 0)
                            Expanded(
                                flex: max(1, outgoing.round()),
                                child: Container(
                                    height: 6,
                                    decoration: BoxDecoration(
                                        color: ReferencePalette.of(context).expense,
                                        borderRadius: BorderRadius.circular(99))))
                        ]),
                  const SizedBox(height: 10),
                  Row(children: [
                    for (final pair in [
                      [
                        tr('بداية الشهر', 'Opening'),
                        flow == null ? w.balance(a, before) : n(flow['open']),
                        'open'
                      ],
                      [tr('مقبوضات', 'Receipts'), incoming, 'in'],
                      [tr('مدفوعات', 'Payments'), -outgoing, 'out'],
                      if (hasAdjustments)
                        [tr('تسويات', 'Adjustments'), adjustments, 'adjust'],
                      if (deferred != 0)
                        [tr('للشهر التالي', 'Next month'), deferred, 'deferred']
                    ])
                      Expanded(
                          child: InkWell(
                              key: ValueKey(
                                  'account-flow-${a['id']}-${pair[2]}'),
                              onTap: () =>
                                  accountFlowTransactions(a, '${pair[2]}'),
                              child: Column(children: [
                                DisplayText('${pair[0]}',
                                    style: TextStyle(
                                        fontSize: 11,
                                        color: ReferencePalette.of(context)
                                            .muted)),
                                DisplayText(
                                    '${(pair[0] == tr('مقبوضات', 'Receipts') || pair[0] == tr('تسويات', 'Adjustments')) && n(pair[1]) > 0 ? '+' : ''}${plain(pair[1], a['cur'])}',
                                    textDirection: TextDirection.ltr,
                                    style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color:
                                            pair[
                                                            0] ==
                                                        tr('تسويات',
                                                            'Adjustments') &&
                                                    adjustments < 0
                                                ? ReferencePalette.of(context)
                                                    .expense
                                                : pair[
                                                                0] ==
                                                            tr('مقبوضات',
                                                                'Receipts') ||
                                                        pair[
                                                                0] ==
                                                            tr('تسويات',
                                                                'Adjustments')
                                                    ? ReferencePalette.of(
                                                            context)
                                                        .income
                                                    : pair[
                                                                0] ==
                                                            tr('مدفوعات',
                                                                'Payments')
                                                        ? ReferencePalette.of(
                                                                context)
                                                            .expense
                                                        : null))
                              ])))
                  ])
                ])));
  }

  List<Widget> accountDetail() {
    final a = w.account(detail);
    if (a == null) return [];
    final end = dateKey(DateTime(int.parse(month.substring(0, 4)),
            int.parse(month.substring(5, 7)) + 1, 0)),
        statement = w.statement(a, '$month-01', end, all: statementAll),
        entries = rows(statement['per']),
        sign = a['type'] == 'acr' ? -1.0 : 1.0,
        colors = ReferencePalette.of(context);
    final groups = <String, List<Data>>{};
    for (final e in entries.reversed) {
      (groups['${e['t']['date']}'] ??= []).add(e);
    }
    return [
      ReferenceCard(
          key: const Key('account-hero'),
          hero: true,
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            heroHeader('${a['name']} · ${typeName(a['type'])}',
                currencySymbol('${a['cur']}', english: en) == '${a['cur']}'
                    ? '${a['cur']}'
                    : '${a['cur']} · ${symbol('${a['cur']}')}'),
            heroAmount(fmt(w.balance(a) * sign, a['cur']),
                negative: w.balance(a) * sign < 0),
            heroTiles([
              [
                tr('أول الفترة', 'Opening'),
                fmt(n(statement['open']) * sign, a['cur'])
              ],
              [
                tr('آخر الفترة', 'Closing'),
                fmt(n(statement['end']) * sign, a['cur'])
              ],
              [
                tr('صافي الحركة', 'Net change'),
                fmt((n(statement['end']) - n(statement['open'])) * sign,
                    a['cur'])
              ]
            ]),
            if (w.liquid(a) && w.reserved(a) > 0)
              heroRow(tr('المبلغ المجنب للادخار', 'Reserved savings'),
                  fmt(w.reserved(a), a['cur']))
          ])),
      ReferenceSegments(
          fontSize: 14,
          labels: [
            DisplayText(tr('شهر محدد', 'Selected month')),
            DisplayText(tr('كل الفترة', 'All time'))
          ],
          selected: statementAll ? 1 : 0,
          onChanged: (i) => refreshView(() => statementAll = i == 1)),
      const SizedBox(height: 12),
      if (!statementAll) monthPicker(),
      Row(children: [
        for (var i = 0; i < 2; i++) ...[
          if (i == 1) const SizedBox(width: 8),
          Expanded(
              child: ReferenceCard(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                DisplayText(
                    i == 0
                        ? tr(
                            a['type'] == 'pre'
                                ? 'تمويل'
                                : a['type'] == 'acr'
                                    ? 'تسويات'
                                    : 'واردات',
                            'Receipts')
                        : tr(
                            a['type'] == 'pre'
                                ? 'مستهلك'
                                : a['type'] == 'acr'
                                    ? 'مُثبَّت'
                                    : 'صادرات',
                            'Payments'),
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: colors.muted)),
                ReferenceMoneyText(
                    fmt(n(statement[i == 0 ? 'tin' : 'tout']), a['cur']),
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: i == 0 ? colors.income : colors.expense))
              ])))
        ]
      ]),
      ReferenceCard(
          child: Column(children: [
        if (entries.isEmpty)
          empty('لا حركات', 'No entries',
              action: '+ إضافة حركة',
              actionEn: '+ Add transaction',
              onAction: () => transactionForm()),
        for (final group in groups.entries) ...[
          Container(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
              decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [
                    colors.primarySoft.withValues(alpha: .65),
                    colors.surface
                  ]),
                  borderRadius: BorderRadius.circular(12),
                  border: BorderDirectional(
                      start: BorderSide(color: colors.primary, width: 3))),
              child: Row(children: [
                Expanded(child: dayLabel(group.key, weight: FontWeight.w800)),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  DisplayText(tr('صافي اليوم', 'Day net'),
                      style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: colors.muted)),
                  ReferenceMoneyText(
                      fmt(group.value.fold(0.0, (v, e) => v + n(e['d']) * sign),
                          a['cur']),
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: group.value.fold(
                                      0.0, (v, e) => v + n(e['d']) * sign) <
                                  0
                              ? colors.expense
                              : colors.income))
                ])
              ])),
          for (final e in group.value)
            InkWell(
                onTap: () => transactionForm(
                    existing: Map<String, dynamic>.from(e['t'])),
                onLongPress: () =>
                    transactionActions(Map<String, dynamic>.from(e['t'])),
                child: Container(
                    padding:
                        const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
                    decoration: BoxDecoration(
                        border:
                            Border(bottom: BorderSide(color: colors.border))),
                    child: Row(children: [
                      Container(
                          width: 36,
                          height: 36,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                              color: colors.panel,
                              borderRadius: BorderRadius.circular(10)),
                          child: e['t']['type'] == 'tr'
                              ? const Icon(Icons.swap_horiz, size: 18)
                              : DisplayText(
                                  catIcon(
                                      '${e['t']['cat']}', '${e['t']['type']}'),
                                  style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800))),
                      const SizedBox(width: 10),
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            DisplayText('${e['ds']}',
                                style: const TextStyle(
                                    fontSize: 14, fontWeight: FontWeight.w700)),
                            DisplayText(
                                '${e['t']['date']} ${e['t']['tm'] ?? ''}${'${e['t']['note'] ?? ''}'.isEmpty ? '' : ' · ${e['t']['note']}'}',
                                style: TextStyle(
                                    fontSize: 10.5, color: colors.muted))
                          ])),
                      const SizedBox(width: 8),
                      Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            ReferenceMoneyText(fmt(n(e['d']) * sign, a['cur']),
                                style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: n(e['d']) * sign > 0
                                        ? colors.income
                                        : colors.expense)),
                            ReferenceMoneyText(
                                '${tr(a['type'] == 'acr' ? 'المستحق' : 'الرصيد', 'Balance')} ${fmt(n(e['run']) * sign, a['cur'])}',
                                style: TextStyle(
                                    fontSize: 11, color: colors.muted))
                          ])
                    ])))
        ]
      ])),
      if (n(statement['fut']) > 0)
        DisplayText(
            tr('⏳ يتضمن الكشف حركات قادمة؛ لا تدخل في الرصيد الحالي إلا عند حلول تاريخها، ورصيد آخر الفترة متوقع.',
                '⏳ Upcoming entries affect the projected closing balance; current balances change when their dates arrive.'),
            style: TextStyle(fontSize: 11, color: colors.muted))
    ];
  }

  /// Debt actions used by the debt page buttons ('pay', 'edit', 'delete',
  /// 'history').
  Future<void> debtActions(Data d,
      {String? initialChoice, double? payAmount}) async {
    final choice = initialChoice;
    if (choice == 'history') {
      await openDebtPage(d);
    } else if (choice == 'edit') {
      await debtForm(d);
    } else if (choice == 'delete') {
      if (await confirm(
          tr('حذف الدين وحركاته؟', 'Delete loan and linked transactions?'),
          d['who'])) {
        await change(() {
          w.s['tx'] =
              w.transactions.where((t) => t['debtId'] != d['id']).toList();
          w.deleteRecord('debts', d['id']);
        });
      }
    } else if (choice == 'pay') {
      final r = await form(tr('تسجيل دفعة', 'Record payment'), [
        field('amt', 'المبلغ', 'Amount',
            number: true,
            value: (payAmount ??
                    w.nextDebtInstallment(d)?['left'] ??
                    (n(d['amt']) - n(d['paid']))) /
                100),
        field('acc', 'الحساب', 'Account', options: {
          '': tr('خارج حسابات المحفظة', 'Outside wallet accounts'),
          ...accountOptions(cashOnly: true)
        }),
        field('date', 'التاريخ', 'Date', value: today, type: 'date')
      ], initial: {
        'cur': d['cur']
      });
      if (r != null) {
        try {
          final v = amount(r['amt']);
          await change(() {
            if (r['acc'] == '') {
              w.recordExternalPayment(d, v, r['date']);
            } else {
              w.repay(d, v, r['acc'], r['date']);
            }
          });
        } catch (e) {
          message('$e', error: true);
        }
      }
    }
  }
}
