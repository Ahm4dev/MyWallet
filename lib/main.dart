import 'zero_display.dart';
import 'pin_screen.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:share_plus/share_plus.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:file_picker/file_picker.dart';
import 'package:local_auth/local_auth.dart';
import 'voice_engine.dart';
import 'voice_sheet.dart';
import 'transaction_editor.dart';
import 'engine.dart';
import 'integrity.dart';
import 'domain_updates.dart';
import 'note_editor.dart';
import 'gold_piece.dart';
import 'goal_templates.dart';
import 'alerts.dart';
import 'services.dart';
import 'original_metadata.dart';
import 'reference_ui.dart';
import 'reference_palette.dart';
import 'gold_screen.dart';
import 'setup_screen.dart';
import 'market_data.dart';
import 'spending_forecast.dart';
import 'secondary_ui.dart';
import 'account_appearance.dart';
import 'review_queries.dart';
import 'entry_rules.dart';
import 'entry_sheet.dart';
import 'source_panel.dart';
import 'hijri_date.dart';
import 'currency_display.dart';
import 'number_pad.dart';
import 'reference_forms.dart';
import 'reference_text_scale.dart';
import 'transaction_filters.dart';
import 'app_notice.dart';
import 'entry_scroll.dart';
import 'scrolling_page.dart';
import 'reconciliation_preview.dart';
import 'currency_picker.dart';
import 'auto_backup.dart';
import 'wallet_transition.dart';
import 'debt_plan.dart';
import 'zakat.dart';
import 'zakat_history.dart';
import 'backup_crypto.dart';
import 'backup_password_ui.dart';

part 'app_shell.dart';
part 'secondary_pages.dart';
part 'home_page.dart';
part 'transactions_page.dart';
part 'accounts_pages.dart';
part 'goals_gold_pages.dart';
part 'budget_report_pages.dart';
part 'flow_chart_block.dart';
part 'zakat_page.dart';

/// Light/dark mode and colour theme from the last run (kept by Android
/// outside the encrypted wallet), used until the wallet has been read.
Map<String, String>? walletBootTheme;

/// [args]: the saved mode and theme, handed over by MainActivity with the
/// start itself, so nothing is waited for (none on the first run).
void main(List<String> args) {
  WidgetsFlutterBinding.ensureInitialized();
  if (args.length >= 2) walletBootTheme = {'mode': args[0], 'pal': args[1]};
  runApp(const WalletApp());
}

class WalletHome extends StatefulWidget {
  final WalletAppState app;
  const WalletHome({super.key, required this.app});
  @override
  State<WalletHome> createState() => _HomeState();
}

final _moneyFormats = <String, NumberFormat>{};

class _HomeState extends State<WalletHome> {
  List<Widget> secondaryPage(String route) => switch (route) {
        'root' => referenceSettings(),
        'gen' => referenceAppearance(),
        'home' => referenceHomeSettings(),
        'cur' => referenceCurrencies(),
        'voice' => referenceVoice(),
        'sec' => referenceSecurity(),
        'data' => referenceBackups(),
        'cat' => referenceCategories(),
        'debt' => referenceDebts(),
        'pe' => referencePrepaid(),
        'rcn' => referenceReconciliations(),
        'rec' => referenceRecurring(),
        'notes' => notesHub(),
        'zakat' => zakatPage(),
        _ => referenceSettings()
      };
  Wallet get w => widget.app.wallet;
  bool get en => w.s['lang'] == 'en';
  String tr(String ar, String english) => en ? english : ar;
  int tab = 0, accTab = 0, reportTab = 0, notesTab = 0, sourceTab = 0;
  bool statementAll = false;
  String categoryType = 'out', noteSearch = '', taskFilter = 'open';
  String seenMonth = monthNow;
  String month = monthNow, filter = 'all', query = '', accFilter = '';
  bool busy = false, archived = false;

  /// Shows or hides the busy indicator (usable from the page extensions).
  void setBusy(bool value) {
    if (mounted) setState(() => busy = value);
  }
  bool flowCumulative = true;
  bool reportFiltersOpen = false, txFiltersOpen = false;
  // Reports: every smart insight shown, not only the most important ones.
  // The filter card opens in place under the header, pushing the page
  // down. The page itself does not move; only when it was scrolled down does
  // it glide back to the top so the header, the button and the card show.
  final filterAnchor = GlobalKey();
  void revealFilters() => WidgetsBinding.instance.addPostFrameCallback((_) {
        final c = filterAnchor.currentContext;
        final position = c != null && c.mounted
            ? Scrollable.maybeOf(c)?.position
            : null;
        if (position != null && position.pixels > 0)
          position.animateTo(0,
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutQuart);
      });

