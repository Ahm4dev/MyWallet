part of 'main.dart';

// Savings goals and gold pages. Split out of main.dart.
extension _GoalsGoldPageSections on _HomeState {
  List<Widget> goals() {
    final list = w.list('goals'),
        plan = w.goalPlan(),
        capacity = w.goalCapacity(),
        target = known(() =>
            list.fold(0.0, (v, g) => v + w.toBase(n(g['target']), g['cur']))),
        allocated = capacity['totalAllocated'],
        needed = known(() => list.fold(0.0, (v, g) {
              final saved = w.goalSaved(g, plan);
              if (saved == null) throw StateError('FX');
              return v + w.toBase(max(0, n(g['target']) - saved), g['cur']);
            })),
        capped = known(() => list.fold(0.0, (v, g) {
              final saved = w.goalSaved(g, plan);
              if (saved == null) throw StateError('FX');
              return v + w.toBase(min(saved, n(g['target'])), g['cur']);
            })),
        pct = target != null && target > 0 && capped != null
            ? min(100.0, capped / target * 100)
            : null,
        // What all dated goals together need saved each month, in the base
        // currency (same rule as each goal's card).
        monthlyTotal = known(() => list.fold(0.0, (v, g) {
              if (!validDate(g['date']) ||
                  '${g['date']}'.compareTo(today) < 0) return v;
              final saved = w.goalSaved(g, plan);
              if (saved == null) throw StateError('FX');
              final left = max(0.0, n(g['target']) - saved);
              if (left <= 0) return v;
              final d = DateTime.parse(g['date']), now = DateTime.parse(today),
                  months = max(1,
                      (d.year - now.year) * 12 + d.month - now.month),
                  scale = pow(10, digits(g['cur'])) / 100;
              return v +
                  w.toBase((left * scale / months).ceil() / scale, g['cur']);
            }));
    final colors = ReferencePalette.of(context);
    Widget note(String text) =>
        DisplayText(text, style: TextStyle(fontSize: 12, color: colors.muted));
    Widget tile(String label, String value, {bool summary = false}) =>
        Container(
            padding: EdgeInsets.symmetric(
                vertical: summary ? 10 : 8, horizontal: 10),
            decoration: BoxDecoration(
                color: colors.panel, borderRadius: BorderRadius.circular(10)),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              DisplayText(label,
                  style: TextStyle(
                      fontSize: summary ? 11.2 : 11,
                      height: 1.6,
                      fontWeight: summary ? FontWeight.w400 : FontWeight.w600,
                      color: colors.muted)),
              SizedBox(height: summary ? 5 : 2),
              ReferenceMoneyText(value,
                  style: TextStyle(
                      fontSize: 15, height: 1.6, fontWeight: FontWeight.w800))
            ]));
    return [
      if (n(capacity['excess']) > 0)
        // The amount stays whole on its own line end, never split.
        ReferenceCard(
            child: Row(children: [
          Expanded(
              child: DisplayText(
                  tr('⚠️ تخصيصات الأهداف تتجاوز المدخرات الفعلية بمقدار',
                      '⚠️ Goal allocations exceed actual savings by'),
                  style: TextStyle(fontSize: 14, color: colors.expense))),
          const SizedBox(width: 8),
          ReferenceMoneyText(money(capacity['excess']),
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: colors.expense))
        ])),
      if (list.isNotEmpty)
        ReferenceCard(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
              Row(children: [
                Expanded(
                    child: DisplayText(
                        tr('تقدّم الأهداف الإجمالي', 'Overall goal progress'),
                        style: const TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w700))),
                DisplayText(pct == null ? '—' : '${pct.round()}%',
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w700))
              ]),
              const SizedBox(height: 8),
              ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: ReferenceProgress(
                      value: n(pct) / 100,
                      minHeight: 8,
                      backgroundColor: colors.color('s3'))),
              const SizedBox(height: 12),
              LayoutBuilder(
                  builder: (context, box) =>
                      Wrap(spacing: 9, runSpacing: 9, children: [
                        for (final item in [
                          [
                            tr('إجمالي المستهدف', 'Total target'),
                            money(target)
                          ],
                          [
                            tr('إجمالي التخصيصات', 'Total allocations'),
                            money(allocated)
                          ],
                          [
                            tr('المطلوب للاكتمال', 'Needed to complete'),
                            money(needed)
                          ],
                          [
                            tr('الادخار الشهري المطلوب', 'Monthly saving needed'),
                            money(monthlyTotal)
                          ]
                        ])
                          SizedBox(
                              width: (box.maxWidth - 9) / 2,
                              child: tile(item[0], item[1], summary: true))
                      ])),
              const SizedBox(height: 10),
              // One distribution covers every goal, so it is edited from
              // here rather than from each goal.
              ReferenceButton(
                  key: const ValueKey('goal-distribution-button'),
                  minHeight: 44,
                  onPressed: () => goalDistribution(),
                  child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        DisplayText(
                            list.any(w.goalLinked)
                                ? tr('🔗 تعديل ربط المدخرات وتوزيعها',
                                    '🔗 Edit savings links and distribution')
                                : tr('🔗 ربط الأهداف بالمدخرات',
                                    '🔗 Link goals to savings'),
                            style: const TextStyle(
                                fontSize: 14, fontWeight: FontWeight.w700))
                      ])),
            ])),
      ReferenceCard(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        sectionTitle(tr('🎯 أهداف الادخار', '🎯 Savings goals'),
            action: list.isEmpty ? null : tr('+ هدف', '+ Goal'),
            actionSize: 14,
            onPressed: () => goalForm()),
        for (final g in list)
          Builder(key: ValueKey('row-goal-${g['id']}'), builder: (context) {
            final target = n(g['target']),
                saved = w.goalSaved(g, plan),
                remaining = saved == null ? null : max(0.0, target - saved),
                progress =
                    saved == null || target <= 0 ? null : saved / target * 100,
                done = n(progress) >= 100,
                months = validDate(g['date'])
                    ? max(
                        1,
                        (DateTime.parse(g['date']).year -
                                    DateTime.parse(today).year) *
                                12 +
                            DateTime.parse(g['date']).month -
                            DateTime.parse(today).month)
                    : null,
                scale = pow(10, digits(g['cur'])) / 100,
                monthly = remaining != null && months != null
                    ? (remaining * scale / months).ceil() / scale
                    : null;
            Widget figure(String label, String value, {Color? color}) =>
                Expanded(
                    child: Container(
                        padding: const EdgeInsets.symmetric(
                            vertical: 8, horizontal: 6),
                        decoration: BoxDecoration(
                            color: colors.panel,
                            borderRadius: BorderRadius.circular(10)),
                        child: Column(children: [
                          DisplayText(label,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  fontSize: 11, color: colors.muted)),
                          const SizedBox(height: 2),
                          FittedBox(
                              fit: BoxFit.scaleDown,
                              child: ReferenceMoneyText(value,
                                  style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                      color: color)))
                        ])));
            // Tapping the card opens the goal, like a budget item.
            return InkWell(
                key: ValueKey('goal-card-${g['id']}'),
                borderRadius: BorderRadius.circular(14),
                onTap: () => goalForm(g),
                child: Container(
                margin: const EdgeInsets.only(top: 12),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                    color: colors.surface,
                    // The same ring as an account card.
                    border: Border.all(color: ReferenceStyle.line(context)),
                    borderRadius: BorderRadius.circular(14)),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(children: [
                        Container(
                            width: 42,
                            height: 42,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                                color: colors.primarySoft,
                                borderRadius: BorderRadius.circular(12)),
                            child: Text(walletIconText(goalIcon(g)),
                                style: const TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w400))),
                        const SizedBox(width: 10),
                        Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              DisplayText(
                                  '${done ? '✅ ' : ''}${g['name'] ?? g['n']}',
                                  style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700)),
                              if (validDate(g['date']))
                                DisplayText(
                                    '📅 ${DateFormat('dd/MM/yyyy').format(DateTime.parse(g['date']))}',
                                    style: TextStyle(
                                        fontSize: 11, color: colors.muted))
                            ])),
                        if (!w.goalLinked(g))
                          ReferenceChoice(
                              fontSize: 12,
                              weight: FontWeight.w600,
                              selected: true,
                              label: tr('+ تخصيص', '+ Allocate'),
                              onTap: () => allocateForm(g))
                      ]),
                      const SizedBox(height: 12),
                      Row(children: [
                        Expanded(
                            child: ClipRRect(
                                borderRadius: BorderRadius.circular(5),
                                child: ReferenceProgress(
                                    value:
                                        (n(progress) / 100).clamp(0.0, 1.0),
                                    minHeight: 10,
                                    backgroundColor: colors.color('s3')))),
                        const SizedBox(width: 10),
                        DisplayText(
                            progress == null ? '—' : '${progress.round()}%',
                            style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: done ? colors.income : colors.primary))
                      ]),
                      const SizedBox(height: 12),
                      Row(children: [
                        figure(tr('المخصص', 'Allocated'),
                            money(saved, g['cur']),
                            color: colors.primary),
                        const SizedBox(width: 6),
                        figure(tr('المستهدف', 'Target'),
                            money(target, g['cur'])),
                        const SizedBox(width: 6),
                        figure(tr('المتبقي', 'Remaining'),
                            done
                                ? tr('مكتمل', 'Complete')
                                : money(remaining, g['cur']),
                            color: done ? colors.income : null)
                      ]),
                      // With a target date: what to save each month to reach it.
                      if (monthly != null &&
                          monthly > 0 &&
                          '${g['date']}'.compareTo(today) >= 0) ...[
                        const SizedBox(height: 10),
                        Container(
                            key: ValueKey('goal-monthly-${g['id']}'),
                            padding: const EdgeInsets.symmetric(
                                vertical: 8, horizontal: 10),
                            decoration: BoxDecoration(
                                color: colors.primarySoft,
                                borderRadius: BorderRadius.circular(10)),
                            child: Row(children: [
                              Expanded(
                                  child: DisplayText(
                                      '${tr('ادخار شهري مطلوب', 'Required monthly saving')} · ${en ? (months == 1 ? '1 month left' : '$months months left') : months == 1 ? 'متبقٍ شهر واحد' : months == 2 ? 'متبقٍ شهران' : months! <= 10 ? 'متبقٍ $months أشهر' : 'متبقٍ $months شهرًا'}',
                                      style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: colors.primary))),
                              ReferenceMoneyText(money(monthly, g['cur']),
                                  style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                      color: colors.primary))
                            ]))
                      ],
                      if (validDate(g['date']) &&
                          '${g['date']}'.compareTo(today) < 0 &&
                          !done)
                        DisplayText(tr('تجاوز الموعد', 'Past target date'),
                            style:
                                TextStyle(fontSize: 14, color: colors.expense)),
                      if ('${g['note'] ?? ''}'.isNotEmpty) note('${g['note']}')
                    ])));
          }),
        if (list.isEmpty)
          empty('أضف هدفًا ثم اختر تخصيصًا يدويًا أو اربطه بالمدخرات الفعلية.',
              'Add a goal, then allocate manually or link it to actual savings.',
              action: '+ إضافة هدف',
              actionEn: '+ Add goal',
              onAction: () => goalForm())
      ]))
    ];
  }

  List<Widget> goldPage() {
    final colors = ReferencePalette.of(context),
        all = w.accounts
            .where((a) => a['type'] == 'gold' && a['arch'] != 1)
            .expand((a) => rows(a['lots']))
            .toList(),
        lots = all
            .where((l) =>
                '${l['d']}'.compareTo(today) <= 0 && w.remainingGold(l) > 0)
            .toList()
          ..sort((a, b) => '${b['d']}'.compareTo('${a['d']}'));
    final price = n(w.s['gold']?['p']),
        grams = lots.fold(0.0, (v, l) => v + w.remainingGold(l)),
        pure =
            lots.fold(0.0, (v, l) => v + w.remainingGold(l) * n(l['k']) / 24),
        priced = lots.where((l) => n(l['p']) > 0).toList(),
        cost = known(() => priced.fold(
            0.0,
            (v, l) =>
                v +
                w.toBase(w.remainingGold(l) * n(l['k']) / 24 * n(l['p']) * 100,
                    'USD'))),
        value =
            price > 0 ? known(() => w.toBase(pure * price * 100, 'USD')) : null,
        pricedValue = price > 0
            ? known(() => w.toBase(
                priced.fold(0.0,
                        (v, l) => v + w.remainingGold(l) * n(l['k']) / 24) *
                    price *
                    100,
                'USD'))
            : null,
        profit =
            cost == null || pricedValue == null ? null : pricedValue - cost,
        karats = lots.map((l) => n(l['k']).toInt()).toSet().toList()
          ..sort((a, b) => b.compareTo(a));
    String weight(double v) => NumberFormat(
            '#,##0.###', !en && w.s['nfmt'] == 'hindi' ? 'ar_EG' : 'en_US')
        .format(v);
    Widget metric(String label, String value, {Color? color}) => ReferenceCard(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          DisplayText(label,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: colors.muted)),
          const SizedBox(height: 3),
          ReferenceMoneyText(value,
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 13,
                  height: 1.3,
                  fontWeight: FontWeight.w700,
                  color: color))
        ]));
    return [
      sectionTitle(tr('🥇 الذهب', '🥇 Gold'),
          action: lots.isEmpty ? null : tr('+ إضافة', '+ Add'),
          onPressed: goldBuyForm),
      if (price <= 0)
        ReferenceButton(
            onPressed: () => refreshMarket(),
            child: DisplayText(tr('⚠️ حدّث سعر الذهب لحساب القيمة والربح',
                '⚠️ Refresh the gold price to calculate value and profit'))),
      if (lots.isNotEmpty) ...[
        LayoutBuilder(
            builder: (context, box) => Wrap(spacing: 8, children: [
                  for (final item in [
                    metric(tr('قيمة الذهب', 'Gold value'), money(value)),
                    metric(
                        tr('ربح / خسارة غير محققة', 'Unrealized gain / loss'),
                        profit == null || priced.isEmpty
                            ? '—'
                            : '${profit >= 0 ? '▲' : '▼'} ${money(profit.abs())} · ${cost != null && cost > 0 ? (profit.abs() / cost * 100).toStringAsFixed(1) : '0'}%',
                        color: profit == null
                            ? null
                            : profit >= 0
                                ? colors.income
                                : colors.expense),
                    metric(tr('إجمالي الجرامات', 'Total grams'),
                        '${weight(grams)} ${tr('جم', 'g')}'),
                    // Display only: the price comes from the market update.
                    metric(
                        tr('السعر الآن · عيار ٢٤', 'Price now · 24K'),
                        price > 0
                            ? safeMoney(() => w.toBase(price * 100, 'USD'))
                            : '—',
                        color: colors.gold)
                  ])
                    SizedBox(width: (box.maxWidth - 8) / 2, child: item)
                ])),
        Row(children: [
          Expanded(
              child: DisplayText(
                  '${tr('آخر تحديث', 'Last update')}: ${n(w.s['gold']?['ts']) <= 0 ? '—' : DateFormat('dd/MM HH:mm').format(DateTime.fromMillisecondsSinceEpoch(n(w.s['gold']['ts']).toInt()))}${'${w.s['gold']?['source'] ?? ''}'.isEmpty ? '' : ' · ${w.s['gold']['source']}'}',
                  style: TextStyle(fontSize: 11.5, color: colors.muted))),
          ReferenceChoice(
              fontSize: 12,
              weight: FontWeight.w700,
              label: tr('⟳ تحديث', '⟳ Refresh'),
              onTap: () => refreshMarket())
        ]),
        const SizedBox(height: 10),
        if (karats.length > 1)
          Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Wrap(spacing: 6, runSpacing: 6, children: [
                ReferenceChoice(
                    label: tr('الكل', 'All'),
                    selected: goldKarat == 'all',
                    onTap: () => refreshView(() => goldKarat = 'all')),
                for (final k in karats)
                  ReferenceChoice(
                      label: '${tr('عيار', 'Karat')} $k',
                      selected: goldKarat == '$k',
                      onTap: () => refreshView(() => goldKarat = '$k'))
              ])),
        for (final lot in lots.where(
            // A karat no longer owned has no chip to turn it off.
            (l) =>
                goldKarat == 'all' ||
                karats.length < 2 ||
                !karats.any((k) => '$k' == goldKarat) ||
                '${n(l['k']).toInt()}' == goldKarat))
          Builder(builder: (context) {
            final lotValue = price > 0
                    ? known(() => w.toBase(
                        w.remainingGold(lot) * n(lot['k']) / 24 * price * 100,
                        'USD'))
                    : null,
                lotCost = n(lot['p']) > 0
                    ? known(() => w.toBase(
                        w.remainingGold(lot) *
                            n(lot['k']) /
                            24 *
                            n(lot['p']) *
                            100,
                        'USD'))
                    : null,
                gain = lotValue == null || lotCost == null
                    ? null
                    : lotValue - lotCost;
            return InkWell(
                onTap: () => openDynamic(
                    tr('تفاصيل القطعة', 'Gold lot details'),
                    () => goldLotDetails(lot).skip(1).toList(),
                    navigationIndex: 2),
                child: ReferenceCard(
                    padding: const EdgeInsets.symmetric(
                        vertical: 10, horizontal: 12),
                    child: Row(children: [
                      Container(
                          width: 44,
                          height: 44,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                              color: colors.goldSoft,
                              borderRadius: BorderRadius.circular(12)),
                          child: GoldPieceIcon('${lot['n'] ?? ''}', size: 32)),
                      const SizedBox(width: 10),
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            DisplayText(goldLotName(lot),
                                style: const TextStyle(
                                    fontSize: 14, fontWeight: FontWeight.w700)),
                            DisplayText(
                                '${weight(w.remainingGold(lot))} ${tr('جم', 'g')} · ${tr('عيار', 'Karat')} ${n(lot['k']).toInt()}',
                                style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: colors.gold)),
                            ReferenceMoneyText(
                                '${lotCost == null ? tr('بدون سعر شراء', 'No purchase price') : '${tr('التكلفة', 'Cost')} ${money(lotCost)}'} · ${DateFormat('dd/MM/yyyy').format(DateTime.parse(lot['d']))}',
                                style: TextStyle(
                                    fontSize: 11.5, color: colors.muted))
                          ])),
                      const SizedBox(width: 8),
                      Flexible(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                            ReferenceMoneyText(money(lotValue),
                                textAlign: TextAlign.left,
                                style: const TextStyle(
                                    fontSize: 14, fontWeight: FontWeight.w700)),
                            if (gain != null)
                              ReferenceMoneyText(
                                  '${gain >= 0 ? '▲' : '▼'} ${money(gain.abs())}',
                                  textAlign: TextAlign.left,
                                  style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: gain >= 0
                                          ? colors.income
                                          : colors.expense))
                          ]))
                    ])));
          }),
        DisplayText(
            tr('الأسعار عالمية استرشادية وقد تختلف عن سوق الصاغة المحلي.',
                'Global indicative prices may differ from local jewellers.'),
            style: TextStyle(
                fontSize: 12, fontWeight: FontWeight.w600, color: colors.muted))
      ] else
        empty('أضف أول ذهب وتابع قيمته وأرباحه أولًا بأول',
            'Add your first gold lot and track its value and gains',
            action: '+ إضافة ذهب',
            actionEn: '+ Add gold',
            onAction: () => goldBuyForm()),
      if (all.any((l) => rows(l['sales']).isNotEmpty))
        ReferenceButton(
            onPressed: () => openDynamic(
                tr('عمليات بيع الذهب', 'Gold sales'),
                () => [
                      for (final lot
                          in all.where((l) => rows(l['sales']).isNotEmpty))
                        ...goldLotDetails(lot).skip(1)
                    ]),
            child: DisplayText(tr('عمليات بيع الذهب', 'Gold sales'))),
      ReferenceButton(
          onPressed: goldAnalysis,
          child: DisplayText(tr('🔭 تحليل الذهب', '🔭 Gold analysis')))
    ];
  }

  List<Widget> goldDetailCards(Data lot) {
    final p = ReferencePalette.of(context),
        remaining = w.remainingGold(lot),
        karat = n(lot['k']);
    final price = n(w.s['gold']?['p']);
    final current = price > 0
        ? known(() => w.toBase(remaining * karat / 24 * price * 100, 'USD'))
        : null;
    final cost = n(lot['p']) > 0
        ? known(
            () => w.toBase(remaining * karat / 24 * n(lot['p']) * 100, 'USD'))
        : null;
    final gain = current == null || cost == null ? null : current - cost;
    String grams(double v) => '${priceNumber(v, digits: 3)} ${tr('جم', 'g')}';
    Widget cell(String label, String value, {Color? color}) => Container(
        padding: const EdgeInsets.all(12),
        constraints: const BoxConstraints(minHeight: 90),
        decoration: BoxDecoration(
            color: p.panel,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: p.border)),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          DisplayText(label,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: p.muted)),
          const SizedBox(height: 5),
          FittedBox(
              fit: BoxFit.scaleDown,
              child: ReferenceMoneyText(value,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w800, color: color)))
        ]));
    final originalCost = n(lot['oc']?['p']) > 0
        ? fmt(
            n(lot['g']) * karat / 24 * n(lot['oc']['p']) * 100, lot['oc']['c'])
        : n(lot['p']) > 0
            ? safeMoney(() =>
                w.toBase(n(lot['g']) * karat / 24 * n(lot['p']) * 100, 'USD'))
            : tr('بدون سعر شراء', 'No purchase price');
    return [
      ReferenceCard(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(
              width: 56,
              height: 56,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                  color: p.goldSoft, borderRadius: BorderRadius.circular(14)),
              child: GoldPieceIcon('${lot['n'] ?? ''}', size: 40)),
          const SizedBox(width: 12),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                DisplayText(goldLotName(lot),
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w800)),
                DisplayText(
                    '${formatEntryValue(n(lot['g']))} ${tr('جم', 'g')} · ${tr('عيار', 'Karat')} ${formatEntryValue(karat)}',
                    style: TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w700, color: p.gold)),
                DisplayText(
                    '${tr('تاريخ الشراء', 'Purchase date')}: ${validDate(lot['d']) ? DateFormat('dd/MM/yyyy').format(DateTime.parse(lot['d'])) : '—'}',
                    style: TextStyle(fontSize: 12, color: p.muted))
              ]))
        ]),
        const SizedBox(height: 14),
        LayoutBuilder(
            builder: (ctx, box) => Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final item in [
                    cell(tr('القيمة الحالية', 'Current value'), money(current),
                        color: p.gold),
                    cell(tr('ربح / خسارة غير محققة', 'Unrealized gain / loss'),
                        money(gain),
                        color: gain == null
                            ? p.muted
                            : gain >= 0
                                ? p.income
                                : p.expense),
                    cell(tr('الوزن المتبقي', 'Remaining weight'),
                        grams(remaining)),
                    cell(tr('مكافئ عيار 24', '24K equivalent'),
                        grams(remaining * karat / 24))
                  ])
                    SizedBox(width: (box.maxWidth - 8) / 2, child: item)
                ])),
        const SizedBox(height: 12),
        kv(tr('الوزن عند الشراء', 'Purchased weight'), grams(n(lot['g'])),
            valueOnLeft: true),
        kv(tr('إجمالي تكلفة الشراء', 'Total purchase cost'), originalCost,
            valueOnLeft: true),
        kv(
            tr('تكلفة المتبقي', 'Remaining cost'),
            cost == null
                ? tr('بدون سعر شراء', 'No purchase price')
                : money(cost),
            valueOnLeft: true),
        const SizedBox(height: 10),
        Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              ReferenceButton(
                  primary: true,
                  onPressed: remaining > 0 ? () => goldSellForm(lot) : null,
                  child: DisplayText(tr('بيع الذهب', 'Sell gold'))),
              ReferenceButton(
                  onPressed: () => goldEdit(lot),
                  child: DisplayText(tr('تعديل القطعة', 'Edit lot')))
            ])
      ])),
      ReferenceCard(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        heading('سجل المبيعات', 'Sales history'),
        if (rows(lot['sales']).isEmpty)
          DisplayText(tr('لا توجد مبيعات لهذه القطعة', 'No sales for this lot'),
              style: TextStyle(color: p.muted)),
        for (final sale in rows(lot['sales']))
          ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.sell_outlined, color: p.gold),
              title: DisplayText('${sale['date']} · ${grams(n(sale['g']))}',
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w700)),
              subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ReferenceMoneyText(fmt(n(sale['amt']), sale['cur'])),
                    ReferenceMoneyText(
                        '${tr('الربح المحقق', 'Realized gain')}: ${w.goldSaleCost(lot, sale) == null ? '—' : fmt(n(sale['amt']) - n(w.goldSaleCost(lot, sale)), sale['cur'])}',
                        style: TextStyle(fontSize: 12, color: p.muted))
                  ]),
              onTap: () => goldSellForm(lot, sale: sale),
              trailing: IconButton(
                  icon: Icon(Icons.delete_outline, color: p.expense),
                  onPressed: () async {
                    if (await confirm(
                        tr('حذف بيع الذهب؟', 'Delete gold sale?'),
                        tr('سيعود الوزن للقطعة وتُحذف المقبوضات المرتبطة.',
                            'The weight returns and the linked receipt is removed.')))
                      await change(() => w.deleteGoldSale(sale['id']));
                  }))
      ])),
      TextButton(
          onPressed: () async {
            if (!await confirm(
                tr('حذف عملية الشراء؟', 'Delete purchase?'),
                tr('ستُحذف القطعة ومبيعاتها والحركات المرتبطة بها.',
                    'Remove this lot, its sales and linked entries?'))) return;
            final deleted =
                await change(() => w.deleteGoldEntry('${lot['id']}'));
            if (deleted && mounted && Navigator.canPop(context))
              Navigator.pop(context);
          },
          child: DisplayText(tr('حذف القطعة', 'Delete lot'),
              style: TextStyle(color: p.expense)))
    ];
  }
}
