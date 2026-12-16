part of 'main.dart';

// Budget page and reports. Split out of main.dart.
extension _BudgetReportPageSections on _HomeState {
  List<Data> reportBuckets(Data range, Data q) {
    final from = '${range['from']}',
        to = '${range['to']}',
        fullTo = '${range['fullTo']}',
        start = DateTime.parse(from),
        end = DateTime.parse(to),
        fullDays = DateTime.parse(fullTo).difference(start).inDays + 1,
        days = end.difference(start).inDays + 1;
    if (days <= 0) return [];
    final count = fullDays > days && fullDays <= 62 ? fullDays : days,
        result = <Data>[];
    if (count <= 62) {
      for (var i = 0; i < count; i++) {
        final date = dateKey(start.add(Duration(days: i))), v = q['d'][date];
        result.add({
          'date': date,
          'label': int.parse(date.substring(8)).toString(),
          'i': n(v?['i']),
          'o': n(v?['o'])
        });
      }
    } else {
      final years = count > 1100;
      var cursor = from.substring(0, years ? 4 : 7);
      final last = to.substring(0, years ? 4 : 7);
      while (cursor.compareTo(last) <= 0) {
        var income = 0.0, out = 0.0;
        for (final entry in (q['d'] as Map).entries) {
          if ('${entry.key}'.startsWith(cursor)) {
            income += n(entry.value['i']);
            out += n(entry.value['o']);
          }
        }
        result.add({
          'date': cursor,
          'label': years
              ? cursor
              : DateFormat.MMM(en ? 'en' : 'ar')
                  .format(DateTime.parse('$cursor-15')),
          'i': income,
          'o': out
        });
        cursor = years
            ? '${int.parse(cursor) + 1}'
            : addMonths('$cursor-01', 1).substring(0, 7);
      }
    }
    return result;
  }