  /// Slot above the green card that expands into the filter card and
  /// collapses back, so the filters read as part of the page.
  Widget filterSlot(bool open, Widget Function() card) => KeyedSubtree(
      key: filterAnchor,
      child: AnimatedSwitcher(
          // Quick but soft: the card unfolds in 200ms with a decelerating
          // curve and fades in over the first part of it; closing is a bit
          // faster. RepaintBoundary keeps the many chips from repainting
          // every frame.
          duration: const Duration(milliseconds: 200),
          reverseDuration: const Duration(milliseconds: 160),
          switchInCurve: Curves.easeOutQuart,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) => SizeTransition(
              sizeFactor: animation,
              alignment: const AlignmentDirectional(-1, -1),
              child: FadeTransition(
                  opacity: CurvedAnimation(
                      parent: animation,
                      curve: const Interval(0, .7, curve: Curves.easeOut)),
                  child: RepaintBoundary(child: child))),
          child: open
              ? KeyedSubtree(key: const ValueKey('filters-open'), child: card())
              : const SizedBox(
                  key: ValueKey('filters-closed'), width: double.infinity)));
  // Bumped when filters change from outside the open filter card (pill
  // removal, reset, drill-down) so the card reloads its values.
  int txFilterRevision = 0;
  bool reportIncomeCategories = false;
  Data txOptions = {'period': 'm'};
  Data reportOptions = {
    'period': 'm',
    'archived': true,
    'accs': <String>[],
    'cats': <String>[],
    'curs': <String>[]
  };
  String? detail;
  Timer? marketTimer;
  DateTime? lastGoldTry, lastFxTry;
  bool marketRunning = false;

  /// True only for the very first picture after the app opens: it leaves out
  /// the expected spending and the alerts count, the two slow sums, which
  /// follow a moment after it is on the screen.
  bool opening = false;
  @override
  void initState() {
    super.initState();
    ScrollingPageScaffold.forgetScrollPositions();
    if (!widget.app.widget.testMode) {
      opening = true;
      WidgetsBinding.instance.waitUntilFirstFrameRasterized
          .then((_) => Future<void>.delayed(const Duration(milliseconds: 60)))
          .then((_) {
        if (mounted) refreshView(() => opening = false);
      });
      // The shortest configurable interval is 30 s, so a 15 s check suffices.
      marketTimer = Timer.periodic(const Duration(seconds: 15), (_) {
        final active = !widget.app.locked &&
            w.s['setup'] == 1 &&
            WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
        if (active && w.s['live'] != 0) refreshMarket(silent: true);
        if (active) maybeAutoBackup();
      });
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        // A due backup reads and encrypts the whole wallet: not while the
        // first screen is appearing.
        await Future<void>.delayed(const Duration(seconds: 3));
        if (!mounted || widget.app.locked) return;
        await maybeAutoBackup();
        if (mounted) remindBackup();
      });
    }
  }

  bool backingUp = false;
  DateTime? lastBackupAttempt;

  void remindBackup() {
    if (!backupOverdue(w, walletClock())) return;
    widget.app.notices.show(
        tr('مر أكثر من شهر دون نسخة احتياطية لبياناتك.',
            'No backup of your data in over a month.'),
        label: tr('النسخ الاحتياطي', 'Backups'),
        onAction: () => openDynamic(
            tr('النسخ الاحتياطي', 'Backups'), referenceBackups));
  }

  @override
  void dispose() {
    marketTimer?.cancel();
    super.dispose();
  }

  DateTime? exitArmedAt;
  void confirmExit() {
    final now = DateTime.now();
    if (exitArmedAt != null &&
        now.difference(exitArmedAt!) < const Duration(seconds: 2)) {
      exitArmedAt = null;
      unawaited(leaveApp());
      return;
    }
    exitArmedAt = now;
    message(tr('اضغط رجوع مرة أخرى للخروج', 'Press back again to exit'));
  }

  void message(String s, {bool error = false}) {
    s = cleanError(s, english: en);
    if (en) s = '${OriginalData.values['english'][s] ?? s}';
    if (mounted) {
      widget.app.notices.show(s, isError: error);
    }
  }

  /// Everything the phone's scheduled reminders are made from.
  String reminderSource() =>
      jsonEncode([w.s['debts'], w.s['tasks'], w.s['lang'], w.s['zakat']]);

  /// Schedules the reminders again when what they are made from is no longer
  /// [before]: after a change, and after undoing one.
  void syncReminders(String before) {
    if (widget.app.widget.testMode || reminderSource() == before) return;
    unawaited(Reminders.sync(w)
        .catchError((Object e) => logQuiet('reminders', e)));
  }

  Future<bool> change(void Function() fn,
      {bool undo = true,
      bool announce = true,
      bool reportErrors = true,
      bool haptic = true}) async {
    // Kept as text and only decoded if the change is undone.
    final before = jsonEncode(w.s);
    bool edited = false;
    try {
      final schedule = reminderSource();
      await widget.app.mutate(() {
        fn();
        edited = jsonEncode(w.s) != before;
      });
      syncReminders(schedule);
      if (edited) widget.app.pushAlerts();
      if (mounted) {
        setState(() {});
        if (announce && edited) {
          // A light tap confirms a saved entry.
          if (haptic) unawaited(HapticFeedback.lightImpact());
          widget.app.notices.show(tr('تم الحفظ', 'Saved'),
              label: undo ? tr('تراجع', 'Undo') : null,
              onAction: undo
                  ? () async {
                      try {
                        final undone = reminderSource();
                        await widget.app
                            .mutate(() => widget.app.wallet =
                                Wallet(jsonDecode(before) as Data));
                        syncReminders(undone);
                        if (mounted) setState(() {});
                      } catch (e) {
                        message('$e', error: true);
                      }
                    }
                  : null);
        }
      }
      return true;
    } catch (e) {
      if (reportErrors) message('$e', error: true);
      return false;
    }
  }

  String fmt(double v, [String? cur]) {
    final c = cur ?? w.base;
    if (w.s['hide'] == 1) return '••••••';
    if (moneyRound(v, c) == 0) return '-';
    final locale = en
        ? 'en_US'
        : w.s['nfmt'] == 'hindi'
            ? 'ar_EG'
            : 'en_US';
    final places = digits(c);
    // One formatter per locale and precision instead of a new one for every
    // amount (the counting balance formats each frame).
    final f = _moneyFormats['$locale|$places'] ??= NumberFormat.decimalPattern(locale)
      ..minimumFractionDigits = 0
      ..maximumFractionDigits = places;
    final s = f.format(v.abs() / 100);
    final amount = v < 0 ? '($s)' : s;
    return c == 'SAR'
        ? '\u2066⃁ $amount\u2069'
        : '\u2068$amount ${symbol(c)}\u2069';
  }

  /// dd/MM/yyyy, kept in one piece inside right-to-left text.
  String showDate(dynamic date) => isolateText(
      DateFormat('dd/MM/yyyy').format(DateTime.parse('$date')));

  /// Alert texts carry plain values ("-20339.00 SAR", "2026-12-28"); shown
  /// here like everywhere else in the app.
  String readableAlert(String text) => text
      // "(-20339.00 SAR)": the brackets already say it is negative.
      .replaceAllMapped(
          RegExp(r'\(-(\d+(?:\.\d+)?) ([A-Z]{3})\)'),
          (m) => currencies.contains(m[2])
              ? fmt(-double.parse(m[1]!) * 100, m[2])
                  .replaceAll(' ', '\u00a0')
              : m[0]!)
      .replaceAllMapped(
          RegExp(r'(-?)(\d+(?:\.\d+)?) ([A-Z]{3})\b'),
          (m) => currencies.contains(m[3])
              ? fmt(double.parse('${m[1]}${m[2]}') * 100, m[3])
                  .replaceAll(' ', '\u00a0')
              : m[0]!)
      .replaceAllMapped(RegExp(r'\b\d{4}-\d{2}-\d{2}\b'),
          (m) => validDate(m[0]) ? showDate(m[0]) : m[0]!);

  String safeMoney(double Function() fn, [String? c]) {
    try {
      return fmt(fn(), c);
    } catch (_) {
      return tr('سعر غير متاح', 'Missing price');
    }
  }

  String aName(dynamic id) => '${w.account(id)?['name'] ?? '—'}';
  String catName(String name) {
    if (!en) return name;
    for (final c in w.list('cat')) {
      if (c['n'] == name) {
        if (c['en'] != null) return '${c['en']}';
        final standard =
            rows(OriginalData.values['categories']).any((c) => c['n'] == name);
        if (standard) return '${OriginalData.values['english']?[name] ?? name}';
        return name;
      }
    }
    return name;
  }

  String typeName(String t) => tr(
      {
            'bank': 'حساب بنكي',
            'cash': 'نقدية',
            'gold': 'الذهب',
            'pre': 'مصروف مقدم',
            'acr': 'مصروف مستحق',
            'in': 'إيراد',
            'out': 'مصروف',
            'tr': 'تحويل'
          }[t] ??
          t,
      {
            'bank': 'Bank',
            'cash': 'Cash',
            'gold': 'Gold',
            'pre': 'Prepaid expense',
            'acr': 'Accrued expense',
            'in': 'Income',
            'out': 'Expense',
            'tr': 'Transfer'
          }[t] ??
          t);
  Color flowColor(Data t) => t['type'] == 'in'
      ? ReferencePalette.of(context).income
      : t['type'] == 'out'
          ? ReferencePalette.of(context).expense
          : ReferencePalette.of(context).info;
  Widget card(List<Widget> children, {Color? color}) => ReferenceCard(
      hero: color != null,
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch, children: children));
  Widget heading(String ar, String english, {VoidCallback? add}) =>
      Row(children: [
        Expanded(
            child: DisplayText(tr(ar, english),
                style: const TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w700))),
        if (add != null)
          IconButton(
              onPressed: add,
              icon: Icon(Icons.add_circle_outline,
                  color: ReferencePalette.of(context).primary))
      ]);
  Widget kv(String label, String value,
          {Color? color,
          Color? labelColor,
          double? labelSize,
          double? valueSize,
          bool valueOnLeft = false,
          FontWeight valueWeight = FontWeight.w700}) =>
      Builder(builder: (c) {
        final hero = ReferenceHeroScope.contains(c);
        return Padding(
            padding: EdgeInsets.symmetric(vertical: hero ? 5 : 6),
            child: Row(
                textDirection: valueOnLeft ? TextDirection.rtl : null,
                children: [
                  Expanded(
                      child: DisplayText(label,
                          style: TextStyle(
                              fontSize: labelSize ?? (hero ? 12 : 14),
                              color: hero
                                  ? Colors.white.withValues(alpha: .85)
                                  : labelColor))),
                  Flexible(
                      fit: FlexFit.tight,
                      child: ReferenceMoneyText(value,
                          textAlign:
                              valueOnLeft ? TextAlign.left : TextAlign.end,
                          style: TextStyle(
                              fontSize: valueSize ?? (hero ? 12.5 : 14),
                              fontWeight: valueWeight,
                              color: hero ? Colors.white : color)))
                ]));
      });

  /// Empty state; with [action] it also offers the button that adds the
  /// first item right there.
  Widget empty(String ar, String english,
          {String? action, String? actionEn, VoidCallback? onAction}) =>
      Padding(
          padding: const EdgeInsets.all(28),
          child: Column(children: [
            Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                    color: ReferencePalette.of(context).primarySoft,
                    shape: BoxShape.circle),
                child: Icon(Icons.inbox_outlined,
                    size: 34, color: ReferencePalette.of(context).primary)),
            const SizedBox(height: 12),
            DisplayText(tr(ar, english), textAlign: TextAlign.center),
            if (action != null && onAction != null) ...[
              const SizedBox(height: 14),
              ReferenceButton(
                  primary: true,
                  minHeight: 42,
                  onPressed: onAction,
                  child: DisplayText(tr(action, actionEn ?? action)))
            ]
          ]));
  Widget monthPicker() => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        ReferenceButton(
            minHeight: 44,
            padding: const EdgeInsets.symmetric(horizontal: 17),
            onPressed: () => refreshView(
                () => month = addMonths('$month-01', -1).substring(0, 7)),
            child: DisplayText(en ? '‹' : '›',
                style: const TextStyle(fontSize: 16))),
        Flexible(
            child: FittedBox(
                fit: BoxFit.scaleDown,
                child: DisplayText(monthLabel(month),
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700)))),
        ReferenceButton(
            minHeight: 44,
            padding: const EdgeInsets.symmetric(horizontal: 17),
            onPressed: () => refreshView(
                () => month = addMonths('$month-01', 1).substring(0, 7)),
            child: DisplayText(en ? '›' : '‹',
                style: const TextStyle(fontSize: 16)))
      ]));
  Widget segments(List<String> labels, int selected, ValueChanged<int> cb) =>
      SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
              children: List.generate(
                  labels.length,
                  (i) => Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: ChoiceChip(
                          label: DisplayText(labels[i]),
                          selected: selected == i,
                          onSelected: (_) => cb(i))))));
  Future<bool> confirm(String title, String body) async =>
      await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
                  title: DisplayText(title),
                  content: DisplayText(body),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(c, false),
                        child: DisplayText(tr('إلغاء', 'Cancel'))),
                    FilledButton(
                        onPressed: () => Navigator.pop(c, true),
                        child: DisplayText(tr('متابعة', 'Continue')))
                  ])) ??
      false;
  Future<bool> deleteEntry(
      String title, String description, void Function() action) async {
    if (!await confirm(title, description)) return false;
    final done = await change(action, haptic: false);
    if (done) unawaited(HapticFeedback.mediumImpact());
    return done;
  }

  Future<bool> deleteAccountEntry(Data account) async {
    final aid = account['id'];
    final used = w.transactions.any((t) => t['acc'] == aid || t['to'] == aid) ||
        w.list('rec').any((r) => r['acc'] == aid || r['to'] == aid);
    return deleteEntry(
        tr(used ? 'أرشفة الحساب؟' : 'حذف الحساب؟',
            used ? 'Archive account?' : 'Delete account?'),
        tr(
            used
                ? 'للحساب حركات مسجلة؛ ستُحفظ بياناته عند أرشفته.'
                : w.balance(account).round() != 0
                    ? 'سيُحذف الحساب نهائيًا ويُزال رصيده من المحفظة.'
                    : 'سيتم حذف هذا الحساب.',
            used
                ? 'The account has linked records. Archiving preserves its data.'
                : w.balance(account).round() != 0
                    ? 'The account and its balance will be removed from the wallet.'
                    : 'This account will be deleted.'), () {
      if (used) {
        w.putAccount({...account, 'arch': 1});
      } else {
        w.deleteRecord('accs', aid);
      }
    });
  }

  Future<Data?> form(String title, List<Data> spec,
      {Data? initial,
      List<Widget> actions = const [],
      String? initialFocus,
      Widget Function(Data)? summary,
      String? retainedCategory,
      bool saveAndAdd = false,
      Future<bool> Function()? onDelete}) async {
    if (spec.any((f) => f['k'] == 'type') &&
        spec.any((f) => f['k'] == 'amt2') &&
        spec.any((f) => f['k'] == 'incomeMonthOffset')) {
      return showModalBottomSheet<Data>(
          context: context,
          isScrollControlled: true,
          enableDrag: false,
          backgroundColor: Colors.transparent,
          useSafeArea: true,
          showDragHandle: false,
          constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * .96),
          builder: (ctx) => TransactionEditor(
              wallet: w,
              fields: spec,
              title: title,
              categoryName: catName,
              retainedCategory: retainedCategory,
              onCreateCategory: (type) => categoryForm(null, type),
              onDelete: onDelete));
    }
    final accountEditor =
        spec.any((f) => f['k'] == 'open') && spec.any((f) => f['k'] == 'ic');
    if (accountEditor) {
      const order = ['type', 'name', 'cur', 'open', 'ic', 'icc', 'pcat'];
      spec = [
        ...spec
      ]..sort((a, b) => order.indexOf(a['k']).compareTo(order.indexOf(b['k'])));
    }
    final filtering = spec.any((f) => f['k'] == 'query') &&
        spec.any((f) => f['k'] == 'period');
    if (filtering) {
      return showModalBottomSheet<Data>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          showDragHandle: false,
          builder: (ctx) => TransactionFilters(
              wallet: w,
              initial: {
                ...?initial,
                for (final f in spec) f['k']: f['value'] ?? ''
              },
              english: en,
              type: filter,
              baseSymbol: symbol(w.base),
              categoryName: catName,
              calculator: (value) => showModalBottomSheet<String>(
                  context: ctx,
                  isScrollControlled: true,
                  showDragHandle: false,
                  builder: (_) => CalculatorSheet(initial: value, en: en))));
    }
    if (spec.any((f) => f['k'] == 'who') && spec.any((f) => f['k'] == 'dir')) {
      const order = [
        'dir',
        'who',
        'amt',
        'cur',
        'acc',
        'due',
        'note',
        'date',
        'inst',
        'count',
        'every',
        'first'
      ];
      spec = [
        ...spec
      ]..sort((a, b) => order.indexOf(a['k']).compareTo(order.indexOf(b['k'])));
    }
    if (spec.any((f) => f['k'] == 'n') && spec.any((f) => f['k'] == 'i')) {
      const order = ['t', 'n', 'en', 'i'];
      spec = [
        ...spec
      ]..sort((a, b) => order.indexOf(a['k']).compareTo(order.indexOf(b['k'])));
    }
    final values = <String, dynamic>{...?initial};
    String? formError, activeFormNumber, lastNumberReveal;
    final inputAnchors = <String, GlobalKey>{};
    bool replaceFormNumber = true;
    final controllers = <String, TextEditingController>{};
    for (final f in spec) {
      final k = f['k'] as String;
      values[k] = values[k] ?? f['value'] ?? '';
      // Defaults must exist even for fields below the lazy viewport.
      if (f['options'] is Map) {
        final options = Map<String, String>.from(f['options']);
        if (f['sameCurrencyAs'] != null) {
          options.removeWhere(
              (id, _) => w.account(id)?['cur'] != values[f['sameCurrencyAs']]);
        }
        final storedCurrency =
            (k == 'cur' || k == 'c' || k == 'icc') && '${values[k]}'.isNotEmpty;
        if (!storedCurrency && !options.containsKey('${values[k]}')) {
          values[k] = options.isEmpty ? '' : options.keys.first;
        }
      }
      final numericEmpty = f['number'] == true &&
          f['secret'] != true &&
          f['options'] is! Map &&
          double.tryParse('${values[k]}') == 0;
      controllers[k] = TextEditingController(
          text: numericEmpty
              ? ''
              : f['number'] == true &&
                      f['secret'] != true &&
                      double.tryParse('${values[k]}') != null
                  ? formatEntryValue(values[k])
                  : '${values[k]}');
    }
    final firstInput = initialFocus ??
        spec
            .where((f) =>
                f['options'] is! Map &&
                f['type'] != 'date' &&
                f['readonly'] != true &&
                !['ic', 'icc', 'pcat'].contains(f['k']))
            .firstOrNull?['k'];
    if (firstInput != null &&
        spec.any((f) =>
            f['k'] == firstInput && f['number'] == true && f['secret'] != true))
      activeFormNumber = '$firstInput';
    final result = await showModalBottomSheet<Data>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: false,
        enableDrag: false,
        backgroundColor: Colors.transparent,
        builder: (ctx) => EntrySheetDrag(
            child: ControllerScope(
                controllers: controllers.values.toList(),
                child: StatefulBuilder(builder: (ctx, update) {
                  final reveal = activeFormNumber == null
                      ? null
                      : '$activeFormNumber/${MediaQuery.viewInsetsOf(ctx).bottom}';
                  if (reveal != lastNumberReveal) {
                    lastNumberReveal = reveal;
                    if (reveal != null)
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        final target =
                            inputAnchors[activeFormNumber]?.currentContext;
                        if (target != null && target.mounted)
                          Scrollable.ensureVisible(target, alignment: 1);
                      });
                  }
                  void choose(String key, dynamic value) => update(() {
                        values[key] = value;
                        if (spec.any((f) => f['k'] == 'next') &&
                            values['type'] == 'tr' &&
                            (values['to'] == values['acc'] ||
                                '${values['to'] ?? ''}'.isEmpty)) {
                          values['to'] = w.accounts
                                  .where((a) =>
                                      w.liquid(a) &&
                                      a['arch'] != 1 &&
                                      a['id'] != values['acc'])
                                  .firstOrNull?['id'] ??
                              '';
                        }
                      });
                  void saveDraft() {
                    for (final f in spec.where(
                        (f) => f['number'] == true && f['secret'] != true)) {
                      final c = controllers[f['k']];
                      if (c != null && c.text.trim().isNotEmpty) {
                        try {
                          c.text = evaluateEntryNumber(c.text);
                        } catch (_) {
                          update(() => formError = tr(
                              'راجع العملية الحسابية', 'Check the expression'));
                          return;
                        }
                      }
                    }
                    for (final f in spec) {
                      final k = f['k'] as String;
                      if (f['options'] is! Map) {
                        values[k] = controllers[k]!.text.trim();
                      }
                      if (f['required'] == true && '${values[k]}'.isEmpty)
                        return;
                    }
                    if (filtering) {
                      final issue = transactionFilterIssue(values);
                      if (issue != null) {
                        update(() => formError = issue == 'amount'
                            ? tr('أدخل حدود مبالغ صحيحة لا تقل عن صفر',
                                'Enter valid amount limits of zero or more')
                            : issue == 'limits'
                                ? tr('الحد الأدنى للمبلغ أكبر من الحد الأقصى',
                                    'Minimum amount exceeds maximum')
                                : tr('تحقق من ترتيب تاريخي البداية والنهاية',
                                    'Check the start and end date order'));
                        return;
                      }
                      if (values['period'] == 'c' &&
                          '${values['from']}'.isEmpty &&
                          '${values['to']}'.isEmpty) values['period'] = 'all';
                    }
                    Navigator.pop(ctx, values);
                  }

                  return Padding(
                      padding: EdgeInsets.fromLTRB(0, EntryMetrics(ctx).top, 0,
                          MediaQuery.viewInsetsOf(ctx).bottom + 6),
                      child: ConstrainedBox(
                          constraints: BoxConstraints(
                              maxHeight: (MediaQuery.sizeOf(ctx).height -
                                      MediaQuery.viewInsetsOf(ctx).bottom -
                                      MediaQuery.paddingOf(ctx).top -
                                      8)
                                  .clamp(180.0,
                                      MediaQuery.sizeOf(ctx).height * .99)),
                          child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: insetEntryChildren([
                                DisplayText(title,
                                    style: const TextStyle(
                                        fontSize: 16,
                                        height: 1.45,
                                        fontWeight: FontWeight.w800)),
                                SizedBox(height: EntryMetrics(ctx).gap),
                                if (summary != null)
                                  summary({
                                    ...values,
                                    for (final e in controllers.entries)
                                      if (spec.any((f) =>
                                          f['k'] == e.key &&
                                          f['options'] is! Map))
                                        e.key: e.value.text
                                  }),
                                Flexible(
                                    child: EntryScrollView(
                                        child: Column(
                                            children: pairEntryFields(
                                                spec,
                                                spec.map((f) {
                                                  final k = f['k'] as String,
                                                      label =
                                                          f['label'] as String;
                                                  if (filtering &&
                                                      ['from', 'to']
                                                          .contains(k) &&
                                                      values['period'] != 'c')
                                                    return const SizedBox
                                                        .shrink();
                                                  if (accountEditor &&
                                                      k == 'pcat' &&
                                                      !['pre', 'acr'].contains(
                                                          values['type']))
                                                    return const SizedBox
                                                        .shrink();
                                                  if (k == 'amt' &&
                                                      values['savingsMode'] ==
                                                          'full')
                                                    return const SizedBox
                                                        .shrink();
                                                  if (accountEditor &&
                                                      k == 'icc')
                                                    return const SizedBox
                                                        .shrink();
                                                  if (values.containsKey(
                                                          'type') &&
                                                      ((k == 'cat' &&
                                                              values['type'] ==
                                                                  'tr') ||
                                                          (k == 'to' &&
                                                              values['type'] !=
                                                                  'tr') ||
                                                          (k == 'incomeMonthOffset' &&
                                                              values['type'] !=
                                                                  'in')))
                                                    return const SizedBox
                                                        .shrink();
                                                  if (values.containsKey(
                                                          'plan') &&
                                                      ['months', 'start']
                                                          .contains(k) &&
                                                      values['plan'] != '1')
                                                    return const SizedBox
                                                        .shrink();
                                                  // Receivables/payables: the due
                                                  // date for one payment, count and
                                                  // frequency for installments.
                                                  if (values.containsKey('inst') &&
                                                      ((['count', 'every', 'first']
                                                                  .contains(k) &&
                                                              values['inst'] !=
                                                                  '1') ||
                                                          (k == 'due' &&
                                                              values['inst'] ==
                                                                  '1')))
                                                    return const SizedBox
                                                        .shrink();
                                                  Widget field;
                                                  if (accountEditor &&
                                                      k == 'ic') {
                                                    field = ListTile(
                                                        contentPadding:
                                                            EdgeInsets.zero,
                                                        title: DisplayText(tr(
                                                            'رمز الحساب ولونه',
                                                            'Account symbol and color')),
                                                        trailing:
                                                            ReferenceAccountIcon({
                                                          'ic': controllers[k]!
                                                              .text,
                                                          'icc': values['icc'],
                                                          'type':
                                                              values['type'],
                                                          'name': controllers[
                                                                  'name']!
                                                              .text,
                                                          'cur': values['cur']
                                                        }),
                                                        onTap: () async {
                                                          final result = await showModalBottomSheet<
                                                                  Data>(
                                                              context: ctx,
                                                              isScrollControlled:
                                                                  true,
                                                              useSafeArea: true,
                                                              showDragHandle:
                                                                  false,
                                                              builder: (c) =>
                                                                  AccountAppearanceEditor(
                                                                      account: {
                                                                        'ic': controllers[k]!
                                                                            .text,
                                                                        'icc': values[
                                                                            'icc'],
                                                                        'type':
                                                                            values['type'],
                                                                        'name':
                                                                            controllers['name']!.text,
                                                                        'cur': values[
                                                                            'cur']
                                                                      },
                                                                      recentColors: List<
                                                                          String>.from(w.s[
                                                                              'accCols'] ??
                                                                          []),
                                                                      english:
                                                                          en));
                                                          if (result != null)
                                                            update(() {
                                                              controllers[k]!
                                                                      .text =
                                                                  result['ic'];
                                                              values['icc'] =
                                                                  result['icc'];
                                                              controllers['icc']!
                                                                      .text =
                                                                  result['icc'];
                                                            });
                                                        });
                                                  } else if (f['options']
                                                      is Map) {
                                                    final opts = Map<String,
                                                            String>.from(
                                                        f['options']);
                                                    if (k == 'cat' &&
                                                        values.containsKey(
                                                            'type') &&
                                                        values['type'] !=
                                                            'tr') {
                                                      opts.clear();
                                                      opts.addAll({
                                                        for (final category in w
                                                            .list('cat')
                                                            .where((c) =>
                                                                c['t'] ==
                                                                values['type']))
                                                          '${category['n']}':
                                                              catName(
                                                                  category['n'])
                                                      });
                                                    }
                                                    if ((k == 'cur' ||
                                                            k == 'c') &&
                                                        '${values[k]}'
                                                            .isNotEmpty)
                                                      opts.putIfAbsent(
                                                          '${values[k]}',
                                                          () => '${values[k]}');
                                                    if (f['sameCurrencyAs'] !=
                                                        null)
                                                      opts.removeWhere((id,
                                                              _) =>
                                                          w.account(
                                                              id)?['cur'] !=
                                                          values[f[
                                                              'sameCurrencyAs']]);
                                                    if (opts.isEmpty) {
                                                      opts[''] =
                                                          tr('لا يوجد', 'None');
                                                    }
                                                    if (!opts.containsKey(
                                                        '${values[k]}')) {
                                                      values[k] =
                                                          opts.keys.first;
                                                    }
                                                    final categoryField =
                                                        k == 'cat' ||
                                                            k == 'pcat';
                                                    final currencyField =
                                                        k == 'cur' || k == 'c';
                                                    final buttons = <Widget>[
                                                      for (final e
                                                          in opts.entries)
                                                        EntryChoice(
                                                            key: ValueKey(
                                                                'choice-$k-${e.key}'),
                                                            selected:
                                                                '${values[k]}' ==
                                                                    e.key,
                                                            onTap: () => choose(
                                                                k, e.key),
                                                            account: w.account(e.key) !=
                                                                    null ||
                                                                [
                                                                  'acc',
                                                                  'source',
                                                                  'to'
                                                                ].contains(k),
                                                            currency:
                                                                currencyField,
                                                            leading: w.account(e.key) !=
                                                                    null
                                                                ? EntryGlyph(
                                                                    w.account(
                                                                        e.key)!)
                                                                : categoryField
                                                                    ? Text(
                                                                        walletIconText('${w.list('cat').where((x) => x['n'] == e.key).firstOrNull?['i'] ?? '📦'}'),
                                                                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w400))
                                                                    : accountEditor && k == 'type'
                                                                        ? DisplayText(e.key == 'bank' ? '🏦' : '💵', style: const TextStyle(fontSize: 13))
                                                                        : null,
                                                            subtitle: w.account(e.key) != null
                                                                ? DisplayText(spec.any((f) => f['k'] == 'next') ? symbol('${w.account(e.key)!['cur']}') : fmt(w.balance(w.account(e.key)!), '${w.account(e.key)!['cur']}'))
                                                                : ['acc', 'source'].contains(k) && e.key.isEmpty
                                                                    ? DisplayText(tr('لا تؤثر على الأرصدة', 'No balance effect'))
                                                                    : null,
                                                            label: currencyField ? currencySymbol(e.key, english: en) : e.value)
                                                    ];
                                                    if ([
                                                          'dir',
                                                          'per',
                                                          'type',
                                                          't'
                                                        ].contains(k) &&
                                                        !(accountEditor &&
                                                            k == 'type')) {
                                                      field = EntrySegments(
                                                          leading: k == 'dir'
                                                              ? [
                                                                  const Icon(
                                                                      Icons.south_west,
                                                                      key: Key(
                                                                          'debt-lent-icon'),
                                                                      size: 16),
                                                                  const Icon(
                                                                      Icons.north_east,
                                                                      key: Key(
                                                                          'debt-borrowed-icon'),
                                                                      size: 16)
                                                                ]
                                                              : null,
                                                          colors: k == 'dir'
                                                              ? [
                                                                  sc.income,
                                                                  sc.expense
                                                                ]
                                                              : null,
                                                          fills: k == 'dir'
                                                              ? [
                                                                  sc.incomeSoft,
                                                                  sc.expenseSoft
                                                                ]
                                                              : null,
                                                          labels: opts.values
                                                              .toList(),
                                                          selected: opts.keys
                                                              .toList()
                                                              .indexOf(
                                                                  '${values[k]}'),
                                                          onChanged: (i) =>
                                                              choose(
                                                                  k,
                                                                  opts.keys
                                                                      .elementAt(
                                                                          i)));
                                                    } else if (k == 'plan') {
                                                      field = CheckboxListTile(
                                                          dense: true,
                                                          contentPadding:
                                                              EdgeInsets.zero,
                                                          controlAffinity:
                                                              ListTileControlAffinity
                                                                  .leading,
                                                          title: DisplayText(
                                                              label,
                                                              style: TextStyle(
                                                                  fontSize: EntryMetrics(
                                                                          ctx)
                                                                      .label)),
                                                          value:
                                                              values[k] == '1',
                                                          onChanged: (v) =>
                                                              update(() =>
                                                                  values[k] =
                                                                      v == true
                                                                          ? '1'
                                                                          : '0'));
                                                    } else {
                                                      field =
                                                          entryStrip(buttons);
                                                    }
                                                    if (k == 'cat' ||
                                                        k == 'pcat')
                                                      field = entryStrip([
                                                        ...buttons,
                                                        ReferenceButton(
                                                            minHeight: 36,
                                                            onPressed:
                                                                () async {
                                                              final created =
                                                                  await categoryForm(
                                                                      null,
                                                                      values['type'] ==
                                                                              'in'
                                                                          ? 'in'
                                                                          : 'out');
                                                              if (created !=
                                                                      null &&
                                                                  ctx.mounted)
                                                                update(() {
                                                                  f['options'] =
                                                                      {
                                                                    ...Map<String,
                                                                            String>.from(
                                                                        f['options']),
                                                                    created:
                                                                        catName(
                                                                            created)
                                                                  };
                                                                  values[k] =
                                                                      created;
                                                                });
                                                            },
                                                            child: DisplayText(
                                                                tr('+ تصنيف',
                                                                    '+ Category'),
                                                                style:
                                                                    const TextStyle(
                                                                        fontSize:
                                                                            12)))
                                                      ]);
                                                  } else if (k == 'ic' ||
                                                      k == 'i') {
                                                    field = ListTile(
                                                        contentPadding:
                                                            EdgeInsets.zero,
                                                        title:
                                                            DisplayText(label),
                                                        trailing: k == 'ic'
                                                            ? ReferenceAccountIcon({
                                                                'ic':
                                                                    controllers[
                                                                            k]!
                                                                        .text,
                                                                'type': values[
                                                                    'type']
                                                              })
                                                            : DisplayText(
                                                                controllers[k]!
                                                                    .text,
                                                                style:
                                                                    const TextStyle(
                                                                        fontSize:
                                                                            28)),
                                                        onTap: () async {
                                                          final icon = await showModalBottomSheet<
                                                                  String>(
                                                              context: ctx,
                                                              isScrollControlled:
                                                                  true,
                                                              showDragHandle:
                                                                  false,
                                                              builder: (c) =>
                                                                  SizedBox(
                                                                      height:
                                                                          MediaQuery.sizeOf(c).height *
                                                                              .65,
                                                                      child: ListView(
                                                                          children: [
                                                                            GridView.count(
                                                                                shrinkWrap: true,
                                                                                physics: const NeverScrollableScrollPhysics(),
                                                                                crossAxisCount: 7,
                                                                                padding: const EdgeInsets.all(12),
                                                                                children: [
                                                                                  for (final e in List<String>.from(OriginalData.values['emoji'])) InkWell(onTap: () => Navigator.pop(c, e), child: Center(child: DisplayText(e, style: const TextStyle(fontSize: 27))))
                                                                                ]),
                                                                            if (k ==
                                                                                'ic')
                                                                              for (final b in rows(OriginalData.values['banks']))
                                                                                ListTile(
                                                                                    leading: ReferenceAccountIcon({
                                                                                      'ic': 'bank:${b['k']}',
                                                                                      'type': 'bank'
                                                                                    }),
                                                                                    title: DisplayText('${b[en ? 'en' : 'ar']}'),
                                                                                    onTap: () => Navigator.pop(c, 'bank:${b['k']}'))
                                                                          ])));
                                                          if (icon != null) {
                                                            update(() =>
                                                                controllers[k]!
                                                                        .text =
                                                                    icon);
                                                          }
                                                        });
                                                  } else if (f['type'] ==
                                                      'time') {
                                                    field = TextField(
                                                        key:
                                                            ValueKey('form-$k'),
                                                        textAlignVertical:
                                                            TextAlignVertical
                                                                .center,
                                                        controller:
                                                            controllers[k],
                                                        readOnly: true,
                                                        style: const TextStyle(
                                                            fontSize: 14,
                                                            height: 1.4),
                                                        decoration: entryDecoration(
                                                            ctx,
                                                            suffix: const Icon(
                                                                Icons.schedule,
                                                                size: 18)),
                                                        onTap: () async {
                                                          update(() =>
                                                              activeFormNumber =
                                                                  null);
                                                          final parts =
                                                              controllers[k]!
                                                                  .text
                                                                  .split(':');
                                                          final chosen = await showTimePicker(
                                                              context: ctx,
                                                              initialTime: TimeOfDay(
                                                                  hour: int.tryParse(
                                                                          parts
                                                                              .first) ??
                                                                      9,
                                                                  minute: parts
                                                                              .length >
                                                                          1
                                                                      ? (int.tryParse(
                                                                              parts[1]) ??
                                                                          0)
                                                                      : 0));
                                                          if (chosen != null &&
                                                              ctx.mounted)
                                                            update(() =>
                                                                controllers[k]!
                                                                        .text =
                                                                    '${chosen.hour.toString().padLeft(2, '0')}:${chosen.minute.toString().padLeft(2, '0')}');
                                                        });
                                                  } else if (f['type'] ==
                                                      'date') {
                                                    field = TextField(
                                                        key:
                                                            ValueKey('form-$k'),
                                                        textAlignVertical:
                                                            TextAlignVertical
                                                                .center,
                                                        controller:
                                                            controllers[k],
                                                        readOnly: true,
                                                        style: const TextStyle(
                                                            fontSize: 14,
                                                            height: 1.4),
                                                        decoration: entryDecoration(
                                                            ctx,
                                                            suffix: [
                                                                      'due',
                                                                      'end'
                                                                    ].contains(
                                                                        k) &&
                                                                    controllers[k]!
                                                                        .text
                                                                        .isNotEmpty
                                                                ? IconButton(
                                                                    icon: const Icon(Icons.clear,
                                                                        size:
                                                                            18),
                                                                    onPressed: () =>
                                                                        update(() => controllers[k]!.clear()))
                                                                : const Icon(Icons.calendar_today_outlined, size: 18)),
                                                        onTap: () async {
                                                          FocusScope.of(ctx)
                                                              .unfocus();
                                                          update(() =>
                                                              activeFormNumber =
                                                                  null);
                                                          final d = await showDatePicker(
                                                              context: ctx,
                                                              initialDate: DateTime.tryParse(
                                                                      controllers[
                                                                              k]!
                                                                          .text) ??
                                                                  DateTime
                                                                      .now(),
                                                              firstDate:
                                                                  DateTime(
                                                                      1900),
                                                              lastDate:
                                                                  DateTime(
                                                                      2150));
                                                          if (d != null) {
                                                            update(() =>
                                                                controllers[k]!
                                                                        .text =
                                                                    dateKey(d));
                                                          }
                                                        });
                                                  } else {
                                                    field = TextField(
                                                        key:
                                                            ValueKey('form-$k'),
                                                        textAlignVertical:
                                                            f['multiline'] == true
                                                                ? TextAlignVertical
                                                                    .top
                                                                : TextAlignVertical
                                                                    .center,
                                                        autofocus: k == firstInput &&
                                                            activeFormNumber ==
                                                                null,
                                                        onChanged: (_) =>
                                                            update(() {}),
                                                        controller:
                                                            controllers[k],
                                                        readOnly: f['readonly'] == true ||
                                                            f['number'] == true &&
                                                                f['secret'] !=
                                                                    true,
                                                        onTap: f['number'] == true &&
                                                                f['readonly'] !=
                                                                    true &&
                                                                f['secret'] !=
                                                                    true
                                                            ? () {
                                                                FocusScope.of(
                                                                        ctx)
                                                                    .unfocus();
                                                                update(() {
                                                                  activeFormNumber =
                                                                      k;
                                                                  replaceFormNumber =
                                                                      true;
                                                                });
                                                              }
                                                            : () => update(() =>
                                                                activeFormNumber =
                                                                    null),
                                                        maxLines: f['multiline'] == true
                                                            ? 4
                                                            : 1,
                                                        obscureText:
                                                            f['secret'] == true,
                                                        maxLength: f['max'],
                                                        keyboardType: f['number'] == true ? const TextInputType.numberWithOptions(decimal: true, signed: true) : TextInputType.text,
                                                        style: TextStyle(fontSize: entryIsAmount(k) && f['secret'] != true ? 26 : 14, height: 1.4, fontWeight: entryIsAmount(k) && f['secret'] != true ? FontWeight.w800 : FontWeight.w400),
                                                        textAlign: f['number'] == true ? TextAlign.center : TextAlign.start,
                                                        textDirection: f['number'] == true ? TextDirection.ltr : null,
                                                        decoration: entryIsAmount(k) && f['secret'] != true ? InputDecoration(isDense: true, isCollapsed: true, hintText: '-', hintStyle: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: sc.muted.withValues(alpha: .45)), border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false, contentPadding: EdgeInsets.zero, constraints: BoxConstraints(minHeight: EntryMetrics(ctx).field)) : entryDecoration(ctx));
                                                  }
                                                  if (field is TextField &&
                                                      f['multiline'] != true)
                                                    field = SizedBox(
                                                        height: entryIsAmount(k)
                                                            ? EntryMetrics(ctx)
                                                                .amountField
                                                            : EntryMetrics(ctx)
                                                                .field,
                                                        child: field);
                                                  if (k == 'n' &&
                                                      spec.any(
                                                          (f) => f['k'] == 'i'))
                                                    field = Row(children: [
                                                      Expanded(child: field),
                                                      const SizedBox(width: 8),
                                                      Container(
                                                          width: 48,
                                                          height: 48,
                                                          alignment:
                                                              Alignment.center,
                                                          decoration: BoxDecoration(
                                                              color: sc.panel,
                                                              borderRadius:
                                                                  BorderRadius
                                                                      .circular(
                                                                          10),
                                                              border: Border.all(
                                                                  color: sc
                                                                      .border)),
                                                          child: DisplayText(
                                                              walletIconText(
                                                                  controllers['i']!
                                                                      .text),
                                                              style: const TextStyle(
                                                                  fontSize: 28,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w400)))
                                                    ]);
                                                  if (k == 'i' &&
                                                      spec.any(
                                                          (f) => f['k'] == 'n'))
                                                    return SizedBox(
                                                        height: 220,
                                                        child: GridView.extent(
                                                            maxCrossAxisExtent:
                                                                48,
                                                            mainAxisSpacing: 4,
                                                            crossAxisSpacing: 4,
                                                            childAspectRatio: 1,
                                                            children: [
                                                              for (final icon
                                                                  in List<String>.from(OriginalData.values['emoji'])
                                                                      .where((s) =>
                                                                          cleanAccountSymbol(s)
                                                                              .isNotEmpty))
                                                                InkWell(
                                                                    onTap: () =>
                                                                        update(() =>
                                                                            controllers[k]!.text =
                                                                                icon),
                                                                    child: Center(
                                                                        child: DisplayText(
                                                                            walletIconText(icon),
                                                                            style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w400))))
                                                            ]));
                                                  if (k == 'due' &&
                                                      spec.any((f) =>
                                                          f['k'] == 'tm'))
                                                    field = Column(
                                                        crossAxisAlignment:
                                                            CrossAxisAlignment
                                                                .stretch,
                                                        children: [
                                                          entryStrip([
                                                            for (final day in [
                                                              -1,
                                                              0,
                                                              1,
                                                              7
                                                            ])
                                                              EntryChoice(
                                                                  label: day ==
                                                                          -1
                                                                      ? tr(
                                                                          'بدون تاريخ',
                                                                          'No date')
                                                                      : day == 0
                                                                          ? tr(
                                                                              'اليوم', 'Today')
                                                                          : day ==
                                                                                  1
                                                                              ? tr(
                                                                                  'غدًا', 'Tomorrow')
                                                                              : tr(
                                                                                  'بعد أسبوع', 'In a week'),
                                                                  onTap: () => update(() => controllers[k]!
                                                                      .text = day ==
                                                                          -1
                                                                      ? ''
                                                                      : shiftDate(today, day)),
                                                                  selected: controllers[k]!.text == (day == -1 ? '' : shiftDate(today, day)))
                                                          ]),
                                                          const SizedBox(
                                                              height: 4),
                                                          field
                                                        ]);
                                                  field = KeyedSubtree(
                                                      key: inputAnchors
                                                          .putIfAbsent(
                                                              k,
                                                              () =>
                                                                  GlobalKey()),
                                                      child: field);
                                                  if (accountEditor &&
                                                      k == 'ic')
                                                    return Container(
                                                        margin: EdgeInsets.symmetric(
                                                            vertical:
                                                                EntryMetrics(ctx)
                                                                    .gap),
                                                        decoration: BoxDecoration(
                                                            border: Border.all(
                                                                color:
                                                                    sc.border),
                                                            borderRadius:
                                                                BorderRadius.circular(
                                                                    12)),
                                                        child: ExpansionTile(
                                                            tilePadding: const EdgeInsets.symmetric(
                                                                horizontal: 10),
                                                            shape:
                                                                const Border(),
                                                            collapsedShape:
                                                                const Border(),
                                                            leading: ReferenceAccountIcon({
                                                              'ic': controllers[
                                                                      'ic']!
                                                                  .text,
                                                              'icc':
                                                                  values['icc'],
                                                              'type': values[
                                                                  'type'],
                                                              'name': controllers[
                                                                      'name']!
                                                                  .text
                                                            },
                                                                size: 32),
                                                            title: DisplayText(tr('أيقونة الحساب ولونها', 'Account icon and color'),
                                                                style: const TextStyle(
                                                                    fontSize: 13,
                                                                    fontWeight: FontWeight.w600)),
                                                            children: [
                                                              Padding(
                                                                  padding: const EdgeInsets
                                                                      .symmetric(
                                                                      horizontal:
                                                                          10),
                                                                  child:
                                                                      InlineAccountAppearance(
                                                                          account: {
                                                                        'ic': controllers['ic']!
                                                                            .text,
                                                                        'icc': values[
                                                                            'icc'],
                                                                        'type':
                                                                            values['type']
                                                                      },
                                                                          english:
                                                                              en,
                                                                          onChange: (value) =>
                                                                              update(() {
                                                                                controllers['ic']!.text = '${value['ic']}';
                                                                                values['icc'] = value['icc'];
                                                                              })))
                                                            ]));
                                                  if (filtering && k == 'cat')
                                                    field = ConstrainedBox(
                                                        constraints:
                                                            const BoxConstraints(
                                                                maxHeight: 140),
                                                        child:
                                                            SingleChildScrollView(
                                                                child: field));
                                                  if (entryIsAmount(k) &&
                                                      f['secret'] != true) {
                                                    field = EntryAmountBox(
                                                        currency:
                                                            '${values['cur'] ?? values['c'] ?? w.account(values['acc'] ?? values['source'])?['cur'] ?? w.base}',
                                                        english: en,
                                                        child: Theme(
                                                            data: Theme.of(ctx).copyWith(
                                                                inputDecorationTheme: const InputDecorationTheme(
                                                                    border: InputBorder
                                                                        .none,
                                                                    enabledBorder:
                                                                        InputBorder
                                                                            .none,
                                                                    focusedBorder:
                                                                        InputBorder
                                                                            .none,
                                                                    filled:
                                                                        false)),
                                                            child: DefaultTextStyle.merge(
                                                                style: const TextStyle(
                                                                    fontSize:
                                                                        26,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w800),
                                                                child: field)));
                                                  }
                                                  if (k == 'plan' ||
                                                      ([
                                                            'dir',
                                                            'per',
                                                            'type',
                                                            't'
                                                          ].contains(k) &&
                                                          !(accountEditor &&
                                                              k == 'type')))
                                                    return Padding(
                                                        padding: EdgeInsets
                                                            .symmetric(
                                                                vertical:
                                                                    EntryMetrics(
                                                                            ctx)
                                                                        .gap),
                                                        child: field);
                                                  final inline =
                                                      accountEditor &&
                                                              [
                                                                'name',
                                                                'cur',
                                                                'open',
                                                                'type'
                                                              ].contains(k) ||
                                                          f['options'] is Map ||
                                                          f['number'] == true &&
                                                              !entryIsAmount(k);
                                                  final rendered = Padding(
                                                      padding: EdgeInsets.only(
                                                          bottom:
                                                              EntryMetrics(ctx)
                                                                  .gap),
                                                      child: inline &&
                                                              !(entryIsAmount(k) &&
                                                                  f['secret'] !=
                                                                      true)
                                                          ? entryRow(
                                                              ctx, label, field,
                                                              bold:
                                                                  !accountEditor)
                                                          : Column(
                                                              crossAxisAlignment:
                                                                  CrossAxisAlignment.stretch,
                                                              children: [
                                                                  entryCaption(
                                                                      ctx,
                                                                      label),
                                                                  field
                                                                ]));
                                                  if (k == 'acc' &&
                                                      spec.any((f) =>
                                                          f['k'] == 'next'))
                                                    return Column(children: [
                                                      entryRow(
                                                          ctx,
                                                          tr('العملة',
                                                              'Currency'),
                                                          entryStrip([
                                                            for (final cur in w
                                                                .accounts
                                                                .where((a) =>
                                                                    w.liquid(a) &&
                                                                    a['arch'] !=
                                                                        1)
                                                                .map((a) =>
                                                                    '${a['cur']}')
                                                                .toSet())
                                                              EntryChoice(
                                                                  label: currencySymbol(
                                                                      cur,
                                                                      english:
                                                                          en),
                                                                  currency:
                                                                      true,
                                                                  selected:
                                                                      w.account(values['acc'])?['cur'] ==
                                                                          cur,
                                                                  onTap: () => choose(
                                                                      'acc',
                                                                      w.accounts.firstWhere((a) => w.liquid(a) && a['arch'] != 1 && a['cur'] == cur)['id']))
                                                          ])),
                                                      rendered
                                                    ]);
                                                  return rendered;
                                                }).toList(), english: en)))),
                                const SizedBox(height: 12),
                                ...actions,
                                if (formError != null)
                                  DisplayText(formError!,
                                      key: const Key('form-error'),
                                      style: TextStyle(
                                          fontSize: 12,
                                          color: ReferencePalette.of(ctx)
                                              .expense)),
                                EntryFooter(
                                    child: Row(children: [
                                  Expanded(
                                      child: FilledButton(
                                          style: FilledButton.styleFrom(
                                              minimumSize: const Size(0, 44),
                                              shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          10)),
                                              textStyle: const TextStyle(
                                                  fontFamily: 'Cairo',
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w600)),
                                          onPressed: saveDraft,
                                          child: DisplayText(
                                              filtering
                                                  ? tr('تطبيق', 'Apply')
                                                  : tr('حفظ', 'Save'),
                                              style: const TextStyle(
                                                  fontSize: 13)))),
                                  if (onDelete != null) ...[
                                    const SizedBox(width: 8),
                                    EntryDeleteButton(
                                        english: en,
                                        onDelete: () async {
                                          if (await onDelete() && ctx.mounted)
                                            Navigator.pop(ctx);
                                        })
                                  ],
                                  if (saveAndAdd) const SizedBox(width: 8),
                                  if (saveAndAdd)
                                    SizedBox(
                                        width:
                                            MediaQuery.sizeOf(ctx).width * .324,
                                        height: 44,
                                        child: TextButton(
                                            onPressed: () {
                                              values['__addAnother'] = true;
                                              saveDraft();
                                            },
                                            child: DisplayText(
                                                tr('حفظ وإضافة أخرى',
                                                    'Save and add another'),
                                                style: const TextStyle(
                                                    fontFamily: 'Cairo',
                                                    fontSize: 13,
                                                    fontWeight:
                                                        FontWeight.w600)))),
                                ])),
                                if (filtering)
                                  ReferenceButton(
                                      onPressed: () =>
                                          Navigator.pop(ctx, <String, dynamic>{
                                            'period': 'm',
                                            'query': '',
                                            'acc': '',
                                            'cat': '',
                                            'min': '',
                                            'max': '',
                                            'sort': 'new'
                                          }),
                                      child: DisplayText(
                                          tr('إعادة ضبط', 'Reset'),
                                          style:
                                              const TextStyle(fontSize: 13))),
                                if (activeFormNumber != null &&
                                    MediaQuery.viewInsetsOf(ctx).bottom == 0)
                                  ReferenceNumberPad(
                                      onClear: () => update(() {
                                            controllers[activeFormNumber]!
                                                .clear();
                                            replaceFormNumber = true;
                                          }),
                                      english: en,
                                      value: controllers[activeFormNumber]
                                          ?.text,
                                      onKey: (key) {
                                        final c =
                                            controllers[activeFormNumber]!;
                                        var v = c.text;
                                        if (key == '⌫') {
                                          if (v.isNotEmpty)
                                            v = v.substring(0, v.length - 1);
                                        } else {
                                          if (replaceFormNumber &&
                                              RegExp(r'[0-9.]').hasMatch(key))
                                            v = '';
                                          v += key;
                                        }
                                        update(() {
                                          replaceFormNumber = false;
                                          c.text = v;
                                        });
                                      },
                                      onDone: () {
                                        try {
                                          final c =
                                              controllers[activeFormNumber]!;
                                          if (c.text.trim().isEmpty) {
                                            update(
                                                () => activeFormNumber = null);
                                            return;
                                          }
                                          final n = calculate(c.text);
                                          update(() {
                                            c.text = n
                                                .toStringAsFixed(8)
                                                .replaceFirst(
                                                    RegExp(r'0+$'), '')
                                                .replaceFirst(
                                                    RegExp(r'\.$'), '');
                                            activeFormNumber = null;
                                          });
                                        } catch (_) {
                                          update(() => formError = tr(
                                              'راجع العملية الحسابية',
                                              'Check the expression'));
                                        }
                                      })
                              ], EntryMetrics(ctx).inset))));
                }))));
    return result;
  }

  Data field(String k, String ar, String english,
          {dynamic value,
          bool number = false,
          String? type,
          Map<String, String>? options,
          bool multiline = false}) =>
      {
        'k': k,
        'label': tr(ar, english),
        'value': value ?? '',
        'number': number,
        'type': type,
        'options': options,
        'multiline': multiline
      };
  Map<String, String> currencyOptions({bool all = false}) {
    final codes = all
        ? currencies
        : <String>{
            ...List<String>.from(w.s['on'] ?? [w.base]),
            w.base,
            ...w.accounts.map((a) => '${a['cur']}')
          }.toList();
    return {for (final c in codes) c: c == 'SAR' ? '⃁' : symbol(c)};
  }

  /// [keep]: accounts a saved record already uses, offered even when
  /// archived so that opening the record does not move it to another one.
  Map<String, String> accountOptions(
          {bool cashOnly = false,
          String? except,
          List<dynamic> keep = const []}) =>
      {
        for (final a in w.accounts.where((a) =>
            keep.contains(a['id']) ||
            a['arch'] != 1 && (!cashOnly || w.liquid(a)) && a['id'] != except))
          '${a['id']}': '${a['name']} · ${symbol(a['cur'])}'
      };
  void resetTransactionFilters() {
    txFilterRevision++;
    txFiltersOpen = false;
    filter = 'all';
    query = '';
    accFilter = '';
    txOptions = {'period': 'm'};
    month = monthNow;
  }

  void accountFlowTransactions(Data account, String kind) {
    final first = '$monthNow-01';
    refreshView(() {
      txFilterRevision++;
      tab = 1;
      detail = null;
      filter = 'all';
      query = '';
      accFilter = '${account['id']}';
      txOptions = {
        'period': 'c',
        'acc': accFilter,
        'accountLedger': 1,
        // Income moved to the next month belongs to that month here too.
        'incomePeriod': 1,
        'from': kind == 'open' ? '0001-01-01' : first,
        'to': kind == 'open'
            ? shiftDate(first, -1)
            : today,
        if (kind != 'open') 'cashFlow': kind,
      };
    });
  }

  void removeTransactionFilter(String key) => refreshView(() {
        txFilterRevision++;
        if (key == 'query') {
          query = '';
        } else if (key == 'acc') {
          accFilter = '';
          txOptions.remove('acc');
          txOptions.remove('cashFlow');
          txOptions.remove('accountLedger');
        } else if (key == 'period') {
          txOptions['period'] = 'm';
          txOptions.remove('from');
          txOptions.remove('to');
          month = monthNow;
        } else if (key == 'amt') {
          txOptions.remove('min');
          txOptions.remove('max');
        } else {
          txOptions.remove(key);
        }
      });

  String transactionRangeLabel() {
    final range = selectedRange(report: false);
    String date(String value) {
      if (value.startsWith('0001') || value.startsWith('9999')) return '…';
      final d = DateTime.parse(value);
      final formatted = en
          ? DateFormat('d MMM yyyy', 'en').format(d)
          : '${d.day} ${DateFormat.MMM('ar').format(d)} ${d.year}';
      return !en && w.s['nfmt'] == 'hindi'
          ? formatted.replaceAllMapped(
              RegExp(r'\d'), (m) => '٠١٢٣٤٥٦٧٨٩'[int.parse(m[0]!)])
          : formatted;
    }

    return txOptions['period'] == 'all'
        ? tr('كل الفترات', 'All dates')
        : '${date('${range['from']}')} → ${date('${range['to']}')}';
  }

  void refreshView(void Function() fn) {
    setState(() {
      final previousTab = tab;
      fn();
      if (previousTab == 1 && tab != 1) resetTransactionFilters();
    });
    widget.app.revision.value++;
  }

  String monthLabel(String m) =>
      '${DateFormat.MMMM(en ? 'en' : 'ar').format(DateTime.parse('$m-01'))} ${w.s['nfmt'] == 'hindi' && !en ? NumberFormat('0', 'ar_EG').format(int.parse(m.substring(0, 4))) : m.substring(0, 4)}';
  double? known(double Function() fn) {
    try {
      return fn();
    } catch (_) {
      return null;
    }
  }

  // Shared pieces of the green hero cards so the budget and account pages
  // follow the home card: small header row, large amount, translucent tiles
  // and thin-divider rows.
  Widget heroHeader(String label, [String? trailing, Widget? action]) =>
      SizedBox(
      height: 38,
      child: Row(children: [
        Expanded(
            child: DisplayText(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 12, color: Colors.white.withValues(alpha: .85)))),
        if (trailing != null)
          DisplayText(trailing,
              style: TextStyle(
                  fontSize: 12, color: Colors.white.withValues(alpha: .85))),
        if (action != null) action
      ]));

  /// The months offered by the budget and reports pages: this month and the
  /// three before it.
  List<String> recentMonths() => [
        for (var i = 0; i < 4; i++) addMonths('$monthNow-01', -i).substring(0, 7)
      ];

  /// Month pill shown at the top of the green card of the budget and
  /// reports pages; tapping it opens [pickRecentMonth].
  Widget heroMonthChip({String? label}) => Material(
      key: const Key('hero-month-chip'),
      color: Colors.white.withValues(alpha: .18),
      shape: StadiumBorder(
          side: BorderSide(color: Colors.white.withValues(alpha: .28))),
      child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: pickRecentMonth,
          child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 36),
              child: Padding(
                  padding: const EdgeInsetsDirectional.only(start: 11, end: 6),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.calendar_month_outlined,
                        size: 14, color: Colors.white),
                    const SizedBox(width: 5),
                    DisplayText(label ?? monthLabel(month),
                        style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Colors.white)),
                    const Icon(Icons.expand_more_rounded,
                        size: 18, color: Colors.white)
                  ])))));

  String reportPeriodLabel() {
    final period = '${reportOptions['period'] ?? 'm'}';
    return {
          '3m': tr('آخر 3 أشهر', 'Last 3 months'),
          '6m': tr('آخر 6 أشهر', 'Last 6 months'),
          'y': '${tr('سنة', 'Year')} ${month.substring(0, 4)}',
          'all': tr('كل الفترة', 'All time'),
          'c': tr('فترة مخصصة', 'Custom range')
        }[period] ??
        monthLabel(month);
  }

  Widget heroAmount(String text,
          {bool negative = false, Key? key, double bottom = 8}) =>
      Padding(
      padding: EdgeInsets.only(top: 2, bottom: bottom),
      child: ReferenceMoneyText(text,
          key: key,
          style: TextStyle(
              fontSize: 26,
              height: 1.25,
              fontWeight: FontWeight.w800,
              color: negative ? const Color(0xfffde68a) : Colors.white)));

  Widget heroTiles(List<List<String>> tiles) => EqualRow(children: [
        for (var i = 0; i < tiles.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
              child: HeroStatTile(tiles[i][0], tiles[i][1],
                  kind: HeroStatTile.kindOf(tiles[i][0])))
        ]
      ]);

  Widget heroRow(String label, String value, {String? note, bool warn = false}) =>
      Container(
          margin: const EdgeInsets.only(top: 8),
          padding: const EdgeInsets.only(top: 8),
          decoration: BoxDecoration(
              border: Border(
                  top: BorderSide(color: Colors.white.withValues(alpha: .19)))),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  Expanded(
                      child: DisplayText(label,
                          style: const TextStyle(fontSize: 11, height: 1.65))),
                  ReferenceMoneyText(value,
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color:
                              warn ? const Color(0xfffde68a) : Colors.white))
                ]),
                if (note != null)
                  DisplayText(note,
                      style: TextStyle(
                          fontSize: 10.5,
                          color: Colors.white.withValues(alpha: .7)))
              ]));

  Widget heroProgress(double value, Color color, {Key? key}) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: ReferenceProgress(
          key: key,
          value: value.clamp(0.0, 1.0),
          minHeight: 4,
          radius: 3,
          fillRadius: 3,
          backgroundColor: Colors.white.withValues(alpha: .2),
          color: color));

  String money(dynamic value, [String? cur]) => value is num && value.isFinite
      ? fmt(value.toDouble(), cur)
      : '—';
  String symbol(String code) => currencySymbol(code, english: en);

  Widget sectionTitle(String label,
          {String? action,
          VoidCallback? onPressed,
          Widget? leading,
          double actionSize = 12}) =>
      Padding(
          padding: const EdgeInsets.only(bottom: 2),
          child: Row(children: [
            if (leading != null) ...[leading, const SizedBox(width: 5)],
            Expanded(
                child: DisplayText(label,
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w700))),
            if (action != null)
              ReferenceButton(
                  onPressed: onPressed,
                  child: DisplayText(action,
                      style: TextStyle(fontSize: actionSize)))
          ]));
  void sectionSwipe(DragEndDetails d) {
    if ((d.primaryVelocity ?? 0).abs() < 180) return;
    final step =
        (en ? (d.primaryVelocity ?? 0) < 0 : (d.primaryVelocity ?? 0) > 0)
            ? 1
            : -1;
    refreshView(() {
      if (detail != null) {
        statementAll = !statementAll;
      } else if (tab == 4) {
        reportTab = (reportTab + step).clamp(0, 2);
      } else if (tab == 2) {
        accTab = (accTab + step).clamp(0, 2);
      } else if (tab == 1) {
        final types = ['all', 'in', 'out', 'tr'];
        filter = types[(types.indexOf(filter) + step).clamp(0, 3)];
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final titles = [
      tr('محفظتي', 'MyWallet'),
      tr('الحركات', 'Transactions'),
      tr('الحسابات', 'Accounts'),
      tr('الموازنة', 'Budget'),
      tr('التقارير', 'Reports'),
      tr('المزيد', 'More')
    ];
    // Left open into a new month: pages showing the current month follow it.
    if (monthNow != seenMonth) {
      if (month == seenMonth) month = monthNow;
      seenMonth = monthNow;
    }
    // Undo or an import can take away the account being shown.
    if (detail != null && w.account(detail) == null) detail = null;
    // One read scope per build: repeated balance reads are computed once.
    return w.readScope(() => ScrollingPageScaffold(
        key: ValueKey('wallet-page-$tab-${detail ?? ''}'),
        visibleOnly: opening,
        // Back on the home tab no longer closes the app at once (an edge
        // swipe could do that by accident): a second back within two
        // seconds is needed.
        onBack: detail != null || tab != 0
            ? () => refreshView(() {
                  if (detail != null) {
                    detail = null;
                  } else {
                    tab = 0;
                  }
                })
            : confirmExit,
        extendBody: true,
        resizeToAvoidBottomInset: false,
        appBar: AppBar(
            primary: false,
            // One height on every tab so the green card starts at the same y.
            toolbarHeight: 64,
            titleSpacing: 12,
            title: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: DisplayText(
                    detail == null
                        ? titles[tab]
                        : tr('كشف حساب', 'Account statement'),
                    style: const TextStyle(
                        fontSize: 20, fontWeight: FontWeight.w800))),
            leading: detail != null
                ? IconButton(
                    onPressed: () => refreshView(() => detail = null),
                    icon: ReferenceIcon(en ? 'backL' : 'backR'))
                : null,
            actions: [
              Padding(
                  padding: const EdgeInsetsDirectional.only(end: 12),
                  child: detail != null
                      ? Row(mainAxisSize: MainAxisSize.min, children: [
                          ReferenceButton(
                              minHeight: 40,
                              onPressed: () => accountForm(w.account(detail)),
                              child: DisplayText(tr('تعديل', 'Edit'),
                                  style: const TextStyle(fontSize: 14))),
                          if (w.liquid(w.account(detail)!)) ...[
                            const SizedBox(width: 8),
                            ReferenceButton(
                                minHeight: 40,
                                onPressed: () =>
                                    savingsForm(w.account(detail)!),
                                child: DisplayText(tr('الادخار', 'Savings'),
                                    style: const TextStyle(fontSize: 14)))
                          ]
                        ])
                      : tab == 0
                          ? SizedBox(
                              width: 44,
                              height: 44,
                              child: ReferenceButton(
                                  onPressed: () => openDynamic(
                                      tr('الإشعارات', 'Notifications'),
                                      notifications),
                                  child: Badge(
                                      offset: const Offset(9, -9),
                                      isLabelVisible: !opening && w.unreadAlerts() > 0,
                                      label: DisplayText(
                                          opening ? '' : '${min(99, w.unreadAlerts())}'),
                                      child: ReferenceIcon('bell',
                                          color: ReferencePalette.of(context)
                                              .primary))))
                          : tab == 3
                              ? ReferenceButton(
                                  key: const ValueKey('budget-add-button'),
                                  minHeight: 44,
                                  onPressed: () => budgetForm(),
                                  child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const ReferenceIcon('plus', size: 18),
                                        const SizedBox(width: 6),
                                        DisplayText(tr('بند', 'Item'),
                                            style:
                                                const TextStyle(fontSize: 14))
                                      ]))
                              : tab == 4
                                  ? filterButton(
                                      const ValueKey('report-filter-button'),
                                      reportFiltersOpen,
                                      reportFilterCount(),
                                      reportFilters)
                                  : tab == 5
                                      ? ReferenceButton(
                                          onPressed: () =>
                                              refreshView(() => tab = 0),
                                          child: DisplayText(tr('الرئيسية', 'Home'),
                                              style: const TextStyle(
                                                  fontSize: 14)))
                                      : tab == 1
                                          ? filterButton(
                                              const ValueKey(
                                                  'transaction-filter-button'),
                                              txFiltersOpen,
                                              transactionFilterLabels().length,
                                              transactionFilters)
                                          : const SizedBox.shrink())
            ]),
        onRefresh: () => refreshMarket(),
        onHorizontalDragEnd: sectionSwipe,
        children: detail != null
            ? accountDetail()
            : tab == 0
                ? home()
                : tab == 1
                    ? txPage()
                    : tab == 2
                        ? accountsPage()
                        : tab == 3
                            ? budgetPage()
                            : tab == 4
                                ? reports()
                                : more(),
        bottomNavigationBar: ReferenceNavigation(
            index: tab,
            english: en,
            onAdd: () => transactionForm(),
            onVoice: voiceInput,
            onChanged: (i) => refreshView(() {
                  if (i != tab) HapticFeedback.selectionClick();
                  tab = i;
                  detail = null;
                  if (i == 4) reportTab = 0;
                }))));
  }

  /// The budget page's "budget remaining": the engine's total with
  /// overspent items counted as zero; null when any item is unknown.
  double? budgetRemaining(Data? budget) {
    if (budget == null) return null;
    try {
      // Same figure as the budget page (cached for the build).
      final value = w.budget(monthNow)['remainingPositive'];
      return value == null ? null : n(value);
    } catch (_) {
      return null;
    }
  }

  Data? knownBudget(String m) {
    if (w.list('bud').isEmpty) return null;
    try {
      final total = w.budget(m);
      final remaining = {
        for (final item in rows(total['items']))
          '${item['b']['id']}': item['remaining']
      };
      // Reuse already computed items, preserving the original budget order.
      final positive = w
          .list('bud')
          .fold(0.0, (v, b) => v + max(0, n(remaining['${b['id']}'])));
      return {...total, 'remainingPositive': positive};
    } catch (_) {
      return null;
    }
  }

  List<Data> sortedAccounts() {
    final list = w.accounts
        .where((a) => w.liquid(a) && (archived || a['arch'] != 1))
        .toList();
    // Valid only for this sort; no retained cache that could outlive an edit.
    final balances = <String, double?>{};
    double? value(Data a) => balances.putIfAbsent('${a['id']}', () {
          try {
            return w.toBase(w.balance(a), a['cur']);
          } catch (_) {
            return null;
          }
        });
    list.sort((a, b) {
      final av = value(a), bv = value(b);
      return av != null && bv != null
          ? bv.compareTo(av)
          : '${a['name']}'.compareTo('${b['name']}');
    });
    return list;
  }

  Widget accountTile(Data a, {bool separator = false}) {
    final reserve = w.reserved(a),
        converted = a['cur'] == w.base
            ? null
            : known(() => w.toBase(w.balance(a), a['cur']));
    return InkWell(
        onTap: () => openAccount(a),
        child: Container(
            key: ValueKey('home-account-${a['id']}'),
            decoration: BoxDecoration(
                border: separator
                    ? Border(
                        bottom: BorderSide(
                            color: ReferencePalette.of(context).border))
                    : null),
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
            child: Row(children: [
              ReferenceAccountIcon(a),
              const SizedBox(width: 10),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text('${a['name']}',
                        style: const TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w700)),
                    ReferenceMoneyText(
                        '${typeName(a['type'])}${reserve > 0 ? ' · ${tr('مجنب للادخار', 'Reserved savings')}: ${fmt(reserve, a['cur'])}' : ''}${reserve <= 0 || w.s['hide'] == 1 ? ' · ${symbol(a['cur'])}' : ''}',
                        style: TextStyle(
                            fontSize: 12,
                            height: 1.55,
                            color: ReferencePalette.of(context).muted))
                  ])),
              const SizedBox(width: 5),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                ReferenceMoneyText(
                    w.s['hide'] == 1 ? '••••••' : fmt(w.balance(a), a['cur']),
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w700)),
                if (a['cur'] != w.base)
                  ReferenceMoneyText('≈ ${money(converted)}',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: ReferencePalette.of(context).muted))
              ])
            ])));
  }

  List<String> marketCurrencies() {
    final picked = List<String>.from(w.s['mkc'] ?? [])
        .where((c) => currencies.contains(c) && c != w.base)
        .toSet()
        .toList();
    for (final c in {
      ...['EUR', 'SAR', 'GBP'],
      ...currencies
    }) {
      if (picked.length >= 3) break;
      if (c != w.base && !picked.contains(c)) picked.add(c);
    }
    return picked.take(3).toList();
  }

  String priceNumber(double? value, {int digits = 2}) {
    if (value == null || !value.isFinite) return '—';
    return (NumberFormat.decimalPattern(
            en || w.s['nfmt'] != 'hindi' ? 'en_US' : 'ar_EG')
          ..maximumFractionDigits = digits)
        .format(value);
  }

  String relativeMarketUpdate() {
    final ts = n(w.s['gold']?['ts']) > 0 ? n(w.s['gold']['ts']) : n(w.s['upd']);
    if (!ts.isFinite || ts <= 0 || ts > 8640000000000000) return '—';
    final seconds =
        max(0, ((walletClock().millisecondsSinceEpoch - ts) / 1000).round());
    if (seconds < 45) return tr('الآن', 'Now');
    if (seconds < 3600)
      return '${priceNumber((seconds / 60).roundToDouble(), digits: 0)} ${tr('دقيقة', 'min')}';
    return DateFormat(en ? 'd MMM, HH:mm' : 'd MMM، HH:mm', en ? 'en' : 'ar')
        .format(DateTime.fromMillisecondsSinceEpoch(ts.toInt()));
  }

  Widget marketCard() {
    final baseRate = w.availableRate(w.base);
    final gram = n(w.s['gold']?['p']) > 0 && baseRate != null
        ? n(w.s['gold']['p']) * baseRate
        : null;
    return ReferenceCard(
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
            child: DisplayText(
                '🥇 ${tr('الذهب والعملات', 'Gold & currencies')}',
                style: const TextStyle(
                    fontSize: 14, fontWeight: FontWeight.w700))),
        Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
                color: ReferencePalette.of(context).primarySoft,
                borderRadius: BorderRadius.circular(30)),
            child: ReferenceMoneyText(
                '${tr('الأسعار بـ', 'Prices in')} ${symbol(w.base)}',
                style: TextStyle(
                    fontSize: 11,
                    color: ReferencePalette.of(context).primary,
                    fontWeight: FontWeight.w700)))
      ]),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(
            child: DisplayText(
                '${tr('آخر تحديث', 'Last update')} · ${relativeMarketUpdate()}',
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: ReferencePalette.of(context).muted))),
        ReferenceButton(
            onPressed: goldAnalysis,
            minHeight: 28,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            child: DisplayText('${tr('تحليل الذهب ‹', 'Gold analysis ›')}',
                style: const TextStyle(fontSize: 11)))
      ]),
      const SizedBox(height: 8),
      Row(children: [
        for (var i = 0; i < 3; i++) ...[
          Expanded(
              child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                      gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            ReferencePalette.of(context)
                                .goldSoft
                                .withValues(alpha: .85),
                            ReferenceStyle.panel(context)
                          ]),
                      border: Border.all(color: ReferenceStyle.line(context)),
                      borderRadius: BorderRadius.circular(12)),
                  child: Column(children: [
                    DisplayText('${tr('عيار', 'Karat')} ${[24, 21, 18][i]}',
                        style: TextStyle(
                            fontSize: 11.5,
                            color: ReferencePalette.of(context).gold,
                            fontWeight: FontWeight.w800)),
                    DisplayText(
                        priceNumber(
                            gram == null ? null : gram * [24, 21, 18][i] / 24,
                            digits: 0),
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w800)),
                    ReferenceMoneyText(
                        '${symbol(w.base)} / ${tr('جرام', 'gram')}',
                        style: TextStyle(
                            fontSize: 10.5,
                            color: ReferencePalette.of(context).muted))
                  ]))),
          if (i < 2) const SizedBox(width: 8)
        ]
      ]),
      const SizedBox(height: 10),
      DisplayText(tr('أسعار العملات', 'Exchange rates'),
          style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: ReferencePalette.of(context).muted)),
      const SizedBox(height: 6),
      Row(children: [
        for (var i = 0; i < marketCurrencies().length; i++) ...[
          Expanded(child: Builder(builder: (c) {
            final cur = marketCurrencies()[i],
                quoteRate = w.availableRate(cur),
                baseRate = w.availableRate(w.base),
                value = quoteRate == null || baseRate == null || quoteRate <= 0
                    ? null
                    : baseRate / quoteRate;
            return Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                    color: ReferenceStyle.panel(context),
                    border: Border.all(color: ReferenceStyle.line(context)),
                    borderRadius: BorderRadius.circular(12)),
                child: Column(children: [
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    DisplayText('${OriginalData.values['flags'][cur]}',
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w700)),
                    const SizedBox(width: 4),
                    ReferenceMoneyText('1 ${symbol(cur)}',
                        style: const TextStyle(fontSize: 11))
                  ]),
                  DisplayText(
                      priceNumber(value,
                          digits: value != null && value < 1
                              ? 4
                              : value != null && value < 10
                                  ? 3
                                  : 2),
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w800)),
                  ReferenceMoneyText(symbol(w.base),
                      style: TextStyle(
                          fontSize: 10.5,
                          color: ReferencePalette.of(context).muted))
                ]));
          })),
          if (i < marketCurrencies().length - 1) const SizedBox(width: 8)
        ]
      ]),
      const SizedBox(height: 10),
      DisplayText(tr('↓ اسحب لأسفل للتحديث', '↓ Pull down to refresh'),
          textAlign: TextAlign.center,
          style: TextStyle(
              fontSize: 11, color: ReferencePalette.of(context).muted))
    ]));
  }

  void reportFilters() {
    refreshView(() => reportFiltersOpen = !reportFiltersOpen);
    if (reportFiltersOpen) revealFilters();
  }
  void transactionFilters() {
    refreshView(() => txFiltersOpen = !txFiltersOpen);
    if (txFiltersOpen) revealFilters();
  }

  /// Applies values coming from the filter card or sheet.
  void applyTransactionFilters(Data r) {
    final sameAccount = '${r['acc'] ?? ''}' == accFilter;
    txOptions = {...r};
    if ('${r['acc'] ?? ''}'.isEmpty || !sameAccount) {
      txOptions.remove('cashFlow');
      txOptions.remove('accountLedger');
    }
    accFilter = '${r['acc'] ?? ''}';
    query = '${r['query'] ?? ''}';
  }

  Widget transactionFilterCard() => ReferenceCard(
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
        TransactionFilters(
          key: ValueKey('tx-filter-card-$txFilterRevision'),
          inline: true,
          wallet: w,
          initial: {
            'sort': 'new',
            ...txOptions,
            'period': txOptions['period'] ?? 'm',
            'acc': accFilter,
            'query': query,
          },
          english: en,
          type: filter,
          baseSymbol: symbol(w.base),
          categoryName: catName,
          calculator: (_) async => null,
          onChanged: (r) => refreshView(() => applyTransactionFilters(r)),
          onReset: () => refreshView(() {
                final open = txFiltersOpen;
                resetTransactionFilters();
                txFiltersOpen = open;
              }))
      ]));

  Data selectedRange({bool report = false}) {
    final options = report ? reportOptions : txOptions,
        period = '${options['period'] ?? 'm'}',
        d = DateTime.parse('$month-01');
    var from = '$month-01', to = dateKey(DateTime(d.year, d.month + 1, 0));
    if (period == '7' || period == '30') {
      from = shiftDate(today, 1 - int.parse(period));
      to = today;
    } else if (period == '3m' || period == '6m' || period == '12m') {
      from =
          '${addMonths('$month-01', -(int.parse(period.replaceAll('m', '')) - 1)).substring(0, 7)}-01';
    } else if (period == 'y') {
      from = '${d.year}-01-01';
      to = '${d.year}-12-31';
    } else if (period == 'all') {
      if (report) {
        final dates = w.txView
            .expand((t) => ['${t['date']}', w.incomeDate(t)])
            .toList()
          ..sort();
        from = dates.firstOrNull ?? '$month-01';
        to = dates.lastOrNull ?? dateKey(DateTime(d.year, d.month + 1, 0));
      } else {
        from = '0001-01-01';
        to = '9999-12-31';
      }
    } else if (period == 'c') {
      from = validDate(options['from'])
          ? options['from']
          : report
              ? from
              : '0001-01-01';
      to = validDate(options['to'])
          ? options['to']
          : report
              ? today
              : '9999-12-31';
    }
    if (from.compareTo(to) > 0 && period == 'c' && report) {
      final old = from;
      from = to;
      to = old;
    }
    final fullTo = to;
    var cutoff = today;
    if (report && reportTab == 0) {
      for (final t in w.txView
          .where((t) => '${t['date']}'.compareTo(today) <= 0)) {
        final attributed = w.incomeDate(t);
        if (attributed.compareTo(cutoff) > 0) cutoff = attributed;
      }
    }
    if (report && to.compareTo(cutoff) > 0) to = cutoff;
    // Days passed: up to today only. Income moved to the next month can
    // stretch [to] past today, but those days have not passed yet.
    final empty = from.compareTo(to) > 0,
        passed = to.compareTo(today) > 0 ? today : to,
        elapsed = empty ? 0 : max(0, daysBetween(from, passed) + 1);
    String? pf, pt;
    if (period == 'm') {
      final previous = addMonths(from, -1).substring(0, 7);
      pf = '$previous-01';
      final realEnd = from.compareTo(today) > 0
          ? to
          : to.compareTo(today) < 0
              ? to
              : today;
      pt = report && options['compare'] == 'full'
          ? '$previous-${SpendingForecast.days(previous).toString().padLeft(2, '0')}'
          : '$previous-${min(int.parse(realEnd.substring(8)), SpendingForecast.days(previous)).toString().padLeft(2, '0')}';
    } else if (period == 'y') {
      final prev = d.year - 1,
          end = from.compareTo(today) > 0 || to.compareTo(today) < 0
              ? to
              : today,
          monthTo = end.substring(5, 7),
          maxDay = SpendingForecast.days('$prev-$monthTo');
      pf = '$prev-01-01';
      pt =
          '$prev-$monthTo-${min(int.parse(end.substring(8)), maxDay).toString().padLeft(2, '0')}';
    } else if (period != 'all' && elapsed > 0) {
      pt = shiftDate(from, -1);
      pf = shiftDate(from, -elapsed);
    }
    return {
      'from': from,
      'to': to,
      'fullTo': fullTo,
      'eff': elapsed,
      'empty': empty,
      'pf': pf,
      'pt': pt
    };
  }

  /// One look for the transactions and reports filter buttons; filled
  /// while its filter card is open, with a count of active conditions.
  Widget filterButton(Key key, bool open, int count, VoidCallback onPressed) =>
      ReferenceButton(
          key: key,
          minHeight: 44,
          primary: open,
          onPressed: onPressed,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            ReferenceIcon('filter',
                size: 18,
                color: open ? ReferencePalette.of(context).onPrimary : null),
            const SizedBox(width: 6),
            DisplayText(tr('فلاتر', 'Filters'),
                style: const TextStyle(fontSize: 14)),
            if (count > 0) ...[
              const SizedBox(width: 6),
              Badge(label: DisplayText('$count'))
            ]
          ]));

  int reportFilterCount() =>
      ['accs', 'cats', 'curs']
          .where((k) => List.from(reportOptions[k] ?? const []).isNotEmpty)
          .length +
      ((reportOptions['period'] ?? 'm') == 'm' ? 0 : 1) +
      (reportOptions['archived'] == false ? 1 : 0);

  /// Same chips, labels and sizes as the transactions filter card.
  Widget filterLabel(String ar, String en) => Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: DisplayText(tr(ar, en),
          style: TextStyle(
              fontSize: 12.8,
              height: 1.55,
              color: ReferencePalette.of(context).textSecondary)));

  Widget filterChoice(String label, bool selected, VoidCallback onTap,
          {Widget? leading}) =>
      ReferenceChoice(
          label: label,
          selected: selected,
          weight: FontWeight.w600,
          minHeight: 44,
          horizontalPadding: 14,
          leading: leading,
          onTap: onTap);

  Widget reportFilterCard() {
    Widget group(String ar, String en, String field, Map<String, String> values) {
      final selected = List<String>.from(reportOptions[field] ?? []);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        filterLabel(ar, en),
        Wrap(spacing: 6, runSpacing: 6, children: [
          filterChoice(tr('الكل', 'All'), selected.isEmpty,
              () => refreshView(() => reportOptions[field] = <String>[])),
          for (final e in values.entries)
            filterChoice(
                e.value,
                selected.contains(e.key),
                leading: field == 'accs' && w.account(e.key) != null
                    ? ReferenceAccountIcon(w.account(e.key)!, size: 22)
                    : field == 'cats'
                        ? DisplayText(
                            walletIconText(
                                '${w.list('cat').where((c) => c['n'] == e.key).firstOrNull?['i'] ?? '🏷️'}'),
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w400))
                        : field == 'curs'
                            ? DisplayText(
                                '${OriginalData.values['flags']?[e.key] ?? '💱'}',
                                style: const TextStyle(fontSize: 16))
                            : null,
                () => refreshView(() {
                      final set = List<String>.from(reportOptions[field] ?? []);
                      set.contains(e.key) ? set.remove(e.key) : set.add(e.key);
                      reportOptions[field] = set;
                    }))
        ])
      ]);
    }

    return ReferenceCard(
        key: const Key('report-filter-card'),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      filterLabel('الفترة', 'Period'),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final e in {
          'm': tr('شهر', 'Month'),
          '3m': tr('3 أشهر', '3 months'),
          '6m': tr('6 أشهر', '6 months'),
          'y': tr('سنة', 'Year'),
          'all': tr('الكل', 'All'),
          'c': tr('مخصص', 'Custom')
        }.entries)
          filterChoice(e.value, (reportOptions['period'] ?? 'm') == e.key,
              () => refreshView(() => reportOptions['period'] = e.key))
      ]),
      if (reportOptions['period'] == 'c')
        Row(children: [
          for (final key in ['from', 'to']) ...[
            if (key == 'to') const SizedBox(width: 8),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                  filterLabel(key == 'from' ? 'من' : 'إلى',
                      key == 'from' ? 'From' : 'To'),
                  ReferenceButton(
                      minHeight: 44,
                      onPressed: () async {
                        final picked = await showDatePicker(
                            context: context,
                            initialDate:
                                DateTime.tryParse('${reportOptions[key]}') ??
                                    DateTime.now(),
                            firstDate: DateTime(1900),
                            lastDate: DateTime(2150));
                        if (picked != null) {
                          refreshView(
                              () => reportOptions[key] = dateKey(picked));
                        }
                      },
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.calendar_today_outlined, size: 16),
                        const SizedBox(width: 6),
                        DisplayText(
                            '${reportOptions[key] ?? (key == 'from' ? '$month-01' : today)}',
                            style: const TextStyle(fontSize: 13))
                      ]))
                ]))
          ]
        ]),
      group('الحساب', 'Account', 'accs',
          {for (final a in w.accounts) '${a['id']}': '${a['name']}'}),
      if (reportTab == 0)
        group('التصنيف', 'Category', 'cats',
            {for (final c in w.list('cat')) '${c['n']}': catName(c['n'])}),
      group('العملة', 'Currency', 'curs',
          {for (final c in w.accounts.map((a) => '${a['cur']}').toSet()) c: symbol(c)}),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(
            child: DisplayText(
                tr('تضمين الحسابات المؤرشفة', 'Include archived accounts'),
                style: const TextStyle(fontSize: 13))),
        ReferenceToggle(
            value: reportOptions['archived'] != false,
            onChanged: (v) => refreshView(() => reportOptions['archived'] = v))
      ]),
      const SizedBox(height: 8),
      ReferenceButton(
          onPressed: () => refreshView(() => reportOptions = {
                'period': 'm',
                'archived': true,
                'accs': <String>[],
                'cats': <String>[],
                'curs': <String>[]
              }),
          child: DisplayText(tr('إعادة ضبط الفلاتر', 'Reset filters'),
              style: const TextStyle(fontSize: 13)))
    ]));
  }

  Future<void> refreshMarket({bool silent = false}) async {
    if (marketRunning) return;
    final now = walletClock(),
        goldDue = !silent ||
            lastGoldTry == null ||
            now.difference(lastGoldTry!).inMilliseconds >=
                max(.5, n(w.s['gu']) > 0 ? n(w.s['gu']) : 5) * 60000,
        fxDue = !silent ||
            lastFxTry == null ||
            now.difference(lastFxTry!).inMilliseconds >=
                max(1, n(w.s['ui']) > 0 ? n(w.s['ui']) : 15) * 60000;
    if (!goldDue && !fxDue) return;
    marketRunning = true;
    if (!silent && mounted) setState(() => busy = true);
    final errors = <String>[];
    Data? fx, q;
    final market = GoldMarket(getJson,
            cacheDirectory: widget.app.storage?.dir,
            enabled: w.s['goldSources'] is Map
                ? Map<String, dynamic>.from(w.s['goldSources'])
                : null),
        selection = '${w.s['sg'] ?? 'auto'}';
    await Future.wait([
      if (fxDue)
        () async {
          lastFxTry = now;
          try {
            fx = await fetchRatesChecked(
                Map<String, dynamic>.from(w.s['rates'] ?? {}),
                selection: '${w.s['sf'] ?? 'auto'}');
            final held = List<String>.from(fx!['held'] ?? const []);
            if (held.isNotEmpty) {
              errors.add(tr(
                  'لم يُعتمد تغير كبير غير مؤكد في: ${held.join('، ')}',
                  'Unconfirmed large change not applied: ${held.join(', ')}'));
            }
          } catch (e) {
            errors.add('$e');
          }
        }(),
      if (goldDue)
        () async {
          lastGoldTry = now;
          try {
            q = await market.quote(selection: selection);
          } catch (e) {
            errors.add('$e');
          }
        }()
    ]);
    if (mounted && (fx != null || q != null)) {
      try {
        final saved = await change(() {
          if (fx != null) {
            w.applyRates(Map<String, dynamic>.from(fx!['rates']),
                trusted: true, source: '${fx!['source']}');
          }
          if (q != null && '${w.s['sg'] ?? 'auto'}' == selection) {
            market.apply(w, q!);
          }
        }, undo: false, announce: false, reportErrors: false);
        if (!saved)
          errors.add(
              tr('تعذر حفظ تحديث الأسعار', 'Unable to save updated prices'));
      } catch (e) {
        errors.add('$e');
      }
    }
    marketRunning = false;
    if (mounted) setState(() => busy = false);
    if (errors.isNotEmpty && !silent)
      message(errors.join('\n'), error: true);
    else if (!silent && mounted)
      widget.app.notices.show(tr('تم تحديث الأسعار', 'Prices updated'));
  }

  /// Transactions newest first. With [after], only those dated after it
  /// are copied and sorted.
  List<Data> sortedTx({String? after}) {
    final list = after == null
            ? w.transactions
            : [
                for (final t in w.txView)
                  if ('${t['date']}'.compareTo(after) > 0)
                    Map<String, dynamic>.from(t)
              ],
        order = {
          for (var i = 0; i < list.length; i++)
            '${list[i]['id']}': i
        };
    list.sort((a, b) {
      final comparison = '${b['date']} ${b['tm'] ?? ''}'
          .compareTo('${a['date']} ${a['tm'] ?? ''}');
      return comparison != 0
          ? comparison
          : order['${b['id']}']!.compareTo(order['${a['id']}']!);
    });
    return list;
  }

  String plain(dynamic value, [String? currency]) {
    if (w.s['hide'] == 1) return '••••••';
    if (value is! num || !value.isFinite) return '—';
    if (moneyRound(value.toDouble(), currency ?? w.base) == 0) return '-';
    final formatted = NumberFormat('#,##0.${'#' * digits(currency ?? w.base)}',
            w.s['nfmt'] == 'hindi' && !en ? 'ar_EG' : 'en_US')
        .format(value.abs() / 100);
    return value < 0 ? '($formatted)' : formatted;
  }

  String percent(dynamic value) {
    if (value is! num || !value.isFinite) return '—';
    if (value.abs() < .005) return '-';
    final formatted = NumberFormat(
            '#,##0.##', w.s['nfmt'] == 'hindi' && !en ? 'ar_EG' : 'en_US')
        .format(value.abs());
    return value < 0 ? '($formatted%)' : '$formatted%';
  }

  String catIcon(String name, [String? type]) => walletIconText(
      '${w.list('cat').firstWhere((c) => c['n'] == name && (type == null || c['t'] == type), orElse: () => {
            'i': '📦'
          })['i']}');
  static const txPageSize = 80;
  int txLimit = txPageSize;
  String txLimitKey = '';

  Future<void> transactionForm(
      {String type = 'out', Data? existing, Data? copy}) async {
    if (w.accounts.where((a) => w.liquid(a) && a['arch'] != 1).isEmpty) {
      message(tr('أضف حسابًا أولًا', 'Add an account first'));
      await accountForm();
      return;
    }
    // [copy] only fills in a new entry, dated now.
    final source = existing ?? copy;
    type = source?['type'] ?? type;
    final opts = accountOptions(cashOnly: true);
    for (final key in ['acc', 'to']) {
      final retained = source?[key];
      if (retained != null && w.account(retained) != null)
        opts['$retained'] = aName(retained);
    }
    if (existing?['lot'] != null) {
      opts['${existing!['to']}'] = aName(existing['to']);
    }
    final debt = existing?['debtId'] == null
        ? null
        : w
            .list('debts')
            .where((d) => d['id'] == existing!['debtId'])
            .firstOrNull;
    final lot = existing?['lot'] == null
        ? null
        : w.goldLot('${existing!['lot']}')?['lot'];
    final sale = existing?['saleId'] == null
        ? null
        : w.goldSale('${existing!['saleId']}')?['sale'];
    final r = await form(
        tr(existing == null ? 'حركة جديدة' : 'تعديل الحركة',
            existing == null ? 'New transaction' : 'Edit transaction'),
        [
          field('type', 'نوع الحركة', 'Type', value: type, options: {
            'in': typeName('in'),
            'out': typeName('out'),
            'tr': typeName('tr')
          }),
          field('amt', 'المبلغ', 'Amount',
              number: true,
              value: source == null ? '' : n(source['amt']) / 100),
          field('acc', 'الحساب', 'Account',
              options: opts,
              value: source?['acc'] ??
                  VoiceEngine(w).defaultAccount(w.accounts
                      .where((a) => w.liquid(a) && a['arch'] != 1)
                      .toList())?['id']),
          field('to', 'حساب التحويل إليه', 'Transfer destination',
              options: {'': tr('لا يوجد', 'None'), ...opts},
              value: source?['to']),
          field('amt2', 'مبلغ الاستلام عند التحويل (اختياري)',
              'Transfer received amount (optional)',
              number: true,
              value: source == null
                  ? ''
                  : n(source['amt2']) > 0
                      ? n(source['amt2']) / 100
                      : ''),
          field('cat', 'التصنيف', 'Category',
              options: {
                for (final c in w.list('cat')) '${c['n']}': catName(c['n'])
              },
              // A new entry starts on the most used category (see the editor).
              value: source?['cat'] ?? ''),
          field('date', 'التاريخ', 'Date',
              type: 'date', value: existing?['date'] ?? today),
          field('tm', 'الوقت HH:MM', 'Time HH:MM',
              value: existing?['tm'] ?? nowTime()),
          field('note', 'ملاحظة', 'Note', value: source?['note']),
          field('incomeMonthOffset', 'احتساب الإيراد في التقارير',
              'Income reporting month',
              value: '${source?['incomeMonthOffset'] ?? 0}',
              options: {
                '0': tr('الشهر الحالي', 'Current month'),
                '1': tr('الشهر التالي', 'Following month')
              }),
          if (debt != null) ...[
            field('who', 'اسم الشخص', 'Person', value: debt['who']),
            field('due', 'تاريخ الاستحقاق', 'Due date',
                value: debt['due'] ?? '', type: 'date'),
            field('debtValue', 'قيمة الحركة بعملة الدين',
                'Entry in debt currency',
                number: true, value: n(w.debtValue(existing!, debt)) / 100)
          ],
          if (lot != null || sale != null)
            field('grams', 'الوزن (جرام)', 'Weight (grams)',
                number: true, value: lot?['g'] ?? sale?['g']),
          if (lot != null) ...[
            field('karat', 'العيار', 'Karat', value: '${lot['k']}', options: {
              for (final k in [24, 22, 21, 18, 14, 12, 10, 9]) '$k': '$k'
            }),
            field('goldName', 'وصف قطعة الذهب', 'Gold lot name',
                value: lot['n'] ?? '')
          ],
          if (existing?['rid'] != null)
            field('updateRule', 'تحديث قاعدة التكرار', 'Update recurring rule',
                value: '0',
                options: {
                  '0': tr('هذه الحركة فقط', 'This transaction only'),
                  '1': tr('تحديث الحركات القادمة', 'Update future entries')
                }),
          if (existing != null && w.account(existing['to'])?['type'] == 'pre')
            field('fundingPolicy', 'عند نقص تمويل المقدم',
                'If prepaid funding is insufficient',
                value: 'reject',
                options: {
                  'reject': tr('منع التعديل', 'Reject change'),
                  'accrue': tr('إثبات الفرق كمصروف مستحق',
                      'Recognize funding gap as accrued liability')
                }),
          field('fee', 'مصروفات بنكية إضافية', 'Additional bank fee',
              number: true,
              value: source == null
                  ? ''
                  : w.transactions
                          .where((t) => t['feeFor'] == source['id'])
                          .fold(0.0, (sum, t) => sum + n(t['amt'])) /
                      100)
        ],
        retainedCategory: existing?['cat'],
        onDelete: existing == null
            ? null
            : () => deleteEntry(
                tr('حذف الحركة؟', 'Delete transaction?'),
                tr('يمكن التراجع بعد الحذف مباشرة.',
                    'You can undo immediately after deletion.'),
                () => w.removeTx(existing['id'])));
    if (r == null) return;
    try {
      final v = amount(r['amt']);
      if (v <= 0 || !validDate(r['date'])) {
        throw StateError(tr('راجع المبلغ والتاريخ', 'Check amount and date'));
      }
      await change(() {
        final t = {
          ...?existing,
          'id': existing?['id'] ?? id(),
          'type': r['type'],
          'amt': v,
          'cur': w.account(r['acc'])!['cur'],
          'av': v,
          'acc': r['acc'],
          'to': r['type'] == 'tr' ? r['to'] : '',
          'amt2': r['type'] == 'tr' && r['amt2'] != '' ? amount(r['amt2']) : 0,
          'cat': r['type'] == 'tr' ? '' : r['cat'],
          'date': r['date'],
          'tm': r['tm'],
          'note': r['note'],
          'incomeMonthOffset': int.parse(r['incomeMonthOffset'])
        };
        if (existing != null && existing['acc'] != r['acc']) {
          t.remove('x');
        }
        if (existing != null) {
          w.editTx(existing['id'], t, options: {
            'fee': r['fee'] == '' ? 0 : amount(r['fee']),
            if (debt != null) 'debtValue': amount(r['debtValue']),
            if (debt != null) 'who': r['who'],
            if (debt != null) 'due': r['due'],
            if (lot != null || sale != null)
              'grams': double.parse(asciiDigits(r['grams'])),
            if (lot != null) 'karat': double.parse(r['karat']),
            if (lot != null) 'goldName': r['goldName'],
            'updateRule': r['updateRule'] == '1',
            'prepaidPolicy': r['fundingPolicy'] ?? 'reject'
          });
          return;
        }
        w.putTx(t);
        if (w.account(t['acc'])?['type'] != 'pre') w.s['lastAcc'] = t['acc'];
        // The fee takes the transfer's account, date and time.
        if (r['type'] == 'tr') {
          w.setTransferFee(w.transactions.firstWhere((x) => x['id'] == t['id']),
              r['fee'] == '' ? 0 : amount(r['fee']));
        }
      });
    } catch (e) {
      message('$e', error: true);
    }
  }

  Widget heroTotal(String label, String amount) => Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
          border:
              Border(bottom: BorderSide(color: Colors.white.withValues(alpha: .19)))),
      child: Row(children: [
        Expanded(
            child: DisplayText(label,
                style: const TextStyle(
                    fontSize: 12, height: 1.55, color: Colors.white70))),
        ReferenceMoneyText(amount,
            style: const TextStyle(
                fontSize: 13,
                height: 1.55,
                fontWeight: FontWeight.w700,
                color: Colors.white))
      ]));

  Widget purposeTotal(String label, String amount) => Container(
      key: ValueKey('purpose-$label'),
      padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 10),
      decoration: BoxDecoration(
          color: ReferenceStyle.panel(context),
          borderRadius: BorderRadius.circular(10)),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        DisplayText(label,
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 11, color: ReferencePalette.of(context).muted)),
        ReferenceMoneyText(amount,
            textAlign: TextAlign.center,
            style: const TextStyle(
                fontSize: 14, height: 1.6, fontWeight: FontWeight.w800))
      ]));

  Widget dayLabel(String date, {FontWeight weight = FontWeight.w700}) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        DisplayText(referenceDayHeading(date),
            style: TextStyle(fontSize: 12, fontWeight: weight)),
        if (!en)
          DisplayText(referenceHijriDate(date, hindi: w.s['nfmt'] == 'hindi'),
              style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                  color: ReferencePalette.of(context)
                      .textSecondary
                      .withValues(alpha: .8),
                  height: 1.55))
      ]);

  String referenceDayHeading(String key) {
    final d = DateTime.parse(key);
    final value = en
        ? DateFormat('EEEE, d MMMM yyyy', 'en').format(d)
        : '${DateFormat.EEEE('ar').format(d)}، ${d.day} ${DateFormat.MMMM('ar').format(d)} ${d.year}';
    return !en && w.s['nfmt'] == 'hindi'
        ? value.replaceAllMapped(
            RegExp(r'\d'), (m) => '٠١٢٣٤٥٦٧٨٩'[int.parse(m[0]!)])
        : value;
  }

  Future<void> accountForm([Data? a]) async {
    if (a != null && ['pre', 'acr'].contains(a['type'])) {
      await prepaidAccountForm(a: a);
      return;
    }
    final r = await form(
        tr(a == null ? 'حساب جديد' : 'تعديل الحساب',
            a == null ? 'New account' : 'Edit account'),
        [
          field('name', 'اسم الحساب', 'Name', value: a?['name']),
          field('ic', 'الأيقونة أو البنك', 'Icon or bank',
              value: '${a?['ic'] ?? ''}'.isNotEmpty
                  ? a!['ic']
                  : '${a?['bk'] ?? ''}'.isNotEmpty
                      ? 'bank:${a!['bk']}'
                      : ''),
          field('icc', 'لون الأيقونة', 'Icon color',
              value: a?['icc'] ?? '',
              options: {
                '': tr('تلقائي', 'Automatic'),
                for (final c in [
                  '#ccfbf1',
                  '#dbeafe',
                  '#fef3c7',
                  '#fce7f3',
                  '#e2e8f0',
                  '#dcfce7',
                  '#ede9fe'
                ])
                  c: c
              }),
          field('type', 'نوع الحساب', 'Account type',
              value: a?['type'] ?? 'bank',
              options: {
                for (final t in ['bank', 'cash']) t: typeName(t)
              }),
          field('cur', 'العملة', 'Currency',
              value: a?['cur'] ?? w.base, options: currencyOptions()),
          field('open', 'الرصيد الافتتاحي', 'Opening balance',
              number: true, value: a == null ? '' : n(a['open']) / 100),
          field('pcat', 'تصنيف المصروف (للمقدم والمستحق)',
              'Expense category (prepaid / accrued)',
              value: a?['pcat'],
              options: {
                for (final c in w.list('cat').where((c) => c['t'] == 'out'))
                  c['n']: catName(c['n'])
              })
        ],
        onDelete: a == null ? null : () => deleteAccountEntry(a));
    if (r == null) return;
    if (r['name'] == '') {
      message(tr('أدخل اسم الحساب', 'Enter account name'));
      return;
    }
    var saved = false;
    try {
      // Left empty: the account starts from zero.
      final v = '${r['open']}'.trim().isEmpty
          ? 0.0
          : moneyRound(amount(r['open']), r['cur']);
      if (a != null) {
        final issue =
            accountEditIssue(w, a, {'cur': r['cur'], 'type': r['type']});
        if (issue != null) {
          message(tr(
              issue == 'reserved-currency'
                  ? 'ألغِ المبلغ المجنب للادخار قبل تغيير عملة الحساب'
                  : issue == 'opening-currency'
                      ? 'لا يمكن تغيير عملة حساب له رصيد افتتاحي غير صفري'
                      : issue == 'active-type'
                          ? 'لا يمكن تغيير نوع حساب له حركات أو حركات متكررة أو رصيد غير صفري'
                          : 'لا يمكن تغيير عملة حساب مرتبط بحركات أو حركات متكررة',
              'Currency or type cannot change while the account has activity, recurring rules, opening balance or reserved savings'));
          return;
        }
      }
      saved = await change(() {
        w.putAccount({
          ...?a,
          'id': a?['id'] ?? id(),
          'name': r['name'],
          'ic': cleanAccountSymbol(r['ic']),
          'bk': r['ic'].startsWith('bank:') ? r['ic'].substring(5) : '',
          'icc': cleanAccountColor(r['icc']),
          'type': r['type'],
          'cur': r['cur'],
          'open': v,
          'pcat': r['pcat']
        });
        final color = cleanAccountColor(r['icc']);
        if (color.isNotEmpty)
          w.s['accCols'] = <String>{
            color,
            ...List<String>.from(w.s['accCols'] ?? [])
                .map(cleanAccountColor)
                .where((c) => c.isNotEmpty)
          }.take(7).toList();
      });
    } catch (e) {
      message('$e', error: true);
    }
    // The account as it is now, not as it was before the edit.
    final account = a == null ? null : w.account(a['id']);
    if (account != null && saved && mounted) {
      await showModalBottomSheet(
          context: context,
          builder: (ctx) => SafeArea(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                ListTile(
                    title: DisplayText(tr(
                        account['arch'] == 1 ? 'إلغاء الأرشفة' : 'أرشفة الحساب',
                        account['arch'] == 1 ? 'Unarchive' : 'Archive')),
                    onTap: () {
                      Navigator.pop(ctx);
                      change(() {
                        account['arch'] = account['arch'] == 1 ? 0 : 1;
                        w.putAccount(account);
                      });
                    }),
                ListTile(
                    title: DisplayText(tr('حذف الحساب', 'Delete account'),
                        style: TextStyle(
                            color: ReferencePalette.of(context).expense)),
                    onTap: () async {
                      Navigator.pop(ctx);
                      if (w.transactions.any(
                          (t) => t['acc'] == account['id'] || t['to'] == account['id'])) {
                        message(tr('الحساب مرتبط بحركات؛ استخدم الأرشفة',
                            'Account has transactions; archive it instead'));
                        return;
                      }
                      if (await confirm(
                          tr('حذف الحساب؟', 'Delete account?'), account['name'])) {
                        await change(() => w.deleteRecord('accs', account['id']));
                        setState(() => detail = null);
                      }
                    })
              ])));
    }
  }

  Future<void> savingsForm(Data a) async {
    final full = w.savingsFull(a);
    final r = await form(tr('تخصيص مبلغ للادخار', 'Reserve savings'), [
      field('savingsMode', 'طريقة الادخار', 'Savings mode',
          options: {
            'amount': tr('مبلغ محدد', 'Fixed amount'),
            'full': tr('الحساب مدخر بالكامل', 'Whole account saved')
          },
          value: full ? 'full' : 'amount'),
      field('amt', 'المبلغ المدخر', 'Reserved amount',
          value: full || n(a['savingsReserve']) == 0
              ? ''
              : formatEntryValue(n(a['savingsReserve']) / 100),
          number: true),
      field('date', 'التاريخ', 'Date', value: today, type: 'date')
    ], initial: {
      'cur': a['cur']
    }, summary: (v) {
      final whole = v['savingsMode'] == 'full';
      double reserved = n(a['savingsReserve']);
      try {
        final raw = '${v['amt'] ?? ''}'.trim();
        reserved = whole
            ? max(0, w.balance(a))
            : raw.isEmpty
                ? 0
                : calculate(raw) * 100;
      } catch (_) {}
      Widget reserveRow(String label, double value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            Expanded(
                child:
                    DisplayText(label, style: const TextStyle(fontSize: 12))),
            Expanded(
                child: ReferenceMoneyText(money(value, a['cur']),
                    textAlign: TextAlign.end,
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w700))),
          ]));
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          EntryGlyph(a, size: 18),
          const SizedBox(width: 6),
          Text('${a['name']}',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700))
        ]),
        reserveRow(tr('الرصيد الفعلي', 'Actual balance'), w.balance(a)),
        reserveRow(tr('المبلغ المجنب للادخار', 'Reserved savings'), reserved),
        reserveRow(tr('المتاح بعد التجنيب', 'Available after reserve'),
            w.balance(a) - reserved),
        DisplayText(
            whole
                ? tr('كل رصيد الحساب يُعد مدخرًا، ويتبع الرصيد تلقائيًا إذا زاد أو نقص. لا يغيّر ذلك رصيد الحساب ولا ينشئ حركات.',
                    'The whole balance counts as savings and follows it as it changes. The balance is not changed and no transactions are created.')
                : tr('لا يغيّر التجنيب رصيد الحساب ولا ينشئ حركات. اترك المبلغ فارغًا أو ضع صفرًا لإلغاء التجنيب.',
                    'Reserving savings does not change the balance or create transactions. Leave the amount blank or enter zero to cancel.'),
            style: TextStyle(
                fontSize: 11,
                height: 1.4,
                color: ReferencePalette.of(context).muted))
      ]);
    });
    if (r != null) {
      try {
        final whole = r['savingsMode'] == 'full';
        final raw = '${r['amt'] ?? ''}'.trim();
        final v = whole ? 0.0 : amount(raw.isEmpty ? '0' : raw);
        await change(() => w.setSavings(a, v, r['date'], full: whole));
      } catch (e) {
        message('$e', error: true);
      }
    }
  }

  Future<void> goalDistribution({String? focus}) async {
    final pools = w.savingsPools();
    var draft = w
        .list('goals')
        .map((g) => {
              'id': g['id'],
              'on': w.goalLinked(g),
              'share': n(g['allocationShare']).round(),
              'source': w.goalSource(g)
            })
        .toList();
    // Shares already used by the linked goals of a source.
    int usedBy(List<Data> rows, String source, {Object? except}) => rows
        .where((r) =>
            r['on'] == true && r['source'] == source && r['id'] != except)
        .fold(0, (v, r) => v + n(r['share']).toInt());
    // The most a goal can have without lowering any other goal.
    int room(List<Data> rows, Data row) {
      final source = '${row['source']}',
          allowed = w.goalShareBudget(
                  w.goalDistribution([
                    for (final r in rows)
                      r['id'] == row['id'] ? {...r, 'share': 0} : r
                  ]),
                  source) ??
              0;
      return max(0, allowed - usedBy(rows, source, except: row['id']));
    }

    if (focus != null) {
      final row = draft.firstWhere((r) => r['id'] == focus);
      if (row['on'] != true) {
        row['on'] = true;
        row['share'] = 0;
        row['share'] = room(draft, row);
      }
    }
    final colors = ReferencePalette.of(context);
    String sourceLabel(String source) => switch (source) {
          'cash' => tr('نقدي', 'Cash'),
          'gold' => tr('ذهب', 'Gold'),
          _ => tr('الكل', 'All')
        };
    await showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        // Closed by dragging down from anywhere, like the other sheets: the
        // list drives the sheet, which closes when pulled below its top.
        showDragHandle: true,
        builder: (_) => DraggableScrollableSheet(
            expand: false,
            initialChildSize: .9,
            maxChildSize: .9,
            minChildSize: 0,
            snap: true,
            builder: (ctx, scroller) =>
                StatefulBuilder(builder: (ctx, update) {
              Data? capacity;
              String? error;
              try {
                capacity = w.goalCapacity(w.goalDistribution(draft));
              } catch (e) {
                error = cleanError(e, english: en);
              }
              void setShare(Data r, int share) =>
                  update(() => draft = w.goalRebalance(draft, r['id'], share));
              void distribute() {
                final active = draft.where((r) => r['on'] == true).toList();
                if (active.isEmpty) {
                  message(tr('اختر هدفًا واحدًا على الأقل',
                      'Select at least one goal'));
                  return;
                }
                // Each source is split equally among its own goals: cash and
                // gold first, then all savings takes what is left.
                var rows = [
                  for (final r in draft) {...r, 'share': 0}
                ];
                for (final source in ['cash', 'gold', 'all']) {
                  final members = rows
                      .where((r) => r['on'] == true && r['source'] == source)
                      .toList();
                  if (members.isEmpty) continue;
                  final allowed =
                      w.goalShareBudget(w.goalDistribution(rows), source) ?? 0,
                      each = allowed ~/ members.length,
                      extra = allowed - each * members.length;
                  for (var i = 0; i < members.length; i++) {
                    members[i]['share'] = each + (i < extra ? 1 : 0);
                  }
                }
                update(() => draft = rows);
              }

              Widget pool(String source) => Expanded(
                  child: Container(
                      padding: const EdgeInsets.symmetric(
                          vertical: 8, horizontal: 8),
                      decoration: BoxDecoration(
                          color: colors.panel,
                          borderRadius: BorderRadius.circular(10)),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            DisplayText(
                                Wallet.goalSourceName(source, english: en),
                                style: TextStyle(
                                    fontSize: 11, color: colors.muted)),
                            const SizedBox(height: 2),
                            ReferenceMoneyText(
                                pools[source] == null
                                    ? tr('غير معروف', 'Unknown')
                                    : n(pools[source]) == 0
                                        ? tr('لا يوجد', 'None')
                                        : money(pools[source]),
                                style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800))
                          ])));

              Widget goalRow(Data r) {
                final g =
                    w.list('goals').firstWhere((g) => g['id'] == r['id']);
                final on = r['on'] == true,
                    share = n(r['share']).round(),
                    // Savings of its source that no goal uses yet.
                    unused = on ? max(0, room(draft, r) - share) : 0,
                    allocated = (capacity?['allocations'] as Map?)?[r['id']];
                return Container(
                    key: ValueKey('goal-row-${r['id']}'),
                    margin: const EdgeInsets.only(top: 10),
                    padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
                    decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: on
                                ? colors.primary.withValues(alpha: .45)
                                : ReferenceStyle.line(context))),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          CheckboxListTile(
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                              title: Text('${g['name']}',
                                  style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700)),
                              subtitle: DisplayText(
                                  '${tr('المستهدف', 'Target')}: ${money(g['target'], g['cur'])}'),
                              value: on,
                              onChanged: (v) => update(() {
                                    r['on'] = v == true;
                                    if (v == true) {
                                      r['share'] = 0;
                                      draft = w.goalRebalance(
                                          draft, r['id'], room(draft, r));
                                    } else {
                                      r['share'] = 0;
                                    }
                                  })),
                          if (on) ...[
                            Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  DisplayText(tr('يُموَّل من:', 'Funded by:'),
                                      style: TextStyle(
                                          fontSize: 12, color: colors.muted)),
                                  for (final source in ['cash', 'gold', 'all'])
                                    ChoiceChip(
                                        key: ValueKey(
                                            'goal-source-${r['id']}-$source'),
                                        visualDensity: VisualDensity.compact,
                                        label: Text(sourceLabel(source)),
                                        selected: r['source'] == source,
                                        onSelected: (_) => update(() {
                                              if (r['source'] == source) {
                                                return;
                                              }
                                              r['source'] = source;
                                              r['share'] = 0;
                                              draft = w.goalRebalance(draft,
                                                  r['id'], room(draft, r));
                                            }))
                                ]),
                            const SizedBox(height: 8),
                            Row(children: [
                              DisplayText(sharePercent(share),
                                  key: ValueKey('goal-share-${r['id']}'),
                                  style: TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w800,
                                      color: colors.primary)),
                              const SizedBox(width: 6),
                              Expanded(
                                  child: DisplayText(
                                      '${tr('من', 'of')} ${Wallet.goalSourceName('${r['source']}', english: en)}',
                                      style: TextStyle(
                                          fontSize: 12, color: colors.muted))),
                              if (allocated != null)
                                ReferenceMoneyText(money(allocated),
                                    style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800)),
                            ]),
                            Slider(
                                key: ValueKey('goal-slider-${r['id']}'),
                                value: share.clamp(0, 10000) / 100,
                                min: 0,
                                max: 100,
                                divisions: 100,
                                label: sharePercent(share),
                                onChanged: (v) =>
                                    setShare(r, (v * 100).round())),
                            if (unused > 0)
                              Row(children: [
                                Expanded(
                                    child: DisplayText(
                                        '${tr('غير مستخدم من هذا المصدر', 'Unused in this source')}: ${sharePercent(unused)}',
                                        style: TextStyle(
                                            fontSize: 11,
                                            color: colors.muted))),
                                TextButton(
                                    onPressed: () =>
                                        setShare(r, share + unused),
                                    child: DisplayText(
                                        tr('+ أضفه لهذا الهدف',
                                            '+ Add to this goal')))
                              ])
                          ]
                        ]));
              }

              final excess = n(capacity?['excess']);
              return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                            child: ListView(
                                controller: scroller,
                                padding:
                                    const EdgeInsets.fromLTRB(16, 0, 16, 12),
                                children: [
                              Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: DisplayText(
                                      tr('ربط المدخرات وتوزيعها',
                                          'Link and distribute savings'),
                                      style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w800))),
                              Row(children: [
                                pool('cash'),
                                const SizedBox(width: 6),
                                pool('gold'),
                                const SizedBox(width: 6),
                                pool('all')
                              ]),
                              const SizedBox(height: 6),
                              DisplayText(
                                  tr('حرّك الشريط لتحديد نسبة كل هدف من المدخرات التي يُموَّل منها. إذا تجاوزت الأهداف معًا المدخرات تنخفض الأهداف الأخرى تلقائيًا. لا تُنقل أموال بين الحسابات.',
                                      'Slide to set each goal\'s share of the savings it is funded by. If the goals together would exceed the savings, the others go down automatically. No money moves between accounts.'),
                                  style: TextStyle(
                                      fontSize: 11,
                                      height: 1.5,
                                      color: colors.muted)),
                              for (final r in draft) goalRow(r)
                            ])),
                        // Only a problem is reported here.
                        if (error != null || excess > 0)
                          Padding(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                              child: DisplayText(
                                  error ??
                                      '⚠️ ${tr('التخصيصات تتجاوز المدخرات بمقدار', 'Allocations exceed savings by')} ${money(excess)}',
                                  style: TextStyle(
                                      fontSize: 11.5,
                                      height: 1.5,
                                      color: colors.expense))),
                        EntryFooter(
                            child: Row(children: [
                          Expanded(
                              child: TextButton(
                                  onPressed: distribute,
                                  child: DisplayText(
                                      tr('تقسيم بالتساوي', 'Split equally')))),
                          Expanded(
                              child: FilledButton(
                                  onPressed: () async {
                                    try {
                                      final next = w.goalDistribution(draft);
                                      if (await change(
                                              () => w.commitGoals(next)) &&
                                          ctx.mounted) Navigator.pop(ctx);
                                    } catch (e) {
                                      message('$e', error: true);
                                    }
                                  },
                                  child: DisplayText(tr('حفظ', 'Save'))))
                        ]))
                      ]);
            })));
  }

  Future<String?> entryCommit(void Function() action) async {
    try {
      return await change(action)
          ? null
          : tr('تعذر الحفظ، راجع البيانات', 'Unable to save; review the data');
    } catch (e) {
      return '$e';
    }
  }

  Future<void> openReferenceEntry(
      EntryKind kind, Future<String?> Function(Data) commit,
      {Data? initial, Data? lot, VoidCallback? manageGoal}) async {
    await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: false,
        enableDrag: false,
        backgroundColor: Colors.transparent,
        builder: (ctx) => ReferenceEntrySheet(
            kind: kind,
            wallet: () => w,
            initial: initial,
            lot: lot,
            month: month,
            english: en,
            currencies: currencyOptions(),
            categoryName: catName,
            money: (v, c) => fmt(n(v), c),
            calculator: (initial) async => null,
            inlineCalculator: true,
            commit: commit,
            newCategory: () => categoryForm(null, 'out'),
            manageGoal: manageGoal));
  }

  Future<void> goalForm([Data? g]) async {
    await openReferenceEntry(EntryKind.goal, (r) async {
      if (r['__delete'] == true) {
        if (!await confirm(tr('حذف الهدف؟', 'Delete goal?'),
            tr('سيتم حذف هذا الهدف من قائمة الأهداف.', 'Remove this goal?')))
          return tr('لم يُحذف الهدف', 'Goal retained');
        return entryCommit(() => w.deleteRecord('goals', '${g!['id']}'));
      }
      return entryCommit(() {
        final saved = g != null && w.goalLinked(g)
            ? w.goalSaved(g)
            : entryAmount(r['saved'].isEmpty ? '0' : r['saved'], r['cur']);
        if (saved == null)
          throw StateError(tr('أكمل أسعار الصرف', 'Complete exchange rates'));
        final row = {
          ...?g,
          'name': r['name'],
          'cur': r['cur'],
          'date': r['date'],
          'note': r['note'],
          if ('${r['ic'] ?? ''}'.isNotEmpty) 'ic': r['ic'],
          'id': g?['id'] ?? id(),
          'target': entryAmount(r['target'], r['cur']),
          'saved': g != null && w.goalLinked(g)
              ? w.convert(n(saved), g['cur'], r['cur'])
              : saved
        }..remove('__delete');
        if ('${r['ic'] ?? ''}'.isEmpty) row.remove('ic');
        w.commitGoals(w.goalsWith(row));
      });
    },
        initial: g,
        manageGoal: g == null
            ? null
            : () {
                Navigator.pop(context);
                goalDistribution(focus: g['id']);
              });
  }

  Future<void> allocateForm(Data g) async {
    if (w.goalLinked(g)) {
      await goalDistribution(focus: g['id']);
      return;
    }
    await openReferenceEntry(
        EntryKind.allocation,
        (r) => entryCommit(() =>
            w.allocateGoal(g, goalEntryAllocation(w, g, r['amt'], r['sign']))),
        initial: g, manageGoal: () {
      Navigator.pop(context);
      goalDistribution(focus: g['id']);
    });
  }

  Future<void> manualGoldPrice() async {
    final rate = w.availableRate(w.base);
    if (rate == null || rate <= 0) {
      message(tr('حدّد سعر الصرف أولًا', 'Set the exchange rate first'));
      return;
    }
    final r = await form(tr('سعر جرام الذهب عيار 24', 'Price per 24K gram'), [
      field('price', '${symbol(w.base)} / جرام', '${w.base} / gram',
          number: true,
          value: n(w.s['gold']?['p']) > 0 ? n(w.s['gold']['p']) * rate : '')
    ]);
    if (r == null) return;
    try {
      final value = amount(r['price']) / 100;
      if (value <= 0)
        throw StateError(tr('أدخل سعرًا صحيحًا', 'Enter a valid price'));
      await change(() {
        final now = walletClock().millisecondsSinceEpoch;
        w.s['gold'] = {
          'c': 'USD',
          'p': value / rate,
          'ts': now,
          'source': 'manual'
        };
        w.s['upd'] = now;
        w.s['src'] = en ? 'Manual' : 'يدوي';
      });
    } catch (e) {
      message('$e', error: true);
    }
  }

  String goldLotName(Data lot) => '${lot['n'] ?? ''}'.trim().isEmpty
      ? tr('قطعة ذهب', 'Gold lot')
      : '${lot['n']}';

  String goldKarat = 'all';
  List<Widget> goldLotDetails(Data selected) {
    final accounts = w.accounts.where((a) => a['type'] == 'gold').toList();
    return [
      card([
        heading('محفظة الذهب', 'Gold portfolio', add: () => goldBuyForm()),
        kv(tr('الوزن الصافي عيار 24', '24K equivalent weight'),
            '${accounts.fold(0.0, (v, a) => v + w.grams(a)).toStringAsFixed(3)} ${tr('جم', 'g')}'),
        kv(tr('القيمة الحالية', 'Current value'),
            safeMoney(() => accounts.fold(0.0, (v, a) => v + w.goldValue(a)))),
        TextButton.icon(
            onPressed: goldAnalysis,
            icon: const Icon(Icons.travel_explore),
            label: DisplayText(tr('تحليل الذهب', 'Gold analysis')))
      ]),
      for (final a in accounts)
        for (final lot
            in rows(a['lots']).where((l) => l['id'] == selected['id']))
          ...goldDetailCards(lot)
    ];
  }

  Future<void> goldBuyForm() async => openReferenceEntry(
      EntryKind.gold, (r) => entryCommit(() => w.saveGoldEntry(r)));
  Future<void> goldSellForm(Data lot, {Data? sale}) async {
    if (accountOptions(cashOnly: true).isEmpty) {
      message(tr('أضف حساب استلام أولًا', 'Add a receiving account'));
      return;
    }
    await openReferenceEntry(EntryKind.sale, (r) async {
      if (r['__delete'] == true) {
        if (!await confirm(
            tr('حذف البيع؟', 'Delete sale?'),
            tr('سيتم حذف البيع والحركة المرتبطة.',
                'Remove the sale and its linked entry?')))
          return tr('لم يُحذف البيع', 'Sale retained');
        return entryCommit(() => w.deleteGoldSale('${sale!['id']}'));
      }
      return entryCommit(() => w.recordGoldSale(
          '${lot['id']}',
          {
            'g': amount(r['g']) / 100,
            'amt': entryAmount(r['amt'], w.account(r['acc'])!['cur']),
            'acc': r['acc'],
            'date': r['date'],
            'note': r['note']
          },
          saleId: '${sale?['id'] ?? ''}'));
    }, initial: sale, lot: lot);
  }

  Future<void> goldEdit(Data lot) async {
    await openReferenceEntry(EntryKind.gold, (r) async {
      if (r['__delete'] == true) {
        if (!await confirm(
            tr('حذف عملية الشراء؟', 'Delete purchase?'),
            tr('سيتم حذف الشراء ومبيعاته والحركات المرتبطة.',
                'Remove the purchase, its sales and linked entries?')))
          return tr('لم تُحذف القطعة', 'Lot retained');
        return entryCommit(() => w.deleteGoldEntry('${lot['id']}'));
      }
      return entryCommit(() => w.saveGoldEntry(r, existing: lot));
    }, initial: lot);
    final exists =
        w.accounts.any((a) => rows(a['lots']).any((l) => l['id'] == lot['id']));
    if (!exists && mounted && Navigator.canPop(context)) Navigator.pop(context);
  }

  Future<void> goldAnalysis() async {
    await Navigator.push(
        context,
        MaterialPageRoute(
            builder: (c) => GoldScreen(
                wallet: w,
                storage: widget.app.storage,
                mutate: widget.app.mutate,
                navigation: ReferenceNavigation(
                    index: 0,
                    english: en,
                    onAdd: () => transactionForm(),
                    onVoice: voiceInput,
                    onChanged: (i) {
                      Navigator.of(context).popUntil((r) => r.isFirst);
                      refreshView(() => tab = i);
                    }))));
  }

  Future<void> budgetForm([Data? b]) async {
    await openReferenceEntry(EntryKind.budget, (r) async {
      if (r['__delete'] == true) {
        if (!await confirm(tr('حذف البند؟', 'Delete budget item?'),
            tr('سيُحذف البند من الموازنة.', 'Remove this budget item?')))
          return tr('لم يُحذف البند', 'Item retained');
        return entryCommit(() => w.deleteRecord('bud', '${b!['id']}'));
      }
      return entryCommit(() {
        if (w
            .list('bud')
            .any((x) => x['id'] != b?['id'] && x['cat'] == r['cat']))
          throw StateError(
              tr('يوجد بند لهذا التصنيف', 'Category already has a budget'));
        w.upsert('bud', {
          ...?b,
          'id': b?['id'] ?? id(),
          'cat': r['cat'],
          'amt': entryAmount(r['amt'], r['cur']),
          'cur': r['cur'],
          'per': r['per'],
          'fixed': r['per'] == 'm' && r['fixed'] == true
        });
      });
    }, initial: b);
  }

  void drillTransactions(
      {String type = 'all',
      String category = '',
      String? from,
      String? to,
      String? transactionId}) {
    final range = selectedRange(report: true);
    if (from != null && from.length == 7) {
      to = dateKey(DateTime(int.parse(from.substring(0, 4)),
          int.parse(from.substring(5)) + 1, 0));
      from = '$from-01';
    }
    if (from != null && from.length == 4) {
      to = '$from-12-31';
      from = '$from-01-01';
    }
    refreshView(() {
      tab = 1;
      detail = null;
      filter = type;
      query = '';
      accFilter = '';
      txOptions = {
        'period': 'c',
        'from': from ?? range['from'],
        'to': to ?? range['to'],
        'accs': List<String>.from(reportOptions['accs'] ?? []),
        'cats': List<String>.from(reportOptions['cats'] ?? []),
        'curs': List<String>.from(reportOptions['curs'] ?? []),
        'cat': category,
        'future': false,
        'archived': reportOptions['archived'] != false,
        'regular': 1,
        'incomePeriod': 1,
        if (transactionId != null) 'txid': transactionId
      };
    });
  }

  void budgetTransactions(String category) => refreshView(() {
        tab = 1;
        detail = null;
        filter = 'out';
        query = '';
        accFilter = '';
        txOptions = {
          'period': 'c',
          'from': '$month-01',
          'to': dateKey(DateTime(int.parse(month.substring(0, 4)),
              int.parse(month.substring(5)) + 1, 0)),
          'cat': category,
          'regular': 1,
          'future': false,
          // Prepaid installments that are due count in the item's actual,
          // so its transactions list shows them too.
          'archived': true
        };
      });

  Widget reportHeading(String label) => Container(
      alignment: AlignmentDirectional.centerStart,
      padding: const EdgeInsets.only(bottom: 10),
      child: DisplayText(label,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)));
  Widget menu(IconData icon, String ar, String eng, VoidCallback cb) =>
      ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(icon, color: ReferencePalette.of(context).primary),
          title: DisplayText(tr(ar, eng)),
          trailing: const Icon(Icons.chevron_right),
          onTap: cb);
  Future<void> openPage(String title, List<Widget> children) async {
    await Navigator.push(
        context,
        MaterialPageRoute(
            builder: (ctx) => ScrollingPageScaffold(
                appBar: AppBar(primary: false, title: DisplayText(title)),
                padding: const EdgeInsets.all(14),
                children: children)));
    if (mounted) setState(() {});
  }

  Future<void> openDynamic(String title, List<Widget> Function() build,
      {ValueChanged<double>? onSwipe, int navigationIndex = 5}) async {
    await Navigator.push(
        context,
        MaterialPageRoute(
            builder: (ctx) => DynamicPage(
                title: title,
                // Same read cache as the main tabs.
                build: () => w.readScope(build),
                onSwipe: onSwipe,
                revision: widget.app.revision,
                navigation: () => ReferenceNavigation(
                    index: navigationIndex,
                    english: en,
                    onAdd: () => transactionForm(),
                    onVoice: voiceInput,
                    onChanged: (i) {
                      Navigator.of(context).popUntil((r) => r.isFirst);
                      refreshView(() {
                        tab = i;
                        detail = null;
                        if (i == 4) reportTab = 0;
                      });
                    }))));
    if (mounted) setState(() {});
  }

  Widget debtTile(Data d, {bool report = false}) => KeyedSubtree(
      key: ValueKey('row-debt-${d['id']}-$report'),
      child: _debtTile(d, report: report));
  Widget _debtTile(Data d, {bool report = false}) => ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(d['dir'] == 'out' ? Icons.south_west : Icons.north_east,
          size: 22,
          color: d['dir'] == 'out'
              ? ReferencePalette.of(context).income
              : ReferencePalette.of(context).expense),
      title: Text('${d['who']}',
          style: TextStyle(
              fontSize: report ? 13 : 14,
              fontWeight: report ? FontWeight.w800 : FontWeight.w700)),
      subtitle: DisplayText(
          [
            d['dir'] == 'out' ? tr('لي عنده', 'Receivable') : tr('عليّ', 'Payable'),
            if (validDate(d['due'])) showDate(d['due'])
          ].join(' · ')),
      trailing: ReferenceMoneyText(fmt(w.debtLeftAt(d, today), d['cur']),
          style: TextStyle(
              fontSize: report ? 13 : 14,
              fontWeight: report ? FontWeight.w800 : FontWeight.w700,
              color: d['dir'] == 'out'
                  ? ReferencePalette.of(context).income
                  : ReferencePalette.of(context).expense)),
      onTap: () => openDebtPage(d));
  Future<void> debtForm([Data? d]) async {
    final r = await form(
        tr(d == null ? 'إضافة حق أو التزام' : 'تعديل حق أو التزام',
            d == null ? 'Add receivable or payable' : 'Edit receivable or payable'),
        [
          field('who', 'اسم الشخص', 'Person', value: d?['who']),
          field('dir', 'الاتجاه', 'Direction',
              value: d?['dir'] ?? 'out',
              options: {
                'out': tr('سلّفته (لي عنده)', 'Lent (receivable)'),
                'in': tr('استلفت (عليّ)', 'Borrowed (payable)')
              }),
          field('amt', 'مبلغ الدين', 'Debt amount',
              number: true, value: d == null ? '' : n(d['amt']) / 100),
          field('cur', 'العملة', 'Currency',
              value: d?['cur'] ?? w.base, options: currencyOptions()),
          // Only a new one can also record the money moving.
          if (d == null)
            field('acc', 'الحساب', 'Account', options: {
              '': tr('دون حركة مالية', 'No cash transaction'),
              ...accountOptions(cashOnly: true)
            }),

          field('due', 'تاريخ الاستحقاق', 'Due date',
              value: d?['due'] ?? '', type: 'date'),
          field('note', 'ملاحظة', 'Note', value: d?['note']),
          field('inst', 'السداد', 'Repayment',
              value: d != null && w.debtPlan(d) != null ? '1' : '0',
              options: {
                '0': tr('دفعة واحدة', 'Single payment'),
                '1': tr('على أقساط', 'In installments')
              }),
          field('count', 'عدد الأقساط', 'Installments',
              number: true,
              value: d == null ? '' : (w.debtPlan(d)?['n'] ?? '')),

          field('first', 'تاريخ أول قسط (اختياري)',
              'First installment date (optional)',
              type: 'date',
              value: d == null ? '' : (w.debtPlan(d)?['start'] ?? '')),
          field('every', 'التكرار', 'Frequency',
              value: d == null ? 'm' : (w.debtPlan(d)?['every'] ?? 'm'),
              options: {
                'w': tr('أسبوعيًا', 'Weekly'),
                'm': tr('شهريًا', 'Monthly'),
                'q': tr('كل 3 أشهر', 'Every 3 months')
              }),
        ],
        onDelete: d == null
            ? null
            : () => deleteEntry(
                    tr('حذف الدين وحركاته؟',
                        'Delete debt and linked transactions?'),
                    '${d['who']}', () {
                  w.s['tx'] = w.transactions
                      .where((t) => t['debtId'] != d['id'])
                      .toList();
                  w.deleteRecord('debts', d['id']);
                }));
    if (r == null) return;
    try {
      final amt = moneyRound(amount(r['amt']), r['cur']);
      if (amt <= 0 || r['who'] == '') {
        throw StateError(tr('راجع الاسم والمبلغ', 'Check name and amount'));
      }
      // A new debt starts today; the first installment falls one period
      // (week, month or 3 months) later. Editing keeps an existing start
      // unless the frequency changes.
      final debtDate = '${d?['date'] ?? today}';
      final oldPlan = d == null ? null : w.debtPlan(d);
      // The first installment falls on the chosen date; with none, an
      // existing plan keeps its start (unless the frequency changes) and a
      // new one starts one period after today.
      final plan = w.debtPlanFrom({
        ...r,
        'first': '${r['first'] ?? ''}'.isNotEmpty
            ? r['first']
            : oldPlan != null && oldPlan['every'] == r['every']
                ? oldPlan['start']
                : ''
      }, debtDate);
      final values = {...r}
        ..removeWhere((k, _) => ['inst', 'count', 'first', 'every'].contains(k));
      if (plan != null) {
        values['due'] = addDebtPeriods('${plan['start']}', '${plan['every']}',
            n(plan['n']).toInt() - 1);
      }
      await change(() {
        final did = d?['id'] ?? id();
        if (d != null) {
          // Earlier unrecorded repayments are kept as they are; a currency
          // change converts the history at the wallet's current rates.
          w.editDebt(did, {
            ...d,
            ...values,
            'amt': amt,
            'unlinked': w.debtUnlinked(d),
            'factor': r['cur'] == d['cur']
                ? 1
                : w.rate('${r['cur']}') / w.rate('${d['cur']}')
          });
        } else {
          w.newDebt({...values, 'id': did, 'amt': amt, 'date': today}, r['acc']);
        }
        final saved = w.list('debts').firstWhere((x) => x['id'] == did);
        if (plan == null) {
          saved.remove('plan');
        } else {
          saved['plan'] = plan;
        }
        w.upsert('debts', saved);
      });
    } catch (e) {
      message('$e', error: true);
    }
  }

  Future<void> externalPaymentForm(Data d, Data p) async {
    final r = await form(
        tr('تعديل دفعة خارج المحفظة', 'Edit external repayment'),
        [
          field('amt', 'المبلغ', 'Amount',
              number: true, value: n(p['amt']) / 100),
          field('date', 'التاريخ', 'Date', type: 'date', value: p['date']),
          field('note', 'ملاحظة', 'Note', value: p['note'])
        ],
        initial: {'cur': d['cur']},
        onDelete: () => deleteEntry(
            tr('حذف الدفعة؟', 'Delete repayment?'),
            tr('سيُعاد مبلغها إلى المتبقي على الدين.',
                'The amount returns to the remaining debt.'),
            () => w.updateExternalPayment(d['id'], p['id'], null)));
    if (r != null) {
      await change(() => w.updateExternalPayment(
          d['id'],
          p['id'],
          {...r, 'amt': moneyRound(amount(r['amt']), d['cur'])}));
    }
  }

  List<Widget> recurringPage() => referenceRecurring();

  Future<void> recurringForm([Data? existing]) async {
    if (accountOptions(cashOnly: true).isEmpty) {
      message(tr('أضف حسابًا أولًا', 'Add an account first'));
      return;
    }
    final r = await form(
        tr('حركة متكررة', 'Recurring transaction'),
        [
          field('type', 'نوع الحركة', 'Type',
              options: {
                'in': typeName('in'),
                'out': typeName('out'),
                'tr': typeName('tr')
              },
              value: existing?['type'] ?? 'out'),
          field('amt', 'المبلغ', 'Amount',
              number: true,
              value: existing == null ? '' : n(existing['amt']) / 100),
          field('acc', 'الحساب', 'Account',
              options: accountOptions(cashOnly: true, keep: [existing?['acc']]),
              value: existing?['acc']),
          field('to', 'إلى حساب', 'To account',
              options: {
                '': tr('لا يوجد', 'None'),
                ...accountOptions(cashOnly: true, keep: [existing?['to']])
              },
              value: existing?['to']),
          field('cat', 'التصنيف', 'Category',
              options: {for (final c in w.list('cat')) c['n']: catName(c['n'])},
              value: existing?['cat']),
          field('per', 'التكرار', 'Repeat',
              options: {
                'd': tr('يومي', 'Daily'),
                'w': tr('أسبوعي', 'Weekly'),
                'm': tr('شهري', 'Monthly'),
                'y': tr('سنوي', 'Yearly')
              },
              value: existing?['per'] ?? 'm'),
          field('next', 'التنفيذ القادم', 'Next date',
              type: 'date', value: existing?['next'] ?? today),
          field('end', 'تاريخ الانتهاء (اختياري)', 'End date (optional)',
              type: 'date', value: existing?['end'] ?? ''),
          field('incomeMonthOffset', 'احتساب الإيراد', 'Income reporting month',
              options: {
                '0': tr('الشهر الحالي', 'Current month'),
                '1': tr('الشهر التالي', 'Next month')
              },
              value: '${existing?['incomeMonthOffset'] ?? 0}'),
          field('note', 'ملاحظة', 'Note', value: existing?['note'])
        ],
        onDelete: existing == null
            ? null
            : () => deleteEntry(
                tr('حذف قاعدة التكرار؟', 'Delete recurring rule?'),
                tr('ستبقى الحركات السابقة محفوظة.',
                    'Past transactions remain.'),
                () => w.deleteRecord('rec', existing['id'])));
    if (r == null) return;
    try {
      final v = moneyRound(amount(r['amt']), w.account(r['acc'])!['cur']);
      if (v <= 0) {
        throw StateError(tr('أدخل مبلغًا صحيحًا', 'Enter a valid amount'));
      }
      if (r['type'] == 'tr' && (r['to'] == '' || r['to'] == r['acc'])) {
        throw StateError(tr('اختر حسابًا آخر للتحويل إليه',
            'Choose another account to transfer to'));
      }
      await change(() {
        w.upsert('rec', {
          ...?existing,
          ...r,
          'id': existing?['id'] ?? id(),
          'amt': v,
          'to': r['type'] == 'tr' ? r['to'] : '',
          'cat': r['type'] == 'tr' ? '' : r['cat'],
          'cur': w.account(r['acc'])!['cur'],
          'on': existing?['on'] ?? 1,
          'incomeMonthOffset': int.parse(r['incomeMonthOffset']),
          // A new date moves the day of the month too; the same date keeps
          // it (a rule for the 31st shows 28 February as its next date).
          'day': n(existing?['day']) > 0 && r['next'] == existing?['next']
              ? existing!['day']
              : DateTime.parse(r['next']).day
        });
        w.processRecurring(validateSnapshot: w.validateFinancialIntegrity);
      });
    } catch (e) {
      message('$e', error: true);
    }
  }

  List<Widget> prepaidPage() => referencePrepaid();

  Future<void> prepaidAccountForm({Data? a, String kind = 'pre'}) async {
    final type = a?['type'] ?? kind, pre = type == 'pre';
    if (a == null &&
        !w.accounts.any((a) => a['type'] != 'gold' && a['arch'] != 1)) {
      message(tr('أضف حسابًا أولًا', 'Add an account first'));
      return;
    }
    final r = await form(
        tr(
            a == null
                ? (pre ? 'مصروف مقدم جديد' : 'مصروف مستحق جديد')
                : (pre ? 'تعديل مصروف مقدم' : 'تعديل مصروف مستحق'),
            a == null
                ? (pre ? 'New prepaid expense' : 'New accrued expense')
                : (pre ? 'Edit prepaid expense' : 'Edit accrued expense')),
        [
          field('name', 'اسم المصروف', 'Expense name', value: a?['name']),
          if (a == null) ...[
            field('amt', pre ? 'المبلغ المدفوع' : 'قيمة المصروف المستحق',
                pre ? 'Paid amount' : 'Accrued expense amount',
                number: true),
            field('cur', 'العملة', 'Currency',
                value: w.base, options: currencyOptions()),
            if (pre)
              {
                ...field('source', 'الحساب', 'Paid from',
                    options: accountOptions(cashOnly: true)),
                'sameCurrencyAs': 'cur'
              },
            field('date', 'تاريخ الإثبات', 'Recognition date',
                type: 'date', value: today)
          ],
          field('pcat', 'التصنيف', 'Category',
              value: a?['pcat'],
              options: {
                for (final c in w.list('cat').where((c) => c['t'] == 'out'))
                  '${c['n']}': catName('${c['n']}')
              }),
          field('note', 'الملاحظة', 'Note', value: a?['pn']),
          if (pre && a == null) ...[
            field('plan', 'إثبات المصروف شهريًا', 'Monthly expense recognition',
                value: '0',
                options: {'0': tr('لا', 'No'), '1': tr('نعم', 'Yes')}),
            field('months', 'عدد الأشهر', 'Number of months',
                number: true, value: '12'),
            field('start', 'تاريخ أول استهلاك', 'First consumption date',
                type: 'date', value: today)
          ]
        ],
        onDelete: a == null ? null : () => deleteAccountEntry(a));
    if (r == null) return;
    try {
      if ('${r['name']}'.trim().isEmpty || '${r['pcat']}'.isEmpty)
        throw StateError(
            tr('أدخل الاسم والتصنيف', 'Enter a name and category'));
      if (a != null) {
        await change(() => w.putAccount(
            {...a, 'name': r['name'], 'pcat': r['pcat'], 'pn': r['note']}));
        return;
      }
      final value = moneyRound(amount(r['amt']), r['cur']),
          cur = r['cur'],
          source = pre ? w.account(r['source']) : null;
      if (value <= 0 ||
          !validDate(r['date']) ||
          pre &&
              (source == null ||
                  !w.liquid(source) ||
                  source['arch'] == 1 ||
                  source['cur'] != cur))
        throw StateError(tr('راجع المبلغ والتاريخ وحساب الخصم',
            'Check the amount, date and paying account'));
      if (pre &&
          r['plan'] == '1' &&
          (!validDate(r['start']) || '${r['start']}'.compareTo(r['date']) < 0))
        throw StateError(tr('أول استهلاك لا يسبق تاريخ إثبات المصروف المقدم',
            'First consumption cannot precede the prepaid funding date'));
      await change(() {
        final accountId = id();
        w.putAccount({
          'id': accountId,
          'name': r['name'],
          'type': type,
          'cur': cur,
          'open': 0,
          'pcat': r['pcat'],
          'pn': r['note']
        });
        w.putTx({
          'id': id(),
          'type': pre ? 'tr' : 'out',
          'amt': value,
          'av': value,
          'cur': cur,
          'acc': pre ? source!['id'] : accountId,
          'to': pre ? accountId : '',
          'amt2': pre ? value : 0,
          'cat': pre ? '' : r['pcat'],
          'date': r['date'],
          'note': r['note']
        });
        if (pre && r['plan'] == '1')
          w.createPlan(accountId, value, n(asciiDigits(r['months'])).toInt(),
              r['start']);
      });
    } catch (e) {
      message('$e', error: true);
    }
  }

  Future<void> prepaidFunding(Data a) async {
    if (accountOptions(cashOnly: true).isEmpty) return;
    final r = await form(
        a['type'] == 'pre'
            ? tr('دفعة جديدة للمصروف المقدم — ${a['name']}',
                'New prepaid payment — ${a['name']}')
            : tr('تسوية المصروف المستحق — ${a['name']}',
                'Settle accrued expense — ${a['name']}'),
        [
          field('amt', 'المبلغ', 'Amount', number: true),
          field('date', 'تاريخ العملية', 'Date', type: 'date', value: today),
          field('note', 'الملاحظة', 'Note'),
          field(
              'acc',
              a['type'] == 'pre' ? 'الخصم من' : 'السداد من',
              'Paid from',
              options: accountOptions(cashOnly: true))
        ],
        initial: {
          'cur': a['cur']
        });
    if (r == null) return;
    try {
      final v = moneyRound(amount(r['amt']), a['cur']);
      final source = w.account(r['acc'])!;
      final from = w.convert(v, a['cur'], source['cur']);
      await change(() => w.putTx({
            'id': id(),
            'type': 'tr',
            'amt': from,
            'av': from,
            'amt2': v,
            'acc': source['id'],
            'to': a['id'],
            'cur': source['cur'],
            'date': r['date'],
            'cat': '',
            'note': '${r['note']}'.isEmpty ? a['name'] : r['note']
          }));
    } catch (e) {
      message('$e', error: true);
    }
  }

  Future<void> expenseRecognition(Data a) async {
    final r = await form(
        a['type'] == 'pre'
            ? tr('استهلاك من المصروف المقدم — ${a['name']}',
                'Consume prepaid expense — ${a['name']}')
            : tr('إثبات استحقاق إضافي — ${a['name']}',
                'Additional accrual — ${a['name']}'),
        [
          field('amt', 'المبلغ', 'Amount', number: true),
          field('date', 'التاريخ', 'Date', type: 'date', value: today),
          field('note', 'ملاحظة', 'Note')
        ],
        initial: {
          'cur': a['cur']
        });
    if (r == null) return;
    try {
      final v = moneyRound(amount(r['amt']), a['cur']);
      if (a['type'] == 'pre' && v > w.balance(a, r['date'])) {
        throw StateError(tr('المبلغ يتجاوز رصيد المصروف المقدم',
            'Amount exceeds prepaid balance'));
      }
      await change(() => w.putTx({
            'id': id(),
            'type': 'out',
            'amt': v,
            'av': v,
            'acc': a['id'],
            'cur': a['cur'],
            'date': r['date'],
            'cat': a['pcat'] ?? 'أخرى',
            'note': r['note']
          }));
    } catch (e) {
      message('$e', error: true);
    }
  }

  Future<void> amortForm(Data a, {bool reschedule = false}) async {
    final r = await form(
        tr(
            reschedule ? 'جدولة الرصيد المتبقي' : 'جدول استهلاك المصروف المقدم',
            reschedule
                ? 'Schedule remaining balance'
                : 'Prepaid amortization plan'),
        [
          if (!reschedule)
            field('total', 'المبلغ الإجمالي', 'Total amount',
                number: true, value: max(0, w.balance(a)) / 100),
          field('months', 'عدد الأشهر', 'Number of months',
              number: true, value: '12'),
          field('start', 'تاريخ أول استهلاك', 'First consumption date',
              type: 'date', value: today)
        ]);
    if (r == null) return;
    await change(() => w.createPlan(
        a['id'],
        reschedule
            ? max(0, w.balance(a))
            : moneyRound(amount(r['total']), a['cur']),
        n(r['months']).toInt(),
        r['start'],
        reschedule: reschedule));
  }

  List<Widget> reconciliationPage() => referenceReconciliations();

  Future<void> reconcileForm(Data a, {Data? record}) async {
    final r = await form(
        tr('مطابقة الرصيد', 'Reconcile balance'),
        [
          field('acc', 'الحساب', 'Account',
              options: accountOptions(cashOnly: true, keep: [record?['acc']]),
              value: record?['acc'] ?? a['id']),
          field('actual', 'الرصيد الفعلي', 'Actual balance',
              number: true,
              value: record == null ? '' : n(record['actual']) / 100),
          field('date', 'تاريخ المطابقة', 'Reconciliation date',
              type: 'date', value: record?['date'] ?? today),
          field('note', 'ملاحظة', 'Note', value: record?['note'])
        ],
        initialFocus: 'actual',
        summary: (v) => ReconciliationPreview(
            wallet: w,
            values: v,
            recordId: record?['id'] ?? '',
            money: (value, cur) => fmt(value, cur),
            english: en),
        onDelete: record == null
            ? null
            : () => deleteEntry(
                tr('حذف سجل التسوية؟', 'Delete reconciliation?'),
                tr('سيُحذف السجل وحركة التسوية المرتبطة ويُعاد احتساب التسويات التالية.',
                    'Remove the count and linked entry; later counts are recalculated.'),
                () => w.deleteReconciliation(record['id'])));
    if (r != null)
      await change(() => w.saveReconciliation(
          r['acc'], amount(r['actual']), r['date'], r['note'],
          recordId: record?['id'] ?? ''));
  }

  List<Widget> tasksPage() => referenceTasks();

  Future<void> taskForm([Data? t]) async {
    final r = await form(
        tr('مهمة', 'Task'),
        [
          field('t', 'عنوان المهمة', 'Task title', value: t?['t']),
          field('due', 'تاريخ المهمة', 'Task date',
              value: t?['due'] ?? '', type: 'date'),
          field('tm', 'الوقت', 'Time', value: t?['tm'] ?? '', type: 'time'),
          field('n', 'تفاصيل', 'Details', value: t?['n'], multiline: true)
        ],
        saveAndAdd: t == null,
        onDelete: t == null
            ? null
            : () async {
                return deleteEntry(tr('حذف المهمة؟', 'Delete task?'),
                    '${t['t']}', () => w.deleteRecord('tasks', t['id']));
              });
    if (r == null) return;
    if (r['t'] == '') {
      message(tr('اكتب عنوان المهمة', 'Enter a task title'), error: true);
      return;
    }
    if ('${r['due']}'.isEmpty ||
        !RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch('${r['tm']}'))
      r['tm'] = '';
    r['t'] = '${r['t']}'.substring(0, min(200, '${r['t']}'.length));
    r['n'] = '${r['n']}'.substring(0, min(2000, '${r['n']}'.length));
    final again = r.remove('__addAnother') == true;
    final saved = await change(() => w.upsert('tasks', {
          ...?t,
          ...r,
          'id': t?['id'] ?? id(),
          'd': t?['d'] ?? 0,
          'ts': DateTime.now().millisecondsSinceEpoch
        }));
    if (saved && again && mounted) await taskForm();
  }

  void notesSwipe(double dx) {
    final step = (en ? dx < 0 : dx > 0) ? 1 : -1;
    if ((notesTab + step).clamp(0, 1) == notesTab) return;
    refreshView(() {
      notesTab = (notesTab + step).clamp(0, 1);
      noteSearch = '';
    });
  }

  List<Widget> notesHub() => [
        ReferenceSegments(
            labels: [
              DisplayText(tr('✅ المهام', '✅ Tasks')),
              DisplayText(tr('📝 الملاحظات', '📝 Notes'))
            ],
            selected: notesTab,
            onChanged: (i) => refreshView(() {
                  notesTab = i;
                  noteSearch = '';
                })),
        const SizedBox(height: 10),
        if (notesTab == 0) ...tasksPage() else ...notesPage()
      ];
  List<Widget> notesPage() => referenceNotes();

  Future<void> noteForm([Data? nt]) async {
    await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (_) => NoteEditor(
            note: nt,
            english: en,
            save: (value) => change(() => w.upsert('notes', value),
                undo: false, announce: false),
            remove: (nid) async {
              if (!await confirm(tr('حذف الملاحظة؟', 'Delete note?'),
                  tr('سيتم حذف الملاحظة نهائيًا.', 'Delete this note.'))) {
                return false;
              }
              return change(() => w.deleteRecord('notes', nid));
            }));
  }

  List<Widget> categoriesPage() => referenceCategories();

  Future<String?> categoryForm([Data? c, String? newType]) async {
    final r = await form(
        tr('التصنيف', 'Category'),
        [
          field('n', 'الاسم العربي', 'Arabic name', value: c?['n']),
          field('en', 'الاسم الإنجليزي', 'English name', value: c?['en']),
          field('i', 'الأيقونة', 'Emoji', value: c?['i'] ?? '📦'),
          field('t', 'نوع التصنيف', 'Type',
              value: c?['t'] ?? newType ?? categoryType,
              options: c == null
                  ? {'out': typeName('out'), 'in': typeName('in')}
                  : {'${c['t']}': typeName(c['t'])})
        ],
        onDelete: c == null
            ? null
            : () => deleteEntry(
                tr('حذف التصنيف؟', 'Delete category?'),
                tr('ستبقى الحركات السابقة محفوظة.',
                    'Past transactions remain.'),
                () => w.removeCategory(c)));
    if (r == null) return null;
    // One name is enough: the English one stands in for the Arabic.
    if (r['n'] == '') r['n'] = r['en'];
    if (r['n'] == '') {
      message(tr('اكتب اسم التصنيف', 'Enter a category name'), error: true);
      return null;
    }
    final saved = await change(() => w.saveCategory(r, c));
    return saved ? '${r['n']}' : null;
  }

  /// Alerts swiped away, hidden at once while the change is saved.
  final Set<String> swipedAlerts = {};

  List<Widget> notifications() {
    final list = w.visibleAlerts()
      ..removeWhere((a) => swipedAlerts.contains('${a['k']}'));
    final read = w.s['al']?['r'] ?? {};
    final rank = {'danger': 0, 'warn': 1, 'info': 2, 'ok': 3};
    list.sort((a, b) {
      final r =
          (read[a['k']] == 1 ? 1 : 0).compareTo(read[b['k']] == 1 ? 1 : 0);
      return r != 0 ? r : (rank[a['lv']] ?? 2).compareTo(rank[b['lv']] ?? 2);
    });
    return [
      if (list.isNotEmpty)
        // Mark all read at the start edge, clear all at the end edge.
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          TextButton(
              key: const ValueKey('alerts-mark-all'),
              style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 4)),
              onPressed: () => change(
                  () => w.markAlerts(list.map((a) => '${a['k']}')),
                  announce: false),
              child: DisplayText(tr('تعليم الكل كمقروء', 'Mark all read'))),
          TextButton(
              key: const ValueKey('alerts-clear-all'),
              style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 4)),
              onPressed: () async {
                if (await confirm(
                    tr('مسح كل التنبيهات؟', 'Clear all alerts?'),
                    tr('سيتم مسح كل التنبيهات الحالية.',
                        'Clear all current alerts.'))) {
                  await change(() => w.markAlerts(list.map((a) => '${a['k']}'),
                      dismiss: true));
                }
              },
              child: DisplayText(tr('مسح الكل', 'Clear all')))
        ]),
      if (list.isEmpty)
        ReferenceCard(
            child: DisplayText(tr('✅ لا توجد تنبيهات', '✅ No alerts'))),
      for (final a in list)
        // Swipe left or right to clear an alert, like the delete button.
        Dismissible(
            key: ValueKey('alert-${a['k']}'),
            direction: DismissDirection.horizontal,
            onDismissed: (_) {
              refreshView(() => swipedAlerts.add('${a['k']}'));
              change(() => w.markAlerts(['${a['k']}'], dismiss: true),
                  announce: false);
            },
            child: ReferenceCard(
            child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: DisplayText(a['ic'],
                    style: const TextStyle(
                        fontSize: 22, fontWeight: FontWeight.w400)),
                title: DisplayText(readableAlert('${a['x']}'),
                    style:
                        TextStyle(fontSize: 13.5, fontWeight: FontWeight.w400)),
                onTap: () async {
                  await change(() => w.markAlerts(['${a['k']}']),
                      undo: false, announce: false);
                  if (!mounted) return;
                  if (a['refresh'] == true) {
                    await refreshMarket();
                    return;
                  }
                  if (a['sp'] == 'notes') {
                    openDynamic(tr('المهام', 'Tasks'), tasksPage);
                    return;
                  }
                  if (a['sp'] == 'zakat') {
                    openZakat();
                    return;
                  }
                  if (a['sp'] == 'debt' || a['sp'] == 'pe') {
                    openDynamic(
                        a['sp'] == 'debt'
                            ? tr('الحقوق والالتزامات', 'Receivables & payables')
                            : tr('المقدم والمستحق', 'Prepaid and accrued'),
                        () => secondaryPage('${a['sp']}'));
                    return;
                  }
                  if (a['go'] == 'set') {
                    Navigator.of(context).popUntil((r) => r.isFirst);
                    showSettings();
                    return;
                  }
                  final nav = {'tx': 1, 'acc': 2, 'bud': 3, 'rep': 4, 'sav': 2};
                  if (nav.containsKey(a['go'])) {
                    Navigator.pop(context);
                    refreshView(() {
                      tab = nav[a['go']]!;
                      if (a['go'] == 'sav') accTab = 1;
                    });
                  }
                },
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (read[a['k']] != 1)
                    IconButton(
                        onPressed: () => change(
                            () => w.markAlerts(['${a['k']}']),
                            undo: false,
                            announce: false),
                        icon: const Icon(Icons.done)),
                  IconButton(
                      onPressed: () => change(
                          () => w.markAlerts(['${a['k']}'], dismiss: true)),
                      icon: const Icon(Icons.delete_outline))
                ]))))
    ];
  }

  List<Widget> settingsPage() => referenceSettings();

  List<Widget> paletteSettings() => referencePalettes();

  List<Widget> homeSettings() => referenceHomeSettings();

  List<Widget> currencySettings() => referenceCurrencies();

  List<Widget> voiceSettings() => referenceVoice();

  Future<void> manualRate([String? code]) async {
    final current = code == null ? null : w.availableRate(code);
    final r = await form(tr('تعديل الأسعار يدويًا', 'Set manual prices'), [
      field('cur', 'العملة', 'Currency',
          value: code ?? w.base, options: currencyOptions()),
      field('rate', 'عدد وحدات العملة لكل دولار', 'Currency units per USD',
          number: true, value: current ?? ''),
      field('gold', 'سعر جرام الذهب عيار 24 بالدولار (اختياري)',
          'USD per 24K gram (optional)',
          number: true)
    ]);
    if (r == null) return;
    try {
      final v = n(asciiDigits(r['rate']));
      if (v <= 0)
        throw StateError(
            tr('أدخل سعر صرف صحيحًا', 'Enter a valid exchange rate'));
      await change(() {
        w.s['rates'] = {...w.s['rates'], r['cur']: v, 'USD': 1};
        if (r['gold'] != '') {
          final p = n(asciiDigits(r['gold']));
          if (p <= 0)
            throw StateError(tr('أدخل سعر ذهب صحيحًا', 'Enter a valid gold price'));
          w.s['gold'] = {'c': 'USD', 'p': p, 'source': 'manual'};
        }
        w.s['src'] = tr('يدوي', 'Manual');
      });
    } catch (e) {
      message('$e', error: true);
    }
  }

  Future<bool> verifyPin() async {
    if (widget.app.security['hash'] == null) return true;
    final verified = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
            builder: (ctx) => LockScreen(
                security: widget.app.security,
                allowBiometrics: false,
                prompt: tr('تحقق من الرمز الحالي', 'Verify current PIN'),
                save: widget.app.setSecurity,
                onCancel: () => Navigator.pop(ctx, false),
                onUnlock: () async => Navigator.pop(ctx, true))));
    return verified == true;
  }

  Future<void> setupPin() async {
    if (!await verifyPin() || !mounted) return;
    final length = await showDialog<int>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: Text(tr('اختر طول الرمز السري', 'Choose PIN length')),
                content: Text(tr('الرمز الأطول أصعب في التخمين',
                    'A longer PIN is harder to guess')),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, 4),
                      child: Text(tr('٤ أرقام', '4 digits'))),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, 6),
                      child: Text(tr('٦ أرقام (أقوى)', '6 digits (stronger)')))
                ]));
    if (length == null || !mounted) return;
    final pin = await Navigator.push<String>(context,
        MaterialPageRoute(builder: (_) => NewPinScreen(length: length)));
    if (pin == null || !mounted) return;
    final nextSecurity = await Security.setup(pin),
        firstPin = widget.app.security['hash'] == null;
    if (!mounted) return;
    await widget.app.setSecurity({
      ...nextSecurity,
      'delay': widget.app.security['delay'] ?? 0,
      // Changing the PIN keeps biometric unlock as the user left it.
      'bio': widget.app.security['bio'] == true
    });
    if (firstPin) await widget.app.applyScreenPrivacy();
    widget.app.lockNow();
  }

  Future<void> importData() async {
    try {
      widget.app.allowExternalFlow();
      final picked = await FilePicker.pickFiles(
          type: FileType.custom, allowedExtensions: ['json', 'xlsx']);
      if (picked.isEmpty) return;
      final selected = picked.single;
      if ((await selected.length() ?? 0) > maxImportBytes) {
        throw const FormatException(
            'الملف أكبر من 25 ميجابايت / File is larger than 25 MB');
      }
      var bytes = await selected.readAsBytes();
      if (bytes.length > maxImportBytes) {
        throw const FormatException(
            'الملف أكبر من 25 ميجابايت / File is larger than 25 MB');
      }
      final ext = '${selected.extension}'.toLowerCase();
      if (ext == 'json' && isEncryptedBackup(bytes)) {
        if (!mounted) return;
        final plain = await unlockEncryptedBackup(context, bytes,
            english: en, onBusy: setBusy);
        if (plain == null) return;
        bytes = plain;
      }
      if (mounted) setState(() => busy = true);
      final Wallet next;
      try {
        // Parsing runs on a background isolate so large files do not freeze
        // the UI (no "app not responding" dialog).
        next = widget.app.widget.testMode
            ? decodeImport(bytes, ext)
            : await compute(decodeImportJob, [bytes, ext]);
      } finally {
        if (mounted) setState(() => busy = false);
      }
      if (!mounted) return;
      if (!await confirm(tr('معاينة الاستيراد', 'Import preview'),
          '${tr('حسابات', 'Accounts')}: ${next.accounts.length}\n${tr('حركات', 'Transactions')}: ${next.transactions.length}\n${tr('سيتم استبدال بيانات نسخة Flutter الحالية.', 'This replaces the current Flutter wallet.')}')) {
        return;
      }
      // This phone is already set up, and its backup folder is its own.
      next.s['setup'] = 1;
      if (autoBackupEnabled(w)) next.s['abk'] = autoBackupSettings(w);
      await change(() => widget.app.wallet = next);
    } catch (e) {
      message('${tr('تعذر الاستيراد', 'Import failed')}: $e', error: true);
    }
  }

}

