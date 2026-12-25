part of 'main.dart';

// Zakat on money and gold. The count itself is in zakat.dart.
extension _ZakatPageSections on _HomeState {
  void openZakat() {
    openDynamic(tr('الزكاة', 'Zakat'),
        zakatPage);
    // Past days are valued at their own gold price: fetched once if the app
    // has not kept the history yet.
    unawaited(widget.app.loadZakatPrices(download: true));
  }

  String hijri(dynamic date) =>
      hijriLabel('$date', english: en, hindi: w.s['nfmt'] == 'hindi');
  String plainDate(dynamic date) => isolateText(
      DateFormat('dd/MM/yyyy').format(DateTime.parse('$date')));
  String zakatDate(dynamic date) => '${hijri(date)} · ${plainDate(date)}';
  Widget zakatRow(String label, String value, {Color? color}) =>
      kv(label, value,
          color: color, labelSize: 13, valueSize: 14, valueOnLeft: !en);
  String zakatGrams(double g) =>
      '${NumberFormat('#,##0.##', !en && w.s['nfmt'] == 'hindi' ? 'ar_EG' : 'en_US').format(g)} ${tr('جم', 'g')}';

  /// One line about zakat under its tile on the More page.
  String zakatSummary() {
    if (!w.zakatOn) return tr('الاحتساب متوقف', 'Counting is off');
    final z = w.zakat();
    if ((z['missing'] as List).isNotEmpty) {
      return tr('حدّث الأسعار لبدء الاحتساب', 'Update prices to start');
    }
    if (n(z['outstanding']) > 0) {
      return '${tr('المستحق', 'Due now')}: ${money(z['outstanding'])}';
    }
    if (z['due'] == null) {
      return tr('لم يبلغ مالك نصاب الذهب', 'Below the gold nisab');
    }
    return '${tr('الحول', 'Year ends')}: ${hijri(z['due'])}';
  }