  List<Widget> budgetPage() {
    final total = w.budget(month),
        items = rows(total['items']),
        // Budget remaining: overspent items count as zero.
        remaining = total['remainingPositive'],
        overspent = n(total['overspent']),
        overItems = n(total['overspentItems']).toInt(),
        left = month == monthNow
            ? SpendingForecast.days(month) - DateTime.parse(today).day + 1
            : 0,
        percent = n(total['plan']) > 0 && total['spent'] != null
            ? n(total['spent']) / n(total['plan']) * 100
            : null;
    Widget value(String label, dynamic v, {Color? color}) => Expanded(
            child: Column(children: [
          DisplayText(label,
              style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: ReferencePalette.of(context).muted)),
          const SizedBox(height: 3),
          DisplayText(plain(v),
              style: TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w800, color: color))
        ]));
    return [
        ReferenceCard(
            key: const Key('budget-hero'),
            hero: true,
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  heroHeader(tr('المتبقي من الموازنة', 'Budget remaining'),
                      null, heroMonthChip()),
                  heroAmount(money(remaining)),
                  heroProgress(
                      n(percent) / 100,
                      n(percent) > 100
                          ? const Color(0xfff87171)
                          : n(percent) >= 80
                              ? const Color(0xfffb923c)
                              : const Color(0xfffde68a)),
                  heroTiles([
                    [tr('موازنة الشهر', 'Month budget'), money(total['plan'])],
                    [tr('المصروف', 'Spent'), money(total['spent'])],
                    [
                      tr('الاستهلاك', 'Used'),
                      percent == null ? '—' : '${percent.round()}%'
                    ]
                  ]),
                  if (left > 0)
                    heroRow(
                        tr('حصة كل يوم متبق', 'Share per remaining day'),
                        remaining == null
                            ? '—'
                            : fmt(moneyRound(
                                n(remaining) / left, w.base)),
                        note:
                            '${tr('المتبقي ÷', 'Remaining ÷')} $left ${tr('يومًا شاملة اليوم', 'days incl. today')}'),
                  // The excess of overspent items, shown apart: it is not
                  // taken from what is left in the other items.
                  if (overItems > 0)
                    heroRow(
                        overItems == 1
                            ? tr('تجاوز في بند واحد', 'Over budget in 1 item')
                            : '${tr('تجاوز في', 'Over budget in')} $overItems ${tr('بنود', 'items')}',
                        fmt(overspent),
                        warn: true,
                        note: tr('لا يُخصم من متبقي الموازنة',
                            'Not deducted from the budget remaining'))
                ])),
      ReferenceCard(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
              child: DisplayText(tr('بنود الموازنة', 'Budget items'),
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700))),
          DisplayText('${items.length}',
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: ReferencePalette.of(context).muted))
        ]),
        const SizedBox(height: 8),
        DisplayText(
            '${tr('القيم حسب خيارات الاحتساب أدناه', 'Values follow the calculation options below')} · ${symbol(w.base)}',
            style: TextStyle(
                fontSize: 10, color: ReferencePalette.of(context).muted)),
        if (items.isEmpty) ...[
          empty('ابدأ موازنتك', 'Start your budget'),
          ReferenceButton(
              primary: true,
              onPressed: () => budgetForm(),
              child: DisplayText(tr('إنشاء موازنة', 'Create budget')))
        ],
        for (final r in items)
          Builder(builder: (c) {
            final b = Map<String, dynamic>.from(r['b']),
                status = r['status'],
                color = status == 'over'
                    ? ReferencePalette.of(context).expense
                    : ['ahead', 'near'].contains(status)
                        ? ReferencePalette.of(context).gold
                        : ReferencePalette.of(context).income;
            final label = r['fxMissing'] == true
                ? '—'
                : status == 'over'
                    ? tr('⛔ تجاوز', '⛔ Over')
                    : n(r['remaining']) == 0
                        ? b['fixed'] == true || b['fixed'] == 1
                            ? tr('✓ مكتمل', '✓ Complete')
                            : tr('✓ بلغ الحد', '✓ At limit')
                        : status == 'ahead'
                            ? tr('⚠ أسرع من المعدل', '⚠ Ahead of pace')
                            : status == 'near'
                                ? tr('⚠ قارب الحد', '⚠ Near limit')
                                : tr('✓ ضمن الحد', '✓ On track');
            return InkWell(
                onTap: () => budgetForm(b),
                child: Container(
                    margin: const EdgeInsets.only(top: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                        border: Border.all(color: ReferenceStyle.line(context)),
                        borderRadius: BorderRadius.circular(12)),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(children: [
                            Container(
                                width: 34,
                                height: 34,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                    color: ReferencePalette.of(context).panel,
                                    borderRadius: BorderRadius.circular(11)),
                                child: DisplayText(
                                    catIcon('${b['cat']}', 'out'),
                                    style: const TextStyle(fontSize: 18))),
                            const SizedBox(width: 7),
                            Expanded(
                                child: DisplayText(catName('${b['cat']}'),
                                    style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700))),
                            Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 9, vertical: 2),
                                decoration: BoxDecoration(
                                    color: status == 'over'
                                        ? ReferencePalette.of(context)
                                            .expenseSoft
                                        : status == 'under' || status == 'ok'
                                            ? ReferencePalette.of(context)
                                                .incomeSoft
                                            : ReferencePalette.of(context)
                                                .goldSoft,
                                    borderRadius: BorderRadius.circular(99)),
                                child: DisplayText(label,
                                    style: TextStyle(
                                        fontSize: 10,
                                        color: color,
                                        fontWeight: FontWeight.w800)))
                          ]),
                          const SizedBox(height: 11),
                          ReferenceProgress(
                              value: (n(r['pct']) / 100).clamp(0.0, 1.0),
                              minHeight: 8,
                              color: color,
                              backgroundColor:
                                  ReferencePalette.of(context).color('s3')),
                          const SizedBox(height: 8),
                          Row(children: [
                            value(tr('الفعلي', 'Actual'), r['spent']),
                            value(tr('المخطط', 'Planned'), r['plan']),
                            if (r['exPlan'] == null || n(r['exPlan']) > 0)
                              value(
                                  tr('المصروف المقدم', 'Prepaid'), r['exPlan']),
                            value(tr('المتبقي', 'Remaining'), r['remaining'],
                                color: n(r['remaining']) < 0
                                    ? ReferencePalette.of(context).expense
                                    : ReferencePalette.of(context).income)
                          ]),
                          if (month == monthNow)
                            Container(
                                margin: const EdgeInsets.only(top: 8),
                                padding: const EdgeInsets.only(top: 7),
                                foregroundDecoration: ReferenceDashedTop(
                                    color: ReferencePalette.of(context).border),
                                child: Row(children: [
                                  Expanded(
                                      child: DisplayText(
                                          tr('المتوقع بنهاية الشهر',
                                              'Projected month-end'),
                                          style: TextStyle(
                                              fontSize: 11,
                                              color:
                                                  ReferencePalette.of(context)
                                                      .muted))),
                                  Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        ReferenceMoneyText(plain(r['forecast']),
                                            style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                                color: n(r['forecast']) >
                                                        n(r['plan'])
                                                    ? ReferencePalette.of(
                                                            context)
                                                        .expense
                                                    : ReferencePalette.of(
                                                            context)
                                                        .text)),
                                        // A percentage of nothing reads
                                        // as "- · 0%": show it only with a
                                        // real projection.
                                        if (n(r['plan']) > 0 &&
                                            r['forecast'] != null &&
                                            n(r['forecast']) > 0) ...[
                                          const DisplayText(' · ',
                                              style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700)),
                                          DisplayText(
                                              '${(n(r['forecast']) / n(r['plan']) * 100).round()}%',
                                              textDirection: TextDirection.ltr,
                                              style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w500,
                                                  color: n(r['forecast']) >
                                                          n(r['plan'])
                                                      ? ReferencePalette.of(
                                                              context)
                                                          .expense
                                                      : ReferencePalette.of(
                                                              context)
                                                          .muted))
                                        ]
                                      ])
                                ])),
                          if (r['daily'] == true)
                            Row(children: [
                              Expanded(
                                  child: DisplayText(
                                      '${tr('الحد اليومي', 'Daily limit')}: ${fmt(n(b['amt']), b['cur'])}',
                                      style: TextStyle(
                                          fontSize: 11.5,
                                          color: ReferencePalette.of(context)
                                              .muted))),
                              if (month == monthNow)
                                DisplayText(
                                    '${tr('صرفت اليوم', 'Spent today')}: ${money(r['todaySpent'])}',
                                    style: TextStyle(
                                        fontSize: 11.5,
                                        color:
                                            ReferencePalette.of(context).muted))
                            ]),
                          Container(
                              margin: const EdgeInsets.only(top: 6),
                              padding: const EdgeInsets.only(top: 7),
                              foregroundDecoration: ReferenceDashedTop(
                                  color: ReferencePalette.of(context).border),
                              child: Row(children: [
                                Expanded(
                                    child: DisplayText(
                                        r['daily'] == true
                                            ? tr('يومية', 'Daily')
                                            : r['fixed'] == true
                                                ? tr('شهرية ثابتة',
                                                    'Fixed monthly')
                                                : tr('شهرية', 'Monthly'),
                                        style: TextStyle(
                                            fontSize: 11.5,
                                            color: ReferencePalette.of(context)
                                                .muted))),
                                ReferenceButton(
                                    onPressed: () =>
                                        budgetTransactions('${b['cat']}'),
                                    child: DisplayText(
                                        tr('الحركات', 'Transactions')))
                              ]))
                        ])));
          })
      ])),
      if ((total['other'] as Map).isNotEmpty)
        ReferenceCard(
            child: Column(children: [
          sectionTitle(
              tr('مصروفات خارج الموازنة', 'Spending outside the budget')),
          for (final e in (total['other'] as Map).entries)
            Row(children: [
              Expanded(
                  child: DisplayText(
                      '${catIcon('${e.key}', 'out')} ${catName('${e.key}')}')),
              DisplayText(plain(e.value)),
              TextButton(
                  onPressed: () => budgetForm(
                      {'cat': e.key, 'amt': 0, 'cur': w.base, 'per': 'm'}),
                  child: DisplayText(tr('+ موازنة', '+ Budget')))
            ]),
          kv(tr('إجمالي المصروف الفعلي', 'Total actual spending'),
              money(total['allSpend']),
              valueOnLeft: true)
        ])),
      ReferenceCard(
          child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: DisplayText(tr('خيارات الاحتساب', 'Calculation options'),
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w700)),
              children: [
            SwitchListTile(
                title: DisplayText(tr(
                    'استبعاد البنود المدفوعة مقدمًا', 'Exclude prepaid items')),
                subtitle: DisplayText(tr(
                    'يُستبعد نصيب الشهر من المصروف المقدم، بما يشمل الأقساط التي لم يحن موعدها.',
                    'Excludes this month’s share, including installments not yet due.')),
                value: w.s['bc']?['ex'] == 1,
                onChanged: (v) =>
                    change(() => w.s['bc'] = {...?w.s['bc'], 'ex': v ? 1 : 0})),
            SwitchListTile(
                title: DisplayText(tr('المتبقي من الشهر للبنود اليومية',
                    'Remaining month for daily items')),
                value: w.s['bc']?['dm'] == 1,
                onChanged: (v) =>
                    change(() => w.s['bc'] = {...?w.s['bc'], 'dm': v ? 1 : 0}))
          ]))
    ];
  }

  Widget referenceComparison(String label, dynamic current, dynamic previous) {
    final color = label == tr('المصروفات', 'Expenses')
        ? ReferencePalette.of(context).expense
        : label == tr('الإيرادات', 'Income')
            ? ReferencePalette.of(context).income
            : ReferencePalette.of(context).primary;
    final scale = max(1.0, max(n(current).abs(), n(previous).abs()));
    return Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
            border:
                Border(top: BorderSide(color: ReferenceStyle.line(context)))),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          DisplayText(label,
              style:
                  const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          const SizedBox(height: 7),
          for (final row in [
            [tr('الحالية', 'Current'), current],
            [tr('السابقة', 'Previous'), previous]
          ])
            Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Row(children: [
                  SizedBox(
                      width: 52,
                      child: DisplayText('${row[0]}',
                          style: TextStyle(
                              fontSize: 12,
                              color: ReferencePalette.of(context).muted,
                              fontWeight: FontWeight.w600))),
                  Expanded(
                      child: ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: ReferenceProgress(
                              value: (n(row[1]).abs() / scale).clamp(.02, 1),
                              minHeight: 6,
                              color: row[0] == tr('الحالية', 'Current')
                                  ? color
                                  : color.withOpacity(.5),
                              backgroundColor: ReferenceStyle.panel(context)))),
                  const SizedBox(width: 8),
                  DisplayText(reportNumber(row[1]),
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w700))
                ]))
        ]));
  }

  List<Widget> reports() {
    final range = selectedRange(report: true),
        from = '${range['from']}',
        to = '${range['to']}',
        accounts = List<String>.from(reportOptions['accs'] ?? []),
        cats = List<String>.from(reportOptions['cats'] ?? []),
        curs = List<String>.from(reportOptions['curs'] ?? []),
        arch = reportOptions['archived'] != false;
    final q = w.query(from, to,
            accounts: accounts,
            categories: cats,
            currencies: curs,
            archived: arch),
        cash = w.cash(from, to,
            accounts: accounts, currencies: curs, archived: arch),
        bad = q['invalid'] == true,
        income = bad ? null : n(q['i']),
        expense = bad ? null : n(q['o']),
        net = bad ? null : n(q['i']) - n(q['o']),
        elapsed = n(range['eff']),
        ratio = income != null && income > 0 ? net! / income * 100 : null;
    final txs = rows(q['all']),
        outTx = txs.where((t) => t['type'] == 'out').toList()
          ..sort((a, b) => w.txBase(b).compareTo(w.txBase(a))),
        inTx = txs.where((t) => t['type'] == 'in').toList();
    Widget amountRow(String label, dynamic v, {Color? color}) =>
        referenceReportRow(label, v, color: color);
    Widget breakdown(Map data, double total, {bool income = false}) {
      final entries = data.entries.toList()
        ..sort((a, b) => n(b.value).compareTo(n(a.value)));
      final largest = entries.isEmpty ? 1.0 : n(entries.first.value);
      return Column(children: [
        for (var i = 0; i < entries.length; i++)
          Builder(builder: (ctx) {
            final e = entries[i], color = referenceCategoryColors[i % 8];
            return InkWell(
                onTap: () => drillTransactions(
                    type: income ? 'in' : 'out', category: '${e.key}'),
                child: Container(
                    padding:
                        const EdgeInsets.symmetric(vertical: 9, horizontal: 2),
                    decoration: BoxDecoration(
                        border: Border(
                            bottom: BorderSide(
                                color: ReferencePalette.of(ctx).border))),
                    child: Column(children: [
                      Row(children: [
                        Container(
                            key: ValueKey('category-dot-${e.key}'),
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                                color: color, shape: BoxShape.circle)),
                        const SizedBox(width: 8),
                        Expanded(
                            child: DisplayText(
                                '${catIcon('${e.key}', income ? 'in' : 'out')} ${catName('${e.key}')}',
                                style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700))),
                        ReferenceMoneyText(plain(e.value),
                            style: const TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w800)),
                        const SizedBox(width: 12),
                        DisplayText(
                            total > 0
                                ? '${(n(e.value) / total * 100).round()}%'
                                : '—',
                            style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: ReferencePalette.of(ctx).muted))
                      ]),
                      const SizedBox(height: 5),
                      ReferenceProgress(
                          value: largest > 0
                              ? (n(e.value) / largest).clamp(0, 1)
                              : 0,
                          minHeight: 6,
                          color: color,
                          backgroundColor: ReferencePalette.of(ctx).color('s3'))
                    ])));
          })
      ]);
    }

    // Report tabs sit under the green card, like the other pages.
    final reportTabs = ReferenceSegments(
          labels: [
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              const ReferenceReportIcon(0),
              const SizedBox(width: 4),
              Flexible(
                  child: DisplayText(tr('الملخص', 'Summary'),
                      maxLines: 1, overflow: TextOverflow.ellipsis))
            ]),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              const ReferenceReportIcon(1),
              const SizedBox(width: 4),
              Flexible(
                  child: DisplayText(tr('التدفقات', 'Cash flows'),
                      maxLines: 1, overflow: TextOverflow.ellipsis))
            ]),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              const ReferenceReportIcon(2),
              const SizedBox(width: 4),
              Flexible(
                  child: DisplayText(tr('المركز المالي', 'Position'),
                      maxLines: 1, overflow: TextOverflow.ellipsis))
            ])
          ],
          selected: reportTab,
          onChanged: (i) => refreshView(() => reportTab = i));
    final result = <Widget>[filterSlot(reportFiltersOpen, reportFilterCard)];
    final heroAt = result.length;
    if (reportTab == 0) {
      final daily = Map<String, dynamic>.from(q['d']),
          days = daily.entries.where((e) => n(e.value['o']) > 0).toList()
            ..sort((a, b) => n(b.value['o']).compareTo(n(a.value['o']))),
          costCats = Map<String, dynamic>.from(q['c']),
          rankCats = costCats.entries.toList()
            ..sort((a, b) => n(b.value).compareTo(n(a.value))),
          avg = expense != null && elapsed > 0
              ? moneyRound(expense / elapsed, w.base)
              : null,
          spendingDays = days.length;
      result.add(ReferenceCard(
          hero: true,
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            heroHeader(
                tr('صافي الفترة', 'Period net'),
                null,
                heroMonthChip(label: reportPeriodLabel())),
            heroAmount(money(net), negative: (net ?? 0) < 0, bottom: 0),
            DisplayText(
                '${tr('نسبة فائض الإيرادات', 'Income surplus ratio')} ${percent(ratio)}',
                style: const TextStyle(fontSize: 12)),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                  child: InkWell(
                      onTap: () => drillTransactions(type: 'in'),
                      child: smallMetric(tr('الإيرادات', 'Income'),
                          income == null ? '—' : '+${plain(income)}'))),
              const SizedBox(width: 6),
              Expanded(
                  child: InkWell(
                      onTap: () => drillTransactions(type: 'out'),
                      child: smallMetric(tr('المصروفات', 'Expenses'),
                          reportNumber(expense == null ? null : -expense)))),
              const SizedBox(width: 6),
              Expanded(
                  child: InkWell(
                      onTap: () => refreshView(() => reportTab = 1),
                      child: smallMetric(
                          tr('السيولة آخر الفترة', 'Closing liquidity'),
                          plain(cash['close']))))
            ])
          ])));
      result.add(ReferenceCard(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        reportHeading(
            tr('الإيرادات مقابل المصروفات', 'Income versus expenses')),
        DisplayText(
            income != null && income > 0
                ? '${tr('المصروفات =', 'Expenses =')} ${(n(expense) / income * 100).round()}% ${tr('من الإيرادات', 'of income')}'
                : '—',
            style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: ReferencePalette.of(context).muted)),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
              flex: max(1, n(income).round()),
              child: Container(
                  height: 8,
                  decoration: BoxDecoration(
                      color: ReferencePalette.of(context).income,
                      borderRadius: const BorderRadiusDirectional.horizontal(
                          start: Radius.circular(8))))),
          Expanded(
              flex: max(1, n(expense).round()),
              child: Container(
                  height: 8,
                  decoration: BoxDecoration(
                      color: ReferencePalette.of(context).expense,
                      borderRadius: const BorderRadiusDirectional.horizontal(
                          end: Radius.circular(8)))))
        ]),
        const SizedBox(height: 6),
        Row(children: [
          DisplayText(
              '${tr('إيرادات', 'Income')} ${n(income) + n(expense) > 0 ? (n(income) / (n(income) + n(expense)) * 100).round() : 0}%',
              style: TextStyle(
                  fontSize: 11, color: ReferencePalette.of(context).income)),
          const Spacer(),
          DisplayText(
              '${tr('مصروفات', 'Expenses')} ${n(income) + n(expense) > 0 ? (n(expense) / (n(income) + n(expense)) * 100).round() : 0}%',
              style: TextStyle(
                  fontSize: 11, color: ReferencePalette.of(context).expense))
        ])
      ])));
      final metrics = [
        [
          tr('💰 نسبة فائض الإيرادات', '💰 Income surplus'),
          percent(ratio),
          ratio == null
              ? ''
              : ratio >= 20
                  ? tr('أداء ممتاز', 'Excellent')
                  : ratio >= 0
                      ? tr('يمكن تحسينه', 'Can improve')
                      : tr('إنفاق أعلى من الدخل', 'Spending exceeds income')
        ],
        [
          tr('📆 متوسط الإنفاق اليومي', '📆 Daily spending average'),
          plain(avg),
          '${tr('خلال', 'Over')} ${elapsed.toInt()} ${tr('يوم', 'days')}'
        ],
        [
          tr('🧾 عدد العمليات', '🧾 Transactions'),
          '${q['n']}',
          '${tr('دخل', 'Income')} ${inTx.length} · ${tr('صرف', 'Expense')} ${outTx.length}'
        ],
        [
          tr('🧮 متوسط المصروف', '🧮 Average expense'),
          plain(expense != null && outTx.isNotEmpty
              ? moneyRound(expense / outTx.length, w.base)
              : null),
          tr('للعملية الواحدة', 'Per transaction')
        ],
        [
          tr('🔥 أعلى يوم إنفاقًا', '🔥 Highest spending day'),
          days.isEmpty ? '—' : plain(days.first.value['o']),
          days.isEmpty ? '—' : days.first.key
        ],
        [
          tr('⬆️ أكبر مصروف', '⬆️ Largest expense'),
          outTx.isEmpty ? '—' : plain(w.txBase(outTx.first)),
          outTx.isEmpty ? '—' : catName('${outTx.first['cat']}')
        ]
      ];
      for (var i = 0; i < metrics.length; i += 2) {
        result.add(Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var j = i; j < min(i + 2, metrics.length); j++) ...[
            Expanded(
                child: InkWell(
                    key: ValueKey('report-metric-$j'),
                    onTap: j == 2
                        ? () => drillTransactions()
                        : j == 4 && days.isNotEmpty
                            ? () => drillTransactions(
                                type: 'out',
                                from: days.first.key,
                                to: days.first.key)
                            : j == 5 && outTx.isNotEmpty
                                ? () => drillTransactions(
                                    type: 'out',
                                    transactionId: '${outTx.first['id']}')
                                : null,
                    child: ReferenceCard(
                        radius: 14,
                        padding: const EdgeInsets.all(12),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(children: [
                                DisplayText(metrics[j][0].split(' ').first,
                                    style: TextStyle(
                                        fontSize: 15,
                                        height: 1.55,
                                        fontWeight: FontWeight.w600,
                                        color: ReferencePalette.of(context)
                                            .muted)),
                                const SizedBox(width: 6),
                                Expanded(
                                    child: DisplayText(
                                        metrics[j][0].substring(
                                            metrics[j][0].indexOf(' ') + 1),
                                        style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: ReferencePalette.of(context)
                                                .muted)))
                              ]),
                              DisplayText(metrics[j][1],
                                  textAlign:
                                      en ? TextAlign.left : TextAlign.right,
                                  style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800)),
                              DisplayText(metrics[j][2],
                                  style: TextStyle(
                                      fontSize: 11,
                                      color:
                                          ReferencePalette.of(context).muted))
                            ])))),
            if (j == i) const SizedBox(width: 10)
          ]
        ]));
      }
      result.add(smartInsightsCard(
          range: range,
          accounts: accounts,
          cats: cats,
          curs: curs,
          arch: arch,
          expense: expense,
          net: net,
          ratio: ratio,
          rankCats: rankCats,
          days: days,
          spendingDays: spendingDays,
          elapsed: elapsed));
      if (range['pf'] != null && range['pt'] != null) {
        final old = w.query(range['pf'], range['pt'],
                accounts: accounts,
                categories: cats,
                currencies: curs,
                archived: arch),
            prevBad = old['invalid'] == true;
        result.add(ReferenceCard(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
              reportHeading(tr('المقارنة', 'Comparison')),
              DisplayText('${range['pf']} → ${range['pt']}',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: ReferencePalette.of(context).muted)),
              ReferenceSegments(
                  fontSize: 14,
                  labels: [
                    DisplayText(tr('حتى اليوم المناظر', 'Comparable day')),
                    DisplayText(
                        tr('الشهر السابق كاملًا', 'Full previous month'))
                  ],
                  selected: reportOptions['compare'] == 'full' ? 1 : 0,
                  onChanged: (i) => refreshView(() =>
                      reportOptions['compare'] = i == 1 ? 'full' : 'elapsed')),
              const SizedBox(height: 10),
              for (final row in [
                [tr('الإيرادات', 'Income'), income, prevBad ? null : old['i']],
                [
                  tr('المصروفات', 'Expenses'),
                  expense,
                  prevBad ? null : old['o']
                ],
                [
                  tr('صافي الفترة', 'Period net'),
                  net,
                  prevBad ? null : n(old['i']) - n(old['o'])
                ]
              ])
                referenceComparison('${row[0]}', row[1], row[2])
            ])));
      }
      final forecast = SpendingForecast.month(w,
          accounts: accounts,
          categories: cats,
          currencies: curs,
          archived: arch);
      result.add(ReferenceCard(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        reportHeading(tr('الإيرادات والمصروفات', 'Income and expenses')),
        ReferenceSegments(
            fontSize: 14,
            labels: [
              DisplayText(tr('تراكمي', 'Cumulative')),
              DisplayText(tr('يومي', 'Daily'))
            ],
            selected: reportCumulative ? 0 : 1,
            onChanged: (i) => refreshView(() => reportCumulative = i == 0)),
        const SizedBox(height: 10),
        if (n(q['n']) > 0)
          ReferenceFlowChart(
              daily: reportBuckets(range, q),
              onDay: (day) => drillTransactions(from: day, to: day),
              format: (v) => fmt(v),
              english: en,
              cumulative: reportCumulative,
              tall: true,
              hidden: w.s['hide'] == 1,
              hindi: !en && w.s['nfmt'] == 'hindi',
              onAdd: () => transactionForm(),
              forecast: month == monthNow ? rows(forecast?['daily']) : [])
        else
          referenceReportEmpty('لا بيانات كافية للرسم', 'No data for chart'),
        kv(tr('توقع المصروفات بنهاية الشهر', 'Projected month-end spending'),
            money(month == monthNow ? (forecast?['total']) : null),
            labelSize: 12,
            labelColor: ReferencePalette.of(context).muted,
            valueSize: 15,
            valueWeight: FontWeight.w800)
      ])));
      final chartCats = reportIncomeCategories
              ? Map<String, dynamic>.from(q['ci'])
              : costCats,
          chartTotal = reportIncomeCategories ? n(income) : n(expense);
      result.add(ReferenceCard(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        reportHeading(tr('التصنيفات', 'Categories')),
        ReferenceSegments(
            fontSize: 14,
            labels: [
              DisplayText(tr('مصروفات', 'Expenses')),
              DisplayText(tr('إيرادات', 'Income'))
            ],
            selected: reportIncomeCategories ? 1 : 0,
            onChanged: (i) =>
                refreshView(() => reportIncomeCategories = i == 1)),
        const SizedBox(height: 10),
        Row(children: [
          for (final pair in [
            [
              reportIncomeCategories
                  ? tr('إجمالي الإيرادات', 'Total income')
                  : tr('إجمالي المصروفات', 'Total expenses'),
              bad ? '—' : plain(chartTotal)
            ],
            [tr('عدد التصنيفات', 'Categories'), '${chartCats.length}'],
            [
              tr('الأعلى', 'Highest'),
              chartCats.isEmpty ? '—' : catName(chartCats.keys.first)
            ]
          ])
            Expanded(
                child: Container(
                    padding: const EdgeInsets.all(10),
                    margin: const EdgeInsetsDirectional.only(end: 4),
                    decoration: BoxDecoration(
                        color: ReferencePalette.of(context).panel,
                        borderRadius: BorderRadius.circular(12)),
                    child: Column(children: [
                      DisplayText(pair[0],
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: ReferencePalette.of(context).muted)),
                      ReferenceMoneyText(pair[1],
                          style: const TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w700))
                    ])))
        ]),
        if (!bad && chartTotal > 0) ...[
          const SizedBox(height: 8),
          ReferenceDonut(
              values: chartCats,
              total: plain(chartTotal),
              english: en,
              onCategory: (category) => drillTransactions(
                  type: reportIncomeCategories ? 'in' : 'out',
                  category: category)),
          const SizedBox(height: 10)
        ],
        breakdown(chartCats, chartTotal, income: reportIncomeCategories)
      ])));
      if (!bad && List<dynamic>.from(q['wk']).any((v) => n(v) > 0))
        result.add(ReferenceCard(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
              reportHeading(
                  tr('الإنفاق حسب أيام الأسبوع', 'Spending by weekday')),
              SizedBox(
                  height: 112,
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (var d = 0; d < 7; d++)
                          Expanded(
                              child: Padding(
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 3),
                                  child: Column(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        Builder(builder: (context) {
                                          final maxValue =
                                                  List<dynamic>.from(q['wk'])
                                                      .fold(
                                                          1.0,
                                                          (v, e) =>
                                                              max(v, n(e))),
                                              value = n(q['wk'][d]);
                                          return Container(
                                              width: 30,
                                              height: max(
                                                  3, value / maxValue * 86),
                                              decoration: BoxDecoration(
                                                  color:
                                                      ReferencePalette
                                                              .of(context)
                                                          .primary
                                                          .withOpacity(
                                                              value ==
                                                                      maxValue
                                                                  ? 1
                                                                  : .45),
                                                  borderRadius:
                                                      const BorderRadius
                                                          .vertical(
                                                          top: Radius.circular(
                                                              7),
                                                          bottom:
                                                              Radius.circular(
                                                                  3))));
                                        }),
                                        const SizedBox(height: 5),
                                        DisplayText(
                                            (en
                                                ? [
                                                    'Sun',
                                                    'Mon',
                                                    'Tue',
                                                    'Wed',
                                                    'Thu',
                                                    'Fri',
                                                    'Sat'
                                                  ]
                                                : [
                                                    'الأحد',
                                                    'الاثنين',
                                                    'الثلاثاء',
                                                    'الأربعاء',
                                                    'الخميس',
                                                    'الجمعة',
                                                    'السبت'
                                                  ])[d],
                                            maxLines: 1,
                                            style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w700,
                                                color:
                                                    ReferencePalette.of(context)
                                                        .muted))
                                      ])))
                      ]))
            ])));
      result.add(ReferenceCard(
          child: Column(children: [
        reportHeading(tr('أكبر المصروفات', 'Largest expenses')),
        ...outTx.take(5).map(txTile)
      ])));
    } else if (reportTab == 1) {
      result.add(ReferenceCard(
          hero: true,
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            heroHeader(tr('صافي التدفقات النقدية', 'Net cash flow'), null,
                heroMonthChip(label: reportPeriodLabel())),
            heroAmount(
                money(cash['invalid'] == true
                    ? null
                    : n(cash['in']) - n(cash['out'])),
                negative: cash['invalid'] != true &&
                    n(cash['in']) - n(cash['out']) < 0,
                bottom: 0),
            DisplayText(tr('المقبوضات − المدفوعات', 'Receipts − payments'),
                style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                    color: Colors.white70)),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                  child: smallMetric(tr('المقبوضات النقدية', 'Cash receipts'),
                      cash['in'] == null ? '—' : '+${plain(cash['in'])}')),
              const SizedBox(width: 6),
              Expanded(
                  child: smallMetric(
                      tr('المدفوعات النقدية', 'Cash payments'),
                      reportNumber(
                          cash['out'] == null ? null : -n(cash['out'])))),
              const SizedBox(width: 6),
              Expanded(
                  child: smallMetric(tr('رصيد آخر الفترة', 'Closing balance'),
                      plain(cash['close']),
                      labelSize: 10.6))
            ])
          ])));
      result.add(ReferenceCard(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        reportHeading(tr('حركة التدفقات النقدية', 'Cash flow movement')),
        amountRow(
            tr('🏁 رصيد النقدية أول الفترة', '🏁 Opening cash'), cash['open']),
        amountRow(tr('⬇️ المقبوضات', '⬇️ Receipts'), cash['in'],
            color: ReferencePalette.of(context).income),
        amountRow(tr('⬆️ المدفوعات', '⬆️ Payments'), cash['out'],
            color: ReferencePalette.of(context).expense),
        amountRow(
            tr('⚖️ تسويات الرصيد', '⚖️ Balance adjustments'), cash['adjust']),
        if (n(cash['reserveChange']) != 0)
          amountRow(
              tr('التغير في المبالغ المجنبة للادخار',
                  'Change in reserved savings'),
              cash['reserveChange']),
        if (n(cash['rounding']) != 0)
          amountRow(tr('فروق التقريب', 'Rounding'), cash['rounding']),
        amountRow(
            tr('🎯 رصيد النقدية آخر الفترة', '🎯 Closing cash'), cash['close'])
      ])));
      final details = w.cashFlowDetails(from, to,
          accounts: accounts,
          currencies: curs,
          archived: arch,
          english: en,
          categoryLabel: catName);
      if (details['invalid'] != true)
        for (final side in ['in', 'out'])
          result.add(ReferenceCard(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                reportHeading(side == 'in'
                    ? tr('المقبوضات حسب النوع', 'Receipts by type')
                    : tr('المدفوعات حسب النوع', 'Payments by type')),
                if ((details[side] as Map).isEmpty)
                  referenceReportEmpty(
                      side == 'in'
                          ? 'لا مقبوضات في الفترة'
                          : 'لا مدفوعات في الفترة',
                      side == 'in'
                          ? 'No receipts in this period'
                          : 'No payments in this period'),
                for (final entry
                    in (Map<String, dynamic>.from(details[side])
                        .entries
                        .toList()
                      ..sort((a, b) => n(b.value).compareTo(n(a.value)))))
                  amountRow(entry.key,
                      side == 'in' ? n(entry.value) : -n(entry.value),
                      color: side == 'in'
                          ? ReferencePalette.of(context).income
                          : ReferencePalette.of(context).expense)
              ])));
    } else {
      final wealth = w.wealthParts(to,
              accounts: accounts, currencies: curs, archived: arch),
          invalid = wealth['bad'] == true;
      dynamic v(String key) => invalid ? null : wealth[key];
      result.add(ReferenceCard(
          hero: true,
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            heroHeader(
                tr('صافي الأصول', 'Net assets'),
                null,
                heroMonthChip(label: reportPeriodLabel())),
            heroAmount(money(v('net')),
                negative: v('net') is num && v('net') < 0, bottom: 0),
            DisplayText(
                '${tr('الأصول − الالتزامات', 'Assets − liabilities')} · ${tr('في', 'at')} ${DateFormat('dd/MM/yyyy').format(DateTime.parse(to))}',
                style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                    color: Colors.white70)),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                  child: smallMetric(
                      tr('الأصول', 'Assets'), reportNumber(v('assets')))),
              const SizedBox(width: 8),
              Expanded(
                  child: smallMetric(tr('الالتزامات', 'Liabilities'),
                      reportNumber(v('liab')))),
              const SizedBox(width: 8),
              Expanded(
                  child: smallMetric(
                      tr('الالتزامات للأصول', 'Liabilities / assets'),
                      invalid || wealth['ratio'] == null
                          ? '—'
                          : '${n(wealth['ratio']).round()}%'))
            ])
          ])));
      result.add(referenceWealthTable(
          tr('الأصول', 'Assets'),
          v('assets'),
          [
            ['💵', tr('السيولة', 'Cash'), v('cash')],
            [
              '🏦',
              tr('المبالغ المجنبة للادخار', 'Reserved savings'),
              v('saved')
            ],
            ['🥇', tr('الذهب', 'Gold'), v('gold')],
            ['🤝', tr('مستحق لك', 'Owed to you'), v('owed')],
            ['📦', tr('مقدم متبقٍ', 'Prepaid balance'), v('pre')]
          ],
          invalid: invalid));
      result.add(referenceWealthTable(
          tr('الالتزامات', 'Liabilities'),
          v('liab'),
          [
            ['💳', tr('ديون عليك', 'Debt owed'), v('owe')],
            ['🧾', tr('مصروفات مستحقة', 'Accrued expenses'), v('acr')]
          ],
          invalid: invalid,
          liability: true));
      if (rows(wealth['debts']).isNotEmpty)
        result.add(ReferenceCard(
            child: Column(children: [
          reportHeading(
              tr('تفاصيل الالتزامات والحقوق', 'Debts and receivables')),
          ...rows(wealth['debts']).map((d) => debtTile(d, report: true))
        ])));
    }
    if (result.length > heroAt) {
      result.insertAll(heroAt + 1, [reportTabs, const SizedBox(height: 10)]);
    } else {
      result.addAll([reportTabs, const SizedBox(height: 10)]);
    }
    return result;
  }
}