class DynamicPage extends StatefulWidget {
  final String title;
  final ValueChanged<double>? onSwipe;
  final List<Widget> Function() build;
  final ValueNotifier<int> revision;
  final Widget Function()? navigation;
  const DynamicPage(
      {super.key,
      required this.title,
      this.onSwipe,
      required this.build,
      required this.revision,
      this.navigation});
  @override
  State<DynamicPage> createState() => _DynamicState();
}

class _DynamicState extends State<DynamicPage> {
  double swipeDx = 0, swipeDy = 0;
  Offset swipeOrigin = Offset.zero;
  DateTime? swipeAt;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
      valueListenable: widget.revision,
      builder: (ctx, value, child) => ScrollingPageScaffold(
          extendBody: true,
          onHorizontalDragDown: widget.onSwipe == null
              ? null
              : (d) {
                  swipeOrigin = d.globalPosition;
                  swipeDx = 0;
                  swipeDy = 0;
                  swipeAt = DateTime.now();
                },
          onHorizontalDragUpdate: widget.onSwipe == null
              ? null
              : (d) {
                  swipeDx = d.globalPosition.dx - swipeOrigin.dx;
                  swipeDy = d.globalPosition.dy - swipeOrigin.dy;
                },
          onHorizontalDragEnd: widget.onSwipe == null
              ? null
              : (_) {
                  if (swipeDx.abs() >= 60 &&
                      swipeDx.abs() >= swipeDy.abs() * 1.5 &&
                      swipeAt != null &&
                      DateTime.now().difference(swipeAt!).inMilliseconds <= 700)
                    widget.onSwipe!(swipeDx);
                },
          appBar: AppBar(
              primary: false,
              toolbarHeight: 60,
              titleSpacing: 0,
              leadingWidth: 64,
              leading: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 10, 8),
                  child: ReferenceButton(
                      minHeight: 40,
                      padding: EdgeInsets.zero,
                      onPressed: () => Navigator.pop(context),
                      child: ReferenceIcon(
                          Directionality.of(context) == TextDirection.rtl
                              ? 'backR'
                              : 'backL',
                          size: 20))),
              title: DisplayText(widget.title,
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w800))),
          bottomNavigationBar: widget.navigation?.call(),
          children: widget.build()));
}

