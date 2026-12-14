part of 'main.dart';

extension ReferenceSecondaryPages on _HomeState {
  ReferencePalette get sc => ReferencePalette.of(context);
  Widget hint(String text,
          {Color? color, FontWeight weight = FontWeight.w600}) =>
      DisplayText(
          text.replaceAllMapped(RegExp(r'\b\d{4}-\d{2}-\d{2}\b'),
              (m) => DateFormat('dd/MM/yyyy').format(DateTime.parse(m[0]!))),
          style: TextStyle(
              fontSize: 12,
              fontWeight: weight,
              height: 1.65,
              color: color ?? sc.muted));
  Widget sb(String label, VoidCallback action,
          {bool primary = false,
          bool small = false,
          double? textSize,
          FontWeight? textWeight}) =>
      ReferenceButton(
          onPressed: action,
          primary: primary,
          minHeight: small ? 34 : 40,
          padding: EdgeInsets.symmetric(
              horizontal: small ? 10 : 12, vertical: small ? 2 : 8),
          child: DisplayText(label,
              style: TextStyle(
                  fontSize: textSize ?? (small ? 12 : 14),
                  fontWeight: textWeight ?? FontWeight.w600)));
  Widget stoggle(String title, String description, bool value,
          ValueChanged<bool> action, {bool border = true}) =>
      ReferenceSettingRow(title,
          description: description,
          border: border,
          control: ReferenceToggle(value: value, onChanged: action));
  Widget subtleHint(String text, {Color? color}) =>
      hint(text, color: color, weight: FontWeight.w400);
  Widget compactSetting(String title, String description, bool value,
          ValueChanged<bool> action, {bool border = true}) =>
      ReferenceSettingRow(title,
          description: description,
          border: border,
          titleSize: 13,
          descriptionSize: 11,
          control: ReferenceToggle(value: value, onChanged: action));
  Widget drop<T>(
          T value, Map<T, String> options, ValueChanged<T?> action) =>
      Container(
          constraints: const BoxConstraints(minWidth: 100, maxWidth: 160),
          padding: const EdgeInsets.symmetric(horizontal: 9),
          decoration:
              BoxDecoration(
                  color: sc.surface,
                  border: Border.all(color: sc.border),
                  borderRadius: BorderRadius.circular(10)),
          child: DropdownButtonHideUnderline(
              child: DropdownButton<T>(
                  isDense: false,
                  isExpanded: true,
                  value: value,
                  style: TextStyle(
                      fontFamily: 'Cairo', fontSize: 14, color: sc.text),
                  items: options.entries
                      .map((e) => DropdownMenuItem(
                          value: e.key,
                          child: DisplayText(e.value,
                              overflow: TextOverflow.ellipsis)))
                      .toList(),
                  onChanged: action)));
  Widget symbolTile(String icon,
          {Color? color,
          Color? background,
          double iconSize = 16,
          FontWeight weight = FontWeight.w800}) =>
      Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
              color: background ?? sc.panel,
              borderRadius: BorderRadius.circular(10)),
          child: ['↗', '↙'].contains(icon)
              ? Icon(icon == '↗' ? Icons.north_east : Icons.south_west,
                  size: 18, color: color)
              : DisplayText(icon,
                  style: TextStyle(
                      fontSize: iconSize, fontWeight: weight, color: color)));
  Widget slimBar(double fraction, {Color? color}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: ReferenceProgress(
              value: fraction.clamp(0, 1),
              minHeight: 8,
              color: color ?? sc.income,
              backgroundColor: sc.color('s3'))));
  Widget statRow(List<List<dynamic>> items) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
              child: Container(
                  padding:
                      const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                  decoration: BoxDecoration(
                      color: sc.panel, borderRadius: BorderRadius.circular(12)),
                  child: Column(children: [
                    DisplayText('${items[i][0]}',
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: sc.muted)),
                    ReferenceMoneyText('${items[i][1]}',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: items[i].length > 2
                                ? items[i][2] as Color
                                : sc.text))
                  ])))
        ]
      ]));
  List<Widget> referenceSettings() => [
        Padding(
            padding: const EdgeInsets.fromLTRB(0, 4, 0, 16),
            child: Row(children: [
              Container(
                  width: 52,
                  height: 52,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                      color: sc.primarySoft,
                      borderRadius: BorderRadius.circular(14)),
                  child:
                      const DisplayText('💳', style: TextStyle(fontSize: 26))),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    DisplayText('MyWallet',
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w700)),
                    hint(
                        'v3.0.14 · ${symbol(w.base)} · ${en ? 'English' : 'العربية'}')
                  ]))
            ])),
        ReferenceCard(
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
                  () => openDynamic(
                      tr('اللغة والمظهر', 'Language and appearance'),
                      referenceAppearance)),
              moreRow(
                  '🏠',
                  tr('تخصيص الصفحة الرئيسية', 'Customize home'),
                  '${rows(w.s['home']).where((c) => c['on'] != 0).length}/${rows(w.s['home']).length} ${tr('كروت ظاهرة', 'visible cards')}',
                  () => openDynamic(
                      tr('تخصيص الصفحة الرئيسية', 'Customize home'),
                      referenceHomeSettings)),
              moreRow(
                  '💱',
                  tr('العملات والأسعار', 'Currencies and prices'),
                  '${symbol(w.base)} · ${tr('تحديث يدوي أو تلقائي', 'Manual or automatic updates')}',
                  () => openDynamic(
                      tr('العملات والأسعار', 'Currencies and prices'),
                      referenceCurrencies)),
              moreRow(
                  '🎤',
                  tr('الإدخال الصوتي', 'Voice input'),
                  tr('إعدادات التعرف على الكلام',
                      'Speech recognition settings'),
                  () => openDynamic(
                      tr('الإدخال الصوتي', 'Voice input'), referenceVoice)),
              moreRow(
                  '🔒',
                  tr('الأمان والخصوصية', 'Security and privacy'),
                  widget.app.security['hash'] == null
                      ? tr('القفل غير مفعّل', 'Lock disabled')
                      : tr('القفل مفعّل', 'Lock enabled'),
                  () => openDynamic(
                      tr('الأمان والخصوصية', 'Security and privacy'),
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
                  'Excel · JSON',
                  () => openDynamic(
                      tr('النسخ الاحتياطي', 'Backups'), referenceBackups),
                  divider: false)
            ]))
      ];
  List<Widget> referenceAppearance() => [
        ReferenceSection(
            titleStyle:
                const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
            title: tr('🌐 اللغة', '🌐 Language'),
            children: [
              Row(children: [
                Expanded(
                    child: ReferenceOption(
                        label: 'العربية',
                        icon: const DisplayText('🇸🇦',
                            style: TextStyle(
                                fontSize: 22, fontWeight: FontWeight.w700)),
                        selected: !en,
                        onTap: () =>
                            change(() => w.s['lang'] = 'ar', undo: false))),
                const SizedBox(width: 8),
                Expanded(
                    child: ReferenceOption(
                        label: 'English',
                        icon: const DisplayText('🇬🇧',
                            style: TextStyle(
                                fontSize: 22, fontWeight: FontWeight.w700)),
                        selected: en,
                        onTap: () =>
                            change(() => w.s['lang'] = 'en', undo: false)))
              ])
            ]),
        ReferenceSection(
            titleStyle:
                const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
            title: tr('🔢 تنسيق الأرقام', '🔢 Number format'),
            children: [
              Row(children: [
                for (final x in [
                  ['arabic', '123', tr('أرقام عربية', 'Western digits')],
                  ['hindi', '١٢٣', tr('أرقام هندية', 'Arabic Indic digits')]
                ]) ...[
                  if (x[0] == 'hindi') const SizedBox(width: 8),
                  Expanded(
                      child: ReferenceOption(
                          label: x[2],
                          icon: DisplayText(x[1],
                              style: TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w700,
                                  color: w.s['nfmt'] == x[0]
                                      ? sc.primary
                                      : sc.text)),
                          selected: (w.s['nfmt'] ?? 'arabic') == x[0],
                          onTap: () =>
                              change(() => w.s['nfmt'] = x[0], undo: false)))
                ]
              ])
            ]),
        ReferenceSection(
            titleStyle:
                const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
            title: tr('🎨 المظهر', '🎨 Appearance'),
            children: [
              Row(children: [
                for (final x in [
                  ['light', '☀️', tr('فاتح', 'Light')],
                  ['dark', '🌙', tr('داكن', 'Dark')],
                  ['auto', '📱', tr('تلقائي', 'Automatic')]
                ]) ...[
                  if (x[0] != 'light') const SizedBox(width: 8),
                  Expanded(
                      child: ReferenceOption(
                          label: x[2],
                          icon: DisplayText(x[1],
                              style: const TextStyle(
                                  fontSize: 22, fontWeight: FontWeight.w700)),
                          selected: (w.s['theme'] ?? 'auto') == x[0],
                          onTap: () =>
                              change(() => w.s['theme'] = x[0], undo: false)))
                ]
              ])
            ]),
        ...referencePalettes()
      ];
  List<Widget> referencePalettes() {
    final palettes = [
      ['', 'تيل (الافتراضي)', 'Teal (default)'],
      ['forest', 'الغابة', 'Forest'],
      ['blue', 'المحيط', 'Ocean'],
      ['moon', 'ضوء القمر', 'Moonlight'],
      ['violet', 'اللافندر', 'Lavender'],
      ['pink', 'حديقة الورد', 'Rose Garden'],
      ['orange', 'الغروب', 'Sunset']
    ];
    return [
      ReferenceSection(
          titleStyle:
              const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
          title: tr('🖌️ لون الثيم', '🖌️ Theme color'),
          children: [
            LayoutBuilder(
                builder: (c, box) => Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final x in palettes)
                        SizedBox(
                            width: (box.maxWidth - 16) / 3,
                            child: ReferenceOption(
                                compact: true,
                                label: x[en ? 2 : 1],
                                selected: (w.s['pal'] ?? '') == x[0],
                                onTap: () => change(() => w.s['pal'] = x[0],
                                    undo: false),
                                icon: Container(
                                    width: 32,
                                    height: 32,
                                    decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                            color: sc.surface, width: 2),
                                        gradient: LinearGradient(colors: [
                                          ReferencePalette(
                                                  x[0].isEmpty ? 'teal' : x[0],
                                                  false)
                                              .heroStart,
                                          ReferencePalette(
                                                  x[0].isEmpty ? 'teal' : x[0],
                                                  false)
                                              .heroEnd
                                        ], stops: const [
                                          .5,
                                          .5
                                        ])))))
                    ])),
            const SizedBox(height: 10),
            hint(tr('تعمل الألوان مع الوضع الفاتح والداكن',
                'Colors work with light and dark modes'))
          ])
    ];
  }

  List<Widget> referenceBackups() => [
        for (final kind in ['Excel', 'JSON'])
          ReferenceSection(
              title: kind == 'Excel' ? '📊 Excel' : '🗂️ JSON',
              description: kind == 'Excel'
                  ? tr('تصدير واستيراد شامل.', 'Complete import and export.')
                  : tr('نسخة كاملة من بياناتك لاستعادتها لاحقًا.',
                      'A complete backup to restore later.'),
              children: [
                Row(children: [
                  Expanded(
                      child: sb('↓ ${tr('تصدير', 'Export')} $kind', () async {
                    try {
                      widget.app.allowExternalFlow();
                      final completed = kind == 'Excel'
                          ? await exportExcel(w)
                          : await exportJson(w);
                      if (completed)
                        await change(
                            () => w.s['bk'] =
                                walletClock().millisecondsSinceEpoch,
                            undo: false,
                            announce: false);
                    } catch (e) {
                      message('$e');
                    }
                  }, primary: kind == 'Excel')),
                  const SizedBox(width: 10),
                  Expanded(
                      child: sb(
                          '↑ ${tr(kind == 'Excel' ? 'استيراد Excel' : 'استعادة JSON', kind == 'Excel' ? 'Import Excel' : 'Restore JSON')}',
                          importData))
                ])
              ])
      ];
  List<Widget> referenceSecurity() => [
        ReferenceSection(
            title: tr('🔒 الأمان', '🔒 Security'),
            description: tr(
                'بيانات التطبيق على Android محفوظة بتشفير الجهاز، ورمز PIN يقفل الواجهة. النسخ المصدرة بصيغة JSON غير مشفرة؛ احفظها في مكان آمن.',
                'Android app data uses device encryption; the PIN locks the interface. JSON exports are unencrypted.'),
            children: [
              stoggle(
                  tr('قفل التطبيق', 'App lock'),
                  tr('رمز سري يُطلب عند فتح التطبيق',
                      'Request a PIN when opening the app'),
                  widget.app.security['hash'] != null, (v) async {
                if (v) {
                  await setupPin();
                } else if (await verifyPin()) {
                  await widget.app.setSecurity({});
                }
              }, border: widget.app.security['hash'] != null),
              if (widget.app.security['hash'] != null) ...[
                stoggle(
                    tr('البصمة', 'Biometrics'),
                    tr('فتح التطبيق ببصمة الإصبع', 'Unlock using biometrics'),
                    widget.app.security['bio'] == true, (v) async {
                  try {
                    if (v) {
                      widget.app.authenticating = true;
                      final a = LocalAuthentication();
                      if (!await a.canCheckBiometrics ||
                          !await a.authenticate(
                              localizedReason: tr('تفعيل فتح المحفظة بالبصمة',
                                  'Enable biometric unlock'),
                              options: const AuthenticationOptions(
                                  biometricOnly: true))) return;
                    }
                    await widget.app
                        .setSecurity({...widget.app.security, 'bio': v});
                  } catch (e) {
                    message(tr('تعذر تفعيل البصمة. تحقق من إعدادات الجهاز.',
                        'Could not enable biometrics. Check device settings.'));
                  } finally {
                    widget.app.authenticating = false;
                  }
                }),
                ReferenceSettingRow(tr('القفل التلقائي', 'Auto lock'),
                    control: drop<int>(
                        n(widget.app.security['delay']).toInt(),
                        {
                          0: tr('فورًا', 'Immediately'),
                          30: tr('بعد ٣٠ ثانية', 'After 30 seconds'),
                          60: tr('بعد دقيقة', 'After a minute'),
                          300: tr('بعد ٥ دقائق', 'After 5 minutes')
                        },
                        (v) => widget.app.setSecurity(
                            {...widget.app.security, 'delay': v}))),
                Row(children: [
                  Expanded(
                      child: sb(tr('تغيير الرمز', 'Change PIN'), setupPin)),
                  const SizedBox(width: 8),
                  Expanded(
                      child: sb(tr('قفل الآن', 'Lock now'), widget.app.lockNow))
                ])
              ]
            ]),
        ReferenceSection(title: tr('🛡️ الخصوصية', '🛡️ Privacy'), children: [
          stoggle(
              tr('منع لقطات الشاشة', 'Prevent screenshots'),
              tr('يحجب محتوى التطبيق في لقطات الشاشة وفي قائمة التطبيقات الأخيرة',
                  'Hide app content in screenshots and recent apps'),
              w.s['secureScreen'] == true, (v) async {
            try {
              await widget.app.setScreenPrivacy(v);
            } catch (e) {
              message('$e');
            }
          }, border: false)
        ])
      ];
  List<Widget> referenceVoice() {
    final config = Map<String, dynamic>.from(w.s['vc'] ?? {});
    return [
      ReferenceSection(
          titleStyle:
              const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
          title: tr('🎤 التعرف على الكلام', '🎤 Speech recognition'),
          children: [
            ReferenceSettingRow(tr('المحرك', 'Engine'),
                description: tr(
                    'محرك أندرويد (على الجهاز)', 'Android engine (on device)'),
                control: sb(tr('تجربة', 'Try'), voiceInput)),
            ReferenceSettingRow(tr('وضع الاتصال', 'Connection mode'),
                description: tr('يعمل بدون إنترنت إذا كانت حزمة اللغة مثبتة',
                    'Works offline if the language pack is installed'),
                control: drop<String>(
                    '${config['mode'] ?? 'auto'}',
                    {
                      'auto': tr('تلقائي', 'Automatic'),
                      'offline': tr('بدون إنترنت', 'Offline'),
                      'online': tr('عبر الإنترنت', 'Online')
                    },
                    (v) => change(() => w.s['vc'] = {...config, 'mode': v},
                        undo: false))),
            ReferenceSettingRow(tr('لغة التعرف', 'Recognition language'),
                control: drop<String>(
                    '${config['lang'] ?? 'ar-EG'}',
                    {
                      'ar-EG': tr('العربية (مصر)', 'Arabic (Egypt)'),
                      'ar-SA':
                          tr('العربية (السعودية)', 'Arabic (Saudi Arabia)'),
                      'ar-AE': tr('العربية (الإمارات)', 'Arabic (UAE)'),
                      'ar-JO': tr('العربية (الأردن)', 'Arabic (Jordan)'),
                      'ar-KW': tr('العربية (الكويت)', 'Arabic (Kuwait)'),
                      'en-US': 'English (US)'
                    },
                    (v) => change(() => w.s['vc'] = {...config, 'lang': v},
                        undo: false))),
            for (final x in [
              [
                'speak',
                tr('الرد صوتيًا', 'Spoken replies'),
                tr('قراءة إجابات الأسئلة بصوت عال', 'Read answers aloud')
              ],
              [
                'auto',
                tr('حفظ تلقائي', 'Automatic save'),
                tr('حفظ الحركة فورًا عند وضوحها التام (مع إمكانية التراجع)',
                    'Save clear transactions immediately, with undo')
              ],
              [
                'cont',
                tr('وضع المحادثة المتواصلة', 'Continuous conversation'),
                tr('يعيد الاستماع بعد كل حفظ لتسجيل عدة حركات متتالية',
                    'Listen again after saving each transaction')
              ]
            ])
              stoggle(
                  x[1],
                  x[2],
                  config[x[0]] == 1,
                  (v) => change(() => w.s['vc'] = {...config, x[0]: v ? 1 : 0},
                      undo: false),
                  border: x[0] != 'cont')
          ])
    ];
  }

  List<Widget> referenceHomeSettings() {
    final list = rows(w.s['home']);
    return [
      ReferenceSection(
          descriptionWeight: FontWeight.w400,
          titleStyle:
              const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
          children: [
            stoggle(
                tr('👁 إخفاء الأرقام', '👁 Hide balances'),
                tr('تستبدل كل المبالغ بنقاط في كل التطبيق',
                    'Replace amounts with dots throughout the app'),
                w.s['hide'] == 1,
                (v) => change(() => w.s['hide'] = v ? 1 : 0, undo: false),
                border: false)
          ]),
      ReferenceSection(
          descriptionWeight: FontWeight.w400,
          titleStyle:
              const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
          title: tr('شريط التقدم في الكارت الأخضر', 'Green card progress bar'),
          description: tr('اختر ما يمثّله الشريط. لا يُكتب عليه أي نص.',
              'Choose what the progress bar represents.'),
          children: [
            for (final x in [
              [
                'inc',
                '📊',
                'نسبة الإيرادات',
                'Income share',
                'الإيرادات من إجمالي حركة الشهر',
                'Income as a share of monthly flows'
              ],
              [
                'bud',
                '🎯',
                'استهلاك الموازنة',
                'Budget use',
                'المصروف من الموازنة مع علامة اليوم من الشهر',
                'Spending against budget'
              ],
              [
                'sav',
                '💰',
                'نسبة فائض الإيرادات',
                'Income surplus',
                'ما تبقى من إيرادات الشهر بعد المصروفات',
                'Income remaining after expenses'
              ],
              [
                'mon',
                '📅',
                'تقدم الشهر',
                'Month progress',
                'الأيام المنقضية من الشهر',
                'Days elapsed this month'
              ],
              [
                'goal',
                '🏆',
                'تقدم أهداف الادخار',
                'Savings goals',
                'المدخر من إجمالي المستهدف',
                'Saved against targets'
              ],
              [
                'off',
                '🚫',
                'بدون شريط',
                'Hidden',
                'إخفاء الشريط',
                'Hide the bar'
              ]
            ])
              Container(
                  decoration: BoxDecoration(
                      color: (w.s['hbar'] ?? 'inc') == x[0]
                          ? sc.primarySoft
                          : null,
                      borderRadius: BorderRadius.circular(10)),
                  child: moreRow(x[1], x[en ? 3 : 2], x[en ? 5 : 4],
                      () => change(() => w.s['hbar'] = x[0], undo: false)))
          ]),
      ReferenceSection(
          descriptionWeight: FontWeight.w400,
          titleStyle:
              const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
          title: tr('الكروت', 'Cards'),
          description: tr('أظهر الكرت أو أخفِه، واسحب ☰ لإعادة الترتيب.',
              'Show or hide cards; drag ☰ to reorder.'),
          children: [
            ReorderableListView(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                onReorder: (oldIndex, newIndex) => change(() {
                      final next = rows(w.s['home']);
                      if (newIndex > oldIndex) newIndex--;
                      next.insert(newIndex, next.removeAt(oldIndex));
                      w.s['home'] = next;
                    }, undo: false),
                children: [
                  for (var i = 0; i < list.length; i++)
                    ReferenceSettingRow(
                        {
                              'hero': tr('💳 إجمالي النقدية والبنوك',
                                  '💳 Cash and banks'),
                              'acc': tr('🏦 الحسابات', '🏦 Accounts'),
                              'debt': tr(
                                  '🤝 الديون والحقوق', '🤝 Debts and rights'),
                              'month': tr('📊 ملخص الشهر', '📊 Month summary'),
                              'mkt': tr(
                                  '💱 الذهب والعملات', '💱 Gold and currencies')
                            }[list[i]['k']] ??
                            '${list[i]['k']}',
                        key: ValueKey(list[i]['k']),
                        control: Row(mainAxisSize: MainAxisSize.min, children: [
                          ReorderableDragStartListener(
                              index: i,
                              child: Icon(Icons.drag_handle, color: sc.muted)),
                          const SizedBox(width: 8),
                          ReferenceToggle(
                              value: list[i]['on'] != 0,
                              onChanged: (v) => change(() {
                                    final next = rows(w.s['home']);
                                    next[i]['on'] = v ? 1 : 0;
                                    w.s['home'] = next;
                                  }, undo: false))
                        ]))
                ])
          ]),
      ReferenceSection(
          descriptionWeight: FontWeight.w400,
          titleStyle:
              const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
          children: [
            sb(tr('↺ إعادة الضبط', '↺ Reset'),
                () => change(() => w.s['home'] = fresh()['home'], undo: false))
          ])
    ];
  }

  Future<void> selectReferenceCurrency({int? slot, bool add = false}) async {
    final result = await form(
        tr(add ? 'إضافة عملة' : 'اختر العملة الرئيسية',
            add ? 'Add currency' : 'Choose currency'),
        [
          field('cur', 'العملة', 'Currency',
              value: slot == null ? w.base : marketCurrencies()[slot],
              options: currencyOptions(all: true))
        ]);
    if (result == null) return;
    await change(() {
      final code = result['cur'];
      if (add) {
        w.s['on'] = {...?w.s['on'], code}.toList();
      } else if (slot != null) {
        final next = marketCurrencies();
        if (next.asMap().entries.any((e) => e.key != slot && e.value == code) ||
            code == w.base)
          throw StateError(tr('العملة مكررة', 'Duplicate currency'));
        next[slot] = code;
        w.s['mkc'] = next;
      } else {
        w.stampTransactions();
        w.s['base'] = code;
      }
    }, undo: false);
  }

  List<Widget> referenceCurrencies() => [
        ReferenceSection(
            descriptionWeight: FontWeight.w400,
            titleStyle:
                const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
            title: tr('العملة الرئيسية', 'Base currency'),
            children: [
              InkWell(
                  onTap: () => selectReferenceCurrency(),
                  child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                          color: sc.panel,
                          border: Border.all(color: sc.border, width: 2),
                          borderRadius: BorderRadius.circular(16)),
                      child: Row(children: [
                        DisplayText(
                            '${OriginalData.values['flags'][w.base] ?? '💱'}',
                            style: const TextStyle(
                                fontSize: 26, fontWeight: FontWeight.w600)),
                        const SizedBox(width: 12),
                        Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              DisplayText(
                                  en
                                      ? w.base
                                      : '${OriginalData.values['currencies'][w.base]?[0] ?? w.base}',
                                  style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700)),
                              ReferenceMoneyText(symbol(w.base),
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: sc.muted))
                            ])),
                        const Icon(Icons.chevron_left, size: 18)
                      ]))),
              const SizedBox(height: 6),
              subtleHint(tr('تُعرض بها كل الإجماليات وأسعار الذهب والعملات.',
                  'Used for all totals and gold and currency prices.'))
            ]),
        ReferenceSection(
            descriptionWeight: FontWeight.w400,
            titleStyle:
                const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
            title: tr('عملات الصفحة الرئيسية', 'Home currencies'),
            description: tr(
                'اختر 3 عملات تظهر أسعارها في قائمة الذهب والعملات.',
                'Choose three currencies for the home market card.'),
            children: [
              Row(children: [
                for (var i = 0; i < 3; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                      child: InkWell(
                          onTap: () => selectReferenceCurrency(slot: i),
                          child: Container(
                              padding: const EdgeInsets.symmetric(
                                  vertical: 10, horizontal: 4),
                              decoration: BoxDecoration(
                                  color: sc.panel,
                                  border: Border.all(color: sc.borderStrong),
                                  borderRadius: BorderRadius.circular(14)),
                              child: Column(children: [
                                DisplayText(
                                    '${OriginalData.values['flags'][marketCurrencies()[i]] ?? '💱'}',
                                    style: const TextStyle(
                                        fontSize: 26,
                                        fontWeight: FontWeight.w600)),
                                ReferenceMoneyText(
                                    symbol(marketCurrencies()[i]),
                                    style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700)),
                                DisplayText('—',
                                    style: TextStyle(
                                        fontSize: 11, color: sc.muted))
                              ]))))
                ]
              ])
            ]),
        ReferenceSection(
            descriptionWeight: FontWeight.w400,
            titleStyle:
                const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            title: tr('مصادر الأسعار والتحديث', 'Price sources and updates'),
            descriptionSize: 11,
            description: tr('إعدادات الذهب والعملات في مكان واحد',
                'Gold and currency settings in one place'),
            children: [
              ReferenceSourcePanel(
                  wallet: () => w,
                  english: en,
                  mutate: (action) async {
                    if (!await change(action, undo: false))
                      throw StateError(tr('تعذر الحفظ', 'Unable to save'));
                  },
                  refresh: () => refreshMarket(),
                  analysis: goldAnalysis,
                  manualPrice: manualGoldPrice,
                  money: (v, c) => fmt(v, c),
                  clearHistory: () async {
                    final dir = widget.app.storage?.dir;
                    if (dir == null) return;
                    final f = File('${dir.path}/gold-history-v2.json');
                    if (await f.exists()) await f.delete();
                  })
            ]),
        ReferenceSection(
            descriptionWeight: FontWeight.w400,
            titleStyle:
                const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            title: tr('العملات المفعّلة', 'Enabled currencies'),
            description: tr('هي العملات التي تظهر عند إضافة حساب أو حركة.',
                'Available when adding accounts or transactions.'),
            action: sb(tr('+ إضافة', '+ Add'),
                () => selectReferenceCurrency(add: true)),
            children: [
              for (final code in List<String>.from(w.s['on'] ?? [w.base]))
                ReferenceDetailRow(
                    icon: DisplayText(
                        '${OriginalData.values['flags'][code] ?? '💱'}',
                        style: const TextStyle(
                            fontSize: 26, fontWeight: FontWeight.w600)),
                    title: symbol(code),
                    titleSize: 14,
                    details: [
                      subtleHint(en
                          ? code
                          : '${OriginalData.values['currencies'][code]?[0] ?? code}'),
                      DisplayText(
                          code == w.base
                              ? tr('رئيسية', 'Base')
                              : '1 = ${w.availableRate(code) ?? '—'} / USD',
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: code == w.base
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                              color: code == w.base ? sc.primary : sc.muted))
                    ],
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (code != 'USD')
                        IconButton(
                            onPressed: manualRate,
                            icon: const ReferenceIcon('edit', size: 16)),
                      IconButton(
                          icon: Icon(Icons.delete_outline,
                              size: 18, color: sc.expense),
                          onPressed: () async {
                            if (code == w.base ||
                                w.accounts.any((a) => a['cur'] == code) ||
                                w.transactions.any((t) => t['cur'] == code) ||
                                w.list('bud').any((b) => b['cur'] == code) ||
                                w.list('goals').any((g) => g['cur'] == code)) {
                              message(tr('العملة مستخدمة ولا يمكن إزالتها',
                                  'Currency is in use'));
                              return;
                            }
                            await change(() => w.s['on'] =
                                List<String>.from(w.s['on'])
                                    .where((c) => c != code)
                                    .toList());
                          })
                    ]))
            ])
      ];
  List<Widget> referenceRecurring() => [
        ReferenceSection(
            title: tr('🔁 الحركات المتكررة', '🔁 Recurring transactions'),
            description: tr(
                'تُطبق تلقائيًا في موعدها (راتب، إيجار، اشتراكات...)',
                'Applied automatically when due (salary, rent, subscriptions...)'),
            action: sb(tr('+ إضافة', '+ Add'), () => recurringForm(),
                primary: true),
            children: [
              for (final r in w.list('rec'))
                ReferenceDetailRow(
                    icon: symbolTile(catIcon('${r['cat']}', '${r['type']}'),
                        background:
                            r['type'] == 'in' ? sc.incomeSoft : sc.expenseSoft),
                    title:
                        '${catName('${r['cat']}')} · ${fmt(n(r['amt']), r['cur'])}',
                    onTap: () => recurringForm(r),
                    details: [
                      hint('${{
                        'd': tr('يوميًا', 'Daily'),
                        'w': tr('أسبوعيًا', 'Weekly'),
                        'm': tr('شهريًا', 'Monthly'),
                        'y': tr('سنويًا', 'Yearly')
                      }[r['per']]} · ${tr('القادمة', 'Next')}: ${r['next']} · ${aName(r['acc'])}'),
                      if (r['issue'] != null)
                        hint('⚠ ${r['issue']}', color: sc.expense),
                      Row(children: [
                        sb(tr('تعديل', 'Edit'), () => recurringForm(r),
                            small: true),
                        const SizedBox(width: 6),
                        sb(tr('حذف', 'Delete'), () async {
                          if (await confirm(
                              tr('حذف قاعدة التكرار؟',
                                  'Delete recurring rule?'),
                              tr('ستبقى الحركات السابقة محفوظة.',
                                  'Past transactions remain.')))
                            await change(() => w.deleteRecord('rec', r['id']));
                        }, small: true)
                      ])
                    ],
                    trailing: ReferenceToggle(
                        value: r['on'] == 1,
                        onChanged: (v) => change(() {
                              r['on'] = v ? 1 : 0;
                              if (v && '${r['next']}'.compareTo(today) < 0)
                                r['next'] = today;
                              w.upsert('rec', r);
                            }))),
              if (w.list('rec').isEmpty)
                empty('لا توجد حركات متكررة', 'No recurring transactions')
            ])
      ];
  List<Widget> referenceDebts() {
    final list = w.list('debts'),
        open = list.where((d) => d['arch'] != 1).toList();
    double receivable = 0, payable = 0;
    bool missing = false;
    for (final d in open) {
      try {
        final left = w.toBase(w.debtLeftAt(d, today), d['cur']);
        if (d['dir'] == 'out') {
          receivable += left;
        } else {
          payable += left;
        }
      } catch (_) {
        missing = true;
      }
    }
    return [
      statRow([
        [
          tr('مستحق لك', 'Receivable'),
          missing ? '—' : money(receivable),
          sc.income
        ],
        [
          tr('مستحق عليك', 'Payable'),
          missing ? '—' : money(payable),
          sc.expense
        ],
        [tr('الصافي', 'Net'), missing ? '—' : money(receivable - payable)]
      ]),
      ReferenceSection(
          title: tr('🤝 الحقوق والديون', '🤝 Debts and rights'),
          action: sb(tr('+ إضافة', '+ Add'), () => debtForm(), primary: true),
          children: [
            for (final d in open)
              ReferenceDetailRow(
                  icon: symbolTile(d['dir'] == 'out' ? '↗' : '↙',
                      color: d['dir'] == 'out' ? sc.income : sc.expense,
                      background:
                          d['dir'] == 'out' ? sc.incomeSoft : sc.expenseSoft),
                  title: '${d['who']}',
                  onTap: () => debtActions(d),
                  details: [
                    hint(
                        '${tr(d['dir'] == 'out' ? 'مبلغ مستحق لك' : 'مبلغ مستحق عليك', d['dir'] == 'out' ? 'Receivable' : 'Payable')} ${fmt(n(d['amt']), d['cur'])}${'${d['due'] ?? ''}'.isEmpty ? '' : ' · ${tr('الاستحقاق', 'Due')}: ${d['due']}'}'),
                    slimBar(n(d['amt']) > 0 ? n(d['paid']) / n(d['amt']) : 0),
                    hint(
                        '${tr('المتبقي', 'Remaining')}: ${fmt(w.debtLeftAt(d, today), d['cur'])}')
                  ],
                  trailing: Column(children: [
                    sb(
                        tr(d['dir'] == 'out' ? 'استلام' : 'سداد',
                            d['dir'] == 'out' ? 'Receive' : 'Pay'),
                        () => debtActions(d, initialChoice: 'pay'),
                        primary: true,
                        small: true),
                    const SizedBox(height: 4),
                    sb(tr('تعديل', 'Edit'), () => debtForm(d), small: true)
                  ])),
            if (open.isEmpty) empty('لا ديون مسجّلة', 'No debts recorded'),
            if (list.any((d) => d['arch'] == 1))
              ExpansionTile(
                  title: DisplayText(tr('مؤرشفة', 'Archived'),
                      style: const TextStyle(fontSize: 14)),
                  children: [
                    for (final d in list.where((d) => d['arch'] == 1))
                      ReferenceSettingRow('${d['who']}',
                          control: sb(
                              tr('استعادة', 'Restore'),
                              () => change(
                                  () => w.upsert('debts', {...d, 'arch': 0}))))
                  ])
          ])
    ];
  }

  double referenceExpenseProgress(Data a) {
    var incoming = n(a['open']), outgoing = 0.0;
    for (final t
        in w.transactions.where((t) => '${t['date']}'.compareTo(today) <= 0)) {
      if (t['type'] == 'tr') {
        if (t['to'] == a['id']) incoming += n(t['amt2']);
        if (t['acc'] == a['id']) outgoing += n(t['av']);
      } else if (t['acc'] == a['id']) {
        if (t['type'] == 'in') {
          incoming += n(t['av']);
        } else {
          outgoing += n(t['av']);
        }
      }
    }
    final total = a['type'] == 'pre' ? incoming : outgoing;
    return total > 0 ? (a['type'] == 'pre' ? outgoing : incoming) / total : 0;
  }

  List<Widget> referencePrepaid() {
    final accounts =
        w.accounts.where((a) => ['pre', 'acr'].contains(a['type'])).toList();
    double pre = 0, acr = 0;
    bool missing = false;
    for (final a in accounts.where((a) => a['arch'] != 1)) {
      try {
        if (a['type'] == 'pre') {
          pre += w.toBase(w.balance(a), a['cur']);
        } else {
          acr += w.toBase(-w.balance(a), a['cur']);
        }
      } catch (_) {
        missing = true;
      }
    }
    return [
      ReferenceSection(children: [
        kv(tr('مقدم متبقٍ', 'Prepaid remaining'), missing ? '—' : money(pre),
            color: sc.income),
        kv(tr('مستحق علينا', 'Accrued payable'), missing ? '—' : money(acr),
            color: sc.expense),
        Divider(color: sc.border),
        kv(tr('الصافي', 'Net'), missing ? '—' : money(pre - acr))
      ]),
      for (final kind in ['pre', 'acr'])
        ReferenceSection(
            title: tr(
                kind == 'pre'
                    ? '🗓️ المصروفات المقدمة'
                    : '🧾 المصروفات المستحقة',
                kind == 'pre' ? '🗓️ Prepaid expenses' : '🧾 Accrued expenses'),
            description: tr(
                kind == 'pre'
                    ? 'مدفوع مسبقًا؛ استهلكه من هنا أو عند تسجيل مصروف بنفس التصنيف.'
                    : 'مصروف مثبت لم يُسدد بعد؛ سوّه من هنا بالخصم من حساباتك.',
                kind == 'pre'
                    ? 'Paid in advance; recognize it here or with an expense in the same category.'
                    : 'Expense recognized and awaiting payment.'),
            action: sb(
                tr('+ إضافة', '+ Add'), () => prepaidAccountForm(kind: kind),
                primary: true),
            children: [
              for (final a in accounts
                  .where((a) => a['type'] == kind && a['arch'] != 1)) ...[
                ReferenceDetailRow(
                    icon: symbolTile(kind == 'pre' ? '🗓️' : '🧾',
                        background:
                            kind == 'pre' ? sc.incomeSoft : sc.expenseSoft),
                    title: '${a['name']}',
                    onTap: () => openDynamic(
                        '${a['name']}',
                        () => [
                              ReferenceSection(children: [
                                kv(tr('الرصيد', 'Balance'),
                                    fmt(w.balance(a), a['cur'])),
                                sb(tr('تعديل الحساب', 'Edit account'),
                                    () => accountForm(a))
                              ]),
                              ...referencePlans(a)
                            ]),
                    details: [
                      hint(
                          '${catIcon('${a['pcat']}', 'out')} ${a['pcat'] ?? '—'} · ${symbol(a['cur'])}'),
                      slimBar(referenceExpenseProgress(a)),
                      hint(
                          '${tr('المتبقي', 'Remaining')}: ${fmt(w.balance(a).abs(), a['cur'])}')
                    ],
                    trailing: Column(children: [
                      sb(
                          tr(kind == 'pre' ? 'استهلاك' : 'تسوية',
                              kind == 'pre' ? 'Recognize' : 'Settle'),
                          () => kind == 'pre'
                              ? expenseRecognition(a)
                              : prepaidFunding(a),
                          primary: true,
                          small: true),
                      const SizedBox(height: 4),
                      sb(
                          tr(kind == 'pre' ? '+ دفعة' : '+ استحقاق',
                              kind == 'pre' ? '+ Fund' : '+ Accrue'),
                          () => kind == 'pre'
                              ? prepaidFunding(a)
                              : expenseRecognition(a),
                          small: true)
                    ])),
                if (kind == 'pre') ...referencePlans(a)
              ]
            ]),
      ReferenceCard(
          child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: DisplayText(tr('كيف يعمل؟', 'How does it work?'),
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w700)),
              children: [
            hint(tr(
                'المصروف المقدم يُثبت عند الاستهلاك دون خصم المبلغ مجددًا. المصروف المستحق يُثبت عند الاستحقاق، وتسويته تخفض الالتزام دون تكرار المصروف.',
                'Prepaid recognition does not repeat the cash payment. Settling an accrued expense reduces the liability without recognizing the expense twice.'))
          ]))
    ];
  }

  List<Widget> referencePlans(Data a) => [
        for (final p in rows(a['amortPlans']))
          ReferenceSection(
              title:
                  '${tr('جدول استهلاك المقدم', 'Prepaid amortization')} · ${a['name']}',
              action: sb(
                  tr('إدارة', 'Manage'),
                  () => openDynamic(
                      tr('جدول الاستهلاك', 'Amortization plan'),
                      () => [
                            ReferenceSection(children: [
                              sb(
                                  p['on'] == 1
                                      ? tr('إيقاف', 'Pause')
                                      : tr('استئناف', 'Resume'),
                                  () => change(
                                      () => w.togglePlan(a['id'], p['id']))),
                              sb(tr('جدولة المتبقي', 'Schedule remaining'),
                                  () => amortForm(a, reschedule: true)),
                              for (var i = 0; i < n(p['months']).toInt(); i++)
                                ReferenceSettingRow(
                                    '${i + 1}. ${w.planDate(p, i)}',
                                    description:
                                        fmt(w.planAmount(p, i, a), a['cur']),
                                    onTap: () {
                                  final tx = w.transactions
                                      .where((t) =>
                                          t['amortId'] == p['id'] &&
                                          t['amortIndex'] == i)
                                      .firstOrNull;
                                  if (tx != null) transactionForm(existing: tx);
                                })
                            ])
                          ]),
                  small: true,
                  textSize: 14),
              children: [
                hint(
                    '${p['on'] == 1 ? tr('نشط', 'Active') : tr('متوقف', 'Paused')} · ${p['months']} ${tr('شهر', 'months')} · ${tr('متبقٍ', 'Remaining')}: ${fmt(w.planRemaining(p, a), a['cur'])}${p['issue'] == null ? '' : ' · ⚠ ${p['issue']}'}')
              ]),
        sb(tr('تعديل الحركات والأقساط', 'Edit transactions and installments'),
            () => amortForm(a))
      ];
  List<Widget> referenceReconciliations() {
    final records = w.list('rcn').toList()
      ..sort((a, b) => '${b['date']}'.compareTo('${a['date']}'));
    double pos = 0, neg = 0;
    for (final r in records) {
      try {
        final diff = w.toBase(n(r['diff']), r['cur']);
        if (diff > 0) {
          pos += diff;
        } else {
          neg -= diff;
        }
      } catch (_) {}
    }
    return [
      statRow([
        [tr('عدد التسويات', 'Adjustments'), '${records.length}'],
        [tr('زيادات', 'Surplus'), money(pos), sc.income],
        [tr('عجز', 'Shortage'), money(neg), sc.expense]
      ]),
      ReferenceSection(
          title: tr('⚖️ مطابقة الأرصدة', '⚖️ Reconcile accounts'),
          description: tr(
              'قارن الرصيد الفعلي (النقد في يدك أو كشف البنك) برصيد التطبيق، وسيُسجّل الفرق كحركة تسوية تلقائيًا.',
              'Compare the actual bank or cash balance with the app; the difference is recorded as an adjustment.'),
          children: [
            for (final a in sortedAccounts().where(w.liquid))
              ReferenceDetailRow(
                  icon: ReferenceAccountIcon(a),
                  title: '${a['name']}',
                  details: [
                    hint(
                        '${tr('الرصيد الدفتري', 'Book balance')}: ${fmt(w.balance(a), a['cur'])}'),
                    hint(records.any((r) => r['acc'] == a['id'])
                        ? '${tr('آخر جرد', 'Last count')}: ${records.firstWhere((r) => r['acc'] == a['id'])['date']}'
                        : tr('لم يتم الجرد بعد', 'Not reconciled yet'))
                  ],
                  trailing: sb(
                      tr('مطابقة', 'Reconcile'), () => reconcileForm(a),
                      primary: true))
          ]),
      ReferenceSection(
          title: tr('🧾 سجل تسويات الأرصدة', '🧾 Reconciliation history'),
          children: [
            for (final r in records)
              ReferenceDetailRow(
                  icon: symbolTile(n(r['diff']) >= 0 ? '↗' : '↙',
                      color: n(r['diff']) >= 0 ? sc.income : sc.expense,
                      background:
                          n(r['diff']) >= 0 ? sc.incomeSoft : sc.expenseSoft),
                  title:
                      '${w.account(r['acc'])?['name'] ?? r['an']} · ${fmt(n(r['diff']), r['cur'])}',
                  details: [
                    hint(
                        '${r['date']} · ${tr('الرصيد الدفتري', 'Book balance')} ${fmt(n(r['book']), r['cur'])}'),
                    hint(
                        '${tr('الفعلي', 'Actual')}: ${fmt(n(r['actual']), r['cur'])}'),
                    if ('${r['note'] ?? ''}'.isNotEmpty) hint('${r['note']}')
                  ],
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    sb(tr('تعديل', 'Edit'),
                        () => reconcileForm(w.account(r['acc'])!, record: r),
                        small: true, textSize: 14),
                    const SizedBox(width: 4),
                    sb(tr('حذف', 'Delete'), () async {
                      if (await confirm(
                          tr('حذف سجل التسوية؟', 'Delete reconciliation?'),
                          tr('سيُحذف السجل وحركة التسوية المرتبطة ويُعاد احتساب التسويات التالية.',
                              'Later counts will be recalculated.')))
                        await change(() => w.deleteReconciliation(r['id']));
                    }, small: true, textSize: 14)
                  ])),
            if (records.isEmpty)
              empty('لا توجد تسويات بعد', 'No reconciliations yet')
          ])
    ];
  }

  Future<void> toggleReferenceTask(Data task, bool done) async {
    await change(() {
      task['d'] = done ? 1 : 0;
      task['dts'] = done ? walletClock().millisecondsSinceEpoch : 0;
      w.upsert('tasks', task);
    });
    try {
      await Reminders.sync(w);
    } catch (e) {
      message('$e');
    }
  }

  Widget referenceTaskTile(Data task) => GestureDetector(
      onLongPress: () async {
        if (await confirm(tr('حذف المهمة؟', 'Delete task?'), '${task['t']}'))
          await change(() => w.deleteRecord('tasks', task['id']));
      },
      child: ReferenceCard(
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        InkWell(
            onTap: () => toggleReferenceTask(task, n(task['d']) != 1),
            child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: n(task['d']) == 1 ? sc.income : sc.surface,
                    border: Border.all(
                        color: n(task['d']) == 1 ? sc.income : sc.borderStrong,
                        width: 2)),
                child: n(task['d']) == 1
                    ? const Icon(Icons.check, size: 18, color: Colors.white)
                    : null)),
        const SizedBox(width: 10),
        Expanded(
            child: InkWell(
                onTap: () => taskForm(task),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      DisplayText('${task['t']}',
                          style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              decoration: n(task['d']) == 1
                                  ? TextDecoration.lineThrough
                                  : null)),
                      if ('${task['n'] ?? ''}'.isNotEmpty)
                        DisplayText('${task['n']}',
                            style: TextStyle(
                                fontSize: 13,
                                height: 1.65,
                                color: sc.textSecondary)),
                      if (validDate(task['due']))
                        Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: ReferenceBadge(
                                '📅 ${task['due']} ${task['tm'] ?? ''}',
                                color: sc.gold,
                                background: sc.goldSoft))
                    ])))
      ])));
  List<Widget> referenceTasks() {
    final tasks = w.list('tasks'),
        open = tasks.where((t) => n(t['d']) == 0).toList(),
        done = tasks.where((t) => n(t['d']) != 0).toList()
          ..sort((a, b) => n(b['dts']).compareTo(n(a['dts'])));
    final over = open
            .where((t) =>
                validDate(t['due']) && '${t['due']}'.compareTo(today) < 0)
            .toList(),
        todayTasks = open.where((t) => t['due'] == today).toList();
    List<Data> ordered(List<Data> x) => x
      ..sort((a, b) => '${a['due'] ?? '9999'} ${a['tm'] ?? ''}'
          .compareTo('${b['due'] ?? '9999'} ${b['tm'] ?? ''}'));
    final groups = taskFilter == 'done'
        ? [
            [tr('✅ منجزة', '✅ Completed'), done]
          ]
        : [
            if (over.isNotEmpty) [tr('⏰ متأخرة', '⏰ Overdue'), ordered(over)],
            if (todayTasks.isNotEmpty)
              [tr('📅 اليوم', '📅 Today'), ordered(todayTasks)],
            if (open.any((t) =>
                validDate(t['due']) && '${t['due']}'.compareTo(today) > 0))
              [
                tr('🗓️ قادمة', '🗓️ Upcoming'),
                ordered(open
                    .where((t) =>
                        validDate(t['due']) &&
                        '${t['due']}'.compareTo(today) > 0)
                    .toList())
              ],
            if (open.any((t) => !validDate(t['due'])))
              [
                tr('📝 بدون موعد', '📝 No due date'),
                open.where((t) => !validDate(t['due'])).toList()
              ],
            if (taskFilter == 'all') [tr('✅ منجزة', '✅ Completed'), done]
          ];
    return [
      ReferenceSection(children: [
        sb(tr('＋ مهمة جديدة', '＋ New task'), () => taskForm(), primary: true)
      ]),
      if (tasks.isNotEmpty) ...[
        Row(children: [
          for (final x in [
            ['⏰ ${tr('متأخرة', 'Overdue')}', over.length],
            ['📅 ${tr('اليوم', 'Today')}', todayTasks.length],
            ['🕓 ${tr('مفتوحة', 'Open')}', open.length],
            ['✅ ${tr('منجزة', 'Done')}', done.length]
          ])
            Expanded(
                child: ReferenceCard(
                    padding:
                        const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                    child: Column(children: [
                      DisplayText('${x[0]}',
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: sc.muted)),
                      DisplayText('${x[1]}',
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.w700))
                    ])))
        ]),
        Row(children: [
          for (final x in [
            ['open', tr('المفتوحة', 'Open'), open.length],
            ['done', tr('المنجزة', 'Done'), done.length],
            ['all', tr('الكل', 'All'), tasks.length]
          ])
            Expanded(
                child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: ReferenceChoice(
                        label: '${x[1]} (${x[2]})',
                        onTap: () => refreshView(() => taskFilter = '${x[0]}'),
                        selected: taskFilter == x[0],
                        fontSize: 13,
                        weight: FontWeight.w700,
                        minHeight: 34,
                        foregroundColor:
                            taskFilter == x[0] ? sc.primary : sc.textSecondary,
                        backgroundColor:
                            taskFilter == x[0] ? sc.primarySoft : sc.panel)))
        ]),
        const SizedBox(height: 12),
        for (final group in groups) ...[
          Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                Expanded(
                    child: DisplayText('${group[0]}',
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: '${group[0]}'.contains('⏰')
                                ? sc.expense
                                : sc.muted))),
                DisplayText('${(group[1] as List).length}',
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: sc.muted))
              ])),
          for (final task in group[1] as List<Data>) referenceTaskTile(task)
        ],
        if (done.isNotEmpty && taskFilter != 'open')
          sb(tr('مسح المنجزة', 'Clear completed'), () async {
            if (await confirm(
                tr('مسح المهام المنجزة؟', 'Clear completed tasks?'),
                tr('سيتم حذف المهام المنجزة.', 'Delete completed tasks.')))
              await change(() => w.s['tasks'] = open);
          })
      ] else
        empty('لا توجد مهام بعد', 'No tasks yet')
    ];
  }

  List<Widget> referenceNotes() {
    final list = w.list('notes')
      ..sort((a, b) {
        final p = n(b['pin']).compareTo(n(a['pin']));
        return p != 0 ? p : n(b['upd']).compareTo(n(a['upd']));
      });
    return [
      ReferenceSection(children: [
        sb(tr('＋ ملاحظة جديدة', '＋ New note'), () => noteForm(), primary: true)
      ]),
      if (list.length > 3)
        Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: GestureDetector(
                onHorizontalDragUpdate: (_) {},
                child: TextField(
                    decoration: InputDecoration(
                        hintText: tr('بحث في الملاحظات', 'Search notes'),
                        prefixIcon: const Icon(Icons.search)),
                    onChanged: (v) =>
                        refreshView(() => noteSearch = v.toLowerCase())))),
      for (final note in list.where((nt) =>
          '${nt['title']} ${nt['body']}'.toLowerCase().contains(noteSearch)))
        InkWell(
            onTap: () => noteForm(note),
            child: Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding:
                    const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                decoration: BoxDecoration(
                    color: sc.surface,
                    border: Border.all(
                        color: note['pin'] == 1 ? sc.primary : sc.border),
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: const [
                      BoxShadow(
                          color: Color(0x0f0f172a),
                          blurRadius: 3,
                          offset: Offset(0, 1))
                    ]),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      DisplayText(
                          '${note['pin'] == 1 ? '📌 ' : ''}${'${note['title'] ?? ''}'.isEmpty ? '${note['body'] ?? ''}'.split('\n').first : note['title']}',
                          style: const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w700)),
                      DisplayText('${note['body'] ?? ''}',
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 13,
                              height: 1.65,
                              color: sc.textSecondary)),
                      const SizedBox(height: 8),
                      DisplayText(
                          n(note['upd']) > 0
                              ? DateFormat('dd/MM/yyyy').format(
                                  DateTime.fromMillisecondsSinceEpoch(
                                      n(note['upd']).toInt()))
                              : '',
                          style: TextStyle(fontSize: 11, color: sc.muted))
                    ]))),
      if (list.isEmpty) empty('لا توجد ملاحظات بعد', 'No notes yet')
    ];
  }

  List<Widget> referenceCategories() {
    final categories =
        w.list('cat').where((c) => c['t'] == categoryType).toList();
    return [
      ReferenceSection(
          title: tr('🏷️ التصنيفات', '🏷️ Categories'),
          action: sb(tr('+ تصنيف', '+ Category'), () => categoryForm(),
              primary: true),
          children: [
            ReferenceSegments(
                fontSize: 14,
                labels: [
                  DisplayText(tr('المصروفات', 'Expenses')),
                  DisplayText(tr('الإيرادات', 'Income'))
                ],
                selected: categoryType == 'out' ? 0 : 1,
                onChanged: (i) =>
                    refreshView(() => categoryType = i == 0 ? 'out' : 'in')),
            const SizedBox(height: 10),
            hint(tr(
                '☰ اسحب لإعادة ترتيب التصنيفات؛ يُستخدم الترتيب نفسه عند إضافة حركة.',
                '☰ Drag to reorder categories. The same order is used when adding a transaction.')),
            const SizedBox(height: 8),
            ReorderableListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                itemCount: categories.length,
                onReorder: (oldIndex, newIndex) {
                  if (newIndex > oldIndex) newIndex--;
                  final value = categories.removeAt(oldIndex);
                  categories.insert(newIndex, value);
                  change(() {
                    var i = 0;
                    w.s['cat'] = w
                        .list('cat')
                        .map(
                            (c) => c['t'] == categoryType ? categories[i++] : c)
                        .toList();
                  });
                },
                itemBuilder: (ctx, i) {
                  final c = categories[i];
                  return Container(
                      key: ValueKey('${c['t']}:${c['n']}'),
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 10),
                      constraints: const BoxConstraints(minHeight: 68),
                      decoration: BoxDecoration(
                          color: sc.surface,
                          border: Border.all(color: sc.border),
                          borderRadius: BorderRadius.circular(14)),
                      child: Row(children: [
                        ReorderableDragStartListener(
                            index: i,
                            child: Icon(Icons.drag_handle, color: sc.muted)),
                        const SizedBox(width: 12),
                        DisplayText('${c['i'] ?? '📦'}',
                            style: const TextStyle(fontSize: 22)),
                        const SizedBox(width: 10),
                        Expanded(
                            child: InkWell(
                                onTap: () => categoryForm(c),
                                child: DisplayText(catName(c['n']),
                                    style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600)))),
                        IconButton(
                            icon: Icon(Icons.delete_outline,
                                size: 18, color: sc.expense),
                            onPressed: () async {
                              if (await confirm(
                                  tr('حذف التصنيف؟', 'Delete category?'),
                                  tr('ستبقى الحركات السابقة محفوظة.',
                                      'Past transactions remain.')))
                                await change(() => w.removeCategory(c));
                            })
                      ]));
                }),
            hint(tr('اضغط على اسم التصنيف لتعديل اسمه أو أيقونته.',
                'Tap a category to edit its name or icon.'))
          ])
    ];
  }

  String reportNumber(dynamic value) => plain(value);
  Widget referenceReportRow(String label, dynamic value,
          {Color? color,
          double? labelSize,
          FontWeight valueWeight = FontWeight.w800}) =>
      Builder(builder: (c) {
        final hero = ReferenceHeroScope.contains(c),
            colors = ReferencePalette.of(c);
        return Container(
            constraints: BoxConstraints(minHeight: hero ? 30 : 48),
            padding:
                EdgeInsets.symmetric(vertical: hero ? 4 : 12, horizontal: 2),
            decoration: hero
                ? null
                : BoxDecoration(
                    border: Border(bottom: BorderSide(color: colors.border))),
            child: Row(children: [
              Expanded(
                  child: DisplayText(label,
                      style: TextStyle(
                          fontSize: labelSize ?? (hero ? 12 : 13),
                          fontWeight: FontWeight.w600,
                          color: hero ? Colors.white70 : colors.text))),
              const SizedBox(width: 10),
              ReferenceMoneyText(reportNumber(value),
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: valueWeight,
                      color: hero ? Colors.white : color ?? colors.text))
            ]));
      });
  Widget referenceWealthTable(
      String title, dynamic total, List<List<dynamic>> rows,
      {bool invalid = false, bool liability = false}) {
    final visible = rows.where((row) => invalid || n(row[2]) != 0).toList(),
        color = liability ? sc.expense : sc.income;
    return ReferenceCard(
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
            child: DisplayText(title,
                style: const TextStyle(
                    fontSize: 14, fontWeight: FontWeight.w700))),
        ReferenceMoneyText(money(total),
            style: TextStyle(
                fontSize: 11, fontWeight: FontWeight.w600, color: sc.muted))
      ]),
      const SizedBox(height: 10),
      for (final row in visible)
        Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
                border: Border(top: BorderSide(color: sc.border))),
            child: Row(children: [
              symbolTile('${row[0]}', iconSize: 17, weight: FontWeight.w400),
              const SizedBox(width: 10),
              Expanded(
                  child: Column(children: [
                Row(children: [
                  Expanded(
                      child: DisplayText('${row[1]}',
                          style: const TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w700))),
                  ReferenceMoneyText(reportNumber(row[2]),
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w800))
                ]),
                const SizedBox(height: 5),
                ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: ReferenceProgress(
                        value: invalid || n(total) == 0
                            ? 0
                            : (n(row[2]) / n(total)).clamp(0, 1),
                        minHeight: 6,
                        color: color,
                        backgroundColor: sc.color('s3')))
              ])),
              const SizedBox(width: 10),
              SizedBox(
                  width: 30,
                  child: DisplayText(
                      invalid || n(total) == 0
                          ? '—'
                          : '${(n(row[2]) / n(total) * 100).round()}%',
                      textAlign: TextAlign.end,
                      style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: sc.muted)))
            ])),
      if (visible.isEmpty) hint(tr('لا أرصدة', 'No balances'))
    ]));
  }

  Widget referenceReportEmpty(String ar, String english) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 8),
      child: DisplayText(tr(ar, english),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: sc.muted)));
}
