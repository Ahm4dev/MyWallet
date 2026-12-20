part of 'main.dart';

// Home page, the "more" page, voice input and automatic backups. Split out of main.dart.
extension _HomePageSections on _HomeState {
  /// Writes an automatic backup into the chosen folder when one is due (or
  /// right away when [now] is true). Failed attempts are retried at most
  /// every 6 hours, and the same error is shown only once.
  Future<void> maybeAutoBackup({bool now = false}) async {
    final clock = walletClock();
    if (backingUp || !autoBackupEnabled(w)) return;
    if (!now) {
      if (!autoBackupDue(w, clock)) return;
      if (lastBackupAttempt != null &&
          clock.difference(lastBackupAttempt!) < const Duration(hours: 6)) {
        return;
      }
    }
    backingUp = true;
    lastBackupAttempt = clock;
    final settings = autoBackupSettings(w);
    try {
      // Encrypted with the backup password when one is set.
      final bytes =
          await walletBackupBytes(w, await widget.app.loadedBackupKey());
      await writeBackupFile('${settings['uri']}', autoBackupName(clock), bytes,
          n(settings['keep']) > 0 ? n(settings['keep']).toInt() : 5);
      await change(() {
        w.s['abk'] = {
          ...autoBackupSettings(w),
          'last': clock.millisecondsSinceEpoch
        }..remove('err');
      }, undo: false, announce: false, reportErrors: false);
      if (now) {
        message(tr('تم حفظ نسخة احتياطية في المجلد',
            'Backup saved to the folder'));
      }
    } catch (e) {
      final text = e is PlatformException && e.message == 'NO_ACCESS'
          ? tr('لا يوجد إذن بالكتابة في مجلد النسخ الاحتياطي. أعد اختيار المجلد.',
              'No permission to write to the backup folder. Choose it again.')
          : '${tr('تعذّر النسخ الاحتياطي التلقائي', 'Automatic backup failed')}: ${e is PlatformException ? e.message : e}';
      if (now || autoBackupSettings(w)['err'] != text) {
        message(text, error: true);
        await change(() => w.s['abk'] = {...autoBackupSettings(w), 'err': text},
            undo: false, announce: false, reportErrors: false);
      }
    } finally {
      backingUp = false;
    }
  }

  /// Once per app start: if the newest backup is over a month old.

