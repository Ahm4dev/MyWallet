part of 'main.dart';

// The income and expense chart with its indicators. The home page and the
// reports page both show exactly this block; only the period differs.
extension _FlowChartBlock on _HomeState {
  /// The current month up to today, in the form [selectedRange] gives.
  Data currentMonthRange() {
    final now = monthNow,
        d = DateTime.parse(today),
        previous = addMonths('$now-01', -1).substring(0, 7);
    String two(int v) => v.toString().padLeft(2, '0');
    return {
      'from': '$now-01',
      'to': today,
      'fullTo': '$now-${two(SpendingForecast.days(now))}',
      'eff': d.day,
      'pf': '$previous-01',
      'pt': '$previous-${two(min(d.day, SpendingForecast.days(previous)))}'
    };
  }

  /// The budget of a period made of whole months (0: no line to draw). A
  /// budget is set per category, so it follows the category filter but means
  /// nothing for part of the accounts or currencies.
  double flowBudget(Data range,
      {List<String> accounts = const [],
      List<String> categories = const [],
      List<String> currencies = const []}) {
    final from = '${range['from']}', to = '${range['fullTo']}';
    if (accounts.isNotEmpty ||
        currencies.isNotEmpty ||
        w.list('bud').isEmpty ||
        !from.endsWith('-01') ||
        !shiftDate(to, 1).endsWith('-01')) return 0;
    var total = 0.0, count = 0;
    for (var m = from.substring(0, 7);
        m.compareTo(to.substring(0, 7)) <= 0;
        m = addMonths('$m-01', 1).substring(0, 7)) {
      if (++count > 12) return 0;
      for (final b in w.list('bud')) {
        if (categories.isNotEmpty && !categories.contains(b['cat'])) continue;
        final plan = known(() {
          final value = w.budgetItem(b, m)['plan'];
          return value == null ? double.nan : n(value);
        });
        // One unknown amount makes the whole line wrong.
        if (plan == null || !plan.isFinite) return 0;
        total += plan;
      }
    }
    return total;
  }

  Widget flowChartBlock(Data range, Data q,
      {List<String> accounts = const [],
      List<String> categories = const [],
      List<String> currencies = const [],
      bool archived = true,
      required bool withForecast}) {
    final from = '${range['from']}',
        to = '${range['to']}',
        bad = q['invalid'] == true,
        spent = bad ? null : n(q['o']),
        elapsed = n(range['eff']),
        muted = ReferencePalette.of(context).muted;
    final forecast = withForecast && !opening
        ? SpendingForecast.month(w,
            accounts: accounts,
            categories: categories,
            currencies: currencies,
            archived: archived)
        : null;
    double? delta;
    if (range['pf'] != null && range['pt'] != null) {
      final old = w.query(range['pf'], range['pt'],
          accounts: accounts,
          categories: categories,
          currencies: currencies,
          archived: archived);
      if (spent != null && old['invalid'] != true && n(old['o']) > 0) {
        delta = (spent - n(old['o'])) / n(old['o']) * 100;
      }
    }
    final wholeMonth = from.endsWith('-01') &&
        from.substring(0, 7) == '${range['fullTo']}'.substring(0, 7) &&
        shiftDate('${range['fullTo']}', 1).endsWith('-01');
    Widget metric(String label, String value, {Color? color}) => Expanded(
        child: smallMetric(label, value,
            labelSize: 10.4,
            labelWeight: FontWeight.w400,
            labelColor: ReferencePalette.of(context).dark
                ? muted
                : const Color(0xff64748b),
            valueSize: 13,
            color: color));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ReferenceSegments(
          fontSize: 14,
          labels: [
            DisplayText(tr('تراكمي', 'Cumulative')),
            DisplayText(tr('يومي', 'Daily'))
          ],
          selected: flowCumulative ? 0 : 1,
          onChanged: (i) => refreshView(() => flowCumulative = i == 0)),
      const SizedBox(height: 8),
      if (bad)
        referenceReportEmpty('لا يمكن رسم الفترة: سعر صرف ناقص لبعض الحركات',
            'Chart unavailable: some transactions have no exchange rate')
      else
        ReferenceFlowChart(
            daily: reportBuckets(range, q),
            // A month or a year opens only its part inside the period.
            onDay: (day) => drillTransactions(
                from: day.length == 10
                    ? day
                    : from.compareTo(day) > 0
                        ? from
                        : '$day${day.length == 7 ? '-01' : '-01-01'}',
                to: day.length == 10
                    ? day
                    : to.startsWith(day)
                        ? to
                        : day.length == 7
                            ? '$day-${SpendingForecast.days(day)}'
                            : '$day-12-31'),
            cumulative: flowCumulative,
            hidden: w.s['hide'] == 1,
            hindi: !en && w.s['nfmt'] == 'hindi',
            budget: flowBudget(range,
                accounts: accounts,
                categories: categories,
                currencies: currencies),
            onAdd: () => transactionForm(),
            forecast: forecast?['available'] == true
                ? rows(forecast!['daily'])
                : const [],
            format: (v) => fmt(v),
            english: en),
      const SizedBox(height: 8),
      EqualRow(children: [
        metric(
            tr('متوسط يومي', 'Daily average'),
            money(spent == null || elapsed <= 0
                ? null
                : (spent / elapsed).roundToDouble())),
        const SizedBox(width: 5),
        metric(tr('المتوقع بنهاية الشهر', 'Expected month end'),
            opening && withForecast ? ' ' : money(forecast?['total'])),
        const SizedBox(width: 5),
        metric(
            wholeMonth
                ? tr('مقابل الشهر السابق', 'Vs previous month')
                : tr('مقابل الفترة السابقة', 'Vs previous period'),
            delta == null
                ? '—'
                : '${delta > 0 ? '▲' : delta < 0 ? '▼' : ''} ${delta.abs().toStringAsFixed(2)}٪'
                    .trim(),
            color: delta == null || delta == 0
                ? null
                : delta > 0
                    ? ReferencePalette.of(context).expense
                    : ReferencePalette.of(context).income)
      ])
    ]);
  }
}