class CalculatorSheet extends StatefulWidget {
  final String initial;
  final bool en;
  const CalculatorSheet({super.key, required this.initial, required this.en});
  @override
  State<CalculatorSheet> createState() => _CalculatorState();
}

class _CalculatorState extends State<CalculatorSheet> {
  late String value;
  String? error;
  bool replace = true;
  @override
  void initState() {
    super.initState();
    value = widget.initial;
  }

  void key(String k) {
    setState(() {
      error = null;
      if (k == 'C') {
        value = '';
      } else if (k == '⌫') {
        if (value.isNotEmpty) value = value.substring(0, value.length - 1);
      } else {
        if (replace && RegExp(r'[0-9.]').hasMatch(k)) value = '';
        value += k;
      }
      replace = false;
    });
  }

  @override
  Widget build(BuildContext context) => SafeArea(
      child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.all(16),
                child: DisplayText(value.isEmpty ? '0' : value,
                    count: false,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                        fontSize: 30, fontWeight: FontWeight.bold))),
            if (error != null)
              DisplayText(error!,
                  style:
                      TextStyle(color: ReferencePalette.of(context).expense)),
            GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 4,
                childAspectRatio: 1.8,
                mainAxisSpacing: 6,
                crossAxisSpacing: 6,
                children: [
                  'C',
                  '(',
                  ')',
                  '÷',
                  '7',
                  '8',
                  '9',
                  '×',
                  '4',
                  '5',
                  '6',
                  '-',
                  '1',
                  '2',
                  '3',
                  '+',
                  '0',
                  '00',
                  '.',
                  '⌫'
                ]
                    .map((k) => FilledButton.tonal(
                        onPressed: () => key(k),
                        style: FilledButton.styleFrom(padding: EdgeInsets.zero),
                        child: Text(k, style: const TextStyle(fontSize: 22))))
                    .toList()),
            const SizedBox(height: 10),
            SizedBox(
                width: double.infinity,
                child: FilledButton(
                    onPressed: () {
                      try {
                        final v = calculate(value.isEmpty ? '0' : value);
                        Navigator.pop(
                            context,
                            v == v.roundToDouble()
                                ? v.toInt().toString()
                                : v
                                    .toStringAsFixed(8)
                                    .replaceFirst(RegExp(r'0+$'), '')
                                    .replaceFirst(RegExp(r'\.$'), ''));
                      } catch (_) {
                        setState(() => error = widget.en
                            ? 'Check the expression'
                            : 'راجع العملية الحسابية');
                      }
                    },
                    child: DisplayText(widget.en ? 'Done' : 'تم')))
          ])));
}

class ControllerScope extends StatefulWidget {
  final List<TextEditingController> controllers;
  final Widget child;
  const ControllerScope(
      {super.key, required this.controllers, required this.child});
  @override
  State<ControllerScope> createState() => _ControllerScopeState();
}

class _ControllerScopeState extends State<ControllerScope> {
  @override
  void dispose() {
    for (final c in widget.controllers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