  /// Green card at the top of the transactions page, in the same layout as
  /// the home, budget, reports and account cards.
  Widget transactionHero(
      {Data? ledger,
      bool adjustOnly = false,
      dynamic opening,
      dynamic receipts,
      dynamic payments,
      dynamic net,
      dynamic closing,
      double adjustment = 0}) {
    final cur = ledger?['cur'] as String?,
        monthly = txOptions['period'] == null || txOptions['period'] == 'm';
    return ReferenceCard(
        key: const Key('transactions-hero'),
        hero: true,
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          heroHeader(
              ledger == null
                  ? tr('صافي النتائج', 'Net result')
                  : '${ledger['name']} · ${tr('صافي الحركة', 'Net change')}',
              null,
              heroMonthChip(
                  label: monthly
                      ? null
                      : txOptions['period'] == 'all'
                          ? tr('كل الفترات', 'All dates')
                          : {
                                '7': tr('آخر 7 أيام', 'Last 7 days'),
                                '30': tr('آخر 30 يومًا', 'Last 30 days'),
                                'y': '${tr('سنة', 'Year')} ${month.substring(0, 4)}'
                              }[txOptions['period']] ??
                              tr('فترة مخصصة', 'Custom range'))),
          heroAmount(
              net is num && net.isFinite ? money(net, cur) : money(null),
              negative: net is num && net < 0),
          if (!monthly)
            Padding(
                key: const ValueKey('transaction-period-range'),
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(children: [
                  Expanded(
                      child: DisplayText('📅 ${transactionRangeLabel()}',
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Colors.white.withValues(alpha: .9)))),
                  const SizedBox(width: 8),
                  Material(
                      key: const ValueKey('transaction-current-month'),
                      color: Colors.white,
                      shape: const StadiumBorder(),
                      child: InkWell(
                          customBorder: const StadiumBorder(),
                          onTap: () => removeTransactionFilter('period'),
                          child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 7),
                              child: DisplayText(
                                  tr('الشهر الحالي', 'Current month'),
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: ReferencePalette.of(context)
                                          .primary)))))
                ])),
          heroTiles([
            [
              tr('أول الفترة', 'Opening'),
              money(opening, cur)
            ],
            [
              ledger == null
                  ? tr('الإيرادات', 'Income')
                  : adjustOnly
                      ? tr('تسويات بالزيادة', 'Upward adj.')
                      : tr('المقبوضات', 'Receipts'),
              money(receipts, cur)
            ],
            [
              ledger == null
                  ? tr('المصروفات', 'Expenses')
                  : adjustOnly
                      ? tr('تسويات بالنقص', 'Downward adj.')
                      : tr('المدفوعات', 'Payments'),
              money(payments, cur)
            ]
          ]),
          heroRow(
              ledger == null
                  ? tr('السيولة آخر الفترة', 'Closing liquidity')
                  : tr('رصيد الحساب آخر الفترة', 'Closing account balance'),
              money(closing, cur),
              note: ledger == null
                  ? null
                  : adjustment != 0 && !adjustOnly
                      ? '${tr('تسويات النتائج', 'Filtered adjustments')}: ${money(adjustment, cur)}'
                      : null)
        ]));
  }

  Future<void> pickRecentMonth() async {
    final picked = await showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        builder: (ctx) {
          final c = ReferencePalette.of(ctx), months = recentMonths();
          Widget tile(String m) {
            final selected = m == month &&
                (tab == 4
                    ? (reportOptions['period'] ?? 'm') == 'm'
                    : tab == 1
                        ? (txOptions['period'] ?? 'm') == 'm'
                        : true);
            final d = DateTime.parse('$m-01');
            return Material(
                key: ValueKey('recent-month-$m'),
                color: selected ? c.primary : c.panel,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(color: selected ? c.primary : c.border)),
                child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => Navigator.pop(ctx, m),
                    child: Padding(
                        padding: const EdgeInsets.symmetric(
                            vertical: 12, horizontal: 12),
                        child: Column(children: [
                          DisplayText(
                              DateFormat('MMMM', en ? 'en' : 'ar').format(d),
                              style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: selected ? Colors.white : c.text)),
                          DisplayText(
                              m == monthNow
                                  ? tr('الشهر الحالي', 'This month')
                                  : '${d.year}',
                              style: TextStyle(
                                  fontSize: 11.5,
                                  color: selected
                                      ? Colors.white.withValues(alpha: .85)
                                      : c.muted))
                        ]))));
          }

          return SafeArea(
              top: false,
              child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        DisplayText(tr('اختر الشهر', 'Choose month'),
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 4),
                        DisplayText(
                            tr('الشهر الحالي والأشهر الثلاثة السابقة',
                                'This month and the three before it'),
                            style: TextStyle(fontSize: 12, color: c.muted)),
                        const SizedBox(height: 12),
                        for (var r = 0; r < 2; r++) ...[
                          if (r > 0) const SizedBox(height: 8),
                          Row(children: [
                            Expanded(child: tile(months[r * 2])),
                            const SizedBox(width: 8),
                            Expanded(child: tile(months[r * 2 + 1]))
                          ])
                        ]
                      ])));
        });
    if (picked == null || !mounted) return;
    refreshView(() {
      month = picked;
      if (tab == 4) {
        reportOptions['period'] = 'm';
        reportOptions.remove('from');
        reportOptions.remove('to');
      }
      if (tab == 1) {
        txFilterRevision++;
        txOptions['period'] = 'm';
        txOptions.remove('from');
        txOptions.remove('to');
      }
    });
  }

  /// Label of the reports period on the month pill.

  Widget smallMetric(String label, String value,
          {Color? color,
          Color? labelColor,
          bool tinted = false,
          double? valueSize,
          double? labelSize,
          FontWeight? valueWeight,
          FontWeight? labelWeight}) =>
      Builder(builder: (c) {
        final hero = ReferenceHeroScope.contains(c),
            colors = ReferencePalette.of(c);
        return Container(
            constraints:
                BoxConstraints(minHeight: hero && label.isEmpty ? 42 : 0),
            alignment: hero && label.isEmpty ? Alignment.center : null,
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 7),
            decoration: BoxDecoration(
                color: hero
                    ? Colors.white.withValues(alpha: .14)
                    : tinted
                        ? colors.primarySoft
                        : colors.panel,
                borderRadius: BorderRadius.circular(12)),
            child: Column(children: [
              if (label.isNotEmpty)
                DisplayText(label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: labelSize ?? 11,
                        fontWeight: labelWeight ?? FontWeight.w600,
                        height: 1.55,
                        color: hero
                            ? Colors.white.withValues(alpha: .85)
                            : labelColor ?? colors.muted)),
              ReferenceMoneyText(value,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: valueSize ?? (hero ? 13 : 15),
                      fontWeight: valueWeight ??
                          (hero ? FontWeight.w800 : FontWeight.w700),
                      height: hero ? 1.35 : 1.55,
                      color: hero ? Colors.white : color ?? colors.text))
            ]));
      });

  List<Widget> home() {
    final cm = monthNow,
        q = w.query('$cm-01', today),
        cash = w.cash('$cm-01', today, incomePeriod: true),
        current = DateTime.parse(today),
        count = DateTime(current.year, current.month + 1, 0).day,
        left = count - current.day + 1,
        forecast = SpendingForecast.month(w);
    final budget = knownBudget(cm);
    final available = known(w.available),
        saved = known(() => w.accounts
            .where(w.liquid)
            .fold(0.0, (v, a) => v + w.toBase(w.reserved(a), a['cur'])));
    final incoming = q['invalid'] == true ? null : q['i'],
        spent = q['invalid'] == true ? null : q['o'];
    Widget hero() {
      final total = n(incoming) + n(spent);
      var progress = total > 0 ? n(incoming) / total : 0.0;
      final mode = w.s['hbar'] ?? 'inc';
      if (mode == 'bud') {
        progress = n(budget?['plan']) > 0
            ? n(budget?['spent']) / n(budget?['plan'])
            : 0;
      } else if (mode == 'sav')
        progress = n(incoming) > 0 ? (n(incoming) - n(spent)) / n(incoming) : 0;
      else if (mode == 'mon')
        progress = current.day / count;
      else if (mode == 'goal') {
        final goalTotal = known(() => w
                .list('goals')
                .fold(0.0, (v, g) => v + w.toBase(n(g['target']), g['cur']))),
            goalSaved = known(() => w.list('goals').fold(
                0.0,
                (v, g) =>
                    v +
                    w.toBase(
                        min(
                            w.goalSaved(g) ??
                                (throw StateError('Missing allocation rate')),
                            n(g['target'])),
                        g['cur'])));
        progress = n(goalTotal) > 0 ? n(goalSaved) / n(goalTotal) : 0;
      }
      String visible(dynamic v) => w.s['hide'] == 1 ? '••••••' : money(v);
      Widget edgeRow(String label, dynamic value) => Container(
          margin: const EdgeInsets.only(top: 8),
          padding: const EdgeInsets.only(top: 8),
          decoration: BoxDecoration(
              border: Border(
                  top: BorderSide(color: Colors.white.withValues(alpha: .19)))),
          key: label == tr('المبالغ المجنبة للادخار', 'Reserved savings')
              ? const ValueKey('home-hero-reserve-divider')
              : null,
          child: SizedBox(
              height: 20.2,
              child: Row(children: [
                Expanded(
                    child: DisplayText(label,
                        style: const TextStyle(fontSize: 11, height: 1.65))),
                ReferenceMoneyText(visible(value),
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: value is num && value < 0
                            ? const Color(0xfffde68a)
                            : Colors.white))
              ])));
      // Exactly the budget page's "budget remaining" (overspent items count
      // as zero), shown in the tile below and subtracted here.
      final budgetLeft = budgetRemaining(budget);
      final after = available == null || budgetLeft == null
          ? null
          : available - budgetLeft;
      return ReferenceCard(
          hero: true,
          feature: true,
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
                height: 38,
                child: Row(children: [
                  Expanded(
                      child: Row(children: [
                    Flexible(
                        child: DisplayText(
                            tr('إجمالي النقدية والبنوك',
                                'Cash and bank accounts'),
                            style: TextStyle(
                                fontSize: 12,
                                color: Colors.white.withValues(alpha: .85)))),
                    SizedBox(
                        width: 44,
                        height: 44,
                        child: IconButton(
                            padding: EdgeInsets.zero,
                            onPressed: () => change(
                                () => w.s['hide'] = w.s['hide'] == 1 ? 0 : 1,
                                undo: false),
                            icon: ReferenceIcon(
                                w.s['hide'] == 1 ? 'eyeoff' : 'eye',
                                color: Colors.white)))
                  ])),
                  DisplayText(monthLabel(cm),
                      style: TextStyle(
                          fontSize: 12, color: Colors.white.withValues(alpha: .85)))
                ])),
            Padding(
                padding: EdgeInsets.only(
                    top: 2,
                    bottom:
                        w.accounts.any((a) => w.liquid(a) && w.reserved(a) > 0)
                            ? 0
                            : 8),
                child: CountUpMoney(
                    key: const ValueKey('home-hero-balance'),
                    value: available,
                    format: (v) => money(v),
                    fallback: w.s['hide'] == 1 ? '••••••' : null,
                    style: const TextStyle(
                        fontSize: 32,
                        height: 1.2,
                        letterSpacing: -.3,
                        fontWeight: FontWeight.w800))),
            if (w.accounts.any((a) => w.liquid(a) && w.reserved(a) > 0))
              edgeRow(tr('المبالغ المجنبة للادخار', 'Reserved savings'), saved),
            if (mode != 'off')
              Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: Stack(children: [
                        ReferenceProgress(
                            key: const ValueKey('home-hero-progress'),
                            value: progress.clamp(0.0, 1.0),
                            minHeight: 4,
                            radius: 3,
                            fillRadius: 3,
                            backgroundColor: Colors.white.withValues(alpha: .2),
                            color: mode == 'bud' && progress > 1
                                ? const Color(0xfff87171)
                                : mode == 'bud' && progress >= .8
                                    ? const Color(0xfffb923c)
                                    : const Color(0xfffde68a)),
                        if (mode == 'bud')
                          Positioned.fill(
                              child: LayoutBuilder(
                                  builder: (context, constraints) =>
                                      Stack(clipBehavior: Clip.none, children: [
                                        PositionedDirectional(
                                            start: constraints.maxWidth *
                                                    current.day /
                                                    count -
                                                1,
                                            top: 0,
                                            bottom: 0,
                                            child: Container(
                                                key: const ValueKey(
                                                    'home-budget-day-marker'),
                                                width: 2,
                                                color: Colors.white
                                                    .withValues(alpha: .95)))
                                      ]))),
                      ]))),
            Row(children: [
              for (final pair in [
                [tr('إيرادات', 'Income'), incoming],
                [tr('مصروفات', 'Expenses'), spent],
                [tr('متبقي الموازنة', 'Budget left'), budgetLeft]
              ]) ...[
                Expanded(
                    child: HeroStatTile(pair[0] as String, visible(pair[1]),
                        kind: HeroStatTile.kindOf(pair[0] as String))),
                if (pair[0] != tr('متبقي الموازنة', 'Budget left'))
                  const SizedBox(width: 8)
              ]
            ]),
            if (after != null)
              edgeRow(
                  tr('الرصيد بعد إنفاق متبقي الموازنة',
                      'Balance after remaining budget'),
                  after),
            if (available != null)
              edgeRow(
                  '${tr('السيولة لكل يوم متبق', 'Liquidity per remaining day')} ($left ${tr('يومًا', 'days')})',
                  moneyRound(available / left, w.base))
          ]));
    }

    Widget accountBlock() {
      final visibleAccounts = sortedAccounts()
          .where((a) => a['arch'] != 1 && w.balance(a).round() != 0)
          .toList();
      return ReferenceCard(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        sectionTitle(tr('الحسابات', 'Accounts'),
            action: tr('+ حساب', '+ Account'), onPressed: () => accountForm()),
        for (var i = 0; i < visibleAccounts.length; i++)
          accountTile(visibleAccounts[i],
              separator: i < visibleAccounts.length - 1),
        if (!w.accounts.any(
            (a) => w.liquid(a) && a['arch'] != 1 && w.balance(a).round() != 0))
          empty('أضف حسابًا', 'Add an account',
              action: '+ إضافة حساب',
              actionEn: '+ Add account',
              onAction: () => accountForm())
      ]));
    }

    Widget monthBlock() {
      final stats = w.month(cm),
          previous = addMonths('$cm-01', -1).substring(0, 7),
          comparison = w.query('$previous-01',
              '$previous-${min(current.day, SpendingForecast.days(previous)).toString().padLeft(2, '0')}'),
          delta = n(comparison['o']) > 0
              ? (n(spent) - n(comparison['o'])) / n(comparison['o']) * 100
              : null;
      return ReferenceCard(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        sectionTitle(
            '📊 ${tr('ملخص الشهر', 'Monthly summary')} ${monthLabel(cm)}',
            action: tr('التقارير', 'Reports'),
            onPressed: () => refreshView(() => tab = 4)),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(
              child: smallMetric(tr('إيرادات', 'Income'), money(incoming),
                  color: ReferencePalette.of(context).income)),
          const SizedBox(width: 8),
          Expanded(
              child: smallMetric(tr('مصروفات', 'Expenses'), money(spent),
                  color: ReferencePalette.of(context).expense))
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
              child: smallMetric(
                  tr('صافي الإيرادات والمصروفات', 'Income less expenses'),
                  money(stats['net']))),
          const SizedBox(width: 8),
          Expanded(
              child: smallMetric(
                  tr('رصيد البنوك والنقدية', 'Cash and bank balance'),
                  money(cash['close']),
                  tinted: true))
        ]),
        const SizedBox(height: 10),
        ReferenceSegments(
            fontSize: 14,
            labels: [
              DisplayText(tr('تراكمي', 'Cumulative')),
              DisplayText(tr('يومي', 'Daily'))
            ],
            selected: monthCumulative ? 0 : 1,
            onChanged: (i) => refreshView(() => monthCumulative = i == 0)),
        const SizedBox(height: 8),
        if (q['invalid'] != true)
          ReferenceFlowChart(
              daily: flowDays(cm, q),
              onDay: (day) => drillTransactions(from: day, to: day),
              cumulative: monthCumulative,
              hidden: w.s['hide'] == 1,
              hindi: !en && w.s['nfmt'] == 'hindi',
              budget: n(budget?['plan']),
              onAdd: () => transactionForm(),
              forecast: rows(forecast?['daily']),
              format: (v) => fmt(v),
              english: en),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
              child: smallMetric(
                  tr('متوسط يومي', 'Daily average'),
                  labelSize: 10.4,
                  labelWeight: FontWeight.w400,
                  labelColor: ReferencePalette.of(context).dark
                      ? ReferencePalette.of(context).muted
                      : const Color(0xff64748b),
                  valueSize: 13,
                  money(spent == null
                      ? null
                      : (n(spent) / current.day).roundToDouble()))),
          const SizedBox(width: 5),
          Expanded(
              child: smallMetric(
                  tr('المتوقع بنهاية الشهر', 'Expected month end'),
                  labelSize: 10.4,
                  labelWeight: FontWeight.w400,
                  labelColor: ReferencePalette.of(context).dark
                      ? ReferencePalette.of(context).muted
                      : const Color(0xff64748b),
                  valueSize: 13,
                  money(forecast?['total']))),
          const SizedBox(width: 5),
          Expanded(
              child: smallMetric(
                  tr('مقابل الشهر الماضي', 'Vs previous month'),
                  labelSize: 10.4,
                  labelWeight: FontWeight.w400,
                  labelColor: ReferencePalette.of(context).dark
                      ? ReferencePalette.of(context).muted
                      : const Color(0xff64748b),
                  valueSize: 13,
                  delta == null
                      ? '—'
                      : '${delta > 0 ? '▲' : '▼'} ${delta.abs().toStringAsFixed(2)}٪',
                  color: delta == null
                      ? null
                      : delta > 0
                          ? ReferencePalette.of(context).expense
                          : ReferencePalette.of(context).income))
        ])
      ]));
    }

    final cards = <String, Widget Function()>{
      'hero': hero,
      'acc': accountBlock,
      'debt': () => !w.list('debts').any((d) => w.debtLeftAt(d, today) > 0)
          ? const SizedBox()
          : ReferenceCard(
              child: Column(children: [
              sectionTitle(
                  tr('الحقوق والالتزامات', 'Receivables & payables')),
              ...w
                  .list('debts')
                  .where((d) => w.debtLeftAt(d, today) > 0)
                  .map(debtTile)
            ])),
      'month': monthBlock,
      'mkt': marketCard
    };
    final layout = rows(w.s['home']);
    return [
      if (!w.accounts.any((a) => w.liquid(a) && a['arch'] != 1))
        ReferenceCard(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
              DisplayText(tr('ابدأ بإضافة حساب', 'Start with an account'),
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              DisplayText(
                  tr('أضف حسابًا بنكيًا أو نقدية.',
                      'Add a bank or cash account.'),
                  style: TextStyle(
                      fontSize: 12, color: ReferencePalette.of(context).muted)),
              const SizedBox(height: 8),
              ReferenceButton(
                  primary: true,
                  onPressed: () => accountForm(),
                  child: DisplayText(tr('+ حساب', '+ Account')))
            ])),
      for (final row in layout)
        if (row['on'] != 0 && cards.containsKey(row['k'])) cards[row['k']]!()
    ];
  }

  /// The More tab: the app card, the tools as tiles, then every setting
  /// (they used to sit one level deeper, behind a Settings row).
  List<Widget> more() {
    final palette = ReferencePalette.of(context);
    final tools = <List<dynamic>>[
      [
        '🗓️',
        tr('المقدم والمستحق', 'Prepaid and accrued'),
        tr('تمويل واستهلاك وتسوية', 'Funding, recognition and settlement'),
        () => openDynamic(
            tr('المقدم والمستحق', 'Prepaid and accrued'), prepaidPage)
      ],
      [
        '🤝',
        tr('الحقوق والالتزامات', 'Receivables & payables'),
        tr('السلف والاستلام والسداد', 'Loans, receipts and repayment'),
        () => openDynamic(
            tr('الحقوق والالتزامات', 'Receivables & payables'), referenceDebts)
      ],
      [
        '⚖️',
        tr('تسويات الأرصدة', 'Balance adjustments'),
        tr('مطابقة أرصدة البنك والنقد', 'Reconcile bank and cash balances'),
        () => openDynamic(
            tr('تسويات الأرصدة', 'Balance adjustments'), reconciliationPage)
      ],
      [
        '🔁',
        tr('الحركات المتكررة', 'Recurring transactions'),
        tr('رواتب واشتراكات دورية', 'Recurring salaries and subscriptions'),
        () => openDynamic(
            tr('الحركات المتكررة', 'Recurring transactions'), recurringPage)
      ],
    ];
    Widget heading(String text) => Padding(
        padding: const EdgeInsetsDirectional.only(start: 4, top: 6, bottom: 8),
        child: DisplayText(text,
            style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: palette.muted)));
    final backup = autoBackupSettings(w), last = n(backup['last']);
    final backupNote = !autoBackupEnabled(w)
        ? tr('Excel · JSON · النسخ التلقائي غير مفعّل',
            'Excel · JSON · automatic backup off')
        : last > 0
            ? '${tr('آخر نسخة', 'Last backup')}: ${DateFormat(en ? 'd MMM, HH:mm' : 'd MMM، HH:mm', en ? 'en' : 'ar').format(DateTime.fromMillisecondsSinceEpoch(last.toInt()))}'
            : tr('Excel · JSON · لا توجد نسخة بعد', 'Excel · JSON · no backup yet');
    return [
      // App card (was the top of the Settings page).
      ReferenceCard(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
          child: Row(children: [
            Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: palette.primarySoft,
                    borderRadius: BorderRadius.circular(14)),
                child: const DisplayText('💳', style: TextStyle(fontSize: 24))),
            const SizedBox(width: 12),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  const DisplayText('MyWallet',
                      style:
                          TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                  DisplayText(
                      'v$appVersion · ${symbol(w.base)} · ${en ? 'English' : 'العربية'}',
                      style: TextStyle(fontSize: 12, color: palette.muted))
                ]))
          ])),
      heading(tr('الأدوات', 'Tools')),
      for (var i = 0; i < tools.length; i += 2)
        Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: IntrinsicHeight(
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                  for (var j = i; j < i + 2 && j < tools.length; j++) ...[
                    if (j > i) const SizedBox(width: 10),
                    Expanded(
                        child: moreTile(tools[j][0] as String,
                            tools[j][1] as String, tools[j][2] as String,
                            tools[j][3] as VoidCallback))
                  ]
                ]))),
      ReferenceCard(
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
          child: moreRow(
              '✅',
              tr('المهام والملاحظات', 'Tasks and notes'),
              '${w.list('tasks').where((t) => n(t['d']) == 0).length} ${tr('مهمة مفتوحة', 'open tasks')} · ${w.list('notes').length} ${tr('ملاحظة', 'notes')}',
              () => openDynamic(tr('المهام والملاحظات', 'Tasks and notes'),
                  notesHub,
                  onSwipe: notesSwipe),
              divider: false)),
      heading(tr('الإعدادات', 'Settings')),
      ReferenceCard(
          key: const ValueKey('more-settings'),
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
          child: Column(children: [
            moreRow(
                '🌐',
                tr('اللغة والمظهر', 'Language and appearance'),
                '${en ? 'English' : 'العربية'} · ${tr({
                      'auto': 'تلقائي',
                      'light': 'فاتح',
                      'dark': 'داكن'
                    }[w.s['theme']] ?? 'تلقائي', '${w.s['theme']}')}',
                () => openDynamic(tr('اللغة والمظهر', 'Language and appearance'),
                    referenceAppearance)),
            moreRow(
                '🏠',
                tr('تخصيص الصفحة الرئيسية', 'Customize home'),
                '${rows(w.s['home']).where((c) => c['on'] != 0).length}/${rows(w.s['home']).length} ${tr('كروت ظاهرة', 'visible cards')}',
                () => openDynamic(tr('تخصيص الصفحة الرئيسية', 'Customize home'),
                    referenceHomeSettings)),
            moreRow(
                '💱',
                tr('العملات والأسعار', 'Currencies and prices'),
                '${symbol(w.base)} · ${tr('تحديث يدوي أو تلقائي', 'Manual or automatic updates')}',
                () => openDynamic(tr('العملات والأسعار', 'Currencies and prices'),
                    referenceCurrencies)),
            moreRow(
                '🎤',
                tr('الإدخال الصوتي', 'Voice input'),
                tr('إعدادات التعرف على الكلام', 'Speech recognition settings'),
                () => openDynamic(
                    tr('الإدخال الصوتي', 'Voice input'), referenceVoice)),
            moreRow(
                '🔒',
                tr('الأمان والخصوصية', 'Security and privacy'),
                widget.app.security['hash'] == null
                    ? tr('القفل غير مفعّل', 'Lock disabled')
                    : tr('القفل مفعّل', 'Lock enabled'),
                () => openDynamic(tr('الأمان والخصوصية', 'Security and privacy'),
                    referenceSecurity)),
            moreRow(
                '🏷️',
                tr('التصنيفات', 'Categories'),
                '${w.list('cat').length} ${tr('تصنيف', 'categories')}',
                () => openDynamic(
                    tr('التصنيفات', 'Categories'), referenceCategories)),
            moreRow(
                '💾',
                tr('النسخ الاحتياطي', 'Backups'),
                backupNote,
                () => openDynamic(
                    tr('النسخ الاحتياطي', 'Backups'), referenceBackups),
                divider: false)
          ]))
    ];
  }

  /// Opens the settings: they now live on the More tab.
  void showSettings() => refreshView(() {
        tab = 5;
        detail = null;
      });

  Widget moreTile(
      String icon, String title, String subtitle, VoidCallback onTap) {
    final palette = ReferencePalette.of(context);
    return Material(
        color: palette.surface,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: palette.border)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              onTap();
            },
            child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                          width: 46,
                          height: 46,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                              gradient: LinearGradient(
                                  begin: AlignmentDirectional.topStart,
                                  end: AlignmentDirectional.bottomEnd,
                                  colors: [
                                    palette.primarySoft,
                                    palette.primarySoft.withValues(alpha: .55)
                                  ]),
                              borderRadius: BorderRadius.circular(14)),
                          child: DisplayText(icon,
                              style: const TextStyle(
                                  fontSize: 22, fontWeight: FontWeight.w600))),
                      const SizedBox(height: 10),
                      DisplayText(title,
                          style: const TextStyle(
                              fontSize: 14.5, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      DisplayText(subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 11.5,
                              height: 1.5,
                              fontWeight: FontWeight.w600,
                              color: palette.muted))
                    ]))));
  }

  Widget moreRow(String icon, String title, String subtitle, VoidCallback onTap,
          {bool divider = true}) =>
      InkWell(
          onTap: onTap,
          child: Container(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
              decoration: BoxDecoration(
                  border: divider
                      ? Border(
                          bottom:
                              BorderSide(color: ReferenceStyle.line(context)))
                      : null),
              child: Row(children: [
                Container(
                    width: 42,
                    height: 42,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                        color: ReferencePalette.of(context).primarySoft,
                        borderRadius: BorderRadius.circular(12)),
                    child: DisplayText(icon,
                        style: const TextStyle(
                            fontSize: 21, fontWeight: FontWeight.w600))),
                const SizedBox(width: 10),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      DisplayText(title,
                          style: const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w700)),
                      DisplayText(subtitle,
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: ReferencePalette.of(context).muted))
                    ])),
                Icon(Icons.chevron_left,
                    size: 18, color: ReferencePalette.of(context).muted)
              ])));

  Future<void> voiceInput() async {
    await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (ctx) => VoiceSheet(
            wallet: w,
            apply: (items, management) => change(() {
                  final engine = VoiceEngine(w);
                  if (management) {
                    engine.applyCommands(items);
                  } else {
                    engine.saveItems(items);
                  }
                }),
            edit: (item) async {
              final r = await form(tr('مراجعة الحركة', 'Review transaction'), [
                field('amt', 'المبلغ', 'Amount',
                    number: true, value: n(item['amt']) / 100),
                field('acc', 'الحساب', 'Account',
                    options: accountOptions(cashOnly: true),
                    value: item['acc']),
                if (item['type'] == 'tr')
                  field('to', 'الحساب المستلم', 'Destination',
                      options: accountOptions(cashOnly: true),
                      value: item['to']),
                if (item['type'] == 'tr')
                  field('amt2', 'مبلغ الاستلام', 'Received amount',
                      number: true, value: n(item['amt2']) / 100),
                if (item['type'] != 'tr' && item['dbt'] == null)
                  field('cat', 'التصنيف', 'Category',
                      options: {
                        for (final c in w
                            .list('cat')
                            .where((c) => c['t'] == item['type']))
                          '${c['n']}': catName(c['n'])
                      },
                      value: item['cat']),
                field('date', 'التاريخ', 'Date',
                    type: 'date', value: item['date']),
                field('note', 'ملاحظة', 'Note', value: item['note'])
              ]);
              if (r == null) return null;
              return {
                ...item,
                ...r,
                'amt': amount(r['amt']),
                'cur': w.account(r['acc'])?['cur'],
                if (item['type'] == 'tr') 'amt2': amount(r['amt2'])
              };
            },
            navigate: (target) {
              final tabs = {
                'home': 0,
                'tx': 1,
                'acc': 2,
                'bud': 3,
                'rep': 4,
                'money': 5
              };
              if (tabs.containsKey(target)) {
                refreshView(() {
                  tab = tabs[target]!;
                  detail = null;
                });
              } else if (target == 'sav') {
                refreshView(() {
                  tab = 2;
                  accTab = 1;
                  detail = null;
                });
              } else if (target == 'set') {
                showSettings();
              } else if (target == 'alr') {
                openDynamic(tr('الإشعارات', 'Notifications'), notifications);
              }
            }));
  }
}
