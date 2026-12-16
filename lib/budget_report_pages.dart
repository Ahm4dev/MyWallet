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
    final scope = InsightScope(
        from: from,
        to: to,
        previousFrom: range['pf'] as String?,
        previousTo: range['pt'] as String?,
        accounts: accounts,
        categories: cats,
        currencies: curs,
        archived: arch,
        monthly: (reportOptions['period'] ?? 'm') == 'm');
    String cat(Object? c) => '${catIcon('$c', 'out')} ${catName('$c')}';
    String signed(double v) => '${v > 0 ? '+' : '−'}${money(v.abs())}';
    String pct(double v) => '${v.abs().round()}%';
    String dayName(String d) {
      final date = DateTime.parse(d);
      // Day in the app's digits (as in every other date), month by name.
      final day = w.s['nfmt'] == 'hindi' && !en
          ? '${date.day}'.split('').map((c) => '٠١٢٣٤٥٦٧٨٩'[int.parse(c)]).join()
          : '${date.day}';
      return '$day ${DateFormat('MMMM', en ? 'en' : 'ar').format(date)}';
    }
    String names(List<String> list) => list.length <= 1
        ? list.join()
        : '${list.sublist(0, list.length - 1).join('، ')} ${tr('و', 'and ')}${list.last}';

    // [priority, icon, text, onTap, warn]
    final items = <(double, String, String, VoidCallback?, bool)>[];
    void add(double p, String icon, String text,
            {VoidCallback? onTap, bool warn = false}) =>
        items.add((p, icon, text, onTap, warn));

    // 4. Cash until the end of this month.
    if (scope.monthly &&
        from.substring(0, 7) == monthNow &&
        !scope.filtered &&
        arch) {
      final f = w.cashForecast();
      if (f != null) {
        if (f['shortDay'] != null) {
          add(100, '⚠️',
              '${tr('قد لا تكفي السيولة حتى نهاية الشهر: متوقع أن تنخفض تحت الصفر نحو', 'Cash may not last the month: it is expected to go below zero around')} ${dayName('${f['shortDay']}')}${tr('، وأقل رصيد متوقع', ', lowest expected balance')} ${money(f['lowest'])}.',
              warn: true);
        } else {
          add(60, '💧',
              '${tr('متوقع أن يبقى لك نحو', 'You should have about')} ${money(f['end'])} ${tr('سيولة بنهاية الشهر، بعد مصروفات ومستحقات متوقعة', 'in cash at month end, after expected spending and payments of')} ${money(f['expected'])}${n(f['incoming']) > 0 ? '${tr(' ومقبوضات متوقعة', ' and expected receipts of')} ${money(f['incoming'])}' : ''}.');
        }
      }
    }

    // Spending above income in the period.
    if (net != null && net < 0) {
      add(90, '⚠️',
          '${tr('المصروفات تجاوزت الإيرادات بمقدار', 'Expenses exceeded income by')} ${money(-net)}.',
          warn: true);
    } else if (ratio != null) {
      add(25, '💰',
          '${tr('وفّرت', 'You saved')} ${percent(ratio)} ${tr('من دخلك', 'of your income')} (${money(net)}).');
    }

    // 1. What changed against the previous period, and why.
    final change = w.changeDrivers(scope);
    if (change != null) {
      final delta = n(change['delta']),
          drivers = rows(change['drivers']);
      add(
          80,
          delta > 0 ? '📈' : '📉',
          '${delta > 0 ? tr('المصروفات أعلى بـ', 'Spending is up by') : tr('المصروفات أقل بـ', 'Spending is down by')} ${money(delta.abs())} ${tr('عن نفس الفترة السابقة', 'on the same period before')}'
          '${drivers.isEmpty ? '.' : '${delta > 0 ? tr('؛ أكثر ما رفعها: ', '; mostly: ') : tr('؛ أكثر ما خفّضها: ', '; mostly: ')}${drivers.map((d) => '${cat(d['cat'])} (${signed(n(d['delta']))})').join('، ')}.'}',
          onTap: drivers.isEmpty
              ? null
              : () => drillTransactions(
                  type: 'out', category: '${drivers.first['cat']}'));
      final incomeDelta = n(change['incomeDelta']);
      if (incomeDelta != 0) {
        add(55, '💵',
            '${incomeDelta > 0 ? tr('الإيرادات أعلى بـ', 'Income is up by') : tr('الإيرادات أقل بـ', 'Income is down by')} ${money(incomeDelta.abs())} ${tr('عن نفس الفترة السابقة.', 'on the same period before.')}',
            onTap: () => drillTransactions(type: 'in'));
      }
    }

    // 2. Against your usual spending up to the same day of the month.
    final habit = w.habitAnomalies(scope);
    final above = rows(habit['above']);
    for (var i = 0; i < above.length; i++) {
      final a = above[i], usual = n(a['usual']), spent = n(a['spent']);
      add(
          70.0 - i,
          '🔎',
          usual > 0
              ? '${cat(a['cat'])} ${tr('أعلى من عادتك بـ', 'is above your usual by')} ${pct((spent / usual - 1) * 100)}: ${money(spent)} ${tr('مقابل', 'against')} ${money(usual)} ${tr('في المعتاد حتى نفس اليوم.', 'usually by this day.')}'
              : '${cat(a['cat'])} ${tr('غير معتاد هذا الشهر:', 'is unusual this month:')} ${money(spent)} ${tr('ولم يكن يُصرف عليه عادةً حتى هذا اليوم.', 'with little or nothing by this day before.')}',
          onTap: () => drillTransactions(type: 'out', category: '${a['cat']}'));
    }
    for (final b in rows(habit['below'])) {
      add(35, '👏',
          '${tr('أنفقت على', 'You spent')} ${cat(b['cat'])} ${tr('أقل من عادتك بـ', 'less than usual by')} ${money(b['saved'])} ${tr('حتى الآن.', 'so far.')}',
          onTap: () => drillTransactions(type: 'out', category: '${b['cat']}'));
    }

    // 5. What returning to the habit would save.
    final chance = w.savingsChance(habit);
    if (chance != null) {
      final goal = chance['goal'] as Map?, share = n(chance['goalShare']);
      add(
          65,
          '💡',
          '${tr('لو بقي', 'Keeping')} ${names([for (final c in chance['cats']) catName('$c')])} ${tr('عند معدلك لوفّرت نحو', 'at your usual level would save about')} ${money(chance['amount'])} ${tr('هذا الشهر', 'this month')}'
          '${goal == null ? '.' : share >= 1 ? '${tr('، وهذا يكفي لإكمال هدف', ', enough to complete the goal')} «${goal['name']}».' : '${tr('، أي', ', that is')} ${pct(share * 100)} ${tr('من المتبقي لهدف', 'of what is left for the goal')} «${goal['name']}».'}');
    }

    // 6. The same month last year.
    final year = w.lastYear(scope);
    if (year != null) {
      final delta = n(year['delta']), before = n(year['previous']);
      add(
          50,
          '📅',
          '${tr('مقارنة بـ', 'Compared with')} ${monthLabel('${year['from']}'.substring(0, 7))} ${tr('حتى نفس اليوم: المصروفات', 'to the same day: spending is')} ${delta > 0 ? tr('أعلى', 'higher') : tr('أقل', 'lower')} ${tr('بـ', 'by')} ${pct(delta / before * 100)} (${signed(delta)})'
          '${year['cat'] == null ? '.' : '${tr('، أكثرها في', ', mostly in')} ${cat(year['cat'])}.'}');
    }

    // 3. Fixed charges.
    if (!scope.filtered) {
      final fixed = w.fixedCosts();
      // This month only: fixed costs usually paid by now, and what is left.
      if (scope.monthly && from.substring(0, 7) == monthNow) {
        final items = rows(fixed['items']);
        final strong = items.where((i) => i['strong'] == true).toList();
        final late = strong.where((i) => i['late'] == true).take(2);
        for (final i in late) {
          add(75, '⏰',
              '${cat(i['cat'])} (${tr('نحو', 'about')} ${money(i['left'])}) ${tr('لم يُسجَّل هذا الشهر، وعادةً يُدفع حول يوم', 'is not recorded this month; it is usually paid around day')} ${i['day']}.',
              onTap: () =>
                  drillTransactions(type: 'out', category: '${i['cat']}'));
        }
        final due =
            strong.where((i) => i['due'] == true && i['late'] != true).toList();
        if (due.isNotEmpty) {
          final total = due.fold<double>(0, (t, i) => t + n(i['left']));
          add(58, '🧾',
              '${tr('متبقٍ من المصروفات الثابتة هذا الشهر:', 'Fixed costs still due this month:')} ${names([for (final i in due.take(3)) catName('${i['cat']}')])}${due.length > 3 ? tr(' وغيرها', ' and more') : ''} ${tr('بنحو', 'about')} ${money(total)}${tr('، وهي محسوبة في توقع السيولة.', ', included in the cash forecast.')}');
        }
      }
      for (final c in rows(fixed['candidates'])) {
        add(45, '🔁',
            '${tr('يبدو أن', 'It looks like')} ${cat(c['cat'])} ${tr('بنحو', 'of about')} ${money(c['amount'])} ${tr('يتكرر كل شهر ولم يُسجَّل كمعاملة متكررة؛ سجّله ليدخل في التوقع والتنبيهات.', 'repeats every month but is not a recurring entry; add it so forecasts and alerts include it.')}',
            onTap: () => drillTransactions(type: 'out', category: '${c['cat']}'));
      }
      final income = n(fixed['usualIncome']), total = n(fixed['fixed']);
      if (income > 0 && total > 0) {
        add(40, '🧱',
            '${tr('المصاريف الثابتة نحو', 'Fixed costs are about')} ${money(total)} ${tr('شهريًا، أي', 'a month, that is')} ${pct(total / income * 100)} ${tr('من دخلك المعتاد.', 'of your usual income.')}');
      }
    }

    // The earlier insights, lower in the order.
    if (rankCats.isNotEmpty) {
      add(30, '🏷️',
          '${tr('أعلى تصنيف إنفاقًا:', 'Top spending category:')} ${catIcon(rankCats.first.key, 'out')} ${catName(rankCats.first.key)} — ${n(expense) > 0 ? (n(rankCats.first.value) / n(expense) * 100).toStringAsFixed(2) : '0'}% ${tr('من المصروفات', 'of expenses')} (${money(rankCats.first.value)}).',
          onTap: () => drillTransactions(
              type: 'out', category: '${rankCats.first.key}'));
    }
    if (SpendingForecast.month(w,
                accounts: accounts,
                categories: cats,
                currencies: curs,
                archived: arch)?['total']
            case final num projected when projected.isFinite) {
      add(28, '🔭',
          '${tr('المصروفات المتوقعة بنهاية الشهر:', 'Projected month-end expenses:')} ${money(projected)}${tr('، حسب النمط المسجل والمصروفات المجدولة.', ', based on recorded patterns and scheduled expenses.')}');
    }
    if (days.isNotEmpty) {
      add(20, '📅',
          '${tr('أكثر يوم إنفاقًا:', 'Highest spending day:')} ${dayName(days.first.key)} (${money(days.first.value['o'])}).',
          onTap: () => drillTransactions(
              type: 'out', from: days.first.key, to: days.first.key));
    }
    add(10, '🗓️',
        '${tr('أنفقت في', 'Spending on')} $spendingDays ${tr('من', 'of')} ${elapsed.toInt()} ${tr('يوم', 'days')}.');

    items.sort((a, b) => b.$1.compareTo(a.$1));
    const shown = 5;
    final visible = insightsAll ? items : items.take(shown).toList();
    return ReferenceCard(
        key: const Key('smart-insights'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          reportHeading(tr('ملاحظات ذكية', 'Smart insights')),
          for (var i = 0; i < visible.length; i++)
            referenceInsight(visible[i].$2, visible[i].$3,
                onTap: visible[i].$4,
                warn: visible[i].$5,
                key: ValueKey('insight-$i')),
          if (items.length > shown)
            Padding(
                padding: const EdgeInsets.only(top: 8),
                child: ReferenceButton(
                    key: const Key('insights-more'),
                    onPressed: () => refreshView(() => insightsAll = !insightsAll),
                    child: DisplayText(
                        insightsAll
                            ? tr('عرض أهم الملاحظات فقط', 'Show the key insights only')
                            : '${tr('عرض كل الملاحظات', 'Show all insights')} (${items.length})',
                        style: const TextStyle(fontSize: 13))))
        ]));
  }
}