/// Smart insights of the reports page: the facts come from
/// smart_insights.dart, the wording and the order of importance from here.
extension _SmartInsightsCard on _HomeState {
  /// One adviser's sentence for a category fact from
  /// [ExpenseNatures.categoryAdvice]: icon, text and whether it is a warning.
  /// The wording follows the category's nature: essentials are planned, not
  /// cut; flexible spending is where savings come from; seasonal and
  /// unplanned costs are prepared for, not blamed; giving is never a target.
  (String, String, bool)? adviceText(Data f,
      {required String Function(Object?) cat,
      required String Function(double) pct,
      required String Function(List<String>) names}) {
    final c = cat(f['cat']), nature = '${f['nature']}';
    String count(Object? v) {
      final s = '${n(v).round()}';
      return w.s['nfmt'] == 'hindi' && !en
          ? s.split('').map((d) => '٠١٢٣٤٥٦٧٨٩'[int.parse(d)]).join()
          : s;
    }

    final essential = nature == ExpenseNature.essential;
    switch (f['kind']) {
      case 'over':
        final excess = money(f['excess']),
            repeated = n(f['overMonths']) >= 2,
            avg = money(f['recentAvg']);
        final head =
            '$c ${tr('تجاوز موازنته بـ', 'is over its budget by')} $excess (${money(f['spent'])} ${tr('من', 'of')} ${money(f['budget'])}).';
        return switch (nature) {
          ExpenseNature.essential => ('⚠️',
              '$head ${repeated ? '${tr('وتكرر التجاوز في', 'It was also over in')} ${count(f['overMonths'])} ${tr('من آخر', 'of the last')} ${count(f['recentMonths'])} ${tr('أشهر بمتوسط', 'months, averaging')} $avg${tr('؛ ولأنه مصروف أساسي فالأرجح أن الموازنة أقل من واقعك: اجعلها نحو', '; as an essential, the budget is probably below reality: set it near')} $avg.' : tr('ولأنه مصروف أساسي لا يمكن إيقافه، خطّط ما تبقى من مشترياته بقائمة أسبوعية وعوّض الفرق من بند مرن.', 'As an essential it cannot simply stop: plan the rest of the month with a weekly list and take the difference from a flexible category.')}',
              true),
          ExpenseNature.seasonal => ('🗓️',
              '$head ${tr('وهو مصروف موسمي يأتي دفعة واحدة؛ لا بأس إن كان مخططًا، والأنسب أن تُجمع موازنته شهريًا كرصيد بدل سقف لكل شهر.', 'It is seasonal and comes at once; fine if planned, and its budget works better as a fund saved monthly than as a monthly cap.')}',
              false),
          ExpenseNature.irregular => ('🩺',
              '$head ${tr('وهو مصروف طارئ بطبيعته لا يُلام عليه؛ المهم أن يُغطّى من احتياطي الطوارئ لا من بنود الشهر الأساسية.', 'It is unplanned by nature, nothing to blame; what matters is covering it from an emergency reserve, not from the month\'s essentials.')}',
              false),
          _ => ('⚠️',
              '$head ${tr('كل إنفاق إضافي عليه هذا الشهر يُقتطع من ادخارك مباشرة؛ أجّل ما يمكن تأجيله منه إلى الشهر القادم.', 'Every extra spend on it this month comes straight out of your savings; postpone what can wait until next month.')}',
              true),
        };
      case 'pace':
        final cause = switch (f['reason']) {
          'ticket' => ' ${tr('السبب أن متوسط المرة ارتفع إلى', 'Each time now costs')} ${money(f['ticket'])} ${tr('بعد', 'against')} ${money(f['usualTicket'])}${tr(' مع أن عدد المرات طبيعي.', ', at the usual frequency.')}',
          'count' => ' ${tr('السبب عدد المرات:', 'It is how often:')} ${count(f['count'])} ${tr('مقابل', 'against')} ${count(f['usualCount'])} ${tr('عادةً حتى هذا اليوم.', 'usually by this day.')}',
          'both' => ' ${tr('زاد عدد المرات وقيمة كل مرة معًا.', 'Both how often and how much each time went up.')}',
          _ => '',
        };
        return essential
            ? ('🧭',
                '${tr('بوتيرتك المعتادة سيصل', 'At your usual pace')} $c ${tr('إلى نحو', 'will reach about')} ${money(f['projected'])} ${tr('من موازنة', 'of a budget of')} ${money(f['budget'])}.$cause ${tr('ليبقى ضمنها خصّص له نحو', 'To stay within it, allow about')} ${money(f['weekly'])} ${tr('أسبوعيًا لبقية الشهر.', 'a week for the rest of the month.')}',
                false)
            : ('🧭',
                '${tr('بوتيرتك الحالية سيتجاوز', 'At this pace')} $c ${tr('موازنته (المتوقع', 'will go over budget (expected')} ${money(f['projected'])} ${tr('من', 'of')} ${money(f['budget'])}).$cause ${tr('المتبقي فيه', 'What is left is')} ${money(f['left'])}${tr('، أي نحو', ', about')} ${money(f['weekly'])} ${tr('أسبوعيًا حتى نهاية الشهر.', 'a week until month end.')}',
                true);
      case 'unrealistic':
        final kind = switch (nature) {
          ExpenseNature.fixed => tr('ثابت', 'a fixed cost'),
          ExpenseNature.bill => tr('فاتورة', 'a bill'),
          _ => tr('أساسي', 'an essential'),
        };
        return ('🎯',
            '${tr('موازنة', 'The budget for')} $c (${money(f['budget'])}) ${tr('أقل من إنفاقك الفعلي في آخر 3 أشهر (متوسط', 'is below what you actually spent in the last 3 months (average')} ${money(f['recentAvg'])}). ${tr('ولأنه مصروف', 'As')} $kind${tr('، فالموازنة الواقعية نحو', ', a realistic budget is about')} ${money(f['recentAvg'])}${tr('؛ التقدير الواقعي يجعل باقي الأرقام صادقة.', '; realistic budgets keep the other numbers honest.')}',
            false);
      case 'slack':
        return ('🪙',
            '${tr('موازنة', 'The budget for')} $c (${money(f['budget'])}) ${tr('أعلى بكثير من إنفاقك (متوسط', 'is far above your spending (average')} ${money(f['recentAvg'])} ${tr('في آخر 3 أشهر)؛ يمكن نقل نحو', 'in the last 3 months); about')} ${money(n(f['budget']) - n(f['recentAvg']))} ${tr('شهريًا إلى الادخار أو إلى بند أحوج.', 'a month could go to savings or a tighter category.')}',
            false);
      case 'above':
        final up = pct((n(f['spent']) / max(1, n(f['usual'])) - 1) * 100);
        final head =
            '$c ${tr('أعلى من عادتك بـ', 'is above your usual by')} $up ${tr('حتى اليوم', 'so far')} (${money(f['spent'])} ${tr('مقابل', 'against')} ${money(f['usual'])})';
        final why = switch (f['reason']) {
          'new' => null,
          'count' => essential
              ? '${tr('؛ السبب عدد مرات الشراء', '; the cause is more trips')} (${count(f['count'])} ${tr('مقابل', 'against')} ${count(f['usualCount'])} ${tr('عادةً) وقيمة المرة طبيعية — ربما شراء متفرق بدل مرة أسبوعية مخططة.', 'usually) at a normal size — perhaps scattered shopping instead of one planned weekly trip.')}'
              : '${tr('؛ السبب عدد المرات', '; the cause is how often')} (${count(f['count'])} ${tr('مقابل', 'against')} ${count(f['usualCount'])} ${tr('عادةً)، وكل مرة أقل أسبوعيًا توفر نحو', 'usually); one time fewer a week saves about')} ${money(n(f['ticket']) * 4)} ${tr('شهريًا.', 'a month.')}',
          'ticket' => essential
              ? '${tr('؛ عدد المرات طبيعي لكن متوسط المرة ارتفع إلى', '; trips are normal but the average basket rose to')} ${money(f['ticket'])} ${tr('من', 'from')} ${money(f['usualTicket'])} ${tr('— قد يكون ارتفاع أسعار أو شراء بكميات أكبر.', '— higher prices or buying in bulk.')}'
              : '${tr('؛ عدد المرات طبيعي لكن متوسط المرة ارتفع إلى', '; frequency is normal but each time now costs')} ${money(f['ticket'])} ${tr('من', 'against')} ${money(f['usualTicket'])}.',
          _ => tr('؛ زاد عدد المرات وقيمة كل مرة معًا.', '; both how often and how much each time went up.'),
        };
        if (f['reason'] == 'new') {
          return ('🔎',
              '$c ${tr('غير معتاد هذا الشهر:', 'is unusual this month:')} ${money(f['spent'])} ${tr('ولم يكن يُصرف عليه عادةً حتى هذا اليوم.', 'with little or nothing by this day before.')}',
              false);
        }
        return ('🔎', '$head${why ?? '.'}', false);
      case 'below':
        return essential
            ? ('🛒',
                '$c ${tr('أقل من عادتك بـ', 'is below your usual by')} ${money(f['saved'])} ${tr('حتى الآن؛ ولأنه مصروف أساسي، تأكد أن ذلك ليس تأجيلًا لمشتريات ستأتي لاحقًا في الشهر.', 'so far; as an essential, check it is not just shopping put off to later in the month.')}',
                false)
            : ('👏',
                '${tr('أنفقت على', 'You spent')} $c ${tr('أقل من عادتك بـ', 'less than usual by')} ${money(f['saved'])} ${tr('حتى الآن؛ فرق حقيقي يمكن تحويله للادخار.', 'so far; a real difference you can move to savings.')}',
                false);
      case 'bill-high':
        final last = f['sameLastYear'];
        return f['seasonal'] == true
            ? ('🌡️',
                '$c ${tr('أعلى من متوسطها', 'is above its average')} (${money(f['spent'])} ${tr('مقابل', 'against')} ${money(f['usual'])})${tr('، وهذا نمط موسمي متوقع: كانت', ', an expected seasonal pattern: it was')} ${money(last)} ${tr('في نفس الشهر العام الماضي.', 'in the same month last year.')}',
                false)
            : ('🧾',
                '$c ${tr('أعلى من متوسطها بـ', 'is above its average by')} ${pct((n(f['spent']) / n(f['usual']) - 1) * 100)} (${money(f['spent'])} ${tr('مقابل', 'against')} ${money(f['usual'])})${last == null ? '' : '${tr('، وكانت', ', and was')} ${money(last)} ${tr('في نفس الشهر العام الماضي', 'in the same month last year')}'}${tr('؛ لا يبدو موسميًا، فراجع الفاتورة أو الاستهلاك.', '; it does not look seasonal, so check the bill or the usage.')}',
                true);
      case 'seasonal-now':
        return ('🗓️',
            '$c ${tr('مصروف موسمي:', 'is seasonal:')} ${money(f['spent'])} ${tr('هذا الشهر مقابل متوسط شهري', 'this month against a monthly average of')} ${money(f['avgMonthly'])} ${tr('على مدار السنة', 'over the year')}${f['repeats'] == true ? '${tr('، ويتكرر في هذا الوقت (', ', and it recurs at this time (')}${money(f['sameLastYear'])} ${tr('في نفس الشهر العام الماضي)', 'in the same month last year)')}' : ''}. ${tr('تجنيب نحو', 'Setting aside about')} ${money(f['avgMonthly'])} ${tr('شهريًا له يجعل هذه المواسم بلا ضغط على الشهر.', 'a month for it takes the pressure off months like this.')}',
            false);
      case 'seasonal-ahead':
        return ('📆',
            '${tr('استعد لشهر', 'Get ready for')} ${monthLabel('${f['month']}')}: ${tr('أنفقت', 'you spent')} ${money(f['amount'])} ${tr('على', 'on')} $c ${tr('في نفس الشهر العام الماضي؛ البدء بتجنيب جزء منه الآن يخفف الضغط.', 'in the same month last year; setting part aside now eases it.')}',
            false);
      case 'irregular':
        return ('🩺',
            '$c: ${money(f['spent'])} ${tr('هذا الشهر', 'this month')}${n(f['avgMonthly']) > 0 ? ' ${tr('مقابل متوسط شهري', 'against a monthly average of')} ${money(f['avgMonthly'])}' : ''}. ${tr('هذا مصروف طارئ بطبيعته لا يُقاس بالعادة؛ وجود احتياطي طوارئ يغطي مثله يحمي بقية خططك.', 'This is unplanned by nature and not a habit; an emergency reserve that covers costs like it protects the rest of your plans.')}',
            false);
      case 'fees':
        return ('🏧',
            '${tr('دفعت', 'You paid')} ${money(f['spent'])} ${tr('رسومًا بنكية هذا الشهر، ونحو', 'in bank fees this month, and about')} ${money(f['year'])} ${tr('خلال السنة. كثير منها يمكن تجنبه: باقة حساب مناسبة، والسحب من صراف بنكك، وتجميع التحويلات.', 'over the year. Much of it is avoidable: the right account plan, your own bank\'s ATMs, and fewer, grouped transfers.')}',
            false);
      case 'fixed-changed':
        final latest = n(f['latest']), usual = n(f['usual']), diff = latest - usual;
        final budget = f['budget'] == null ? null : n(f['budget']);
        final fix = budget != null && (budget - latest).abs() >= 100
            ? tr(' حدّث بنده في الموازنة ليعكس المبلغ الجديد.', ' Update its budget item to the new amount.')
            : '';
        return diff > 0
            ? ('📌',
                '$c ${tr('أصبح', 'is now')} ${money(latest)} ${tr('بعد أن كان', 'after usually')} ${money(usual)}${tr(' عادةً', '')} (+${money(diff)} ${tr('شهريًا، نحو', 'a month, about')} ${money(diff * 12)} ${tr('سنويًا).', 'a year).')}$fix',
                true)
            : ('📌',
                '$c ${tr('انخفض إلى', 'went down to')} ${money(latest)} ${tr('بعد أن كان', 'from')} ${money(usual)} (−${money(-diff)} ${tr('شهريًا)؛ وفر ثابت يمكن توجيهه للادخار كل شهر.', 'a month); a lasting saving you can send to savings every month.')}$fix',
                false);
      case 'flexible-share':
        return ('🎛️',
            '${tr('الإنفاق المرن', 'Flexible spending')} (${names([for (final x in f['cats']) catName('$x')])}) ${tr('بلغ', 'reached')} ${money(f['amount'])} ${tr('هذا الشهر، أي', 'this month,')} ${pct(n(f['share']) * 100)} ${tr('من مصروفاتك. هذا هو الجزء الأسهل في التحكم، وأي توفير حقيقي يبدأ منه.', 'of your spending. It is the easiest part to steer, and real savings start there.')}',
            false);
    }
    return null;
  }

  /// A date as "20 December", in the app's digits.
  String adviserDate(String d) {
    final date = DateTime.parse(d);
    return '${adviserNumber(date.day)} ${DateFormat('MMMM', en ? 'en' : 'ar').format(date)}';
  }

  /// A whole number (or one decimal) in the app's digits.
  String adviserNumber(num v, {int decimals = 0}) {
    final s = v.toStringAsFixed(decimals);
    return w.s['nfmt'] == 'hindi' && !en
        ? s.split('').map((c) => RegExp(r'\d').hasMatch(c) ? '٠١٢٣٤٥٦٧٨٩'[int.parse(c)] : c == '.' ? '٫' : c).join()
        : s;
  }

  /// "5 أيام", "11 يومًا", "يومان"… with Arabic counted-noun rules.
  String adviserDays(num v) => adviserCount(v, 'يوم', 'يومين', 'أيام', 'يومًا', 'day', 'days');
  String adviserMonths(num v, {int decimals = 0}) => decimals > 0 && v != v.roundToDouble()
      ? '${adviserNumber(v, decimals: decimals)} ${tr(v <= 10 ? 'أشهر' : 'شهرًا', 'months')}'
      : adviserCount(v.round(), 'شهر', 'شهرين', 'أشهر', 'شهرًا', 'month', 'months');
  String adviserCount(num v, String one, String two, String few, String many,
      String enOne, String enMany) {
    final k = v.round();
    if (en) return '${adviserNumber(k)} ${k == 1 ? enOne : enMany}';
    if (k == 1) return '$one ${tr('واحد', '')}'.trim();
    if (k == 2) return two;
    return '${adviserNumber(k)} ${k <= 10 ? few : many}';
  }

  String adviserPct(num share) => '${adviserNumber((share * 100).round())}%';

  String adviserNames(List<String> list) => list.length <= 1
      ? list.join()
      : '${list.sublist(0, list.length - 1).join(tr('، ', ', '))} ${tr('و', 'and ')}${list.last}';

  /// The adviser's sentence for one fact: icon and text.
  (String, String)? adviserText(Data f) {
    String cat(Object? c) => '${catIcon('$c', 'out')} ${catName('$c')}';
    String inCat(Object? c) => '${catIcon('$c', 'in')} ${catName('$c')}';
    switch (f['kind']) {
      case 'prepaid-funds':
        return ('🧾',
            '${tr('رصيد', 'The balance of')} «${f['name']}» ${tr('المدفوع مقدمًا لا يكفي لإكمال خطة استهلاكه؛ موّله أو عدّل الخطة حتى تبقى مصروفات', 'prepaid does not cover the rest of its plan; fund it or adjust the plan so the expenses of')} ${cat(f['cat'])} ${tr('صحيحة.', 'stay right.')}');
      case 'prepaid-ending':
        return ('🔄',
            '${tr('تنتهي تغطية', 'The prepaid coverage of')} «${f['name']}» ${tr('المدفوعة مقدمًا نحو', 'ends around')} ${adviserDate('${f['end']}')}${tr('، والتجديد المتوقع نحو', ', and renewal is likely about')} ${money(f['renewal'])} ${tr('دفعة واحدة', 'at once')}${f['perMonth'] == null ? tr('؛ جهّز المبلغ من الآن.', '; have it ready now.') : '${tr('؛ تجنيب', '; setting aside')} ${money(f['perMonth'])} ${tr('شهريًا من الآن يجعله بلا ضغط.', 'a month from now takes the pressure off.')}'}');
      case 'accrued':
        final parts = [
          for (final a in rows(f['items']))
            '«${a['name']}»${rows(f['items']).length > 1 ? ' ${money(a['amount'])}' : ''}${a['age'] == null ? '' : ' ${tr('منذ', 'for')} ${adviserDays(n(a['age']))}'}'
        ];
        return ('📎',
            '${tr('عليك', 'You owe')} ${money(f['amount'])} ${tr('مصروفات مستحقة لم تُسدد بعد', 'in accrued expenses not paid yet')} (${parts.join(tr('، ', ', '))}). ${tr('هي التزام حقيقي، فالسيولة الفعلية بعد سدادها', 'They are a real obligation: cash after paying them is')} ${money(f['cashAfter'])}.');
      case 'payable-overdue':
        return ('⛔',
            n(f['count']) > 1
                ? '${tr('تأخرت', '')} ${adviserNumber(n(f['count']))} ${tr('أقساط لـ', 'installments to')} ${f['who']} ${tr('بإجمالي', 'are overdue, totalling')} ${money(f['amount'])}${tr('، أقدمها منذ', ', the oldest by')} ${adviserDays(n(f['late']))}${tr('. سدادها أولوية قبل أي إنفاق مرن حتى لا تتراكم.', '. Paying them comes before any flexible spending, so they do not pile up.')}'
                : '${tr('المستحق لـ', 'What you owe')} ${f['who']} (${money(f['amount'])}) ${tr('متأخر منذ', 'is overdue by')} ${adviserDays(n(f['late']))}${tr('؛ سداده أولوية قبل أي إنفاق مرن.', '; paying it comes before any flexible spending.')}');
      case 'receivable-overdue':
        return ('🤝',
            '${f['who']} ${tr('متأخر في سداد', 'is late paying you')} ${money(f['amount'])} ${tr('لك منذ', 'by')} ${adviserDays(n(f['late']))}${tr('. التذكير الآن أسهل من لاحقًا، ولا تبنِ خطة الشهر على هذا المبلغ.', '. A reminder now is easier than later; do not build this month\'s plan on it.')}');
      case 'debt-load':
        return ('⚖️',
            '${tr('أقساطك نحو', 'Your installments are about')} ${money(f['monthly'])} ${tr('شهريًا، أي', 'a month, that is')} ${adviserPct(n(f['ratio']))} ${tr('من دخلك المعتاد.', 'of your usual income.')} ${n(f['ratio']) >= .5 ? tr('هذا عبء مرتفع: تجنّب أي التزام جديد، وإن استطعت فعجّل سداد الأعلى تكلفة.', 'That is a heavy load: avoid any new commitment and, if you can, pay off the costliest first.') : tr('المستوى الآمن عادةً أقل من 35%؛ تجنّب التزامات جديدة حتى ينخفض.', 'A safe level is usually under 35%; avoid new commitments until it drops.')}');
      case 'debt-ending':
        return ('🏁',
            '${n(f['left']) == 1 ? tr('يتبقى قسط واحد على', 'One installment is left on') : tr('يتبقى قسطان على', 'Two installments are left on')} ${f['who']}${tr('، آخرها في', ', the last on')} ${adviserDate('${f['end']}')}. ${tr('بعدها يتحرر', 'After that')} ${money(f['monthly'])} ${tr('شهريًا؛ وجّهه للادخار من أول شهر قبل أن يذوب في الإنفاق.', 'a month is free; send it to savings from the first month before it melts into spending.')}');
      case 'income-late':
        return ('⏳',
            '${inCat(f['cat'])} ${tr('المعتاد (نحو', 'usually arrives (about')} ${money(f['amount'])} ${tr('حول يوم', 'around day')} ${adviserNumber(n(f['day']))}) ${tr('لم يُسجَّل بعد، متأخرًا', 'and is not recorded yet,')} ${adviserDays(n(f['late']))}${tr('. إن وصل فسجّله؛ وإن تأخر فعلًا فأجّل الإنفاق المرن حتى يصل.', ' late. If it came, record it; if it is really late, hold flexible spending until it does.')}');
      case 'fixed-late':
        return ('⏰',
            '${cat(f['cat'])} (${tr('نحو', 'about')} ${money(f['amount'])}) ${tr('لم يُسجَّل هذا الشهر، وعادةً يُدفع حول يوم', 'is not recorded this month; it is usually paid around day')} ${adviserNumber(n(f['day']))}. ${f['nature'] == ExpenseNature.bill ? tr('تأكد من سداد الفاتورة تجنبًا للغرامة أو الانقطاع.', 'Make sure the bill is paid to avoid a fine or a cut-off.') : tr('إن دفعته فسجّله لتبقى الأرقام صحيحة، وإلا فهو محسوب في توقع السيولة.', 'If you paid it, record it; otherwise it is counted in the cash forecast.')}');
      case 'annual-ahead':
        return ('📆',
            '${tr('قبل عام دفعت', 'A year ago you paid')} ${money(f['amount'])} ${tr('لـ', 'for')} ${cat(f['cat'])} ${tr('في', 'on')} ${adviserDate('${f['lastDate']}')}. ${tr('إن كان سنويًا (تأمين، رسوم، تجديد) فموعده نحو', 'If it is yearly (insurance, fees, a renewal), it is due around')} ${adviserDate('${f['date']}')}${tr('؛ احسبه من الآن.', '; plan for it now.')}');
      case 'savings-chance':
        return ('💡',
            '${tr('لو عاد', 'Bringing')} ${adviserNames([for (final c in f['cats']) catName('$c')])} ${tr('إلى معدلك المعتاد لبقي معك نحو', 'back to your usual level would keep about')} ${money(f['amount'])} ${tr('إضافية هذا الشهر.', 'more this month.')}');
      case 'budget-above-income':
        return ('🧮',
            '${tr('مجموع الموازنة', 'Your budget total')} (${money(f['plan'])}) ${tr('أكبر من دخلك المعتاد', 'is above your usual income')} (${money(f['income'])}). ${tr('موازنة تتجاوز الدخل عجز مخطط؛ ابدأ التخفيض من البنود المرنة.', 'A budget above income is a planned deficit; trim the flexible items first.')}');
      case 'unbudgeted':
        return ('🗂️',
            '${money(f['amount'])} ${tr('من إنفاقك هذا الشهر', 'of this month\'s spending')} (${adviserPct(n(f['share']))}) ${tr('خارج الموازنة، أكبره:', 'is outside the budget, mostly:')} ${adviserNames([for (final c in f['cats']) catName('$c')])}. ${tr('إضافة بنود لها تجعل الموازنة تعكس واقعك.', 'Budget items for them make the budget match reality.')}');
      case 'goal-gap':
        return ('🎯',
            '${tr('هدف', 'The goal')} «${f['name']}» ${tr('يحتاج نحو', 'needs about')} ${money(f['need'])} ${tr('شهريًا حتى', 'a month until')} ${monthLabel('${f['date']}'.substring(0, 7))}${tr('، بينما متوسط ادخارك', ', while you save on average')} ${money(f['saving'])}${tr('؛ الفجوة', '; the gap is')} ${money(f['gap'])} ${tr('شهريًا. زِد الادخار بهذا القدر أو أجّل الموعد.', 'a month. Save that much more or move the date.')}');
      case 'goal-on-track':
        return ('🎯',
            '${tr('هدف', 'The goal')} «${f['name']}» ${tr('على المسار: يحتاج', 'is on track: it needs')} ${money(f['need'])} ${tr('شهريًا حتى', 'a month until')} ${monthLabel('${f['date']}'.substring(0, 7))}${tr('، ومتوسط ادخارك', ', and your average saving of')} ${money(f['saving'])} ${tr('يغطيه.', 'covers it.')}');
      case 'goal-pace':
        return ('🎯',
            '${tr('بمعدل ادخارك الحالي', 'At your current saving')} (${money(f['saving'])} ${tr('شهريًا) يكتمل هدف', 'a month), the goal')} «${f['name']}» ${tr('خلال نحو', 'completes in about')} ${adviserMonths(n(f['monthsAtPace']))}.');
      case 'emergency-low':
        return ('🛟',
            '${tr('سيولتك تغطي أقل من شهر من مصروفاتك الأساسية', 'Your cash covers less than a month of essential costs')} (${money(f['essentials'])} ${tr('شهريًا: الثابت والفواتير والأساسيات والأقساط). اجعل أولويتك احتياطي طوارئ يبلغ', 'a month: fixed costs, bills, essentials and installments). Make an emergency reserve of')} ${money(f['target'])} ${tr('(3 أشهر).', '(3 months) the priority.')}');
      case 'emergency-build':
        return ('🛟',
            '${tr('سيولتك تغطي نحو', 'Your cash covers about')} ${adviserMonths(n(f['months']), decimals: 1)} ${tr('من المصروفات الأساسية. المستوى الآمن 3 إلى 6 أشهر، أي', 'of essential costs. A safe level is 3 to 6 months, at least')} ${money(f['target'])} ${tr('على الأقل.', '.')}');
      case 'emergency-strong':
        return ('🛟',
            '${tr('احتياطيك يغطي نحو', 'Your reserve covers about')} ${adviserMonths(n(f['months']), decimals: 1)} ${tr('من المصروفات الأساسية، وهو مستوى قوي؛ ما يزيد عن 6 أشهر يمكن توجيهه لأهدافك أو استثماره.', 'of essential costs, a strong level; anything above 6 months can go to your goals or be invested.')}');
      case 'spending-shape':
        final saving = n(f['saving']);
        return ('🧭',
            '${tr('في آخر 3 أشهر ذهب من دخلك', 'Over the last 3 months your income went')} ${adviserPct(n(f['needs']))} ${tr('للاحتياجات، و', 'to needs,')} ${adviserPct(n(f['wants']))} ${tr('للرغبات', 'to wants')}${n(f['giving']) > 0.005 ? '${tr('، و', ', ')}${adviserPct(n(f['giving']))} ${tr('للعطاء', 'to giving')}' : ''}${tr('، و', ' and')} ${adviserPct(saving)} ${tr('ادخار. المرجع الشائع 50/30/20', 'to savings. The common guide is 50/30/20')}${saving < .1 ? tr('؛ رفع الادخار يبدأ من الرغبات.', '; raising savings starts with wants.') : saving >= .2 ? tr('؛ ادخارك أعلى من المرجع.', '; you save more than that.') : '.'}');
      case 'make-recurring':
        final list = [for (final c in rows(f['items'])) '${cat(c['cat'])} (${money(c['amount'])})'];
        return ('🔁',
            '${adviserNames(list)} ${list.length > 1 ? tr('تتكرر', 'repeat') : tr('يتكرر', 'repeats')} ${tr('كل شهر بنفس المبلغ تقريبًا ولم تُسجَّل كمعاملات متكررة؛ تسجيلها يدخلها في التوقعات والتنبيهات تلقائيًا.', 'every month at about the same amount but are not recurring entries; adding them puts them in forecasts and alerts.')}');
      case 'review-shape':
        return ('🧭',
            '${tr('توزيع مصروفات الفترة: ثابتة وفواتير', 'Spending in this period: fixed costs and bills')} ${adviserPct(n(f['committed']))}${tr('، أساسية', ', essentials')} ${adviserPct(n(f['needs']))}${tr('، مرنة وموسمية', ', flexible and seasonal')} ${adviserPct(n(f['wants']))}${n(f['giving']) > 0.005 ? '${tr('، عطاء', ', giving')} ${adviserPct(n(f['giving']))}' : ''}.');
      case 'review-change':
        final delta = n(f['delta']), drivers = rows(f['drivers']);
        return (delta > 0 ? '📈' : '📉',
            '${delta > 0 ? tr('المصروفات أعلى بـ', 'Spending is up by') : tr('المصروفات أقل بـ', 'Spending is down by')} ${money(delta.abs())} ${tr('عن الفترة السابقة', 'on the period before')}'
            '${drivers.isEmpty ? '.' : '${tr('؛ أكثر الأسباب: ', '; mostly: ')}${drivers.map((d) => '${cat(d['cat'])} (${d['delta'] > 0 ? '+' : '−'}${money(n(d['delta']).abs())}${switch (d['timing'] == true ? 'timing' : d['nature']) {
                'timing' => tr('، توقيت دفع', ', payment timing'),
                ExpenseNature.seasonal => tr('، موسمي', ', seasonal'),
                ExpenseNature.irregular => tr('، طارئ', ', unplanned'),
                ExpenseNature.giving => tr('، عطاء', ', giving'),
                _ => ''
              }})').join(tr('، ', ', '))}.'}');
      case 'review-budget':
        final over = rows(f['over']);
        if (over.isEmpty) {
          return ('✅', tr('التزمت بالموازنة في كل البنود.', 'You stayed within budget on every item.'));
        }
        final essentialOver = over.any((o) => o['nature'] == ExpenseNature.essential);
        return ('📊',
            '${tr('تجاوزت', 'Over budget on')} ${adviserNumber(n(f['overCount']))} ${n(f['overCount']) == 1 ? tr('بند', 'item') : tr('بنود', 'items')}: ${over.map((o) => '${cat(o['cat'])} (+${money(o['excess'])})').join(tr('، ', ', '))}.${essentialOver ? tr(' تكرار تجاوز بند أساسي يعني أن موازنته تحتاج مراجعة لا لومًا.', ' An essential that keeps going over needs a new budget, not blame.') : ''}');
      case 'review-year':
        final delta = n(f['delta']), before = n(f['previous']);
        return ('📅',
            '${tr('مقارنة بنفس الفترة من العام الماضي: المصروفات', 'Against the same period last year, spending is')} ${delta > 0 ? tr('أعلى', 'higher') : tr('أقل', 'lower')} ${tr('بـ', 'by')} ${adviserPct(before == 0 ? 0 : delta.abs() / before)} (${delta > 0 ? '+' : '−'}${money(delta.abs())})${f['cat'] == null ? '.' : '${tr('، أكثرها في', ', mostly in')} ${cat(f['cat'])}.'}');
    }
    // Category facts: worded by their nature.
    final worded = adviceText(f,
        cat: cat, pct: (v) => adviserPct(v.abs() / 100), names: adviserNames);
    return worded == null ? null : (worded.$1, worded.$2);
  }

  /// The headline: one verdict for the month, or for a finished period.
  String adviserHeadline(Data h, {required bool current}) {
    final month = '${h['month'] ?? ''}';
    final label = month.isEmpty ? '' : monthLabel(month);
    if (!current) {
      final saving = n(h['saving']);
      return '${tr('خلاصة الفترة: دخل', 'This period: income')} ${money(h['income'])}${tr('، مصروفات', ', spending')} ${money(h['expense'])}${tr('، و', ', and')}${saving >= 0 ? '${tr('ادخار', 'saved')} ${money(saving)}${h['rate'] == null ? '' : ' (${adviserPct(n(h['rate']))})'}' : '${tr('عجز', 'a deficit of')} ${money(-saving)}'}.';
    }
    final rate = h['rate'] == null ? null : n(h['rate']),
        usual = h['usualRate'] == null ? null : n(h['usualRate']);
    final verdict = switch (h['status']) {
      'short' => '${tr('السيولة لن تكفي حتى نهاية الشهر: متوقع أن تنفد نحو', 'Cash will not last the month: it is expected to run out around')} ${adviserDate('${h['shortDay']}')}${tr('، وأدنى رصيد متوقع', ', with a low of')} ${money(h['lowest'])}.',
      'deficit' => '${tr('متوقع أن تتجاوز مصروفات', 'Spending in')} $label ${tr('دخله بنحو', 'is expected to exceed income by about')} ${money(-n(h['saving']))}: ${tr('دخل', 'income')} ${money(h['income'])} ${tr('مقابل مصروفات', 'against spending of')} ${money(h['expense'])}.',
      'below' => '${tr('متوقع أن تنهي', 'You should end')} $label ${tr('بادخار نحو', 'saving about')} ${money(h['saving'])} (${adviserPct(rate ?? 0)})${tr('، أقل من معدلك المعتاد', ', below your usual')} ${adviserPct(usual ?? 0)}.',
      _ => '${tr('متوقع أن تنهي', 'You should end')} $label ${tr('بادخار نحو', 'saving about')} ${money(h['saving'])}${rate == null ? '' : ' (${adviserPct(rate)} ${tr('من الدخل', 'of income')})'}${usual == null ? '' : '${tr('، ومعدلك المعتاد', ', against your usual')} ${adviserPct(usual)}'}.',
    };
    final cashLine = h['status'] == 'short'
        ? ''
        : ' ${tr('السيولة الآن', 'Cash now is')} ${money(h['cash'])}. '
            '${tr('بعد الالتزامات الباقية', 'After the commitments left')} (${money(h['committed'])}) '
            '${tr('والإنفاق المعتاد لبقية الشهر', 'and the usual spending for the rest of the month')} (${money(h['variable'])})${tr('', ',')} '
            '${tr('يُتوقع أن يبقى', 'about')} ${money(h['cashEnd'])}${tr('', ' should remain')}'
            '${n(h['accrued']) > 0 ? '${tr('، أو', ', or')} ${money(h['freeEnd'])} ${tr('بعد سداد المستحقات', 'after paying accrued expenses')}' : ''}.';
    final amort = n(h['amortMonth']) > 0
        ? ' ${tr('ويشمل مصروف الشهر', 'This month\'s spending includes')} ${money(h['amortMonth'])} ${tr('استهلاكًا من مصروفات مقدمة دفعتها سابقًا، لا يمس السيولة.', 'consumed from prepaid expenses paid earlier, which does not touch cash.')}'
        : '';
    return '$verdict$cashLine$amort';
  }

  Widget smartInsightsCard(
      {required Data range,
      required List<String> accounts,
      required List<String> cats,
      required List<String> curs,
      required bool arch,
      required double? expense,
      required double? net,
      required double? ratio,
      required List<MapEntry<dynamic, dynamic>> rankCats,
      required List<MapEntry<String, dynamic>> days,
      required int spendingDays,
      required double elapsed}) {
    final from = '${range['from']}', to = '${range['to']}';
    final monthly = (reportOptions['period'] ?? 'm') == 'm';
    final scope = InsightScope(
        from: from,
        to: to,
        previousFrom: range['pf'] as String?,
        previousTo: range['pt'] as String?,
        accounts: accounts,
        categories: cats,
        currencies: curs,
        archived: arch,
        monthly: monthly);
    // This month: the adviser looks at the whole wallet and ahead. Any other
    // period: a review of what happened (with the report's filters).
    final current = monthly && from.substring(0, 7) == monthNow;
    final model = current ? w.advisor() : w.advisorReview(scope);
    final c = ReferencePalette.of(context);
    if (model['invalid'] == true) {
      return ReferenceCard(
          key: const Key('smart-insights'),
          child: DisplayText(tr('تعذّر التحليل: بعض العملات بلا سعر صرف.', 'Analysis unavailable: some currencies have no exchange rate.')));
    }
    final h = Map<String, dynamic>.from(model['headline'] as Map);
    final facts = rows(model['items']);
    final attention = <(String, String, Data)>[], advice = <(String, String, Data)>[];
    for (final f in facts) {
      final t = adviserText(f);
      if (t == null) continue;
      (f['group'] == 'alert' || f['group'] == 'watch' ? attention : advice)
          .add((t.$1, t.$2, f));
    }
    final events = rows(model['timeline']);
    final all = insightsAll;
    final shownAttention = all ? attention : attention.take(3).toList(),
        shownAdvice = all ? advice : advice.take(2).toList(),
        shownEvents = all ? events : events.take(4).toList();
    final hidden = attention.length - shownAttention.length +
        advice.length - shownAdvice.length +
        events.length - shownEvents.length;
    final status = '${h['status']}';
    final tone = switch (status) {
      'short' || 'deficit' => c.expense,
      'below' => c.gold,
      'review' => c.primary,
      _ => c.income,
    };
    VoidCallback? open(Data f) => f['cat'] == null
        ? null
        : () => drillTransactions(type: 'out', category: '${f['cat']}');
    var index = 0;
    Widget section(String title) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 2),
        child: DisplayText(title,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c.muted)));
    Widget eventRow(Data e, int i) {
      final amount = n(e['amount']);
      final label = switch (e['kind']) {
        'installment-out' || 'installment-in' => '${tr('قسط', 'Installment')} · ${e['label']}',
        'debt-out' || 'debt-in' => '${e['label']}',
        'prepaid-renewal' => '${tr('تجديد', 'Renewal')} · ${e['label']}',
        'income-expected' || 'income-late' || 'rule-in' || 'future-in' =>
          '${catIcon('${e['label']}', 'in')} ${catName('${e['label']}')}',
        _ => '${catIcon('${e['label']}', 'out')} ${catName('${e['label']}')}',
      };
      final when = e['overdue'] == true ? tr('متأخر', 'Overdue') : adviserDate('${e['date']}');
      return InkWell(
          key: ValueKey('advisor-event-$i'),
          onTap: e['cat'] == null || amount > 0 ? null : () => drillTransactions(type: 'out', category: '${e['cat']}'),
          child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(children: [
                SizedBox(
                    width: 74,
                    child: DisplayText(when,
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: e['overdue'] == true ? c.expense : c.muted))),
                Expanded(
                    child: DisplayText(label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13))),
                ReferenceMoneyText('${amount > 0 ? '+' : '−'}${money(amount.abs())}',
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: amount > 0 ? c.income : c.expense)),
              ])));
    }

    return ReferenceCard(
        key: const Key('smart-insights'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          reportHeading(tr('ملاحظات ذكية', 'Smart insights')),
          Container(
              key: const Key('advisor-headline'),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                  color: tone.withOpacity(.09),
                  border: Border.all(color: tone.withOpacity(.35)),
                  borderRadius: BorderRadius.circular(12)),
              child: ReferenceMoneyText(adviserHeadline(h, current: current),
                  style: const TextStyle(fontSize: 13.5, height: 1.6, fontWeight: FontWeight.w600))),
          if (shownAttention.isNotEmpty) ...[
            section(tr('يحتاج انتباهك', 'Needs your attention')),
            for (final a in shownAttention)
              referenceInsight(a.$1, a.$2,
                  warn: a.$3['group'] == 'alert',
                  onTap: open(a.$3),
                  key: ValueKey('insight-${index++}')),
          ],
          if (shownEvents.isNotEmpty) ...[
            section(tr('القادم خلال 30 يومًا', 'Coming up in 30 days')),
            for (var i = 0; i < shownEvents.length; i++) eventRow(shownEvents[i], i),
          ],
          if (shownAdvice.isNotEmpty) ...[
            section(tr('توصيات وفرص', 'Advice and opportunities')),
            for (final a in shownAdvice)
              referenceInsight(a.$1, a.$2, onTap: open(a.$3), key: ValueKey('insight-${index++}')),
          ],
          if (hidden > 0 || all)
            Padding(
                padding: const EdgeInsets.only(top: 10),
                child: ReferenceButton(
                    key: const Key('insights-more'),
                    onPressed: () => refreshView(() => insightsAll = !insightsAll),
                    child: DisplayText(
                        all
                            ? tr('عرض الأهم فقط', 'Show the key points only')
                            : '${tr('عرض التحليل الكامل', 'Show the full analysis')} (+${adviserNumber(hidden)})',
                        style: const TextStyle(fontSize: 13))))
        ]));
  }

}