  List<Widget> zakatPage() {
    final cfg = w.zakatSettings;
    if (!w.zakatOn) {
      return [
        ReferenceSection(children: [
          stoggle(
              tr('احتساب الزكاة', 'Count zakat'),
              tr('يتابع بلوغ المال نصاب الذهب وتمام الحول وينبهك بموعد الزكاة وقيمتها.',
                  'Follows the gold nisab and the lunar year, and tells you when zakat is due and how much.'),
              false,
              (_) => change(() => w.setZakat({'on': 1})),
              border: false)
        ])
      ];
    }
    final z = w.zakat();
    final missing = List<String>.from(z['missing']);
    if (missing.isNotEmpty) {
      return [
        ReferenceSection(
            title: tr('⚠️ أسعار ناقصة', '⚠️ Missing prices'),
            description:
                '${tr('لا يمكن احتساب النصاب قبل توفر', 'The nisab needs')}: ${missing.map((c) => c == 'gold' ? tr('سعر الذهب', 'the gold price') : '${tr('سعر صرف', 'the rate of')} $c').join('، ')}',
            children: [
              sb(tr('⟳ تحديث الأسعار', '⟳ Refresh prices'),
                  () => refreshMarket(),
                  primary: true)
            ]),
        ...zakatOptions(cfg)
      ];
    }
    final now = Map<String, dynamic>.from(z['now']),
        years = rows(z['years']),
        open = years.where((y) => n(y['left']) > 0).toList(),
        outstanding = n(z['outstanding']),
        running = z['due'] != null,
        enough = n(now['base']) >= n(now['nisab']) && n(now['base']) > 0;
    return [
      ReferenceCard(
          key: const ValueKey('zakat-hero'),
          hero: true,
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            heroHeader(outstanding > 0
                ? tr('زكاة مستحقة الآن', 'Zakat due now')
                : running
                    ? tr('الزكاة المتوقعة عند تمام الحول',
                        'Expected zakat at the end of the year')
                    : tr('لا زكاة حاليًا', 'No zakat now')),
            heroAmount(money(outstanding > 0
                ? outstanding
                : running
                    ? z['expectedLeft']
                    : 0)),
            if (open.isNotEmpty)
              DisplayText(
                  '${tr('حال الحول في', 'The year ended on')} ${zakatDate(open.last['due'])}',
                  style: const TextStyle(fontSize: 12)),
            if (running) ...[
              const SizedBox(height: 10),
              ReferenceProgress(
                  value: 1 - n(z['days']) / max(1, n(z['length'])),
                  minHeight: 7,
                  color: Colors.white,
                  backgroundColor: Colors.white.withValues(alpha: .25)),
              const SizedBox(height: 8),
              EqualRow(children: [
                Expanded(
                    child: smallMetric(
                        tr('بداية الحول', 'Year started'), hijri(z['start']),
                        valueSize: 11.5)),
                const SizedBox(width: 6),
                Expanded(
                    child: smallMetric(
                        tr('تمام الحول', 'Year ends'), hijri(z['due']),
                        valueSize: 11.5)),
                const SizedBox(width: 6),
                Expanded(
                    child: smallMetric(tr('المتبقي', 'Left'),
                        daysText(n(z['days']).toInt(), english: en),
                        valueSize: 11.5))
              ]),
              const SizedBox(height: 6),
              DisplayText(
                  '${tr('بالميلادي', 'Gregorian')}: ${plainDate(z['start'])} ${en ? '→' : '←'} ${plainDate(z['due'])}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 11,
                      color: Colors.white.withValues(alpha: .85)))
            ] else
              DisplayText(
                  enough
                      ? tr('يبدأ الحول من اليوم الذي يكتمل فيه النصاب.',
                          'The year starts on the day the nisab is reached.')
                      : '${tr('ينقص مالك عن النصاب', 'Short of the nisab by')} ${money(n(now['nisab']) - n(now['base']))}',
                  style: const TextStyle(fontSize: 12))
          ])),
      Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(children: [
            Expanded(
                child: sb(tr('تسجيل إخراج زكاة', 'Record a zakat payment'),
                    () => zakatPaymentForm(),
                    primary: true))
          ])),
      ReferenceSection(
          key: const ValueKey('zakat-wealth'),
          title: tr('⚖️ الوعاء الزكوي اليوم', '⚖️ Zakatable wealth today'),
          children: [
            zakatRow(tr('النقد والبنوك والمدخرات', 'Cash, banks and savings'),
                money(now['cash'])),
            zakatRow(
                '${tr('الذهب', 'Gold')} · ${zakatGrams(n(now['grams']))} ${tr('عيار 24', '24K')}',
                money(now['gold'])),
            if (n(now['owed']) > 0)
              zakatRow(tr('حقوق مرجوة السداد', 'Receivables expected back'),
                  money(now['owed'])),
            if (n(now['ahead']) > 0)
              zakatRow(tr('زكاة أُخرجت مقدمًا', 'Zakat paid in advance'),
                  money(now['ahead'])),
            if (n(now['liabilities']) > 0) ...[
              if (n(now['owe']) > 0)
                zakatRow(tr('التزامات حلّ سدادها', 'Debts already due'),
                    money(-n(now['owe'])),
                    color: sc.expense),
              if (cfg['debts'] == 'all' && n(now['later']) > 0)
                zakatRow(tr('التزامات مؤجلة', 'Debts due later'),
                    money(-n(now['later'])),
                    color: sc.expense),
              if (n(now['accrued']) > 0)
                zakatRow(tr('مصروفات مستحقة', 'Accrued expenses'),
                    money(-n(now['accrued'])),
                    color: sc.expense),
              if (n(now['overdraft']) > 0)
                zakatRow(tr('أرصدة سالبة', 'Overdrawn accounts'),
                    money(-n(now['overdraft'])),
                    color: sc.expense),
              if (n(now['unpaid']) > 0)
                zakatRow(tr('زكاة سابقة لم تُخرج', 'Earlier zakat not paid yet'),
                    money(-n(now['unpaid'])),
                    color: sc.expense)
            ],
            Divider(color: sc.border),
            zakatRow(tr('صافي الوعاء', 'Net wealth'), money(now['base'])),
            zakatRow(
                '${tr('النصاب', 'Nisab')} · ${tr('85 جم عيار ${n(cfg['karat']).toInt()}', '85 g ${n(cfg['karat']).toInt()}K')}',
                money(now['nisab']),
                color: enough ? sc.income : sc.expense),
            if (enough) ...[
              zakatRow(tr('الزكاة 2.5%', 'Zakat 2.5%'),
                  money(z['expected'])),
              if (n(z['zakatGold']) > 0)
                hint(
                    '${tr('منها عن الذهب', 'Of which for gold')} ${money(z['zakatGold'])} (${zakatGrams(n(z['zakatGrams']))} ${tr('عيار 24', '24K')})'),
                hint(
                    '${tr('وعن المال', 'and for money')} ${money(z['zakatCash'])}')
            ],
            if (n(z['prepaid']) > 0 ||
                n(now['doubtful']) > 0 ||
                n(z['wornGrams']) > 0 ||
                cfg['debts'] == 'due' && n(now['later']) > 0 ||
                List.from(cfg['skip']).isNotEmpty) ...[
              const SizedBox(height: 6),
              DisplayText(tr('لم يدخل في الحساب', 'Not counted'),
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: sc.muted)),
              if (n(z['prepaid']) > 0)
                hint(
                    '${tr('مصروفات مدفوعة مقدمًا', 'Prepaid expenses')}: ${money(z['prepaid'])}'),
              if (n(now['doubtful']) > 0)
                hint(
                    '${tr('حقوق غير مرجوة', 'Doubtful receivables')}: ${money(now['doubtful'])}'),
              if (n(z['wornGrams']) > 0)
                hint(
                    '${tr('حلي للاستعمال', 'Worn jewellery')}: ${zakatGrams(n(z['wornGrams']))} ${tr('عيار 24', '24K')}'),
              if (cfg['debts'] == 'due' && n(now['later']) > 0)
                hint(
                    '${tr('التزامات لم يحل موعدها', 'Debts not due yet')}: ${money(now['later'])}'),
              for (final aid in List.from(cfg['skip']))
                if (w.account(aid) != null)
                  hint('${tr('حساب مستثنى', 'Excluded account')}: ${aName(aid)}')
            ]
          ]),
      if (years.isNotEmpty)
        ReferenceSection(
            key: const ValueKey('zakat-years'),
            title: '${tr('📅 الأحوال المنقضية', '📅 Completed years')} (${years.length})',
            children: [
              for (final y in years.reversed)
                ReferenceDetailRow(
                    icon: symbolTile(n(y['left']) > 0 ? '!' : '✓',
                        color: n(y['left']) > 0 ? sc.expense : sc.income,
                        background: n(y['left']) > 0
                            ? sc.expenseSoft
                            : sc.incomeSoft),
                    title: hijri(y['due']),
                    onTap: () => zakatYearDetails(y),
                    details: [
                      hint(
                          '${tr('الوعاء', 'Wealth')} ${money(y['base'])} · ${tr('النصاب', 'Nisab')} ${money(y['nisab'])}'),
                      if (n(y['left']) > 0 && n(y['paid']) > 0)
                        hint(
                            '${tr('أُخرج منها', 'Paid')} ${money(y['paid'])} · ${tr('المتبقي', 'Left')} ${money(y['left'])}')
                    ],
                    trailing: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          ReferenceMoneyText(money(y['zakat']),
                              style: const TextStyle(
                                  fontSize: 13, fontWeight: FontWeight.w800)),
                          hint(
                              n(y['left']) > 0
                                  ? tr('لم تُخرج', 'Not paid')
                                  : tr('أُخرجت', 'Paid'),
                              color: n(y['left']) > 0
                                  ? sc.expense
                                  : sc.income)
                        ])),
              if (open.isNotEmpty) ...[
                const SizedBox(height: 10),
                hint(tr(
                    'إن كنت قد أخرجت زكاة هذه الأعوام من قبل، يبدأ الاحتساب من آخر حول.',
                    'If you already paid for these years, the count starts from the last one.')),
                const SizedBox(height: 6),
                sb(tr('أخرجت زكاة ما سبق', 'Earlier zakat was paid'),
                    () async {
                  final last = '${years.last['due']}';
                  if (await confirm(
                      tr('بدء الاحتساب من آخر حول؟',
                          'Start from the last year?'),
                      tr('تُعد زكاة ما قبل ${hijri(last)} مُخرجة، ويبدأ الحول الجديد من ذلك اليوم. يمكنك تغيير ذلك من «بداية الاحتساب».',
                          'Everything before ${hijri(last)} is taken as paid and a new year starts on that day. You can change this under “Count from”.'))) {
                    await change(() => w.setZakat({'from': last}));
                  }
                })
              ]
            ]),
      zakatPaymentsSection(z),
      if (rows(z['stops']).isNotEmpty)
        ReferenceCard(
            child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: DisplayText(
                    '${tr('مرات انقطاع الحول', 'Interrupted years')} (${rows(z['stops']).length})',
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w700)),
                children: [
              for (final x in rows(z['stops']).reversed.take(20))
                ReferenceDetailRow(
                    icon: symbolTile('↺', background: sc.panel),
                    title: hijri(x['date']),
                    details: [
                      hint(
                          '${tr('بدأ في', 'Started')} ${zakatDate(x['start'])}'),
                      hint(
                          '${tr('الوعاء', 'Wealth')} ${money(x['base'])} · ${tr('النصاب', 'Nisab')} ${money(x['nisab'])}')
                    ])
            ])),
      ...zakatOptions(cfg),
    ];
  }

  Widget zakatPaymentsSection(Data z) {
    final from = '${w.zakatSettings['from'] ?? ''}',
        pays = w.zakatPayments().reversed.toList(),
        // Offered only from the current settling period on.
        oldest = rows(z['years']).firstOrNull?['due'] ?? z['start'],
        other = oldest == null
            ? <Data>[]
            : w
                .zakatCandidates()
                .where((t) =>
                    '${t['date']}'.compareTo('$oldest') >= 0 &&
                    '${t['date']}'.compareTo(from) > 0)
                .take(5)
                .toList();
    if (pays.isEmpty && other.isEmpty) return const SizedBox();
    return ReferenceSection(
        key: const ValueKey('zakat-payments'),
        title: tr('🤲 ما أُخرج من الزكاة', '🤲 Zakat paid'),
        children: [
          for (final p in pays)
            ReferenceDetailRow(
                icon: symbolTile('✓',
                    color: sc.income, background: sc.incomeSoft),
                title: money(p['value']),
                details: [
                  hint([
                    hijri(p['date']),
                    plainDate(p['date']),
                    if (p['inside'] != true)
                      tr('خارج المحفظة', 'Outside the wallet')
                  ].join(' · '))
                ],
                trailing: sb(tr('إلغاء', 'Remove'), () async {
                  if (await confirm(
                      tr('إلغاء احتساب هذه الدفعة؟',
                          'Stop counting this payment?'),
                      p['inside'] == true
                          ? tr('لن تُحسب من الزكاة، وتبقى حركة المصروف كما هي.',
                              'It no longer counts as zakat; the expense itself stays.')
                          : tr('لن تُحسب من الزكاة.',
                              'It no longer counts as zakat.'))) {
                    await change(() => w.removeZakatPayment('${p['id']}'));
                  }
                }, small: true)),
          if (n(z['ahead']) > 0)
            Padding(
                padding: const EdgeInsets.only(top: 8),
                child: hint(
                    '${tr('زائد عن المستحق ويُحسب من الحول القادم', 'More than was due, counted towards next year')}: ${money(z['ahead'])}')),
          if (other.isNotEmpty) ...[
            const SizedBox(height: 10),
            hint(tr(
                'مصروفات بتصنيف «زكاة وصدقات» لم تُحسب من الزكاة. احسب منها ما أخرجته بنية الزكاة، لا الصدقة.',
                'Charity expenses not counted as zakat. Count only what you gave as zakat, not as voluntary charity.')),
            for (final t in other)
              ReferenceDetailRow(
                  icon: symbolTile('🕌', background: sc.panel),
                  title: fmt(n(t['amt']), t['cur']),
                  details: [
                    hint([
                      plainDate(t['date']),
                      if ('${t['note'] ?? ''}'.isNotEmpty)
                        isolateText('${t['note']}')
                    ].join(' · '))
                  ],
                  trailing: sb(tr('احتسابها زكاة', 'Count as zakat'), () {
                    change(() => w.addZakatPayment(
                        amt: w.txBase(t),
                        date: '${t['date']}',
                        txId: '${t['id']}'));
                  }, small: true))
          ]
        ]);
  }

  List<Widget> zakatOptions(Data cfg) {
    Widget choice(String key, String title, String note,
            List<List<dynamic>> options) =>
        Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DisplayText(title,
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  ReferenceSegments(
                      labels: [
                        for (final o in options)
                          DisplayText('${o[1]}', textAlign: TextAlign.center)
                      ],
                      selected: max(
                          0,
                          options
                              .indexWhere((o) => '${o[0]}' == '${cfg[key]}')),
                      onChanged: (i) =>
                          change(() => w.setZakat({key: options[i][0]}))),
                  const SizedBox(height: 4),
                  subtleHint(note)
                ]));
    final lots = [
      for (final a in w.accounts.where((a) => a['type'] == 'gold'))
        for (final l in rows(a['lots']))
          if (w.remainingGold(l) > 0) l
    ];
    final owed = w
        .list('debts')
        .where((d) => d['dir'] == 'out' && w.debtLeftAt(d, today) > 0)
        .toList();
    final money_ = sortedAccounts().where(w.liquid).toList();
    Widget group(String title, String note, List<Widget> children) =>
        ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: DisplayText(title,
                style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w700)),
            children: [
              Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: subtleHint(note)),
              ...children
            ]);
    bool has(String key, dynamic x) =>
        List.from(cfg[key]).contains('$x');
    return [
      ReferenceSection(
          key: const ValueKey('zakat-options'),
          title: tr('⚙️ خيارات الاحتساب', '⚙️ Options'),
          children: [
            ReferenceSettingRow(
                tr('بداية الاحتساب', 'Count from'),
                description: '${cfg['from']}'.isEmpty
                    ? tr('تلقائيًا من سجل المحفظة. إن كان لك موعد زكاة معروف فحدد تاريخ آخر مرة.',
                        'Automatic, from the wallet’s history. If you already have a zakat date, set the last one.')
                    : zakatDate(cfg['from']),
                control: sb(tr('تغيير', 'Change'), zakatStartForm,
                    small: true)),
            const SizedBox(height: 12),
            choice(
                'karat',
                tr('عيار نصاب الـ85 جرامًا', 'Karat of the 85 g nisab'),
                tr('عيار 24 قول الجمهور. دار الإفتاء المصرية تأخذ بعيار 21.',
                    '24K is the majority view. Egypt’s Dar al-Ifta uses 21K.'),
                [
                  [24, tr('عيار 24', '24K')],
                  [21, tr('عيار 21', '21K')]
                ]),
            choice(
                'debts',
                tr('خصم ما عليك من التزامات', 'Deduct what you owe'),
                tr('الحالّ: ما حل موعد سداده فقط (والقرض بلا موعد حالّ). بعض أهل العلم لا يخصم الدين أصلًا.',
                    'Due: only what has fallen due (a loan with no date counts as due). Some scholars deduct nothing.'),
                [
                  ['due', tr('الحالّ فقط', 'Due only')],
                  ['all', tr('كل الديون', 'All debts')],
                  ['none', tr('بدون خصم', 'Nothing')]
                ]),
            choice(
                'drop',
                tr('إذا نقص المال عن النصاب أثناء الحول',
                    'If wealth falls below the nisab during the year'),
                tr('الجمهور: ينقطع الحول ويبدأ من جديد عند اكتمال النصاب. الحنفية: العبرة بأول الحول وآخره.',
                    'Majority: the year restarts when the nisab is reached again. Hanafi: only the start and end count.'),
                [
                  ['break', tr('يبدأ من جديد', 'Restart')],
                  ['ends', tr('العبرة بالطرفين', 'Start and end')]
                ]),
            if (owed.isNotEmpty)
              group(
                  tr('الحقوق التي لك', 'Money owed to you'),
                  tr('الدين على قادر باذل يُزكى كل عام. أوقف ما لا ترجو سداده، ويُحتسب بعد قبضه.',
                      'A debt on someone able and willing to pay is counted every year. Turn off what you do not expect back; it counts once received.'),
                  [
                    for (final d in owed)
                      stoggle(
                          '${d['who']}',
                          fmt(w.debtLeftAt(d, today), d['cur']),
                          !has('doubt', d['id']),
                          (v) => change(() =>
                              w.toggleZakatItem('doubt', '${d['id']}', !v)))
                  ]),
            if (lots.isNotEmpty)
              group(
                  tr('قطع الذهب', 'Gold pieces'),
                  tr('الجمهور لا يوجب الزكاة في الحلي المعد للاستعمال، والحنفية توجبها. أوقف ما هو للاستعمال إن أخذت بالأول.',
                      'Most scholars exempt jewellery in use; Hanafis do not. Turn off worn pieces if you follow the first view.'),
                  [
                    for (final l in lots)
                      stoggle(
                          goldLotName(l),
                          '${zakatGrams(w.remainingGold(l))} · ${tr('عيار', 'Karat')} ${n(l['k']).toInt()}',
                          !has('worn', l['id']),
                          (v) => change(() =>
                              w.toggleZakatItem('worn', '${l['id']}', !v)))
                  ]),
            if (money_.isNotEmpty)
              group(
                  tr('الحسابات', 'Accounts'),
                  tr('أوقف الحساب الذي فيه مال ليس لك، كأمانة لغيرك.',
                      'Turn off an account holding money that is not yours.'),
                  [
                    for (final a in money_)
                      stoggle(
                          '${a['name']}',
                          fmt(w.balance(a), a['cur']),
                          !has('skip', a['id']),
                          (v) => change(() =>
                              w.toggleZakatItem('skip', '${a['id']}', !v)))
                  ]),
            stoggle(
                tr('احتساب الزكاة والتنبيه', 'Count zakat and remind me'),
                tr('تنبيه قبل تمام الحول بشهر وأسبوع ويوم، وفي يومه.',
                    'Reminders a month, a week and a day before, and on the day.'),
                true,
                (v) => change(() => w.setZakat({'on': v ? 1 : 0})),
                border: false)
          ])
    ];
  }

  void zakatYearDetails(Data y) {
    openDynamic(
        '${tr('حول', 'Year to')} ${hijri(y['due'])}',
        () => [
              ReferenceSection(children: [
                zakatRow(tr('من', 'From'), zakatDate(y['start'])),
                zakatRow(tr('إلى', 'To'), zakatDate(y['due'])),
                Divider(color: sc.border),
                zakatRow(tr('النقد والبنوك', 'Cash and banks'), money(y['cash'])),
                zakatRow('${tr('الذهب', 'Gold')} · ${zakatGrams(n(y['grams']))}',
                    money(y['gold'])),
                if (n(y['owed']) > 0)
                  zakatRow(tr('حقوق مرجوة', 'Receivables'), money(y['owed'])),
                if (n(y['ahead']) > 0)
                  zakatRow(tr('زكاة أُخرجت مقدمًا', 'Zakat paid in advance'),
                      money(y['ahead'])),
                if (n(y['liabilities']) > 0)
                  zakatRow(tr('التزامات مخصومة', 'Debts deducted'),
                      money(-n(y['liabilities'])),
                      color: sc.expense),
                zakatRow(tr('صافي الوعاء', 'Net wealth'), money(y['base'])),
                zakatRow(tr('النصاب في ذلك اليوم', 'Nisab that day'),
                    money(y['nisab'])),
                zakatRow(tr('سعر الجرام عيار 24', '24K price per gram'),
                    money(y['gram'])),
                Divider(color: sc.border),
                zakatRow(tr('الزكاة 2.5%', 'Zakat 2.5%'), money(y['zakat'])),
                if (n(y['zakatGold']) > 0)
                  hint(
                      '${tr('منها عن الذهب', 'Of which for gold')} ${money(y['zakatGold'])} (${zakatGrams(n(y['zakatGrams']))} ${tr('عيار 24', '24K')})'),
                zakatRow(tr('أُخرج', 'Paid'), money(y['paid']), color: sc.income),
                zakatRow(tr('المتبقي', 'Left'), money(y['left']),
                    color: n(y['left']) > 0 ? sc.expense : null),
                if (y['rough'] == true)
                  hint(tr('سعر الذهب لذلك اليوم غير متوفر، فاستُخدم السعر الحالي.',
                      'That day’s gold price is not available; today’s was used.'))
              ])
            ]);
  }

  Future<void> zakatStartForm() async {
    final r = await form(tr('بداية الاحتساب', 'Count from'), [
      field('from', 'تاريخ آخر زكاة أو بلوغ النصاب (اتركه فارغًا للتلقائي)',
          'Last zakat or nisab date (empty: automatic)',
          type: 'date', value: w.zakatSettings['from'])
    ]);
    if (r == null) return;
    final from = '${r['from'] ?? ''}';
    if (from.isNotEmpty && (!validDate(from) || from.compareTo(today) > 0)) {
      message(tr('اختر تاريخًا لا يتجاوز اليوم', 'Pick a date up to today'),
          error: true);
      return;
    }
    await change(() => w.setZakat({'from': from}));
  }

  Future<void> zakatPaymentForm() async {
    final z = w.zakat();
    if ((z['missing'] as List).isNotEmpty) return;
    final accounts = accountOptions(cashOnly: true),
        amountDue =
            n(z['outstanding']) > 0 ? n(z['outstanding']) : n(z['expectedLeft']);
    final r = await form(
        tr('إخراج زكاة', 'Zakat payment'),
        [
          field('amt', 'المبلغ (${symbol(w.base)})', 'Amount (${w.base})',
              number: true, value: amountDue / 100),
          field('src', 'من حساب', 'From', options: {
            for (final e in accounts.entries) e.key: e.value,
            'ext': tr('أُخرجت خارج المحفظة', 'Paid outside the wallet')
          }),
          field('date', 'التاريخ', 'Date', type: 'date', value: today),
          field('note', 'ملاحظة', 'Note')
        ],
        initialFocus: 'amt');
    if (r == null) return;
    await change(() {
      final value = moneyRound(amount('${r['amt']}'), w.base),
          date = '${r['date']}';
      if (value <= 0) {
        throw StateError(tr('أدخل مبلغًا صحيحًا', 'Enter a valid amount'));
      }
      if (r['src'] == 'ext') {
        w.addZakatPayment(amt: value, date: date);
        return;
      }
      if (!validDate(date) || date.compareTo(today) > 0) {
        throw StateError(
            tr('اختر تاريخًا لا يتجاوز اليوم', 'Pick a date up to today'));
      }
      final a = w.account(r['src'])!, txId = id();
      final category = w
              .list('cat')
              .where((c) => c['t'] == 'out' && '${c['n']}'.contains('زكا'))
              .firstOrNull?['n'] ??
          'أخرى';
      w.putTx({
        'id': txId,
        'type': 'out',
        'amt': w.convert(value, w.base, '${a['cur']}'),
        'cur': a['cur'],
        'acc': a['id'],
        'cat': category,
        'date': date,
        'tm': nowTime(),
        'note': '${r['note'] ?? ''}'.isEmpty
            ? tr('زكاة المال', 'Zakat')
            : '${r['note']}'
      });
      w.addZakatPayment(amt: value, date: date, txId: txId);
    });
  }
}
