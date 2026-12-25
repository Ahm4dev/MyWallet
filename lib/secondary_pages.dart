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
                  // A value from an older file may not be offered any more.
                  value: options.containsKey(value) ? value : null,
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
      child: EqualRow(children: [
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
                        'v$appVersion · ${symbol(w.base)} · ${en ? 'English' : 'العربية'}')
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
    const palettes = referenceThemes;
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
                                key: ValueKey('theme-${x[0].isEmpty ? 'teal' : x[0]}'),
                                selected: referenceThemeId(w.s['pal']) == x[0],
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

          ])
    ];
  }

  Future<void> chooseBackupFolder() async {
    try {
      widget.app.allowExternalFlow();
      final picked = await pickBackupFolder();
      if (picked == null) return;
      await change(
          () => w.s['abk'] = {
                'every': 7,
                'keep': 5,
                ...autoBackupSettings(w),
                'uri': picked['uri'],
                'label': picked['name'],
                'last': 0
              }..remove('err'),
          undo: false);
      await maybeAutoBackup(now: true);
    } catch (e) {
      message('${tr('تعذّر اختيار المجلد', 'Could not choose the folder')}: $e',
          error: true);
    }
  }

  bool get backupsEncrypted => validBackupKey(widget.app.backupKey);

  /// Sets or changes the password of backups (PIN first when one is set).
  Future<void> chooseBackupPassword() async {
    if (!await verifyPin() || !mounted) return;
    final password = await askBackupPassword(context, english: en, create: true);
    if (password == null || !mounted) return;
    try {
      setBusy(true);
      final key = await createBackupKey(password);
      await widget.app.setBackupKey(key);
      message(backupsEncrypted
          ? tr('ستُشفَّر النسخ الاحتياطية من الآن. النسخ السابقة تبقى بكلمة مرورها القديمة أو بدون تشفير.',
              'Backups are encrypted from now on. Earlier backups keep their old password or stay unencrypted.')
          : tr('تعذّر حفظ كلمة المرور', 'Could not save the password'));
      if (autoBackupEnabled(w)) await maybeAutoBackup(now: true);
    } catch (e) {
      message('${tr('تعذّر حفظ كلمة المرور', 'Could not save the password')}: $e',
          error: true);
    } finally {
      setBusy(false);
    }
  }

  Future<void> removeBackupPassword() async {
    if (!await confirm(
        tr('إيقاف تشفير النسخ؟', 'Stop encrypting backups?'),
        tr('النسخ التالية ستُحفظ بدون تشفير، ويستطيع أي شخص يصل إلى الملف قراءة بياناتك. النسخ المشفرة الموجودة تبقى بحاجة إلى كلمة مرورها.',
            'Later backups are saved unencrypted and anyone with the file can read your data. Existing encrypted backups still need their password.'))) {
      return;
    }
    if (!await verifyPin() || !mounted) return;
    await widget.app.setBackupKey(null);
  }

  String backupTime(dynamic ms) {
    if (n(ms) <= 0) return tr('لم تتم بعد', 'Not yet');
    final d = DateTime.fromMillisecondsSinceEpoch(n(ms).toInt());
    return '${dateKey(d)} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  List<Widget> referenceBackups() => [
        Builder(builder: (_) {
          final a = autoBackupSettings(w), on = autoBackupEnabled(w);
          return ReferenceSection(
              key: const ValueKey('auto-backup'),
              title: tr('🔁 النسخ الاحتياطي التلقائي', '🔁 Automatic backup'),
              description: backupsEncrypted
                  ? tr(
                      'نسخة كاملة بصيغة JSON تُحفظ تلقائيًا في مجلد تختاره (مثل مجلد مزامن مع Google Drive)، مشفرة بكلمة مرور النسخ. يتم النسخ عند فتح التطبيق إذا حان موعده.',
                      'A full JSON backup saved automatically to a folder you choose (for example one synced with Google Drive), encrypted with your backup password. It runs when the app is open and a backup is due.')
                  : tr(
                      'نسخة كاملة بصيغة JSON تُحفظ تلقائيًا في مجلد تختاره (مثل مجلد مزامن مع Google Drive). الملف غير مشفر ما لم تضع كلمة مرور للنسخ أدناه. يتم النسخ عند فتح التطبيق إذا حان موعده.',
                      'A full JSON backup saved automatically to a folder you choose (for example one synced with Google Drive). The file is not encrypted unless you set a backup password below. It runs when the app is open and a backup is due.'),
              children: [
                ReferenceSettingRow(tr('المجلد', 'Folder'),
                    control: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (on)
                        ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 120),
                            child: DisplayText('📁 ${a['label'] ?? ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontSize: 12, color: sc.textSecondary))),
                      const SizedBox(width: 6),
                      sb(on ? tr('تغيير', 'Change') : tr('اختيار مجلد', 'Choose folder'),
                          chooseBackupFolder,
                          primary: !on, small: true)
                    ])),
                if (on) ...[
                  ReferenceSettingRow(tr('التكرار', 'Frequency'),
                      control: drop<int>(
                          n(a['every']) > 0 ? n(a['every']).toInt() : 7,
                          {
                            1: tr('يوميًا', 'Daily'),
                            7: tr('أسبوعيًا', 'Weekly'),
                            30: tr('شهريًا', 'Monthly')
                          },
                          (v) => change(
                              () => w.s['abk'] = {...autoBackupSettings(w), 'every': v},
                              undo: false))),
                  ReferenceSettingRow(tr('الاحتفاظ بآخر', 'Keep the last'),
                      control: drop<int>(
                          n(a['keep']) > 0 ? n(a['keep']).toInt() : 5,
                          {
                            3: tr('٣ نسخ', '3 copies'),
                            5: tr('٥ نسخ', '5 copies'),
                            10: tr('١٠ نسخ', '10 copies'),
                            30: tr('٣٠ نسخة', '30 copies')
                          },
                          (v) => change(
                              () => w.s['abk'] = {...autoBackupSettings(w), 'keep': v},
                              undo: false))),
                  // A settings row like the ones above it, value at the edge.
                  ReferenceSettingRow(
                      tr('آخر نسخة تلقائية', 'Last automatic backup'),
                      key: const ValueKey('last-backup'),
                      border: false,
                      control: DisplayText(backupTime(a['last']),
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(
                              fontSize: 14, fontWeight: FontWeight.w700))),
                  if ('${a['err'] ?? ''}'.isNotEmpty)
                    hint('⚠ ${a['err']}', color: sc.expense),
                  Row(children: [
                    Expanded(
                        child: sb(tr('نسخ الآن', 'Back up now'),
                            () => maybeAutoBackup(now: true),
                            primary: true)),
                    const SizedBox(width: 10),
                    Expanded(
                        child: sb(tr('إيقاف', 'Turn off'), () async {
                      if (await confirm(
                          tr('إيقاف النسخ التلقائي؟', 'Turn off automatic backup?'),
                          tr('لن تُحذف النسخ الموجودة في المجلد.',
                              'Existing backups in the folder are kept.'))) {
                        await change(() => w.s.remove('abk'), undo: false);
                      }
                    }))
                  ])
                ]
              ]);
        }),
        ReferenceSection(
            key: const ValueKey('backup-password'),
            title: tr('🔐 تشفير النسخ الاحتياطية', '🔐 Backup encryption'),
            description: backupsEncrypted
                ? tr(
                    'النسخ التلقائية وتصدير JSON مشفرة بكلمة مرور (AES-256). احتفظ بكلمة المرور في مكان آمن؛ لا يمكن فتح النسخ بدونها. ملف Excel لا يُشفَّر.',
                    'Automatic backups and JSON exports are encrypted with a password (AES-256). Keep the password safe; the backups cannot be opened without it. Excel files are not encrypted.')
                : tr(
                    'ضع كلمة مرور لتشفير النسخ التلقائية وتصدير JSON، فلا يقرأها من يصل إلى الملف. ملف Excel لا يُشفَّر.',
                    'Set a password to encrypt automatic backups and JSON exports so nobody who gets the file can read it. Excel files are not encrypted.'),
            children: [
              ReferenceSettingRow(tr('الحالة', 'Status'),
                  key: const ValueKey('backup-status'),
                  border: false,
                  control: DisplayText(
                      backupsEncrypted
                          ? tr('🔒 مشفرة بكلمة مرور', '🔒 Password protected')
                          : tr('🔓 غير مشفرة', '🔓 Not encrypted'),
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: backupsEncrypted
                              ? ReferencePalette.of(context).income
                              : ReferencePalette.of(context).expense))),
              Row(children: [
                Expanded(
                    child: sb(
                        backupsEncrypted
                            ? tr('تغيير كلمة المرور', 'Change password')
                            : tr('وضع كلمة مرور', 'Set a password'),
                        chooseBackupPassword,
                        primary: !backupsEncrypted)),
                if (backupsEncrypted) ...[
                  const SizedBox(width: 10),
                  Expanded(
                      child: sb(tr('إيقاف التشفير', 'Turn off'),
                          removeBackupPassword))
                ]
              ])
            ]),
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
                          : await exportJson(w,
                              backupKey: await widget.app.loadedBackupKey());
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
                'بيانات التطبيق على Android محفوظة بتشفير الجهاز، ورمز PIN يقفل الواجهة. لتشفير النسخ المصدرة ضع كلمة مرور للنسخ في صفحة النسخ الاحتياطي.',
                'Android app data uses device encryption; the PIN locks the interface. To encrypt exported backups, set a backup password on the Backup page.'),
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
                              biometricOnly: true)) return;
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
              widget.app.screenPrivacy, (v) async {
            try {
              await widget.app.setScreenPrivacy(v);
            } catch (e) {
              message('$e', error: true);
            }
          }, border: false)
        ]),
        ReferenceSection(
            title: tr('🔔 الإشعارات', '🔔 Notifications'),
            children: [
              KeyedSubtree(
                  key: const ValueKey('push-alerts'),
                  child: stoggle(
                      tr('الإشعارات في ستارة الأندرويد',
                          'Notifications in the Android shade'),
                      tr('تظهر تنبيهات التطبيق الجديدة في ستارة الإشعارات، وتختفي منها عند قراءتها. تذكيرات المهام والديون تصل حتى والتطبيق مغلق.',
                          'New app alerts appear in the notification shade and leave it once read. Task and debt reminders arrive even when the app is closed.'),
                      Reminders.pushEnabled(w), (v) async {
                    await change(() => w.s['pushAlerts'] = v,
                        announce: false);
                  }, border: false))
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
                      () => change(() => w.s['hbar'] = x[0], undo: false),
                      divider: x[0] != 'off',
                      selected: (w.s['hbar'] ?? 'inc') == x[0]))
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
                onReorderItem: (oldIndex, newIndex) => change(() {
                      final next = rows(w.s['home']);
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
                                  '🤝 الحقوق والالتزامات', '🤝 Receivables & payables'),
                              'month': tr('📊 ملخص الشهر', '📊 Month summary'),
                              'mkt': tr(
                                  '💱 الذهب والعملات', '💱 Gold and currencies')
                            }[list[i]['k']] ??
                            '${list[i]['k']}',
                        key: ValueKey(list[i]['k']),
                        border: i < list.length - 1,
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
    final market = slot == null ? null : marketCurrencies();
    final code = await showCurrencyPicker(context,
        title: add
            ? tr('إضافة عملة', 'Add currency')
            : slot != null
                ? tr('اختر العملة', 'Choose currency')
                : tr('العملة الرئيسية', 'Base currency'),
        subtitle: add || slot != null
            ? null
            : tr('تُعرض بها كل الإجماليات والأسعار.',
                'All totals and prices use this currency.'),
        selected: add ? null : (market == null ? w.base : market[slot!]),
        english: en,
        disabled: add
            ? {...List<String>.from(w.s['on'] ?? []), w.base}
            : market == null
                ? const {}
                : {
                    w.base,
                    for (var i = 0; i < market.length; i++)
                      if (i != slot) market[i]
                  });
    if (code == null) return;
    if (!add && code == (market == null ? w.base : market[slot!])) return;
    await change(() {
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
                        Icon(en ? Icons.chevron_right : Icons.chevron_left,
                            size: 18)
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
                                DisplayText(
                                    priceNumber(
                                        known(() =>
                                            w.rate(w.base) /
                                            w.rate(marketCurrencies()[i])),
                                        digits: 3),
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
                            onPressed: () => manualRate(code),
                            icon: const ReferenceIcon('edit', size: 16)),
                      IconButton(
                          icon: Icon(Icons.delete_outline,
                              size: 18, color: sc.expense),
                          onPressed: () async {
                            if (code == w.base ||
                                w.accounts.any((a) => a['cur'] == code) ||
                                w.txView.any((t) => t['cur'] == code) ||
                                w.list('bud').any((b) => b['cur'] == code) ||
                                w.list('debts').any((d) => d['cur'] == code) ||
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
            // The empty page has its own add button.
            action: w.list('rec').isEmpty
                ? null
                : sb(tr('+ إضافة', '+ Add'), () => recurringForm(),
                    primary: true),
            children: [
              for (final r in w.list('rec'))
                ReferenceDetailRow(
                    icon: symbolTile(
                        r['type'] == 'tr'
                            ? '⇄'
                            : catIcon('${r['cat']}', '${r['type']}'),
                        background:
                            r['type'] == 'in' ? sc.incomeSoft : sc.expenseSoft),
                    title:
                        '${r['type'] == 'tr' ? typeName('tr') : catName('${r['cat']}')} · ${fmt(n(r['amt']), r['cur'])}',
                    onTap: () => recurringForm(r),
                    details: [
                      hint('${{
                        'd': tr('يوميًا', 'Daily'),
                        'w': tr('أسبوعيًا', 'Weekly'),
                        'm': tr('شهريًا', 'Monthly'),
                        'y': tr('سنويًا', 'Yearly')
                      }[r['per']]} · ${tr('القادمة', 'Next')}: ${r['next']} · ${isolateText(aName(r['acc']))}${r['type'] == 'tr' ? ' ${tr('إلى', 'to')} ${isolateText(aName(r['to']))}' : ''}'),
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
                empty('لا توجد حركات متكررة', 'No recurring transactions',
                    action: '+ إضافة حركة متكررة',
                    actionEn: '+ Add recurring transaction',
                    onAction: () => recurringForm())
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
          title: tr('🤝 الحقوق والالتزامات', '🤝 Receivables & payables'),
          action: open.isEmpty
              ? null
              : sb(tr('+ إضافة', '+ Add'), () => debtForm(), primary: true),
          children: [
            for (final d in open)
              ReferenceDetailRow(
                  icon: symbolTile(d['dir'] == 'out' ? '↙' : '↗',
                      color: d['dir'] == 'out' ? sc.income : sc.expense,
                      background:
                          d['dir'] == 'out' ? sc.incomeSoft : sc.expenseSoft),
                  title: '${d['who']}',
                  onTap: () => openDebtPage(d),
                  details: [
                    hint(
                        '${tr(d['dir'] == 'out' ? 'مبلغ مستحق لك' : 'مبلغ مستحق عليك', d['dir'] == 'out' ? 'Receivable' : 'Payable')} ${fmt(n(d['amt']), d['cur'])}'),
                    if (w.debtPlan(d) == null &&
                        '${d['due'] ?? ''}'.isNotEmpty)
                      hint('📅 ${tr('الاستحقاق', 'Due')} ${d['due']}',
                          color: '${d['due']}'.compareTo(today) < 0
                              ? sc.expense
                              : null),
                    if (w.nextDebtInstallment(d) case final next?)
                      hint(
                          '📅 ${tr('القسط', 'Installment')} ${n(next['i']).toInt() + 1}/${w.debtPlan(d)!['n']} · ${next['date']} · ${fmt(n(next['left']), d['cur'])}',
                          color: '${next['date']}'.compareTo(today) < 0
                              ? sc.expense
                              : null),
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
            if (open.isEmpty)
              empty('لا حقوق أو التزامات مسجّلة', 'No receivables or payables',
                  action: '+ إضافة حق أو التزام',
                  actionEn: '+ Add receivable or payable',
                  onAction: () => debtForm()),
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
        in w.txView.where((t) => '${t['date']}'.compareTo(today) <= 0)) {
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
                    icon: symbolTile(catIcon('${a['pcat']}', 'out'),
                        background:
                            kind == 'pre' ? sc.incomeSoft : sc.expenseSoft),
                    title: '${a['name']}',
                    onTap: () => openAccount(a),
                    details: [
                      if (a['pcat'] != null)
                        hint(
                            '${catIcon('${a['pcat']}', 'out')} ${catName('${a['pcat']}')} · ${symbol(a['cur'])}'),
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
              ],
              if (accounts.any((a) => a['type'] == kind && a['arch'] == 1))
                ExpansionTile(
                    key: ValueKey('prepaid-archive-$kind'),
                    tilePadding: EdgeInsets.zero,
                    title: DisplayText(
                        '${tr('مؤرشفة', 'Archived')} (${accounts.where((a) => a['type'] == kind && a['arch'] == 1).length})',
                        style: const TextStyle(fontSize: 14)),
                    children: [
                      for (final a in accounts
                          .where((a) => a['type'] == kind && a['arch'] == 1))
                        ReferenceDetailRow(
                            icon: symbolTile(catIcon('${a['pcat']}', 'out'),
                                background: sc.panel),
                            title: '${a['name']}',
                            details: [
                              hint(
                                  '${catIcon('${a['pcat']}', 'out')} ${a['pcat'] ?? '—'} · ${tr('الرصيد', 'Balance')}: ${fmt(w.balance(a).abs(), a['cur'])}')
                            ],
                            trailing: Column(children: [
                              sb(
                                  tr('استعادة', 'Restore'),
                                  () => change(() =>
                                      w.putAccount({...a, 'arch': 0})),
                                  primary: true,
                                  small: true),
                              const SizedBox(height: 4),
                              sb(tr('حذف', 'Delete'), () async {
                                final linked = w.transactions
                                    .where((t) =>
                                        t['acc'] == a['id'] ||
                                        t['to'] == a['id'])
                                    .length;
                                await deleteEntry(
                                    tr('حذف نهائي؟', 'Delete permanently?'),
                                    linked == 0
                                        ? tr('سيُحذف هذا الحساب.',
                                            'This account will be deleted.')
                                        : tr(
                                            'سيُحذف الحساب مع $linked حركة مرتبطة به (الدفعات والاستهلاك والتسويات)، ويُعاد احتساب أرصدة الحسابات التي دفعت منها. يمكن التراجع مباشرة بعد الحذف.',
                                            'The account and its $linked linked transactions (payments, consumption, settlements) will be deleted, and the paying accounts recalculated. You can undo right after.'),
                                    () => w.deleteAccountWithHistory(
                                        '${a['id']}'));
                              }, small: true)
                            ]))
                    ])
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

  List<Widget> planPage(Data a, Data p) => [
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
                          ];

  List<Widget> referencePlans(Data a) => [
        for (final p in rows(w.account(a['id'])?['amortPlans']))
          ReferenceSection(
              title:
                  '${tr('جدول استهلاك المقدم', 'Prepaid amortization')} · ${a['name']}',
              action: sb(
                  tr('إدارة', 'Manage'),
                  () => openDynamic(
                      tr('جدول الاستهلاك', 'Amortization plan'),
                      () {
                        final fresh = w.account(a['id']) ?? a,
                            plan = rows(fresh['amortPlans'])
                                .where((x) => x['id'] == p['id'])
                                .firstOrNull;
                        return plan == null
                            ? [
                                empty('لا يوجد هذا الجدول', 'Plan not found')
                              ]
                            : planPage(fresh, plan);
                      }),
                  small: true,
                  textSize: 14),
              children: [
                hint(
                    '${p['on'] == 1 ? tr('نشط', 'Active') : tr('متوقف', 'Paused')} · ${p['months']} ${tr('شهر', 'months')} · ${tr('متبقٍ', 'Remaining')}: ${fmt(w.planRemaining(p, a), a['cur'])}${p['issue'] == null ? '' : ' · ⚠ ${p['issue']}'}')
              ]),
        // An active plan is changed from its own Manage page.
        if (!rows(w.account(a['id'])?['amortPlans'])
            .any((p) => p['on'] == 1 || p['on'] == true))
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: sb(
                tr('+ جدول استهلاك شهري', '+ Monthly recognition plan'),
                () => amortForm(a)))
      ];
  /// One way to open any account from anywhere: cash and bank accounts open
  /// their statement, prepaid/accrued accounts open their own page with every
  /// transaction.
  Future<void> openAccount(Data a) async {
    if (a['type'] == 'pre' || a['type'] == 'acr') {
      final opened = a;
      await openDynamic('${opened['name']}', () {
        final a = w.account(opened['id']);
        if (a == null) {
          return [empty('لا يوجد هذا الحساب', 'Account not found')];
        }
        return [
                ReferenceSection(children: [
                  kv(tr('الرصيد', 'Balance'), fmt(w.balance(a), a['cur'])),
                  sb(tr('تعديل الحساب', 'Edit account'), () => accountForm(a))
                ]),
                if (a['type'] == 'pre') ...referencePlans(a),
                ...referenceAccountMovements(a)
              ];
      });
      return;
    }
    if (a['type'] == 'gold') {
      await goldAnalysis();
      return;
    }
    Navigator.of(context).popUntil((r) => r.isFirst);
    refreshView(() {
      detail = '${a['id']}';
      tab = 2;
      statementAll = false;
      month = monthNow;
    });
  }

  /// Every transaction on a prepaid/accrued account, newest first, with the
  /// balance after each one. Tapping a row opens it for editing.
  List<Widget> referenceAccountMovements(Data account) {
    final a = w.account(account['id']) ?? account;
    final statement = w.statement(a, '', '', all: true),
        entries = rows(statement['per']).reversed.toList(),
        sign = a['type'] == 'acr' ? -1.0 : 1.0,
        pre = a['type'] == 'pre';
    String describe(Data e) {
      final t = e['t'] as Map;
      if (t['amortId'] != null) {
        return '${tr('قسط استهلاك', 'Scheduled recognition')} ${n(t['amortIndex']).toInt() + 1} · ${catName('${t['cat']}')}';
      }
      if (t['type'] == 'tr') return '${e['ds']}';
      return catName('${t['cat']}');
    }

    return [
      statRow([
        [
          tr(pre ? 'إجمالي التمويل' : 'إجمالي التسويات',
              pre ? 'Total funded' : 'Total settled'),
          fmt(n(statement[pre ? 'tin' : 'tout']), a['cur']),
          sc.income
        ],
        [
          tr(pre ? 'إجمالي المستهلك' : 'إجمالي المُثبَّت',
              pre ? 'Total recognized' : 'Total accrued'),
          fmt(n(statement[pre ? 'tout' : 'tin']), a['cur']),
          sc.expense
        ]
      ]),
      ReferenceSection(
          key: ValueKey('account-movements-${a['id']}'),
          title: '${tr('🧾 كل الحركات', '🧾 All transactions')} (${entries.length})',
          children: [
            for (final e in entries)
              ReferenceDetailRow(
                  icon: symbolTile(
                      (e['t'] as Map)['type'] == 'tr'
                          ? '⇄'
                          : catIcon('${(e['t'] as Map)['cat']}', 'out'),
                      background: n(e['d']) * sign > 0
                          ? sc.incomeSoft
                          : sc.expenseSoft),
                  title: describe(e),
                  onTap: () => transactionForm(
                      existing: Map<String, dynamic>.from(e['t'])),
                  details: [
                    hint(
                        '${(e['t'] as Map)['date']}${'${(e['t'] as Map)['note'] ?? ''}'.isEmpty ? '' : ' · ${isolateText('${(e['t'] as Map)['note']}')}'}${'${(e['t'] as Map)['date']}'.compareTo(today) > 0 ? ' · ${tr('قادمة', 'Upcoming')}' : ''}')
                  ],
                  trailing: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ReferenceMoneyText(fmt(n(e['d']) * sign, a['cur']),
                            style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: n(e['d']) * sign > 0
                                    ? sc.income
                                    : sc.expense)),
                        ReferenceMoneyText(
                            '${tr(pre ? 'الرصيد' : 'المستحق', 'Balance')} ${fmt(n(e['run']) * sign, a['cur'])}',
                            style: TextStyle(fontSize: 11, color: sc.muted))
                      ])),
            if (entries.isEmpty)
              empty('لا حركات بعد', 'No transactions yet',
                  action: pre ? '+ دفعة' : '+ استحقاق',
                  actionEn: pre ? '+ Fund' : '+ Accrue',
                  onAction: () =>
                      pre ? prepaidFunding(a) : expenseRecognition(a))
          ])
    ];
  }

  Future<void> openDebtPage(Data debt) => openDynamic(
      '${debt['who']}', () => referenceDebtDetail('${debt['id']}'));

  /// A debt's page: summary, actions and every transaction and repayment,
  /// newest first, with what remained after each one.
  List<Widget> referenceDebtDetail(String did) {
    final d = w.list('debts').where((x) => x['id'] == did).firstOrNull;
    if (d == null) return [empty('لا يوجد هذا الدين', 'Debt not found')];
    final receivable = d['dir'] == 'out', cur = '${d['cur']}';
    final items = <Data>[];
    var index = 0;
    for (final t in w.transactions.where((t) => t['debtId'] == did)) {
      final initial = w.debtInitial(t, d);
      items.add({
        'date': '${t['date']}',
        'tm': '${t['tm'] ?? ''}',
        'ix': index++,
        'kind': initial ? 'initial' : 'payment',
        'v': w.debtValue(t, d),
        'tx': t
      });
    }
    for (final p in rows(d['payments'])) {
      items.add({
        'date': '${p['date']}',
        'tm': '',
        'ix': index++,
        'kind': 'external',
        'v': n(p['amt']),
        'p': p
      });
    }
    items.sort((a, b) {
      final c = '${a['date']}'.compareTo('${b['date']}');
      if (c != 0) return c;
      if (a['kind'] == 'initial' && b['kind'] != 'initial') return -1;
      if (b['kind'] == 'initial' && a['kind'] != 'initial') return 1;
      final t = '${a['tm']}'.compareTo('${b['tm']}');
      return t != 0 ? t : n(a['ix']).compareTo(n(b['ix']));
    });
    final unlinked = w.debtUnlinked(d);
    var left = n(d['amt']) - (unlinked > 0 ? unlinked : 0);
    for (final e in items) {
      if (e['kind'] != 'initial' && e['v'] != null) left -= n(e['v']);
      e['left'] = left;
    }
    final paidColor = receivable ? sc.income : sc.expense;
    Widget row(Data e) {
      final kind = e['kind'], t = e['tx'] as Map?, p = e['p'] as Map?;
      final title = kind == 'initial'
          ? tr(receivable ? 'أصل الدين (سلّفته)' : 'أصل الدين (استلفته)',
              receivable ? 'Principal (lent)' : 'Principal (borrowed)')
          : kind == 'external'
              ? tr(receivable ? 'استلام خارج المحفظة' : 'سداد خارج المحفظة',
                  receivable ? 'Received outside the wallet' : 'Paid outside the wallet')
              : tr(receivable ? 'استلام دفعة' : 'سداد دفعة',
                  receivable ? 'Repayment received' : 'Repayment paid');
      final note = '${(t ?? p)?['note'] ?? ''}';
      return ReferenceDetailRow(
          icon: symbolTile(kind == 'initial' ? (receivable ? '↗' : '↙') : '✓',
              color: kind == 'initial' ? sc.textSecondary : paidColor,
              background: kind == 'initial' ? sc.panel : (receivable ? sc.incomeSoft : sc.expenseSoft)),
          title: title,
          onTap: t != null
              ? () => transactionForm(existing: Map<String, dynamic>.from(t))
              : () => externalPaymentForm(d, Map<String, dynamic>.from(p!)),
          details: [
            hint([
              '${e['date']}',
              if (t != null) isolateText(aName(t['acc'])),
              if (t != null && t['cur'] != cur) fmt(n(t['amt']), '${t['cur']}'),
              if (note.isNotEmpty) isolateText(note),
              if ('${e['date']}'.compareTo(today) > 0) tr('قادمة', 'Upcoming')
            ].join(' · '))
          ],
          trailing: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                ReferenceMoneyText(
                    e['v'] == null ? '—' : fmt(n(e['v']), cur),
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: kind == 'initial' ? sc.text : paidColor)),
                ReferenceMoneyText(
                    '${tr('المتبقي', 'Remaining')} ${fmt(max(0, n(e['left'])).toDouble(), cur)}',
                    style: TextStyle(fontSize: 11, color: sc.muted))
              ]));
    }

    return [
      statRow([
        [tr('أصل الدين', 'Principal'), fmt(n(d['amt']), cur)],
        [
          tr(receivable ? 'المُستلَم' : 'المسدد', receivable ? 'Received' : 'Paid'),
          fmt(n(d['paid']), cur),
          paidColor
        ],
        [tr('المتبقي', 'Remaining'), fmt(w.debtLeftAt(d, today), cur)]
      ]),
      ReferenceSection(children: [
        if ('${d['due'] ?? ''}'.isNotEmpty)
          kv(tr('تاريخ الاستحقاق', 'Due date'),
              validDate(d['due']) ? showDate(d['due']) : '${d['due']}'),
        if ('${d['note'] ?? ''}'.isNotEmpty) kv(tr('ملاحظة', 'Note'), '${d['note']}'),
        Row(children: [
          Expanded(
              child: sb(tr(receivable ? 'استلام' : 'سداد', receivable ? 'Receive' : 'Pay'),
                  () => debtActions(d, initialChoice: 'pay'),
                  primary: true)),
          const SizedBox(width: 8),
          Expanded(child: sb(tr('تعديل', 'Edit'), () => debtForm(d))),
          const SizedBox(width: 8),
          Expanded(
              child: sb(tr('حذف', 'Delete'), () async {
            await debtActions(d, initialChoice: 'delete');
            if (mounted && w.list('debts').every((x) => x['id'] != did)) {
              Navigator.of(context).maybePop();
            }
          }))
        ])
      ]),
      if (w.debtPlan(d) != null) referenceDebtSchedule(d),
      ReferenceSection(
          key: ValueKey('debt-movements-$did'),
          title: '${tr('🧾 كل الحركات', '🧾 All transactions')} (${items.length + (unlinked > 0 ? 1 : 0)})',
          children: [
            for (final e in items.reversed) row(e),
            if (unlinked > 0)
              ReferenceDetailRow(
                  icon: symbolTile('✓', color: paidColor, background: sc.panel),
                  title: tr('مسدد سابق غير مسجل بالتفصيل',
                      'Earlier repayments (not itemized)'),
                  trailing: ReferenceMoneyText(fmt(unlinked, cur),
                      style: TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w800, color: paidColor))),
            if (items.isEmpty && unlinked <= 0)
              empty('لا حركات بعد', 'No transactions yet')
          ])
    ];
  }

  /// The installment table of a debt: date, amount and what is left of each.
  Widget referenceDebtSchedule(Data d) {
    final plan = w.debtPlan(d)!, schedule = w.debtSchedule(d),
        receivable = d['dir'] == 'out', cur = '${d['cur']}';
    final next = schedule.where((e) => n(e['left']) > 0.5).firstOrNull;
    final every = {
      'w': tr('أسبوعيًا', 'weekly'),
      'm': tr('شهريًا', 'monthly'),
      'q': tr('كل 3 أشهر', 'every 3 months')
    }[plan['every']];
    return ReferenceSection(
        key: ValueKey('debt-schedule-${d['id']}'),
        title:
            '${tr('📅 جدول الأقساط', '📅 Installments')} (${schedule.where((e) => n(e['left']) <= 0.5).length}/${schedule.length})',
        description:
            '${plan['n']} ${tr('أقساط', 'installments')} $every · ${tr('تذكير قبل كل قسط بيوم', 'A reminder one day before each')}',
        children: [
          for (final e in schedule)
            ReferenceDetailRow(
                icon: symbolTile(
                    n(e['left']) <= 0.5
                        ? '✓'
                        : '${e['date']}'.compareTo(today) < 0
                            ? '!'
                            : '${n(e['i']).toInt() + 1}',
                    color: n(e['left']) <= 0.5
                        ? (receivable ? sc.income : sc.expense)
                        : '${e['date']}'.compareTo(today) < 0
                            ? sc.expense
                            : sc.textSecondary,
                    background: identical(e, next) ? sc.primarySoft : sc.panel),
                title:
                    '${tr('القسط', 'Installment')} ${n(e['i']).toInt() + 1}',
                onTap: n(e['left']) <= 0.5
                    ? null
                    : () => debtActions(d,
                        initialChoice: 'pay', payAmount: n(e['left'])),
                details: [
                  hint([
                    '${e['date']}',
                    if (n(e['left']) <= 0.5)
                      tr(receivable ? 'مُحصَّل' : 'مسدد', receivable ? 'Collected' : 'Paid')
                    else if (n(e['paid']) > 0)
                      '${tr('مدفوع', 'Paid')} ${fmt(n(e['paid']), cur)}'
                    else if ('${e['date']}'.compareTo(today) < 0)
                      tr('متأخر', 'Overdue')
                  ].join(' · '),
                      color: n(e['left']) > 0.5 &&
                              '${e['date']}'.compareTo(today) < 0
                          ? sc.expense
                          : null)
                ],
                trailing: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ReferenceMoneyText(fmt(n(e['amt']), cur),
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: n(e['left']) <= 0.5 ? sc.muted : sc.text)),
                      if (n(e['left']) > 0.5 && n(e['paid']) > 0)
                        ReferenceMoneyText(
                            '${tr('المتبقي', 'Left')} ${fmt(n(e['left']), cur)}',
                            style: TextStyle(fontSize: 11, color: sc.muted))
                    ]))
        ]);
  }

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
                  onTap: () => openAccount(a),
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
      if (records.isNotEmpty)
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
                  ]))
          ])
    ];
  }

  Future<void> toggleReferenceTask(Data task, bool done) async {
    await change(() {
      task['d'] = done ? 1 : 0;
      task['dts'] = done ? walletClock().millisecondsSinceEpoch : 0;
      w.upsert('tasks', task);
    });
  }

  Widget referenceTaskTile(Data task) => KeyedSubtree(
      key: ValueKey('row-task-${task['id']}'), child: _referenceTaskTile(task));
  Widget _referenceTaskTile(Data task) => GestureDetector(
      onLongPress: () async {
        if (await confirm(tr('حذف المهمة؟', 'Delete task?'), '${task['t']}'))
          await change(() => w.deleteRecord('tasks', task['id']));
      },
      child: ReferenceCard(
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        InkWell(
            onTap: () => toggleReferenceTask(task, n(task['d']) != 1),
            customBorder: const CircleBorder(),
            child: Padding(
              // A 44dp touch target around the 28dp circle.
              padding: const EdgeInsets.all(8),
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
                    ? Icon(Icons.check, size: 18, color: sc.onPrimary)
                    : null))),
        const SizedBox(width: 2),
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
      // The empty page has its own add button.
      if (tasks.isNotEmpty) ReferenceSection(children: [
        sb(tr('+ مهمة جديدة', '+ New task'), () => taskForm(), primary: true)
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
        empty('لا توجد مهام بعد', 'No tasks yet',
            action: '+ إضافة مهمة',
            actionEn: '+ Add task',
            onAction: () => taskForm())
    ];
  }

  List<Widget> referenceNotes() {
    final list = w.list('notes')
      ..sort((a, b) {
        final p = n(b['pin']).compareTo(n(a['pin']));
        return p != 0 ? p : n(b['upd']).compareTo(n(a['upd']));
      });
    return [
      if (list.isNotEmpty) ReferenceSection(children: [
        sb(tr('+ ملاحظة جديدة', '+ New note'), () => noteForm(), primary: true)
      ]),
      if (list.length > 3)
        Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: GestureDetector(
                onHorizontalDragUpdate: (_) {},
                child: TextFormField(
                    initialValue: noteSearch,
                    decoration: InputDecoration(
                        hintText: tr('بحث في الملاحظات', 'Search notes'),
                        prefixIcon: const Icon(Icons.search)),
                    onChanged: (v) =>
                        refreshView(() => noteSearch = v.toLowerCase())))),
      for (final note in list.where((nt) =>
          list.length <= 3 ||
          searchText('${nt['title']} ${nt['body']}')
              .contains(searchText(noteSearch))))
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
      if (list.isEmpty)
        empty('لا توجد ملاحظات بعد', 'No notes yet',
            action: '+ إضافة ملاحظة',
            actionEn: '+ Add note',
            onAction: () => noteForm())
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
                '☰ اسحب لإعادة ترتيب التصنيفات؛ عند إضافة حركة يظهر الأكثر استخدامًا أولًا ثم بهذا الترتيب.',
                '☰ Drag to reorder categories. A new transaction lists the most used first, then this order.')),
            const SizedBox(height: 8),
            ReorderableListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                itemCount: categories.length,
                onReorderItem: (oldIndex, newIndex) {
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
                          horizontal: 4, vertical: 4),
                      constraints: const BoxConstraints(minHeight: 60),
                      decoration: BoxDecoration(
                          color: sc.surface,
                          border: Border.all(color: sc.border),
                          borderRadius: BorderRadius.circular(14)),
                      child: Row(children: [
                        ReorderableDragStartListener(
                            index: i,
                            child: Padding(
                                padding: const EdgeInsets.all(10),
                                child: Icon(Icons.drag_handle,
                                    color: sc.muted))),
                        const SizedBox(width: 2),
                        Expanded(
                            child: InkWell(
                                onTap: () => categoryForm(c),
                                borderRadius: BorderRadius.circular(10),
                                child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 10),
                                    child: Row(children: [
                                      DisplayText('${c['i'] ?? '📦'}',
                                          style:
                                              const TextStyle(fontSize: 22)),
                                      const SizedBox(width: 10),
                                      Expanded(
                                          child: DisplayText(catName(c['n']),
                                              style: const TextStyle(
                                                  fontSize: 14,
                                                  fontWeight:
                                                      FontWeight.w600))),
                                    ])))),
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
          bool last = false,
          FontWeight valueWeight = FontWeight.w800}) =>
      Builder(builder: (c) {
        final hero = ReferenceHeroScope.contains(c),
            colors = ReferencePalette.of(c);
        return Container(
            constraints: BoxConstraints(minHeight: hero ? 30 : 48),
            padding:
                EdgeInsets.symmetric(vertical: hero ? 4 : 12, horizontal: 2),
            decoration: hero || last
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
