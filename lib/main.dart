import 'zero_display.dart';
import 'pin_screen.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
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

part 'secondary_pages.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const WalletApp());
}

class WalletApp extends StatefulWidget {
  final Storage? storageOverride;
  final bool testMode;
  const WalletApp({super.key, this.storageOverride, this.testMode = false});
  @override
  State<WalletApp> createState() => WalletAppState();
}

class WalletAppState extends State<WalletApp> with WidgetsBindingObserver {
  void lockNow() {
    nav.currentState?.popUntil((route) => route.isFirst);
    setState(() => locked = true);
  }

  Wallet wallet = Wallet();
  Storage? storage;
  Data security = {};
  bool loading = true, locked = false, saving = false;
  String? fatal;
  Timer? timer;
  DateTime? backgroundAt;
  bool externalFlow = false;
  bool authenticating = false;
  void allowExternalFlow() => externalFlow = true;
  final nav = GlobalKey<NavigatorState>();
  final notices = AppNoticeController();
  final revision = ValueNotifier<int>(0);
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    init();
  }

  Future<void> init() async {
    try {
      storage = widget.storageOverride ?? await Storage.open();
      wallet = await storage!.load();
      if (wallet.s['setup'] != 1 &&
          (wallet.accounts.isNotEmpty ||
              wallet.transactions.isNotEmpty ||
              wallet.list('bud').isNotEmpty ||
              wallet.list('goals').isNotEmpty ||
              wallet.base != 'USD')) {
        wallet.s['setup'] = 1;
        await storage!.save(wallet);
      }
      security = await storage!.security();
      if (!widget.testMode && wallet.s['secureScreen'] == true) {
        await const MethodChannel('mywallet/platform')
            .invokeMethod('secure', true);
      }
      locked = security['hash'] != null;
      try {
        if (!widget.testMode) await Reminders.init();
      } catch (_) {}
      if (!locked) await autoProcess();
    } catch (e) {
      fatal = '$e';
    }
    if (mounted) setState(() => loading = false);
    if (!widget.testMode) {
      timer = Timer.periodic(const Duration(minutes: 1), (_) {
        if (!locked && !loading && fatal == null) autoProcess();
      });
    }
  }

  Future<void> autoProcess() async {
    if (saving || storage == null) return;
    final old = wallet.copy();
    try {
      final changed = wallet.processRecurring(
              validateSnapshot: wallet.validateFinancialIntegrity) +
          wallet.processPlans();
      if (changed > 0 || jsonEncode(old) != jsonEncode(wallet.s)) {
        wallet.reconcileRecords();
        wallet.validateFinancialIntegrity();
        await storage!.save(wallet);
      }
    } catch (e) {
      wallet.s = old;
      if (mounted) {
        notices.show('$e', isError: true);
      }
    }
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (authenticating) return;
    if (state == AppLifecycleState.paused && security['hash'] != null) {
      backgroundAt ??= walletClock();
      if (!externalFlow && n(security['delay']) == 0) {
        nav.currentState?.popUntil((route) => route.isFirst);
        setState(() => locked = true);
      }
    }
    if (state == AppLifecycleState.resumed) {
      if (externalFlow) {
        externalFlow = false;
        backgroundAt = null;
      } else if (backgroundAt != null && security['hash'] != null) {
        final elapsed = walletClock().difference(backgroundAt!).inMilliseconds;
        if (elapsed < 0 || elapsed >= n(security['delay']) * 1000) {
          nav.currentState?.popUntil((route) => route.isFirst);
          setState(() => locked = true);
        }
        backgroundAt = null;
      }
      if (!locked) autoProcess();
    }
  }

  Future<void> mutate(void Function() fn) async {
    if (saving || fatal != null) throw StateError('الحفظ غير متاح');
    saving = true;
    final old = wallet.copy();
    try {
      fn();
      wallet.reconcileRecords();
      wallet.validate();
      wallet.validateFinancialIntegrity();
      await storage!.save(wallet);
    } catch (_) {
      wallet.s = old;
      rethrow;
    } finally {
      saving = false;
      revision.value++;
      if (mounted) setState(() {});
    }
  }

  Future<void> setScreenPrivacy(bool enabled) async {
    final previous = wallet.s['secureScreen'] == true;
    const channel = MethodChannel('mywallet/platform');
    if (!widget.testMode) await channel.invokeMethod('secure', enabled);
    try {
      await mutate(() => wallet.s['secureScreen'] = enabled);
    } catch (_) {
      if (!widget.testMode) await channel.invokeMethod('secure', previous);
      rethrow;
    }
  }

  Future<void> setSecurity(Data value) async {
    await storage!.saveSecurity(value);
    revision.value++;
    setState(() => security = value);
  }

  @override
  void dispose() {
    timer?.cancel();
    notices.dispose();
    revision.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final en = wallet.s['lang'] == 'en';
    final mode = wallet.s['theme'];
    ThemeData theme(Brightness b) {
      final colors = ReferencePalette(
          '${wallet.s['pal'] ?? 'teal'}', b == Brightness.dark);
      final text = TextStyle(
          fontFamily: 'Cairo',
          fontSize: 14,
          height: 1.55,
          letterSpacing: 0,
          wordSpacing: 0,
          fontWeight: FontWeight.w400,
          color: colors.text);
      return ThemeData(
          useMaterial3: true,
          fontFamily: 'Cairo',
          fontFamilyFallback: const ['Noto Color Emoji'],
          brightness: b,
          extensions: [colors],
          textTheme: TextTheme(
              displayLarge:
                  text.copyWith(fontSize: 32, fontWeight: FontWeight.w800),
              displayMedium:
                  text.copyWith(fontSize: 28, fontWeight: FontWeight.w800),
              displaySmall:
                  text.copyWith(fontSize: 24, fontWeight: FontWeight.w800),
              headlineLarge:
                  text.copyWith(fontSize: 22, fontWeight: FontWeight.w800),
              headlineMedium:
                  text.copyWith(fontSize: 20, fontWeight: FontWeight.w800),
              headlineSmall:
                  text.copyWith(fontSize: 18, fontWeight: FontWeight.w700),
              bodyLarge: text,
              bodyMedium: text,
              bodySmall: text.copyWith(fontSize: 11, color: colors.muted),
              titleLarge:
                  text.copyWith(fontSize: 20, fontWeight: FontWeight.w800),
              titleMedium:
                  text.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
              titleSmall:
                  text.copyWith(fontSize: 14, fontWeight: FontWeight.w700),
              labelLarge:
                  text.copyWith(fontSize: 14, fontWeight: FontWeight.w600),
              labelMedium:
                  text.copyWith(fontSize: 12, fontWeight: FontWeight.w600),
              labelSmall:
                  text.copyWith(fontSize: 11, fontWeight: FontWeight.w600)),
          colorScheme: ColorScheme.fromSeed(seedColor: colors.primary, brightness: b)
              .copyWith(
                  primary: colors.primary,
                  secondary: colors.primaryEnd,
                  onPrimary: colors.onPrimary,
                  onSecondary: colors.onPrimary,
                  surface: colors.surface,
                  onSurface: colors.text,
                  onSurfaceVariant: colors.textSecondary,
                  surfaceContainerHighest: colors.panel,
                  outline: colors.borderStrong,
                  outlineVariant: colors.border,
                  error: colors.expense,
                  onError: colors.onPrimary),
          scaffoldBackgroundColor: colors.background,
          dividerColor: colors.border,
          dividerTheme:
              DividerThemeData(color: colors.border, thickness: 1, space: 1),
          iconTheme: IconThemeData(color: colors.textSecondary, size: 21),
          appBarTheme: AppBarTheme(
              centerTitle: false,
              scrolledUnderElevation: 0,
              backgroundColor: colors.background,
              foregroundColor: colors.text,
              systemOverlayStyle: walletSystemChrome(colors)),
          cardTheme: CardTheme(
              color: colors.surface,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 10),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: colors.border))),
          listTileTheme: ListTileThemeData(
              titleTextStyle:
                  text.copyWith(fontSize: 14, fontWeight: FontWeight.w700),
              subtitleTextStyle:
                  text.copyWith(fontSize: 12, color: colors.muted),
              dense: true),
          textButtonTheme: TextButtonThemeData(
              style: TextButton.styleFrom(
                  textStyle: text.copyWith(
                      fontSize: 12, fontWeight: FontWeight.w700))),
          dialogTheme: DialogTheme(
              titleTextStyle:
                  text.copyWith(fontSize: 18, fontWeight: FontWeight.w700),
              contentTextStyle: text,
              backgroundColor: colors.surface,
              surfaceTintColor: Colors.transparent),
          bottomSheetTheme: BottomSheetThemeData(
              backgroundColor: colors.surface,
              surfaceTintColor: Colors.transparent,
              shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20)))),
          inputDecorationTheme: InputDecorationTheme(filled: true, fillColor: colors.surface, border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: colors.borderStrong)), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: colors.borderStrong)), labelStyle: text.copyWith(fontSize: 12, color: colors.muted), contentPadding: const EdgeInsets.all(12)),
          navigationBarTheme: const NavigationBarThemeData(height: 72),
          filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(foregroundColor: colors.onPrimary, backgroundColor: colors.primary, minimumSize: const Size(100, 40), textStyle: text.copyWith(fontSize: 14, fontWeight: FontWeight.w600), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)))));
    }

    return MaterialApp(
        builder: (context, child) {
          final media = MediaQuery.of(context),
              rootSize = referenceTextFactor(media.size.width) * 16;
          return MediaQuery(
              data: media.copyWith(
                  textScaler: ReferencePlatformTextScaler(
                      media.textScaler, rootSize / 16)),
              child: AppNoticeHost(controller: notices, child: child!));
        },
        navigatorKey: nav,
        title: 'MyWallet',
        debugShowCheckedModeBanner: false,
        theme: theme(Brightness.light),
        darkTheme: theme(Brightness.dark),
        themeMode: mode == 'dark'
            ? ThemeMode.dark
            : mode == 'light'
                ? ThemeMode.light
                : ThemeMode.system,
        locale: Locale(en ? 'en' : 'ar'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: loading
            ? const Scaffold(body: Center(child: CircularProgressIndicator()))
            : fatal != null
                ? Scaffold(
                    appBar: AppBar(
                        title: const DisplayText('تعذّر قراءة البيانات')),
                    body: Padding(
                        padding: const EdgeInsets.all(24),
                        child: SelectableText(
                            '$fatal\nلم يتم استبدال الملف الأصلي.')))
                : locked
                    ? LockScreen(
                        security: security,
                        onAuthenticationActivity: (active) {
                          authenticating = active;
                          if (active) backgroundAt = null;
                        },
                        save: setSecurity,
                        onUnlock: () async {
                          setState(() => locked = false);
                          await autoProcess();
                        })
                    : wallet.s['setup'] != 1
                        ? SetupScreen(wallet: wallet, mutate: mutate)
                        : WalletHome(app: this));
  }
}

class LockScreen extends StatefulWidget {
  final Data security;
  final Future<void> Function() onUnlock;
  final Future<void> Function(Data) save;
  final VoidCallback? onCancel;
  final String? prompt;
  final bool allowBiometrics;
  final ValueChanged<bool>? onAuthenticationActivity;
  const LockScreen(
      {super.key,
      required this.security,
      required this.onUnlock,
      required this.save,
      this.onCancel,
      this.prompt,
      this.allowBiometrics = true,
      this.onAuthenticationActivity});
  @override
  State<LockScreen> createState() => _LockState();
}

class _LockState extends State<LockScreen> {
  String pin = '', error = '';
  late Data currentSecurity = Map<String, dynamic>.from(widget.security);
  Future<void> persist(Data value) async {
    await widget.save(value);
    if (mounted) setState(() => currentSecurity = value);
  }

  @override
  void didUpdateWidget(covariant LockScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.security, widget.security))
      currentSecurity = Map<String, dynamic>.from(widget.security);
  }

  bool busy = false;
  Timer? countdown;
  bool get english => Localizations.localeOf(context).languageCode == 'en';
  String tr(String ar, String en) => english ? en : ar;
  @override
  void initState() {
    super.initState();
    if (widget.allowBiometrics &&
        currentSecurity['bio'] == true &&
        n(currentSecurity['retryAt']) <= walletClock().millisecondsSinceEpoch) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) biometric();
      });
    }
    countdown = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && n(currentSecurity['retryAt']) > 0) {
        setState(() {
          if (n(currentSecurity['retryAt']) <=
              walletClock().millisecondsSinceEpoch) {
            currentSecurity = {...currentSecurity, 'retryAt': 0};
          }
        });
      }
    });
  }

  @override
  void dispose() {
    countdown?.cancel();
    super.dispose();
  }

  Future<void> check() async {
    if (busy) return;
    final now = walletClock().millisecondsSinceEpoch;
    if (n(currentSecurity['retryAt']) > now) return;
    setState(() => busy = true);
    try {
      final verified = await Security.verify(pin, currentSecurity);
      if (!mounted) return;
      if (verified) {
        await persist({...currentSecurity, 'failures': 0, 'retryAt': 0});
        if (mounted) await widget.onUnlock();
        return;
      }
      final failures = n(currentSecurity['failures']).toInt() + 1,
          retry = failures % 5 == 0
              ? now + min(600, 30 * pow(2, failures ~/ 5 - 1)).toInt() * 1000
              : 0;
      await persist(
          {...currentSecurity, 'failures': failures, 'retryAt': retry});
      if (mounted) setState(() => error = tr('رمز غير صحيح', 'Incorrect PIN'));
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
    if (mounted) {
      setState(() {
        busy = false;
        pin = '';
      });
    }
  }

  Future<void> biometric() async {
    if (busy || !widget.allowBiometrics || currentSecurity['bio'] != true)
      return;
    setState(() => busy = true);
    widget.onAuthenticationActivity?.call(true);
    try {
      final local = LocalAuthentication();
      final verified = await local.canCheckBiometrics &&
          await local.authenticate(
              localizedReason: tr('افتح MyWallet', 'Unlock MyWallet'),
              options: const AuthenticationOptions(biometricOnly: true));
      if (!mounted) return;
      if (verified)
        await widget.onUnlock();
      else
        setState(() => error = tr('تعذّر التحقق بالبصمة. أدخل الرمز السري.',
            'Could not verify biometrics. Enter your PIN.'));
    } catch (_) {
      if (mounted)
        setState(() => error = tr('تعذّر التحقق بالبصمة. أدخل الرمز السري.',
            'Could not verify biometrics. Enter your PIN.'));
    } finally {
      widget.onAuthenticationActivity?.call(false);
      if (mounted) setState(() => busy = false);
    }
  }

  void key(String value) {
    if (busy ||
        n(currentSecurity['retryAt']) > walletClock().millisecondsSinceEpoch) {
      return;
    }
    if (value == 'back') {
      setState(() => pin = pin.isEmpty ? '' : pin.substring(0, pin.length - 1));
      return;
    }
    if (pin.length >= (currentSecurity['len'] == 4 ? 4 : 6)) return;
    setState(() => pin += value);
    if (pin.length == (currentSecurity['len'] == 4 ? 4 : 6)) check();
  }

  @override
  Widget build(BuildContext context) {
    final seconds = max(
        0,
        ((n(currentSecurity['retryAt']) -
                    walletClock().millisecondsSinceEpoch) /
                1000)
            .ceil());
    return PinSurface(
        title: widget.prompt ?? tr('محفظتي', 'MyWallet'),
        subtitle: tr('أدخل الرمز السري', 'Enter your PIN'),
        pin: pin,
        length: currentSecurity['len'] == 4 ? 4 : 6,
        busy: busy,
        error: seconds > 0
            ? '${tr('حاول مرة أخرى بعد', 'Try again in')} $seconds ${tr('ثانية', 'seconds')}'
            : error,
        onKey: key,
        onCancel: widget.onCancel,
        onBiometric: widget.allowBiometrics && currentSecurity['bio'] == true
            ? biometric
            : null,
        onHelp: widget.onCancel != null
            ? null
            : () => showDialog(
                context: context,
                builder: (ctx) => AlertDialog(
                        title: Text(tr('نسيت الرمز؟', 'Forgot your PIN?')),
                        content: Text(tr(
                            'بياناتك محفوظة ولن تُحذف. افتح التطبيق بالرمز أو بالبصمة إذا كانت مفعّلة.',
                            'Your data is preserved. Unlock with your PIN or enabled biometrics.')),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: Text(tr('إغلاق', 'Close')))
                        ])));
  }
}

class WalletHome extends StatefulWidget {
  final WalletAppState app;
  const WalletHome({super.key, required this.app});
  @override
  State<WalletHome> createState() => _HomeState();
}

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
        _ => referenceSettings()
      };
  Wallet get w => widget.app.wallet;
  bool get en => w.s['lang'] == 'en';
  String tr(String ar, String english) => en ? english : ar;
  int tab = 0, accTab = 0, reportTab = 0, notesTab = 0, sourceTab = 0;
  bool statementAll = false;
  String categoryType = 'out', noteSearch = '', taskFilter = 'open';
  String month = monthNow, filter = 'all', query = '', accFilter = '';
  bool busy = false, archived = false;
  bool monthCumulative = true, reportCumulative = true;
  bool reportFiltersOpen = false;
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
  @override
  void initState() {
    super.initState();
    if (!widget.app.widget.testMode) {
      marketTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (w.s['live'] != 0 &&
            !widget.app.locked &&
            w.s['setup'] == 1 &&
            WidgetsBinding.instance.lifecycleState ==
                AppLifecycleState.resumed) {
          refreshMarket(silent: true);
        }
      });
    }
  }

  @override
  void dispose() {
    marketTimer?.cancel();
    super.dispose();
  }

  void message(String s, {bool error = false}) {
    s = s.replaceFirst(RegExp(r'^(Bad state: |FormatException: )'), '');
    if (en) s = '${OriginalData.values['english'][s] ?? s}';
    if (mounted) {
      widget.app.notices.show(s, isError: error);
    }
  }

  Future<bool> change(void Function() fn,
      {bool undo = true,
      bool announce = true,
      bool reportErrors = true}) async {
    final old = w.copy(), before = jsonEncode(w.s);
    bool edited = false;
    try {
      await widget.app.mutate(() {
        fn();
        edited = jsonEncode(w.s) != before;
      });
      if (mounted) {
        setState(() {});
        if (announce && edited) {
          widget.app.notices.show(tr('تم الحفظ', 'Saved'),
              label: undo ? tr('تراجع', 'Undo') : null,
              onAction: undo
                  ? () async {
                      try {
                        await widget.app
                            .mutate(() => widget.app.wallet = Wallet(old));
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
    final f = NumberFormat.decimalPattern(en
        ? 'en_US'
        : w.s['nfmt'] == 'hindi'
            ? 'ar_EG'
            : 'en_US')
      ..minimumFractionDigits = 0
      ..maximumFractionDigits = digits(c);
    final s = f.format(v.abs() / 100);
    final amount = v < 0 ? '($s)' : s;
    return c == 'SAR'
        ? '\u2066⃁ $amount\u2069'
        : '\u2068$amount ${symbol(c)}\u2069';
  }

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
                                  ? Colors.white.withOpacity(.85)
                                  : labelColor))),
                  Flexible(
                      fit: valueOnLeft ? FlexFit.tight : FlexFit.loose,
                      child: ReferenceMoneyText(value,
                          textAlign:
                              valueOnLeft ? TextAlign.left : TextAlign.end,
                          style: TextStyle(
                              fontSize: valueSize ?? (hero ? 12.5 : 14),
                              fontWeight: valueWeight,
                              color: hero ? Colors.white : color)))
                ]));
      });

  Widget empty(String ar, String english) => Padding(
      padding: const EdgeInsets.all(28),
      child: Column(children: [
        const Icon(Icons.inbox_outlined, size: 48, color: Colors.grey),
        const SizedBox(height: 12),
        DisplayText(tr(ar, english), textAlign: TextAlign.center)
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
        DisplayText(monthLabel(month),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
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
    return change(action);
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
        'unlinked',
        'factor'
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
                                                                      Icons
                                                                          .call_made,
                                                                      key: Key(
                                                                          'debt-lent-icon'),
                                                                      size: 16),
                                                                  const Icon(
                                                                      Icons
                                                                          .call_received,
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
                                                        decoration: entryIsAmount(k) && f['secret'] != true ? InputDecoration(isDense: true, isCollapsed: true, hintText: '-', hintStyle: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: sc.muted.withOpacity(.45)), border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false, contentPadding: EdgeInsets.zero, constraints: BoxConstraints(minHeight: EntryMetrics(ctx).field)) : entryDecoration(ctx));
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
                                                                      : walletClock()
                                                                          .add(Duration(days: day))
                                                                          .toIso8601String()
                                                                          .substring(0, 10)),
                                                                  selected: controllers[k]!.text == (day == -1 ? '' : walletClock().add(Duration(days: day)).toIso8601String().substring(0, 10)))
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
                                                }).toList())))),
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

  Map<String, String> accountOptions({bool cashOnly = false, String? except}) =>
      {
        for (final a in w.accounts.where((a) =>
            a['arch'] != 1 && (!cashOnly || w.liquid(a)) && a['id'] != except))
          '${a['id']}': '${a['name']} · ${symbol(a['cur'])}'
      };
  void resetTransactionFilters() {
    filter = 'all';
    query = '';
    accFilter = '';
    txOptions = {'period': 'm'};
    month = monthNow;
  }

  void accountFlowTransactions(Data account, String kind) {
    final first = '$monthNow-01';
    refreshView(() {
      tab = 1;
      detail = null;
      filter = 'all';
      query = '';
      accFilter = '${account['id']}';
      txOptions = {
        'period': 'c',
        'acc': accFilter,
        'accountLedger': 1,
        'from': kind == 'open' ? '0001-01-01' : first,
        'to': kind == 'open'
            ? dateKey(DateTime.parse(first).subtract(const Duration(days: 1)))
            : today,
        if (kind != 'open') 'cashFlow': kind,
      };
    });
  }

  Map<String, String> transactionFilterLabels() {
    final labels = <String, String>{};
    final period = '${txOptions['period'] ?? 'm'}';
    if (period != 'm')
      labels['period'] = {
            'all': tr('الكل', 'All'),
            'c': tr('مخصص', 'Custom'),
            '7': tr('آخر ٧ أيام', 'Last 7 days'),
            '30': tr('آخر ٣٠ يومًا', 'Last 30 days'),
            'y': tr('هذه السنة', 'This year')
          }[period] ??
          period;
    if (period == 'c')
      labels['period'] =
          '${labels['period']}: ${txOptions['from'] ?? '…'} → ${txOptions['to'] ?? '…'}';
    if (accFilter.isNotEmpty) labels['acc'] = aName(accFilter);
    for (final key in ['accs', 'cats', 'curs']) {
      final list = List<String>.from(txOptions[key] ?? []);
      if (list.isNotEmpty)
        labels[key] = list
            .map((v) => key == 'accs'
                ? aName(v)
                : key == 'cats'
                    ? catName(v)
                    : symbol(v))
            .join('، ');
    }
    if ('${txOptions['txid'] ?? ''}'.isNotEmpty)
      labels['txid'] = tr('مصروف محدد', 'Selected expense');
    if (txOptions['excludePrepaid'] == true || txOptions['excludePrepaid'] == 1)
      labels['excludePrepaid'] =
          tr('استبعاد المصروف المقدم', 'Prepaid excluded');
    final flow = '${txOptions['cashFlow'] ?? ''}';
    if (flow.isNotEmpty)
      labels['cashFlow'] = {
            'in': tr('المقبوضات', 'Receipts'),
            'out': tr('المدفوعات', 'Payments'),
            'adjust': tr('التسويات', 'Adjustments')
          }[flow] ??
          flow;
    if ('${txOptions['cat'] ?? ''}'.isNotEmpty)
      labels['cat'] =
          '${catIcon('${txOptions['cat']}', filter == 'in' ? 'in' : 'out')} ${catName('${txOptions['cat']}')}';
    if ('${txOptions['min'] ?? ''}'.isNotEmpty ||
        '${txOptions['max'] ?? ''}'.isNotEmpty)
      labels['amt'] =
          '${'${txOptions['min'] ?? ''}'.isEmpty ? '-' : txOptions['min']} – ${'${txOptions['max'] ?? ''}'.isEmpty ? '∞' : txOptions['max']} ${symbol(w.base)}';
    if (txOptions['sort'] != null && txOptions['sort'] != 'new')
      labels['sort'] = {
            'old': tr('الأقدم', 'Oldest'),
            'big': tr('الأعلى مبلغًا', 'Largest'),
            'small': tr('الأقل مبلغًا', 'Smallest')
          }[txOptions['sort']] ??
          '${txOptions['sort']}';
    if (query.trim().isNotEmpty)
      labels['query'] = '${tr('بحث', 'Search')}: ${query.trim()}';
    return labels;
  }

  void removeTransactionFilter(String key) => refreshView(() {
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

  List<Widget> activeTransactionFilters() {
    final labels = transactionFilterLabels(),
        colors = ReferencePalette.of(context);
    if (labels.isEmpty) return [];
    return [
      Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Wrap(
              key: const ValueKey('active-transaction-filters'),
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final e in labels.entries)
                  InputChip(
                      key: ValueKey('tx-filter-${e.key}'),
                      label: DisplayText(e.value,
                          style:
                              TextStyle(fontSize: 12, color: colors.primary)),
                      backgroundColor: colors.primarySoft,
                      side: BorderSide.none,
                      shape: const StadiumBorder(),
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity:
                          const VisualDensity(horizontal: -4, vertical: -1),
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                      deleteIcon: const Icon(Icons.close, size: 14),
                      deleteIconColor: colors.primary,
                      onDeleted: () => removeTransactionFilter(e.key)),
                ActionChip(
                    key: const ValueKey('clear-transaction-filters'),
                    label: DisplayText(tr('مسح الكل', 'Clear all'),
                        style: TextStyle(fontSize: 12, color: colors.muted)),
                    shape: const StadiumBorder(),
                    backgroundColor: Colors.transparent,
                    side: BorderSide(color: colors.border),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity:
                        const VisualDensity(horizontal: -4, vertical: -1),
                    onPressed: () => refreshView(resetTransactionFilters)),
              ]))
    ];
  }

  Widget transactionPeriodBar() {
    if (txOptions['period'] == null || txOptions['period'] == 'm')
      return monthPicker();
    final colors = ReferencePalette.of(context),
        range = selectedRange(report: false);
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

    final label = txOptions['period'] == 'all'
        ? tr('كل الفترات', 'All dates')
        : '${date('${range['from']}')} → ${date('${range['to']}')}';
    return Container(
        key: const ValueKey('transaction-period-range'),
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
        decoration: BoxDecoration(
            color: colors.primarySoft, borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          Expanded(
              child: DisplayText('📅 $label',
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: colors.primary))),
          const SizedBox(width: 8),
          ReferenceButton(
              key: const ValueKey('transaction-current-month'),
              minHeight: 30,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              onPressed: () => removeTransactionFilter('period'),
              child: DisplayText(tr('الشهر الحالي', 'Current month'),
                  style: TextStyle(fontSize: 12, color: colors.primary)))
        ]));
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

  String money(dynamic value, [String? cur]) => value is num && value.isFinite
      ? fmt(value.toDouble(), cur)
      : '— ${symbol(cur ?? w.base)}';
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
                    ? Colors.white.withOpacity(.14)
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
                            ? Colors.white.withOpacity(.85)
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
  List<Data> flowDays(String period, Data q) {
    final d = DateTime.parse('$period-01'),
        count = DateTime(d.year, d.month + 1, 0).day;
    return List.generate(count, (i) {
      final date = '$period-${(i + 1).toString().padLeft(2, '0')}',
          v = q['d'][date];
      return {'date': date, 'i': n(v?['i']), 'o': n(v?['o'])};
    });
  }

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
    return ScrollingPageScaffold(
        key: ValueKey('wallet-page-$tab-${detail ?? ''}'),
        onBack: detail != null || tab != 0
            ? () => refreshView(() {
                  if (detail != null) {
                    detail = null;
                  } else {
                    tab = 0;
                  }
                })
            : null,
        extendBody: true,
        resizeToAvoidBottomInset: false,
        appBar: AppBar(
            primary: false,
            toolbarHeight: detail != null
                ? 64
                : tab == 0
                    ? 64
                    : tab == 2 && detail == null
                        ? 51
                        : 60,
            titleSpacing: 12,
            title: DisplayText(
                detail == null
                    ? titles[tab]
                    : tr('كشف حساب', 'Account statement'),
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            leading: detail != null
                ? IconButton(
                    onPressed: () => refreshView(() => detail = null),
                    icon: const ReferenceIcon('backR'))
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
                                      isLabelVisible: w.unreadAlerts() > 0,
                                      label: DisplayText(
                                          '${min(99, w.unreadAlerts())}'),
                                      child: ReferenceIcon('bell',
                                          color: ReferencePalette.of(context)
                                              .primary))))
                          : tab == 3
                              ? ReferenceButton(
                                  primary: true,
                                  minHeight: 40,
                                  onPressed: () => budgetForm(),
                                  child: DisplayText(tr('+ بند', '+ Item'),
                                      style: const TextStyle(fontSize: 14)))
                              : tab == 4
                                  ? ReferenceButton(
                                      minHeight: 40,
                                      onPressed: reportFilters,
                                      child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const ReferenceIcon('filter',
                                                size: 18),
                                            const SizedBox(width: 4),
                                            DisplayText(
                                                tr('الفلاتر', 'Filters'))
                                          ]))
                                  : tab == 5
                                      ? ReferenceButton(
                                          onPressed: () =>
                                              refreshView(() => tab = 0),
                                          child: DisplayText(tr('الرئيسية', 'Home'),
                                              style: const TextStyle(
                                                  fontSize: 14)))
                                      : tab == 1
                                          ? ReferenceButton(
                                              key: const ValueKey(
                                                  'transaction-filter-button'),
                                              minHeight: 44,
                                              onPressed: transactionFilters,
                                              child: Row(
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: [
                                                    const ReferenceIcon(
                                                        'filter',
                                                        size: 18),
                                                    const SizedBox(width: 6),
                                                    DisplayText(
                                                        tr('فلاتر', 'Filters'),
                                                        style: const TextStyle(
                                                            fontSize: 14)),
                                                    if (transactionFilterLabels()
                                                        .isNotEmpty) ...[
                                                      const SizedBox(width: 6),
                                                      Badge(
                                                          label: DisplayText(
                                                              '${transactionFilterLabels().length}'))
                                                    ]
                                                  ]))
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
                  tab = i;
                  detail = null;
                  if (i == 4) reportTab = 0;
                })));
  }

  List<Widget> home() {
    final cm = monthNow,
        q = w.query('$cm-01', today),
        cash = w.cash('$cm-01', today),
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
                  top: BorderSide(color: Colors.white.withOpacity(.19)))),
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
      final after = available == null || budget == null
          ? null
          : available - max(0, n(budget['remainingPositive']));
      return ReferenceCard(
          hero: true,
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
                height: 28,
                child: Row(children: [
                  Expanded(
                      child: Row(children: [
                    Flexible(
                        child: DisplayText(
                            tr('إجمالي النقدية والبنوك',
                                'Cash and bank accounts'),
                            style: TextStyle(
                                fontSize: 12,
                                color: Colors.white.withOpacity(.85)))),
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
                          fontSize: 12, color: Colors.white.withOpacity(.85)))
                ])),
            Padding(
                padding: EdgeInsets.only(
                    top: 2,
                    bottom:
                        w.accounts.any((a) => w.liquid(a) && w.reserved(a) > 0)
                            ? 0
                            : 8),
                child: ReferenceMoneyText(visible(available),
                    key: const ValueKey('home-hero-balance'),
                    style: const TextStyle(
                        fontSize: 28,
                        height: 1.25,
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
                            backgroundColor: Colors.white.withOpacity(.2),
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
                                                    .withOpacity(.95)))
                                      ]))),
                      ]))),
            Row(children: [
              for (final pair in [
                [tr('إيرادات', 'Income'), incoming],
                [tr('مصروفات', 'Expenses'), spent],
                [tr('متبقي الموازنة', 'Budget left'), budget?['remaining']]
              ]) ...[
                Expanded(
                    child: Container(
                        padding: const EdgeInsets.symmetric(
                            vertical: 8, horizontal: 6),
                        decoration: BoxDecoration(
                            color: Colors.white.withOpacity(.14),
                            borderRadius: BorderRadius.circular(12)),
                        child: Column(children: [
                          DisplayText(pair[0] as String,
                              style: TextStyle(
                                  fontSize: 11,
                                  height: 1.55,
                                  color: Colors.white.withOpacity(.85))),
                          ReferenceMoneyText(visible(pair[1]),
                              style: const TextStyle(
                                  fontSize: 12.5,
                                  height: 1.35,
                                  fontWeight: FontWeight.w700))
                        ]))),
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
          empty('أضف حسابًا', 'Add an account')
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
                  tr('الاستحقاقات والالتزامات', 'Receivables & liabilities')),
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
        onTap: () => refreshView(() {
              detail = '${a['id']}';
              tab = 2;
            }),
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
            child: DisplayText('${tr('تحليل الذهب', 'Gold analysis')} ‹',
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
                                .withOpacity(.85),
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

  void reportFilters() =>
      refreshView(() => reportFiltersOpen = !reportFiltersOpen);
  Future<void> transactionFilters() async {
    final r = await form(
        tr('فلترة الحركات', 'Filter transactions'),
        [
          field('query', 'بحث', 'Search', value: query),
          field('period', 'الفترة', 'Period',
              value: txOptions['period'] ?? 'm',
              options: {
                'm': tr('هذا الشهر', 'This month'),
                '7': tr('آخر 7 أيام', 'Last 7 days'),
                '30': tr('آخر 30 يومًا', 'Last 30 days'),
                'y': tr('هذه السنة', 'This year'),
                'all': tr('الكل', 'All'),
                'c': tr('مخصص', 'Custom')
              }),
          field('from', 'من', 'From',
              value: txOptions['from'] ?? '$month-01', type: 'date'),
          field('to', 'إلى', 'To',
              value: txOptions['to'] ?? today, type: 'date'),
          field('acc', 'الحساب', 'Account', value: accFilter, options: {
            '': tr('كل الحسابات', 'All accounts'),
            for (final a in w.accounts)
              '${a['id']}': '${a['name']} · ${symbol(a['cur'])}'
          }),
          field('cat', 'التصنيف', 'Category',
              value: txOptions['cat'] ?? '',
              options: {
                '': tr('كل التصنيفات', 'All categories'),
                for (final c in w.list('cat')) '${c['n']}': catName(c['n'])
              }),
          field('min', 'أقل مبلغ', 'Minimum amount',
              value: txOptions['min'] ?? '', number: true),
          field('max', 'أكبر مبلغ', 'Maximum amount',
              value: txOptions['max'] ?? '', number: true),
          field('sort', 'الترتيب', 'Sort',
              value: txOptions['sort'] ?? 'new',
              options: {
                'new': tr('الأحدث', 'Newest'),
                'old': tr('الأقدم', 'Oldest'),
                'big': tr('الأكبر مبلغًا', 'Largest amount'),
                'small': tr('الأصغر مبلغًا', 'Smallest amount')
              })
        ],
        initial: txOptions);
    if (r != null) {
      refreshView(() {
        txOptions = r;
        if ('${r['acc'] ?? ''}'.isEmpty) {
          txOptions.remove('cashFlow');
          txOptions.remove('accountLedger');
        }
        accFilter = '${r['acc'] ?? ''}';
        query = '${r['query'] ?? ''}';
      });
    }
  }

  Data selectedRange({bool report = false}) {
    final options = report ? reportOptions : txOptions,
        period = '${options['period'] ?? 'm'}',
        d = DateTime.parse('$month-01');
    var from = '$month-01', to = dateKey(DateTime(d.year, d.month + 1, 0));
    if (period == '7' || period == '30') {
      from = dateKey(DateTime.parse(today)
          .subtract(Duration(days: int.parse(period) - 1)));
      to = today;
    } else if (period == '3m' || period == '6m' || period == '12m') {
      from =
          '${addMonths('$month-01', -(int.parse(period.replaceAll('m', '')) - 1)).substring(0, 7)}-01';
    } else if (period == 'y') {
      from = '${d.year}-01-01';
      to = '${d.year}-12-31';
    } else if (period == 'all') {
      if (report) {
        final dates = w.transactions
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
      for (final t in w.transactions
          .where((t) => '${t['date']}'.compareTo(today) <= 0)) {
        final attributed = w.incomeDate(t);
        if (attributed.compareTo(cutoff) > 0) cutoff = attributed;
      }
    }
    if (report && to.compareTo(cutoff) > 0) to = cutoff;
    final empty = from.compareTo(to) > 0,
        elapsed = empty
            ? 0
            : DateTime.parse(to).difference(DateTime.parse(from)).inDays + 1;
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
          monthTo = to.substring(5, 7),
          maxDay = SpendingForecast.days('$prev-$monthTo');
      pf = '$prev-01-01';
      pt =
          '$prev-$monthTo-${min(int.parse(to.substring(8)), maxDay).toString().padLeft(2, '0')}';
    } else if (period != 'all' && !empty) {
      pt = dateKey(DateTime.parse(from).subtract(const Duration(days: 1)));
      pf = dateKey(DateTime.parse(from).subtract(Duration(days: elapsed)));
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

  Widget reportFilterCard() {
    Widget group(String label, String field, Map<String, String> values) {
      final selected = List<String>.from(reportOptions[field] ?? []);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        DisplayText(label,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
        Wrap(
            spacing: 6,
            runSpacing: 2,
            children: values.entries
                .map((e) => FilterChip(
                    avatar: field == 'accs' && w.account(e.key) != null
                        ? ReferenceAccountIcon(w.account(e.key)!, size: 20)
                        : field == 'cats'
                            ? DisplayText(
                                walletIconText(
                                    '${w.list('cat').where((c) => c['n'] == e.key).firstOrNull?['i'] ?? '🏷️'}'),
                                style: const TextStyle(
                                    fontSize: 16, fontWeight: FontWeight.w400))
                            : null,
                    label: DisplayText(e.value,
                        style: const TextStyle(fontSize: 11)),
                    selected: selected.contains(e.key),
                    onSelected: (yes) => refreshView(() {
                          final set =
                              List<String>.from(reportOptions[field] ?? []);
                          yes ? set.add(e.key) : set.remove(e.key);
                          reportOptions[field] = set;
                        })))
                .toList()),
        const SizedBox(height: 8)
      ]);
    }

    return ReferenceCard(
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      group(tr('الحسابات', 'Accounts'), 'accs',
          {for (final a in w.accounts) '${a['id']}': '${a['name']}'}),
      if (reportTab == 0)
        group(tr('التصنيفات', 'Categories'), 'cats',
            {for (final c in w.list('cat')) '${c['n']}': catName(c['n'])}),
      group(tr('العملات', 'Currencies'), 'curs',
          {for (final c in w.accounts.map((a) => '${a['cur']}').toSet()) c: c}),
      DisplayText(tr('الفترة', 'Period'),
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
      Wrap(
          spacing: 6,
          children: {
            'm': tr('شهر', 'Month'),
            '3m': tr('3 أشهر', '3 months'),
            '6m': tr('6 أشهر', '6 months'),
            'y': tr('سنة', 'Year'),
            'all': tr('الكل', 'All'),
            'c': tr('مخصص', 'Custom')
          }
              .entries
              .map((e) => ChoiceChip(
                  label: DisplayText(e.value,
                      style: const TextStyle(fontSize: 11)),
                  selected: (reportOptions['period'] ?? 'm') == e.key,
                  onSelected: (_) =>
                      refreshView(() => reportOptions['period'] = e.key)))
              .toList()),
      if (reportOptions['period'] == 'c')
        Row(children: [
          for (final key in ['from', 'to'])
            Expanded(
                child: TextButton(
                    onPressed: () async {
                      final picked = await showDatePicker(
                          context: context,
                          initialDate:
                              DateTime.tryParse('${reportOptions[key]}') ??
                                  DateTime.now(),
                          firstDate: DateTime(1900),
                          lastDate: DateTime(2150));
                      if (picked != null) {
                        refreshView(() => reportOptions[key] = dateKey(picked));
                      }
                    },
                    child: DisplayText(
                        '${reportOptions[key] ?? (key == 'from' ? '$month-01' : today)}')))
        ]),
      SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: DisplayText(tr('الحسابات المؤرشفة', 'Archived accounts'),
              style: const TextStyle(fontSize: 12)),
          value: reportOptions['archived'] != false,
          onChanged: (v) => refreshView(() => reportOptions['archived'] = v)),
      ReferenceButton(
          onPressed: () => refreshView(() => reportOptions = {
                'period': 'm',
                'archived': true,
                'accs': <String>[],
                'cats': <String>[],
                'curs': <String>[]
              }),
          child: DisplayText(tr('إعادة ضبط الفلاتر', 'Reset filters')))
    ]));
  }

  Future<void> refreshMarket({bool silent = false}) async {
    if (marketRunning) return;
    final now = walletClock(),
        goldDue = !silent ||
            lastGoldTry == null ||
            now.difference(lastGoldTry!).inMilliseconds >=
                max(.5, n(w.s['gu']) > 0 ? n(w.s['gu']) : .5) * 60000,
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
            fx = await fetchRates(selection: '${w.s['sf'] ?? 'auto'}');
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

  List<Data> sortedTx() {
    final list = w.transactions,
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
  Widget txTile(Data t) {
    final transfer = t['type'] == 'tr',
        income = t['type'] == 'in',
        color = transfer
            ? ReferencePalette.of(context).muted
            : income
                ? ReferencePalette.of(context).income
                : ReferencePalette.of(context).expense;
    return InkWell(
        onTap: () => transactionForm(existing: t),
        onLongPress: () => transactionActions(t),
        child: Container(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
            decoration: BoxDecoration(
                border: Border(
                    bottom: BorderSide(color: ReferenceStyle.line(context)))),
            child: Row(children: [
              Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                      color: transfer
                          ? ReferencePalette.of(context).color('s3')
                          : referenceCategoryColors[
                                  '${t['cat']}'.runes.fold(0, (a, c) => a + c) %
                                      8]
                              .withAlpha(0x22),
                      borderRadius: BorderRadius.circular(10)),
                  child: DisplayText(
                      transfer ? '⇄' : catIcon('${t['cat']}', '${t['type']}'),
                      style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          fontFamilyFallback: ['Noto Color Emoji']))),
              const SizedBox(width: 10),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    DisplayText(
                        transfer
                            ? '${tr('من', 'From')} ${aName(t['acc'])} ${tr('إلى حساب', 'to')} ${aName(t['to'])}'
                            : catName('${t['cat']}'),
                        style: const TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w700)),
                    DisplayText(
                        [
                          if ('${t['note'] ?? ''}'.isNotEmpty) '${t['note']}',
                          transfer ? tr('تحويل', 'Transfer') : aName(t['acc']),
                          if ('${t['tm'] ?? ''}'.isNotEmpty) '${t['tm']}'
                        ].join(' · '),
                        style: TextStyle(
                            fontSize: 11,
                            color: ReferencePalette.of(context).muted)),
                    if (income && t['incomeMonthOffset'] == 1)
                      DisplayText(
                          tr('يُحتسب ضمن إيراد ', 'Income for ') +
                              monthLabel(
                                  addMonths('${t['date']}', 1).substring(0, 7)),
                          style: TextStyle(
                              fontSize: 10.5,
                              color: ReferencePalette.of(context).muted))
                  ])),
              ReferenceMoneyText(
                  '${income ? '+' : ''}${fmt((income || transfer ? 1 : -1) * n(t['amt']), t['cur'])}',
                  style: TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w700, color: color))
            ])));
  }

  List<Widget> transactionGroups(List<Data> list, {bool header = true}) {
    final groups = <String, List<Data>>{};
    for (final t in list) {
      groups.putIfAbsent('${t['date']}', () => []).add(t);
    }
    return [
      for (final e in groups.entries) ...[
        if (header)
          Builder(builder: (c) {
            double net = 0;
            bool missing = false;
            for (final t in e.value) {
              if (t['type'] == 'tr' || adj(t)) continue;
              try {
                net += (t['type'] == 'in' ? 1 : -1) * w.txBase(t);
              } catch (_) {
                missing = true;
              }
            }
            return Container(
                padding:
                    const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [
                      ReferencePalette.of(context).primarySoft.withOpacity(.65),
                      ReferenceStyle.surface(context)
                    ]),
                    border: BorderDirectional(
                        start: BorderSide(
                            color: ReferencePalette.of(context).primary,
                            width: 3))),
                child: Row(children: [
                  Expanded(child: dayLabel(e.key, weight: FontWeight.w700)),
                  Column(children: [
                    DisplayText(tr('صافي اليوم', 'Day net'),
                        style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: ReferencePalette.of(context).muted)),
                    ReferenceMoneyText(
                        missing ? '—' : '${net > 0 ? '+' : ''}${fmt(net)}',
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: net < 0
                                ? ReferencePalette.of(context).expense
                                : ReferencePalette.of(context).income))
                  ])
                ]));
          }),
        ...e.value.map(txTile)
      ],
      if (list.isEmpty)
        empty('لا توجد حركات للفترة', 'No transactions in this period')
    ];
  }

  List<Widget> txPage() {
    final range = selectedRange(report: false),
        from = '${range['from']}',
        to = '${range['to']}',
        cat = '${txOptions['cat'] ?? ''}';
    final list = w.filteredTransactions(from, to, options: {
      ...txOptions,
      'type': filter,
      'acc': accFilter,
      'cat': cat,
      'query': query
    });
    double income = 0, expense = 0;
    bool invalid = false;
    for (final t in list) {
      if (t['type'] == 'tr' || adj(t)) continue;
      try {
        if (t['type'] == 'in') {
          income += w.txBase(t);
        } else {
          expense += w.txBase(t);
        }
      } catch (_) {
        invalid = true;
      }
    }
    final q = {'i': income, 'o': expense, 'invalid': invalid},
        cash = w.cash(from, to,
            accounts: accFilter.isEmpty ? [] : [accFilter],
            future: true,
            includeSavings: txOptions['accountLedger'] == 1);
    final ledger =
        txOptions['accountLedger'] == 1 ? w.account(accFilter) : null;
    final ledgerRow = ledger == null
        ? null
        : rows(cash['rows'])
            .where((r) => r['a']['id'] == ledger['id'])
            .firstOrNull;
    final adjustOnly = txOptions['cashFlow'] == 'adjust';
    double receipts = 0, payments = 0, ledgerAdjustment = 0;
    if (ledger != null) {
      for (final t in list) {
        final delta = (t['acc'] == accFilter
                ? (t['type'] == 'in' ? n(t['av']) : -n(t['av']))
                : 0.0) +
            (t['type'] == 'tr' && t['to'] == accFilter ? n(t['amt2']) : 0.0);
        if (t['recon'] != null) ledgerAdjustment += delta;
        if (t['recon'] == null || adjustOnly) {
          if (delta > 0) {
            receipts += delta;
          } else {
            payments -= delta;
          }
        }
      }
    }
    final ledgerNet = receipts - payments + (adjustOnly ? 0 : ledgerAdjustment);
    final upcoming = txOptions['period'] == 'm' || txOptions['period'] == null
        ? sortedTx()
            .where((t) =>
                '${t['date']}'.compareTo(to) > 0 &&
                '${t['date']}'.compareTo(today) > 0 &&
                (filter == 'all' || t['type'] == filter) &&
                (accFilter.isEmpty ||
                    t['acc'] == accFilter ||
                    t['to'] == accFilter))
            .toList()
        : <Data>[];
    return [
      transactionPeriodBar(),
      Row(children: [
        Expanded(
            child: smallMetric(
                ledger == null
                    ? tr('رصيد السيولة أول الفترة', 'Opening liquidity')
                    : tr('رصيد الحساب أول الفترة', 'Opening account balance'),
                money(ledger == null ? cash['open'] : ledgerRow?['open'] ?? 0,
                    ledger?['cur']))),
        const SizedBox(width: 8),
        Expanded(
            child: smallMetric(
                ledger == null
                    ? tr('إيرادات النتائج', 'Result income')
                    : adjustOnly
                        ? tr('تسويات بالزيادة', 'Upward adjustments')
                        : tr('مقبوضات النتائج', 'Filtered receipts'),
                money(
                    ledger == null
                        ? (q['invalid'] == true ? null : q['i'])
                        : receipts,
                    ledger?['cur']),
                color: ReferencePalette.of(context).income))
      ]),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(
            child: smallMetric(
                ledger == null
                    ? tr('مصروفات النتائج', 'Result expense')
                    : adjustOnly
                        ? tr('تسويات بالنقص', 'Downward adjustments')
                        : tr('مدفوعات النتائج', 'Filtered payments'),
                money(
                    ledger == null
                        ? (q['invalid'] == true ? null : q['o'])
                        : payments,
                    ledger?['cur']),
                color: ReferencePalette.of(context).expense)),
        const SizedBox(width: 8),
        Expanded(
            child: smallMetric(
                tr('صافي النتائج', 'Net result'),
                money(
                    ledger == null
                        ? (q['invalid'] == true ? null : n(q['i']) - n(q['o']))
                        : ledgerNet,
                    ledger?['cur']),
                tinted: true))
      ]),
      const SizedBox(height: 4),
      DisplayText(
          ledger == null
              ? '${tr('السيولة آخر الفترة', 'Closing liquidity')}: ${money(cash['close'])} · ${tr('الصافي = الإيرادات − المصروفات؛ ليس رصيد الحساب', 'Net = income − expenses; distinct from account balance')}'
              : '${tr('رصيد الحساب آخر الفترة', 'Closing account balance')}: ${money(ledgerRow?['close'] ?? 0, ledger['cur'])}${ledgerAdjustment != 0 && !adjustOnly ? ' · ${tr('تسويات النتائج', 'Filtered adjustments')}: ${money(ledgerAdjustment, ledger['cur'])}' : ''}',
          style: TextStyle(
              fontSize: 12, color: ReferencePalette.of(context).muted)),
      const SizedBox(height: 10),
      ReferenceSegments(
          labels: [
            DisplayText(tr('🧾 الكل', '🧾 All')),
            DisplayText(tr('📥 إيراد', '📥 Income')),
            DisplayText(tr('📤 مصروف', '📤 Expense')),
            DisplayText(tr('⇄ تحويل', '⇄ Transfer'))
          ],
          selected: ['all', 'in', 'out', 'tr'].indexOf(filter),
          onChanged: (i) =>
              refreshView(() => filter = ['all', 'in', 'out', 'tr'][i])),
      const SizedBox(height: 10),
      ...activeTransactionFilters(),
      if (upcoming.isNotEmpty)
        ReferenceCard(
            child: Column(children: [
          sectionTitle(tr('⏳ حركات قادمة', '⏳ Upcoming transactions')),
          DisplayText(
              tr('لا تؤثر على الرصيد الحالي حتى يحل تاريخها',
                  'They do not affect the current balance until their date'),
              style: TextStyle(
                  fontSize: 11, color: ReferencePalette.of(context).muted)),
          ...upcoming.take(15).map(txTile)
        ])),
      ReferenceCard(child: Column(children: transactionGroups(list)))
    ];
  }

  Future<void> transactionActions(Data t) async {
    await showModalBottomSheet(
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              ListTile(
                  title: DisplayText(
                      '${typeName(t['type'])} · ${fmt(n(t['amt']), t['cur'])}'),
                  subtitle: DisplayText('${t['date']}\n${t['note'] ?? ''}')),
              ListTile(
                  leading: const Icon(Icons.edit_outlined),
                  title: DisplayText(tr('تعديل', 'Edit')),
                  onTap: () {
                    Navigator.pop(ctx);
                    transactionForm(existing: t);
                  }),
              if (w.linked(t))
                ListTile(
                    leading: const Icon(Icons.link_off),
                    title: DisplayText(tr('فصل الارتباط', 'Unlink')),
                    onTap: () async {
                      Navigator.pop(ctx);
                      if (await confirm(
                          tr('فصل الحركة؟', 'Unlink transaction?'),
                          tr('ستصبح الحركة مستقلة عن سجلها المرتبط.',
                              'The transaction becomes independent of its linked record.'))) {
                        await change(() => w.unlink(t['id']));
                      }
                    }),
              ListTile(
                  leading: Icon(Icons.delete_outline,
                      color: ReferencePalette.of(context).expense),
                  title: DisplayText(tr('حذف', 'Delete')),
                  onTap: () async {
                    Navigator.pop(ctx);
                    if (await confirm(
                        tr('حذف الحركة؟', 'Delete transaction?'),
                        tr('يمكن التراجع بعد الحذف مباشرة.',
                            'You can undo immediately after deletion.'))) {
                      await change(() => w.removeTx(t['id']));
                    }
                  })
            ])));
  }

  Future<void> transactionForm({String type = 'out', Data? existing}) async {
    if (w.accounts.where((a) => w.liquid(a) && a['arch'] != 1).isEmpty) {
      message(tr('أضف حسابًا أولًا', 'Add an account first'));
      await accountForm();
      return;
    }
    type = existing?['type'] ?? type;
    final opts = accountOptions(cashOnly: true);
    for (final key in ['acc', 'to']) {
      final retained = existing?[key];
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
    final cats = w
        .list('cat')
        .where((c) => c['t'] == (type == 'tr' ? 'out' : type))
        .toList();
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
              value: existing == null ? '' : n(existing['amt']) / 100),
          field('acc', 'الحساب', 'Account',
              options: {
                ...opts,
                // Expense only (the editor shows them last in the account row):
                // consume a prepaid balance or accrue a liability.
                for (final a in w.accounts.where((a) =>
                    a['arch'] != 1 &&
                    (a['type'] == 'pre' || a['type'] == 'acr')))
                  '${a['id']}': '${a['name']} · ${symbol(a['cur'])}'
              },
              value: existing?['acc'] ??
                  VoiceEngine(w).defaultAccount(w.accounts
                      .where((a) => w.liquid(a) && a['arch'] != 1)
                      .toList())?['id']),
          field('to', 'حساب التحويل إليه', 'Transfer destination',
              options: {'': tr('لا يوجد', 'None'), ...opts},
              value: existing?['to']),
          field('amt2', 'مبلغ الاستلام عند التحويل (اختياري)',
              'Transfer received amount (optional)',
              number: true,
              value: existing == null
                  ? ''
                  : n(existing['amt2']) > 0
                      ? n(existing['amt2']) / 100
                      : ''),
          field('cat', 'التصنيف', 'Category',
              options: {
                for (final c in w.list('cat')) '${c['n']}': catName(c['n'])
              },
              value: existing?['cat'] ?? cats.firstOrNull?['n'] ?? ''),
          field('date', 'التاريخ', 'Date',
              type: 'date', value: existing?['date'] ?? today),
          field('tm', 'الوقت HH:MM', 'Time HH:MM',
              value: existing?['tm'] ?? DateFormat.Hm().format(DateTime.now())),
          field('note', 'ملاحظة', 'Note', value: existing?['note']),
          field('incomeMonthOffset', 'احتساب الإيراد في التقارير',
              'Income reporting month',
              value: '${existing?['incomeMonthOffset'] ?? 0}',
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
              value: existing == null
                  ? ''
                  : w.transactions
                          .where((t) => t['feeFor'] == existing['id'])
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
      final ledger = w.account(r['acc']);
      if (ledger != null && !w.liquid(ledger)) {
        if (r['type'] != 'out') {
          throw StateError(tr(
              'المقدم والمستحق متاحان للمصروف فقط',
              'Prepaid and accrued accounts are available for expenses only'));
        }
        if (ledger['type'] == 'pre' &&
            existing == null &&
            v > w.balance(ledger, '${r['date']}') + 1e-6) {
          throw StateError(tr('رصيد المقدم لا يغطي الاستهلاك',
              'Prepaid balance does not cover this consumption'));
        }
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
        w.s['lastAcc'] = t['acc'];
        final tx = w.transactions.where((x) => x['feeFor'] != t['id']).toList();
        w.s['tx'] = tx;
        if (r['type'] == 'tr' && r['fee'] != '') {
          final fee = amount(r['fee']);
          if (fee > 0) {
            w.putTx({
              'id': id(),
              'type': 'out',
              'amt': fee,
              'av': fee,
              'acc': r['acc'],
              'date': r['date'],
              'cat': 'مصروفات بنكية',
              'feeFor': t['id'],
              'note': r['note']
            });
          }
        }
      });
    } catch (e) {
      message('$e', error: true);
    }
  }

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
            DisplayText(
                tr(
                    allSavings
                        ? 'المبالغ المجنبة للادخار'
                        : 'إجمالي النقدية والبنوك',
                    allSavings ? 'Reserved savings' : 'Cash and bank accounts'),
                style: const TextStyle(fontSize: 12, color: Colors.white70)),
            ReferenceMoneyText(
                allSavings ? money(reserve) : safeMoney(w.available),
                style: const TextStyle(
                    fontSize: 28, height: 1.25, fontWeight: FontWeight.w800)),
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
            if (totals.length > 1)
              Row(children: [
                for (final e in totals.entries)
                  Expanded(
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
                      DisplayText(
                          '${OriginalData.values['flags'][group.key] ?? ''} ${en ? group.key : OriginalData.values['currencies'][group.key]?[0] ?? group.key}',
                          style: const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w800)),
                      const Spacer(),
                      ReferenceMoneyText(symbol(group.key),
                          style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: ReferencePalette.of(context).muted))
                    ]),
                  if (grouped.length > 1)
                    Divider(height: 10, color: ReferenceStyle.line(context)),
                  if (group.value.any((a) => w.reserved(a) > 0))
                    purposeTotals(
                        fmt(
                            group.value.fold(0.0,
                                (v, a) => v + w.balance(a) - w.reserved(a)),
                            group.key),
                        fmt(group.value.fold(0.0, (v, a) => v + w.reserved(a)),
                            group.key)),
                  for (final a in group.value) accountPanel(a)
                ]))
    ];
  }

  Widget heroTotal(String label, String amount) => Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
          border:
              Border(bottom: BorderSide(color: Colors.white.withOpacity(.19)))),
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
  Widget purposeTotal(String label, String amount) => Container(
      padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 10),
      decoration: BoxDecoration(
          color: ReferenceStyle.panel(context),
          borderRadius: BorderRadius.circular(10)),
      child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            DisplayText(label,
                style: TextStyle(
                    fontSize: 11, color: ReferencePalette.of(context).muted)),
            const SizedBox(width: 8),
            const Spacer(),
            ReferenceInlineMoney(amount,
                style: const TextStyle(
                    fontSize: 14, height: 1.6, fontWeight: FontWeight.w800))
          ]));

  Widget accountPanel(Data a) {
    final bal = w.balance(a),
        reserved = w.reserved(a),
        first = '$monthNow-01',
        before =
            dateKey(DateTime.parse(first).subtract(const Duration(days: 1)));
    final flows = rows(w.cash(first, today,
        accounts: ['${a['id']}'], includeSavings: true)['rows']);
    final flow = flows.firstOrNull;
    final incoming = n(flow?['in']),
        outgoing = n(flow?['out']),
        adjustments = n(flow?['adjust']);
    final hasAdjustments = w.list('rcn').any((r) =>
            r['acc'] == a['id'] &&
            '${r['date']}'.compareTo(first) >= 0 &&
            '${r['date']}'.compareTo(today) <= 0) ||
        w.transactions.any((t) =>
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
                    purposeTotals(
                        fmt(bal - reserved, a['cur']), fmt(reserved, a['cur'])),
                  if (incoming + outgoing > 0) const SizedBox(height: 11),
                  if (incoming + outgoing > 0)
                    ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: Row(children: [
                          Expanded(
                              flex: max(1, incoming.round()),
                              child: Container(
                                  height: 6,
                                  color: ReferencePalette.of(context).income)),
                          Expanded(
                              flex: max(1, outgoing.round()),
                              child: Container(
                                  height: 6,
                                  color: ReferencePalette.of(context).expense))
                        ])),
                  const SizedBox(height: 10),
                  Row(children: [
                    for (final pair in [
                      [
                        tr('بداية الشهر', 'Opening'),
                        w.balance(a, before),
                        'open'
                      ],
                      [tr('مقبوضات', 'Receipts'), incoming, 'in'],
                      [tr('مدفوعات', 'Payments'), -outgoing, 'out'],
                      if (hasAdjustments)
                        [tr('تسويات', 'Adjustments'), adjustments, 'adjust']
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
                      .withOpacity(.8),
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
    Widget total(String label, double value) => Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          DisplayText(label,
              style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.white70)),
          ReferenceMoneyText(fmt(value, a['cur']),
              style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Colors.white))
        ]));
    return [
      ReferenceCard(
          hero: true,
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            DisplayText('${a['name']} · ${typeName(a['type'])}',
                style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.white70)),
            ReferenceMoneyText(fmt(w.balance(a) * sign, a['cur']),
                style: TextStyle(
                    fontSize: referenceHeroAmountSize(context),
                    height: 1.25,
                    fontWeight: FontWeight.w800,
                    color: Colors.white)),
            const SizedBox(height: 12),
            Row(children: [
              total(tr('رصيد أول الفترة', 'Opening balance'),
                  n(statement['open']) * sign),
              const SizedBox(width: 12),
              total(tr('رصيد آخر الفترة', 'Closing balance'),
                  n(statement['end']) * sign)
            ]),
            if (w.liquid(a) && w.reserved(a) > 0)
              kv(tr('المبلغ المجنب للادخار', 'Reserved savings'),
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
        if (entries.isEmpty) empty('لا حركات', 'No entries'),
        for (final group in groups.entries) ...[
          Container(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
              decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [
                    colors.primarySoft.withOpacity(.65),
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

  Future<void> accountForm([Data? a]) async {
    if (a != null && ['pre', 'acr'].contains(a['type'])) {
      await prepaidAccountForm(a: a);
      return;
    }
    final r = await form(
        tr(a == null ? 'حساب جديد' : 'تعديل الحساب',
            a == null ? 'New account' : 'Edit account'),
        [
          field('name', 'اسم الحساب', 'Account name', value: a?['name']),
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
    try {
      final v = amount(r['open']);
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
      await change(() {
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
    if (a != null && mounted) {
      await showModalBottomSheet(
          context: context,
          builder: (ctx) => SafeArea(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                ListTile(
                    title: DisplayText(tr(
                        a['arch'] == 1 ? 'إلغاء الأرشفة' : 'أرشفة الحساب',
                        a['arch'] == 1 ? 'Unarchive' : 'Archive')),
                    onTap: () {
                      Navigator.pop(ctx);
                      change(() {
                        a['arch'] = a['arch'] == 1 ? 0 : 1;
                        w.putAccount(a);
                      });
                    }),
                ListTile(
                    title: DisplayText(tr('حذف الحساب', 'Delete account'),
                        style: TextStyle(
                            color: ReferencePalette.of(context).expense)),
                    onTap: () async {
                      Navigator.pop(ctx);
                      if (w.transactions.any(
                          (t) => t['acc'] == a['id'] || t['to'] == a['id'])) {
                        message(tr('الحساب مرتبط بحركات؛ استخدم الأرشفة',
                            'Account has transactions; archive it instead'));
                        return;
                      }
                      if (await confirm(
                          tr('حذف الحساب؟', 'Delete account?'), a['name'])) {
                        await change(() => w.deleteRecord('accs', a['id']));
                        setState(() => detail = null);
                      }
                    })
              ])));
    }
  }

  Future<void> savingsForm(Data a) async {
    final r = await form(tr('تخصيص مبلغ للادخار', 'Reserve savings'), [
      field('amt', 'المبلغ المدخر', 'Reserved amount',
          value: n(a['savingsReserve']) == 0
              ? ''
              : formatEntryValue(n(a['savingsReserve']) / 100),
          number: true),
      field('date', 'التاريخ', 'Date', value: today, type: 'date')
    ], initial: {
      'cur': a['cur']
    }, summary: (v) {
      double reserved = n(a['savingsReserve']);
      try {
        final raw = '${v['amt'] ?? ''}'.trim();
        reserved = raw.isEmpty ? 0 : calculate(raw) * 100;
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
            tr('لا يغيّر التجنيب رصيد الحساب ولا ينشئ حركات. اترك المبلغ فارغًا أو ضع صفرًا لإلغاء التجنيب.',
                'Reserving savings does not change the balance or create transactions. Leave the amount blank or enter zero to cancel.'),
            style: TextStyle(
                fontSize: 11,
                height: 1.4,
                color: ReferencePalette.of(context).muted))
      ]);
    });
    if (r != null) {
      try {
        final raw = '${r['amt'] ?? ''}'.trim();
        final v = amount(raw.isEmpty ? '0' : raw);
        await change(() => w.setSavings(a, v, r['date']));
      } catch (e) {
        message('$e', error: true);
      }
    }
  }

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
            : null;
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
        ReferenceCard(
            child: DisplayText(
                '${tr('⚠️ تخصيصات الأهداف تتجاوز المدخرات الفعلية بمقدار', '⚠️ Goal allocations exceed actual savings by')} ${money(capacity['excess'])}',
                style: TextStyle(fontSize: 14, color: colors.expense))),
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
                          ]
                        ])
                          SizedBox(
                              width: (box.maxWidth - 9) / 2,
                              child: tile(item[0], item[1], summary: true))
                      ])),
              const SizedBox(height: 8),
              note(tr(
                  'التخصيصات اليدوية ثابتة، والنسبية تتحدث مع المدخرات. مجموعهما لا يتجاوز المدخرات الفعلية عند التخصيص.',
                  'Manual allocations are fixed; proportional allocations follow savings. Their combined total is limited to actual savings when allocating.'))
            ])),
      ReferenceCard(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        sectionTitle(tr('🎯 أهداف الادخار', '🎯 Savings goals'),
            action: tr('+ هدف', '+ Goal'),
            actionSize: 14,
            onPressed: () => goalForm()),
        for (final g in list)
          Builder(builder: (context) {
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
            return Container(
                margin: const EdgeInsets.only(top: 12),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                    color: colors.surface,
                    border:
                        Border.all(color: done ? colors.income : colors.border),
                    borderRadius: BorderRadius.circular(14)),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LayoutBuilder(
                          builder: (context, box) => Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    SizedBox(
                                        width: box.maxWidth > 300
                                            ? box.maxWidth - 210
                                            : box.maxWidth,
                                        child: DisplayText(
                                            '${done ? '✅ ' : ''}${g['name'] ?? g['n']}',
                                            style: const TextStyle(
                                                fontSize: 15,
                                                fontWeight: FontWeight.w700))),
                                    Wrap(spacing: 4, runSpacing: 4, children: [
                                      ReferenceChoice(
                                          fontSize: 12,
                                          weight: FontWeight.w600,
                                          selected: true,
                                          label: w.goalLinked(g)
                                              ? tr('تعديل التوزيع',
                                                  'Edit distribution')
                                              : tr('＋ تخصيص', '＋ Allocate'),
                                          onTap: () => w.goalLinked(g)
                                              ? goalDistribution(focus: g['id'])
                                              : allocateForm(g)),
                                      ReferenceChoice(
                                          fontSize: 12,
                                          foregroundColor: colors.text,
                                          label: tr('تعديل', 'Edit'),
                                          onTap: () => goalForm(g)),
                                      ReferenceChoice(
                                          fontSize: 12,
                                          foregroundColor: colors.expense,
                                          backgroundColor: colors.expenseSoft,
                                          label: tr('حذف', 'Delete'),
                                          onTap: () async {
                                            if (await confirm(
                                                tr('حذف الهدف؟',
                                                    'Delete goal?'),
                                                '${g['name']}'))
                                              await change(() => w.commitGoals(w
                                                  .list('goals')
                                                  .where(
                                                      (x) => x['id'] != g['id'])
                                                  .toList()));
                                          })
                                    ])
                                  ])),
                      Container(
                          margin: const EdgeInsets.symmetric(vertical: 8),
                          padding: const EdgeInsets.symmetric(
                              vertical: 5, horizontal: 8),
                          decoration: BoxDecoration(
                              color: colors.primarySoft,
                              borderRadius: BorderRadius.circular(8)),
                          child: DisplayText(
                              w.goalLinked(g)
                                  ? '${tr('مرتبط بالمدخرات الفعلية', 'Linked to actual savings')} · ${n(g['allocationShare']) / 100}%'
                                  : tr('تخصيص يدوي ثابت',
                                      'Fixed manual allocation'),
                              style: TextStyle(
                                  fontSize: 11,
                                  height: 1.6,
                                  color: colors.primary))),
                      note(
                          '${tr('عملة الهدف', 'Goal currency')}: ${symbol(g['cur'])}${validDate(g['date']) ? ' · ${DateFormat('dd/MM/yyyy').format(DateTime.parse(g['date']))}' : ''}'),
                      const SizedBox(height: 10),
                      Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                                child: tile(
                                    tr('المبلغ المخصص', 'Allocated amount'),
                                    money(saved, g['cur']))),
                            const SizedBox(width: 8),
                            Expanded(
                                child: tile(tr('المستهدف', 'Target'),
                                    money(target, g['cur'])))
                          ]),
                      const SizedBox(height: 10),
                      ClipRRect(
                          borderRadius: BorderRadius.circular(5),
                          child: ReferenceProgress(
                              value: (n(progress) / 100).clamp(0.0, 1.0),
                              minHeight: 10,
                              backgroundColor: colors.color('s3'))),
                      const SizedBox(height: 8),
                      Row(children: [
                        DisplayText(
                            progress == null ? '—' : '${progress.round()}%',
                            style: const TextStyle(fontSize: 12)),
                        const SizedBox(width: 8),
                        Expanded(
                            child: ReferenceMoneyText(
                                done
                                    ? tr('هدف مكتمل', 'Goal complete')
                                    : '${tr('متبقٍ', 'Remaining')} ${money(remaining, g['cur'])}',
                                textAlign: TextAlign.end,
                                style: const TextStyle(fontSize: 12)))
                      ]),
                      if (monthly != null && monthly > 0) ...[
                        const SizedBox(height: 8),
                        ReferenceMoneyText(
                            '${tr('ادخار شهري مطلوب', 'Required monthly saving')}: ${money(monthly, g['cur'])}',
                            style: TextStyle(fontSize: 12, color: colors.muted))
                      ],
                      if (validDate(g['date']) &&
                          '${g['date']}'.compareTo(today) < 0 &&
                          !done)
                        DisplayText(tr('تجاوز الموعد', 'Past target date'),
                            style:
                                TextStyle(fontSize: 14, color: colors.expense)),
                      if ('${g['note'] ?? ''}'.isNotEmpty) note('${g['note']}')
                    ]));
          }),
        if (list.isEmpty)
          empty('أضف هدفًا ثم اختر تخصيصًا يدويًا أو اربطه بالمدخرات الفعلية.',
              'Add a goal, then allocate manually or link it to actual savings.')
      ]))
    ];
  }

  Future<void> goalDistribution({String? focus}) async {
    final plan = w.goalPlan(),
        draft = w
            .list('goals')
            .map((g) => {
                  'id': g['id'],
                  'on': w.goalLinked(g),
                  'share': n(g['allocationShare']).toInt()
                })
            .toList();
    if (focus != null) {
      final row = draft.firstWhere((r) => r['id'] == focus);
      if (row['on'] != true) {
        row['on'] = true;
        final allowed = w.goalShareBudget(w.goalDistribution(draft)) ?? 0,
            used = draft.fold(0, (v, r) => v + n(r['share']).toInt());
        if (allowed > used) row['share'] = allowed - used;
      }
    }
    final controllers = {
      for (final r in draft)
        '${r['id']}':
            TextEditingController(text: formatEntryValue(n(r['share']) / 100))
    };
    List<Data> read() => draft.map((r) {
          final raw =
                  double.tryParse(asciiDigits(controllers['${r['id']}']!.text)),
              share = raw == null ? null : (raw * 100).round();
          if (r['on'] == true &&
              (raw == null ||
                  raw < 0 ||
                  raw > 100 ||
                  (raw * 100 - share!).abs() > 1e-6)) {
            throw StateError(tr(
                'أدخل نسبة من 0 إلى 100 بمنزلتين عشريتين كحد أقصى',
                'Enter 0–100% with at most two decimals'));
          }
          return {...r, 'share': r['on'] == true ? share : 0};
        }).toList();
    String? activeShare =
        focus ?? draft.where((r) => r['on'] == true).firstOrNull?['id'];
    bool replaceShare = true;
    await showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: false,
        builder: (ctx) => ControllerScope(
            controllers: controllers.values.toList(),
            child: StatefulBuilder(builder: (ctx, update) {
              Data? capacity;
              String? error;
              try {
                capacity = w.goalCapacity(w.goalDistribution(read()));
              } catch (e) {
                error = '$e';
              }
              void distribute({String? id}) {
                try {
                  final rows = read(),
                      active = rows.where((r) => r['on'] == true).toList();
                  if (active.isEmpty) {
                    throw StateError(tr('اختر هدفًا واحدًا على الأقل',
                        'Select at least one goal'));
                  }
                  final allowed = w.goalShareBudget(w.goalDistribution(rows));
                  if (allowed == null) throw StateError('FX');
                  if (id == null) {
                    final each = allowed ~/ active.length,
                        extra = allowed - each * active.length;
                    for (var i = 0; i < active.length; i++) {
                      controllers['${active[i]['id']}']!.text =
                          '${(each + (i < extra ? 1 : 0)) / 100}';
                    }
                  } else {
                    final used = rows
                        .where((r) => r['on'] == true && r['id'] != id)
                        .fold(0, (v, r) => v + n(r['share']).toInt());
                    if (used > allowed) {
                      throw StateError(tr('خفّض التخصيصات الأخرى أولًا',
                          'Reduce other allocations first'));
                    }
                    controllers[id]!.text = '${(allowed - used) / 100}';
                  }
                  update(() {});
                } catch (e) {
                  message('$e', error: true);
                }
              }

              return Padding(
                  padding: EdgeInsets.fromLTRB(0, EntryMetrics(ctx).top, 0,
                      MediaQuery.viewInsetsOf(ctx).bottom + 6),
                  child: ConstrainedBox(
                      constraints: BoxConstraints(
                          maxHeight: MediaQuery.sizeOf(ctx).height * .99 -
                              MediaQuery.viewInsetsOf(ctx).bottom -
                              8),
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: insetEntryChildren([
                            DisplayText(
                                tr('ربط المدخرات وتوزيعها',
                                    'Link and distribute savings'),
                                style: const TextStyle(
                                    fontSize: 16, fontWeight: FontWeight.w800)),
                            kv(
                                tr('إجمالي المدخرات الفعلية',
                                    'Total actual savings'),
                                money(plan['pool'])),
                            DisplayText(
                                tr('المبالغ المجنبة للادخار وقيمة الذهب. تتحدث المخصصات تلقائيًا؛ لا تُنقل أموال بين الحسابات.',
                                    'Reserved savings plus gold value. Allocations update automatically; no money moves between accounts.'),
                                style: TextStyle(
                                    fontSize: 11,
                                    color: ReferencePalette.of(context).muted)),
                            Flexible(
                                child: SingleChildScrollView(
                                    child: Column(children: [
                              for (final r in draft)
                                Builder(builder: (c) {
                                  final g = w
                                      .list('goals')
                                      .firstWhere((g) => g['id'] == r['id']);
                                  return Padding(
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 8),
                                      child: Column(children: [
                                        CheckboxListTile(
                                            contentPadding: EdgeInsets.zero,
                                            title: Text('${g['name']}'),
                                            subtitle: DisplayText(
                                                money(g['target'], g['cur'])),
                                            value: r['on'] == true,
                                            onChanged: (v) =>
                                                update(() => r['on'] = v)),
                                        Row(children: [
                                          Expanded(
                                              child: TextField(
                                                  controller:
                                                      controllers['${r['id']}'],
                                                  key: ValueKey(
                                                      'allocation-share-${r['id']}'),
                                                  enabled: r['on'] == true,
                                                  readOnly: true,
                                                  style: const TextStyle(
                                                      fontSize: 14,
                                                      height: 1.4),
                                                  onTap: () {
                                                    FocusScope.of(ctx)
                                                        .unfocus();
                                                    update(() {
                                                      activeShare =
                                                          '${r['id']}';
                                                      replaceShare = true;
                                                    });
                                                  },
                                                  keyboardType:
                                                      const TextInputType
                                                          .numberWithOptions(
                                                          decimal: true),
                                                  decoration: entryDecoration(
                                                      ctx,
                                                      hint: tr(
                                                          'حصة المدخرات (%)',
                                                          'Savings share (%)')),
                                                  onChanged: (_) =>
                                                      update(() {}))),
                                          TextButton(
                                              onPressed: () =>
                                                  distribute(id: r['id']),
                                              child: DisplayText(
                                                  tr('المتبقي', 'Remainder')))
                                        ])
                                      ]));
                                })
                            ]))),
                            DisplayText(
                                error ??
                                    '${tr('مجموع النسب', 'Total shares')}: ${n(capacity?['share']) / 100}% · ${tr('إجمالي التخصيصات', 'Total allocations')}: ${money(capacity?['totalAllocated'])} · ${tr('المتاح بعد التخصيص', 'Available after allocation')}: ${money(capacity?['free'])}',
                                style: TextStyle(
                                    fontSize: 11,
                                    color: error != null ||
                                            n(capacity?['excess']) > 0
                                        ? ReferencePalette.of(context).expense
                                        : ReferencePalette.of(context).muted)),
                            EntryFooter(
                                child: Row(children: [
                              Expanded(
                                  child: TextButton(
                                      onPressed: () => distribute(),
                                      child: DisplayText(tr(
                                          'تقسيم بالتساوي', 'Split equally')))),
                              Expanded(
                                  child: FilledButton(
                                      onPressed: () async {
                                        try {
                                          final next =
                                              w.goalDistribution(read());
                                          if (await change(
                                                  () => w.commitGoals(next)) &&
                                              ctx.mounted) Navigator.pop(ctx);
                                        } catch (e) {
                                          message('$e', error: true);
                                        }
                                      },
                                      child: DisplayText(tr('حفظ', 'Save'))))
                            ])),
                            if (activeShare != null &&
                                draft.any((r) =>
                                    r['id'] == activeShare && r['on'] == true))
                              ReferenceNumberPad(
                                  english: en,
                                  onDone: () =>
                                      update(() => activeShare = null),
                                  onClear: () => update(
                                      () => controllers[activeShare]!.clear()),
                                  onKey: (key) => update(() {
                                        final control =
                                            controllers[activeShare]!;
                                        if (key == '=') {
                                          try {
                                            control.text = evaluateEntryNumber(
                                                control.text);
                                            replaceShare = true;
                                          } catch (_) {}
                                        } else if (key == '⌫') {
                                          control.text = control.text.isEmpty
                                              ? ''
                                              : control.text.substring(
                                                  0, control.text.length - 1);
                                          replaceShare = false;
                                        } else {
                                          if (replaceShare &&
                                              RegExp(r'^[0-9.]$').hasMatch(key))
                                            control.clear();
                                          replaceShare = false;
                                          control.text += key;
                                        }
                                      }))
                          ], EntryMetrics(ctx).inset))));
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
          'id': g?['id'] ?? id(),
          'target': entryAmount(r['target'], r['cur']),
          'saved': g != null && w.goalLinked(g)
              ? w.convert(n(saved), g['cur'], r['cur'])
              : saved
        }..remove('__delete');
        w.commitGoals(
            [...w.list('goals').where((x) => x['id'] != g?['id']), row]);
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
          action: tr('+ إضافة', '+ Add'), onPressed: goldBuyForm),
      if (price <= 0)
        ReferenceButton(
            onPressed: manualGoldPrice,
            child: DisplayText(tr('⚠️ حدّد سعر الذهب لحساب القيمة والربح',
                '⚠️ Set the gold price to calculate value and profit'))),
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
                    InkWell(
                        onTap: manualGoldPrice,
                        child: metric(
                            tr('سعر اليوم · عيار ٢٤', 'Today’s price · 24K'),
                            price > 0
                                ? safeMoney(() => w.toBase(price * 100, 'USD'))
                                : '—',
                            color: colors.gold))
                  ])
                    SizedBox(width: (box.maxWidth - 8) / 2, child: item)
                ])),
        Row(children: [
          Expanded(
              child: DisplayText(
                  '${tr('آخر تحديث', 'Last update')}: ${n(w.s['gold']?['ts']) <= 0 ? '—' : DateFormat('dd/MM HH:mm').format(DateTime.fromMillisecondsSinceEpoch(n(w.s['gold']['ts']).toInt()))} · ${w.s['gold']?['source'] ?? ''}',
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
            (l) => goldKarat == 'all' || '${n(l['k']).toInt()}' == goldKarat))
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
                          decoration: BoxDecoration(
                              color: colors.goldSoft,
                              borderRadius: BorderRadius.circular(12)),
                          child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                DisplayText('${n(lot['k']).toInt()}',
                                    style: TextStyle(
                                        fontSize: 16,
                                        height: 1.05,
                                        fontWeight: FontWeight.w700,
                                        color: colors.gold)),
                                DisplayText(tr('عيار', 'Karat'),
                                    style: TextStyle(
                                        fontSize: 9,
                                        fontWeight: FontWeight.w700,
                                        color: colors.gold))
                              ])),
                      const SizedBox(width: 10),
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            DisplayText(goldLotName(lot),
                                style: const TextStyle(
                                    fontSize: 14, fontWeight: FontWeight.w700)),
                            DisplayText(
                                '${weight(w.remainingGold(lot))} ${tr('جم', 'g')} · ${DateFormat('dd/MM/yyyy').format(DateTime.parse(lot['d']))}',
                                style: TextStyle(
                                    fontSize: 11.5, color: colors.muted)),
                            ReferenceMoneyText(
                                lotCost == null
                                    ? tr('بدون سعر شراء', 'No purchase price')
                                    : '${tr('التكلفة', 'Cost')} ${money(lotCost)}',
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
            'Add your first gold lot and track its value and gains'),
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
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                  color: p.goldSoft, borderRadius: BorderRadius.circular(14)),
              child: DisplayText(
                  '${formatEntryValue(karat)} ${tr('عيار', 'K')}',
                  style:
                      TextStyle(color: p.gold, fontWeight: FontWeight.w800))),
          const SizedBox(width: 12),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                DisplayText(goldLotName(lot),
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w800)),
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
                    cell(tr('مكافئ عيار ٢٤', '24K equivalent'),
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

  List<Widget> budgetPage() {
    final total = w.budget(month),
        items = rows(total['items']),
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
      monthPicker(),
      if (items.isNotEmpty)
        ReferenceCard(
            hero: true,
            radius: 14,
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DisplayText(
                      '${tr('المتبقي من موازنة', 'Budget remaining for')} ${monthLabel(month)}',
                      style:
                          const TextStyle(fontSize: 13, color: Colors.white70)),
                  ReferenceMoneyText(money(total['remaining']),
                      style: TextStyle(
                          fontSize: referenceHeroAmountSize(context),
                          fontWeight: FontWeight.w800,
                          color: n(total['remaining']) < 0
                              ? const Color(0xfffecaca)
                              : Colors.white)),
                  const SizedBox(height: 10),
                  ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: ReferenceProgress(
                          radius: 6,
                          fillRadius: 6,
                          value: (n(percent) / 100).clamp(0.0, 1.0),
                          minHeight: 10,
                          color: n(percent) > 100
                              ? ReferencePalette.of(context).expense
                              : n(percent) >= 80
                                  ? ReferencePalette.of(context).gold
                                  : ReferencePalette.of(context).primary,
                          backgroundColor: const Color(0x33ffffff))),
                  const SizedBox(height: 6),
                  Row(children: [
                    DisplayText(tr('استهلاك الموازنة', 'Budget used'),
                        style: const TextStyle(
                            fontSize: 11, color: Colors.white70)),
                    const Spacer(),
                    DisplayText(percent == null ? '—' : '${percent.round()}%',
                        style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Colors.white))
                  ]),
                  if (left > 0) ...[
                    Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Row(children: [
                          Expanded(
                              child: DisplayText(
                                  tr('📅 حصة كل يوم متبق من الموازنة',
                                      '📅 Budget share per remaining day'),
                                  style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white))),
                          const SizedBox(width: 10),
                          ReferenceMoneyText(
                              total['remaining'] == null
                                  ? '—'
                                  : fmt(moneyRound(
                                      n(total['remaining']) / left, w.base)),
                              style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white))
                        ])),
                    DisplayText(
                        '${tr('المتبقي من الموازنة', 'Remaining budget')} ÷ $left ${tr('يومًا (شاملًا اليوم)', 'days (including today)')}',
                        style: const TextStyle(
                            fontSize: 10, color: Colors.white70))
                  ],
                  const SizedBox(height: 10),
                  Row(children: [
                    for (final pair in [
                      [
                        tr('إجمالي موازنة الشهر', 'Month budget total'),
                        total['plan']
                      ],
                      [tr('المصروف', 'Spent'), total['spent']]
                    ])
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            DisplayText('${pair[0]}',
                                style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white70)),
                            const SizedBox(height: 3),
                            ReferenceMoneyText(money(pair[1]),
                                style: const TextStyle(
                                    fontSize: 16,
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700))
                          ]))
                  ])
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
                                        if (n(r['plan']) > 0 &&
                                            r['forecast'] != null) ...[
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
          'archived': true,
          'excludePrepaid': w.s['bc']?['ex'] == 1 || w.s['bc']?['ex'] == true
        };
      });
  Widget referenceInsight(String icon, String text) => Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 11),
      decoration: BoxDecoration(
          color: ReferencePalette.of(context).panel,
          borderRadius: BorderRadius.circular(12)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        DisplayText(icon, style: const TextStyle(fontSize: 17, height: 1.3)),
        const SizedBox(width: 10),
        Expanded(
            child: ReferenceMoneyText(text,
                style: const TextStyle(fontSize: 13, height: 1.55)))
      ]));

  Widget reportHeading(String label) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DisplayText(label,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)));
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

    final result = <Widget>[
      monthPicker(),
      if (reportFiltersOpen) reportFilterCard(),
      ReferenceSegments(
          labels: [
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              const ReferenceReportIcon(0),
              const SizedBox(width: 4),
              DisplayText(tr('الملخص', 'Summary'))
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
          onChanged: (i) => refreshView(() => reportTab = i)),
      const SizedBox(height: 10)
    ];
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
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            DisplayText(
                tr('صافي الفترة (إيرادات − مصروفات)',
                    'Period net (income − expenses)'),
                style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.white70)),
            ReferenceMoneyText(money(net),
                style:
                    const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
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
      result.add(ReferenceCard(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        reportHeading(tr('ملاحظات ذكية', 'Smart insights')),
        if (rankCats.isNotEmpty)
          referenceInsight('🏷️',
              '${tr('أعلى تصنيف إنفاقًا:', 'Top spending category:')} ${catIcon(rankCats.first.key, 'out')} ${catName(rankCats.first.key)} — ${n(expense) > 0 ? (n(rankCats.first.value) / n(expense) * 100).toStringAsFixed(2) : '0'}% ${tr('من المصروفات', 'of expenses')} (${money(rankCats.first.value)}).'),
        if (days.isNotEmpty)
          referenceInsight('📅',
              '${tr('أكثر يوم إنفاقًا:', 'Highest spending day:')} ${DateFormat('d MMMM', en ? 'en' : 'ar').format(DateTime.parse(days.first.key))} (${money(days.first.value['o'])}).'),
        if (net != null && net < 0)
          referenceInsight('⚠️',
              '${tr('المصروفات تجاوزت الإيرادات بمقدار', 'Expenses exceeded income by')} ${money(-net)}.')
        else if (ratio != null)
          referenceInsight('💰',
              '${tr('وفّرت', 'You saved')} ${percent(ratio)} ${tr('من دخلك', 'of your income')} (${money(net)}).'),
        referenceInsight('🔭',
            '${tr('المصروفات المتوقعة بنهاية الشهر:', 'Projected month-end expenses:')} ${money(SpendingForecast.month(w, accounts: accounts, categories: cats, currencies: curs, archived: arch)?['total'])}${tr('، حسب النمط المسجل والمصروفات المجدولة.', ', based on recorded patterns and scheduled expenses.')}'),
        referenceInsight('🗓️',
            '${tr('أنفقت في', 'Spending on')} $spendingDays ${tr('من', 'of')} ${elapsed.toInt()} ${tr('يوم', 'days')}.'),
      ])));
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
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            DisplayText(tr('صافي التدفقات النقدية', 'Net cash flow'),
                style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.white70)),
            ReferenceMoneyText(
                money(cash['invalid'] == true
                    ? null
                    : n(cash['in']) - n(cash['out'])),
                style: const TextStyle(
                    fontSize: 28,
                    height: 1.25,
                    fontWeight: FontWeight.w800,
                    color: Colors.white)),
            const SizedBox(height: 6),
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
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(
                  child: DisplayText(tr('صافي الأصول', 'Net assets'),
                      style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.white70))),
              Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                      color: Colors.white.withOpacity(.22),
                      borderRadius: BorderRadius.circular(99)),
                  child: DisplayText(
                      DateFormat('dd/MM/yyyy').format(DateTime.parse(to)),
                      style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Colors.white)))
            ]),
            ReferenceMoneyText(money(v('net')),
                style: const TextStyle(
                    fontSize: 28,
                    height: 1.25,
                    fontWeight: FontWeight.w800,
                    color: Colors.white)),
            const SizedBox(height: 6),
            DisplayText(tr('الأصول − الالتزامات', 'Assets − liabilities'),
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
    return result;
  }

  List<Widget> more() => [
        ReferenceCard(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
            child: Column(children: [
              moreRow(
                  '🗓️',
                  tr('المقدم والمستحق', 'Prepaid and accrued'),
                  tr('تمويل واستهلاك وتسوية',
                      'Funding, recognition and settlement'),
                  () => openDynamic(
                      tr('المقدم والمستحق', 'Prepaid and accrued'),
                      prepaidPage)),
              moreRow(
                  '🤝',
                  tr('الديون والحقوق', 'Debts and rights'),
                  tr('السلف والاستلام والسداد',
                      'Loans, receipts and repayment'),
                  () => openDynamic(tr('الديون والحقوق', 'Debts and rights'),
                      referenceDebts)),
              moreRow(
                  '⚖️',
                  tr('تسويات الأرصدة', 'Balance adjustments'),
                  tr('مطابقة أرصدة البنك والنقد',
                      'Reconcile bank and cash balances'),
                  () => openDynamic(tr('تسويات الأرصدة', 'Balance adjustments'),
                      reconciliationPage)),
              moreRow(
                  '🔁',
                  tr('الحركات المتكررة', 'Recurring transactions'),
                  tr('رواتب واشتراكات دورية',
                      'Recurring salaries and subscriptions'),
                  () => openDynamic(
                      tr('الحركات المتكررة', 'Recurring transactions'),
                      recurringPage)),
              moreRow(
                  '✅',
                  tr('المهام والملاحظات', 'Tasks and notes'),
                  '${w.list('tasks').where((t) => n(t['d']) == 0).length} ${tr('مهمة مفتوحة', 'open tasks')} · ${w.list('notes').length} ${tr('ملاحظة', 'notes')}',
                  () => openDynamic(
                      tr('المهام والملاحظات', 'Tasks and notes'), notesHub,
                      onSwipe: notesSwipe)),
              moreRow(
                  '⚙️',
                  tr('الإعدادات', 'Settings'),
                  tr('اللغة والمظهر والخصوصية والنسخ الاحتياطي',
                      'Language, appearance, privacy and backups'),
                  () => openDynamic(tr('الإعدادات', 'Settings'), settingsPage),
                  divider: false)
            ]))
      ];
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
                build: build,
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

  Widget debtTile(Data d, {bool report = false}) => ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(d['dir'] == 'out' ? Icons.call_received : Icons.call_made,
          color: d['dir'] == 'out'
              ? ReferencePalette.of(context).income
              : ReferencePalette.of(context).expense),
      title: Text('${d['who']}',
          style: TextStyle(
              fontSize: report ? 13 : 14,
              fontWeight: report ? FontWeight.w800 : FontWeight.w700)),
      subtitle: DisplayText(
          '${d['dir'] == 'out' ? tr('لي عنده', 'Receivable') : tr('عليّ', 'Payable')} · ${d['due'] ?? ''}'),
      trailing: ReferenceMoneyText(fmt(w.debtLeftAt(d, today), d['cur']),
          style: TextStyle(
              fontSize: report ? 13 : 14,
              fontWeight: report ? FontWeight.w800 : FontWeight.w700,
              color: d['dir'] == 'out'
                  ? ReferencePalette.of(context).income
                  : ReferencePalette.of(context).expense)),
      onTap: () => debtActions(d));
  Future<void> debtForm([Data? d]) async {
    final r = await form(
        tr(d == null ? 'إضافة حق أو دين' : 'تعديل حق أو دين',
            d == null ? 'Add receivable or debt' : 'Edit receivable or debt'),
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
          field('acc', 'الحساب', 'Account', options: {
            '': tr('دون حركة مالية', 'No cash transaction'),
            ...accountOptions(cashOnly: true)
          }),
          field('date', 'التاريخ', 'Date',
              value: d?['date'] ?? today, type: 'date'),
          field('due', 'تاريخ الاستحقاق', 'Due date',
              value: d?['due'] ?? '', type: 'date'),
          field('note', 'ملاحظة', 'Note', value: d?['note']),
          if (d != null)
            field('unlinked', 'مسدد سابق خارج سجل الدفعات',
                'Earlier unrecorded repayments',
                number: true, value: w.debtUnlinked(d) / 100),
          if (d != null)
            field('factor', 'سعر تحويل عملة الدين عند تغييرها',
                'Old to new debt currency rate',
                number: true, value: 1)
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
      final amt = amount(r['amt']);
      if (amt <= 0 || r['who'] == '') {
        throw StateError(tr('راجع الاسم والمبلغ', 'Check name and amount'));
      }
      await change(() {
        if (d != null) {
          w.editDebt(d['id'], {
            ...d,
            ...r,
            'amt': amt,
            'unlinked': amount(r['unlinked']),
            'factor': n(asciiDigits(r['factor']))
          });
        } else {
          w.newDebt({...r, 'id': id(), 'amt': amt}, r['acc']);
        }
      });
    } catch (e) {
      message('$e', error: true);
    }
  }

  Future<void> debtActions(Data d, {String? initialChoice}) async {
    final choice = initialChoice ??
        await showModalBottomSheet<String>(
            context: context,
            builder: (ctx) => SafeArea(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                  ListTile(
                      title: DisplayText(tr('تسجيل دفعة', 'Record payment')),
                      onTap: () => Navigator.pop(ctx, 'pay')),
                  ListTile(
                      title: DisplayText(tr('سجل الحركات والدفعات',
                          'Transactions and repayments')),
                      onTap: () => Navigator.pop(ctx, 'history')),
                  ListTile(
                      title: DisplayText(tr('تعديل', 'Edit')),
                      onTap: () => Navigator.pop(ctx, 'edit')),
                  ListTile(
                      title: DisplayText(
                          tr('حذف الدين وحركاته',
                              'Delete debt and its transactions'),
                          style: TextStyle(
                              color: ReferencePalette.of(context).expense)),
                      onTap: () => Navigator.pop(ctx, 'delete'))
                ])));
    if (choice == 'history') {
      await openDynamic(
          tr('سجل الحركات والدفعات', 'Transactions and repayments'),
          () => [
                ...w.transactions.where((t) => t['debtId'] == d['id']).map(
                    (t) => ListTile(
                        title: DisplayText(
                            '${t['date']} · ${fmt(n(t['amt']), t['cur'])}'),
                        subtitle: DisplayText(aName(t['acc'])),
                        onTap: () => transactionForm(existing: t))),
                ...rows(w
                        .list('debts')
                        .firstWhere((x) => x['id'] == d['id'])['payments'])
                    .map((p) => ListTile(
                        title: DisplayText(
                            '${p['date']} · ${fmt(n(p['amt']), d['cur'])}'),
                        subtitle: DisplayText(tr(
                            'خارج حسابات المحفظة', 'Outside wallet accounts')),
                        onTap: () => externalPaymentForm(d, p),
                        trailing: IconButton(
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () async {
                              if (await confirm(
                                  tr('حذف الدفعة؟', 'Delete repayment?'),
                                  tr('سيُعاد مبلغها إلى المتبقي على الدين.',
                                      'The amount will return to the debt balance.'))) {
                                await change(() => w.updateExternalPayment(
                                    d['id'], p['id'], null));
                              }
                            })))
              ]);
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
            number: true, value: (n(d['amt']) - n(d['paid'])) / 100),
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
          d['id'], p['id'], {...r, 'amt': amount(r['amt'])}));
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
              options: accountOptions(cashOnly: true), value: existing?['acc']),
          field('to', 'إلى حساب', 'To account',
              options: {
                '': tr('لا يوجد', 'None'),
                ...accountOptions(cashOnly: true)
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
      final v = amount(r['amt']);
      if (v <= 0) throw StateError('Invalid amount');
      if (r['type'] == 'tr' && (r['to'] == '' || r['to'] == r['acc'])) {
        throw StateError('Invalid destination');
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
          'day': n(existing?['day']) > 0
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
                ...field('source', 'الحساب', 'Paying account',
                    options: accountOptions(cashOnly: true)),
                'sameCurrencyAs': 'cur'
              },
            field('date', 'تاريخ الإثبات', 'Recognition date',
                type: 'date', value: today)
          ],
          field('pcat', 'التصنيف', 'Expense category',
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
      final value = amount(r['amt']),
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
              a['type'] == 'pre' ? 'خصم المبلغ من حساب' : 'سداد من حساب',
              'Paying account',
              options: accountOptions(cashOnly: true))
        ],
        initial: {
          'cur': a['cur']
        });
    if (r == null) return;
    try {
      final v = amount(r['amt']);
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
      final v = amount(r['amt']);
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
        reschedule ? max(0, w.balance(a)) : amount(r['total']),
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
              options: accountOptions(cashOnly: true),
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
                final ok = await deleteEntry(tr('حذف المهمة؟', 'Delete task?'),
                    '${t['t']}', () => w.deleteRecord('tasks', t['id']));
                if (ok && !widget.app.widget.testMode) {
                  try {
                    await Reminders.sync(w);
                  } catch (e) {
                    message('$e', error: true);
                  }
                }
                return ok;
              });
    if (r == null || r['t'] == '') return;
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
    try {
      if (!widget.app.widget.testMode) await Reminders.sync(w);
    } catch (e) {
      message('$e', error: true);
    }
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
    if (r == null || r['n'] == '') return null;
    final saved = await change(() => w.saveCategory(r, c));
    return saved ? '${r['n']}' : null;
  }

  List<Widget> notifications() {
    final list = w.visibleAlerts();
    final read = w.s['al']?['r'] ?? {};
    final rank = {'danger': 0, 'warn': 1, 'info': 2, 'ok': 3};
    list.sort((a, b) {
      final r =
          (read[a['k']] == 1 ? 1 : 0).compareTo(read[b['k']] == 1 ? 1 : 0);
      return r != 0 ? r : (rank[a['lv']] ?? 2).compareTo(rank[b['lv']] ?? 2);
    });
    return [
      if (list.isNotEmpty)
        Row(children: [
          Expanded(
              child: TextButton(
                  onPressed: () => change(
                      () => w.markAlerts(list.map((a) => '${a['k']}')),
                      announce: false),
                  child:
                      DisplayText(tr('تعليم الكل كمقروء', 'Mark all read')))),
          TextButton(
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
        ReferenceCard(
            child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: DisplayText(a['ic'],
                    style: const TextStyle(
                        fontSize: 22, fontWeight: FontWeight.w400)),
                title: DisplayText(a['x'],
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
                  if (a['go'] == 'set') {
                    openDynamic(tr('الإعدادات', 'Settings'), settingsPage);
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
                ])))
    ];
  }

  List<Widget> settingsPage() => referenceSettings();

  List<Widget> paletteSettings() => referencePalettes();

  List<Widget> homeSettings() => referenceHomeSettings();

  List<Widget> currencySettings() => referenceCurrencies();

  List<Widget> voiceSettings() => referenceVoice();

  List<Widget> settingsPanels() => [
        card([
          heading('المظهر واللغة', 'Appearance & language'),
          ListTile(
              title: DisplayText(tr('اللغة', 'Language')),
              trailing: DropdownButton<String>(
                  value: en ? 'en' : 'ar',
                  items: const [
                    DropdownMenuItem(
                        value: 'ar', child: DisplayText('العربية')),
                    DropdownMenuItem(value: 'en', child: DisplayText('English'))
                  ],
                  onChanged: (v) =>
                      change(() => w.s['lang'] = v, undo: false))),
          ListTile(
              title: DisplayText(tr('المظهر', 'Theme')),
              trailing: DropdownButton<String>(
                  value: ['auto', 'light', 'dark'].contains(w.s['theme'])
                      ? w.s['theme']
                      : 'auto',
                  items: [
                    DropdownMenuItem(
                        value: 'auto',
                        child: DisplayText(tr('النظام', 'System'))),
                    DropdownMenuItem(
                        value: 'light',
                        child: DisplayText(tr('فاتح', 'Light'))),
                    DropdownMenuItem(
                        value: 'dark', child: DisplayText(tr('داكن', 'Dark')))
                  ],
                  onChanged: (v) =>
                      change(() => w.s['theme'] = v, undo: false))),
          SwitchListTile(
              title: DisplayText(
                  tr('الأرقام الهندية ١٢٣', 'Arabic Indic digits ١٢٣')),
              value: w.s['nfmt'] == 'hindi',
              onChanged: (v) => change(
                  () => w.s['nfmt'] = v ? 'hindi' : 'arabic',
                  undo: false))
        ]),
        card([
          heading('العملات والأسعار', 'Currencies & prices'),
          ListTile(
              title: DisplayText(tr('العملة الرئيسية', 'Base currency')),
              trailing: DropdownButton<String>(
                  value: w.base,
                  items: currencies
                      .map((c) =>
                          DropdownMenuItem(value: c, child: DisplayText(c)))
                      .toList(),
                  onChanged: (v) => change(() {
                        w.stampTransactions();
                        w.s['base'] = v;
                      }, undo: false))),
          menu(Icons.edit_outlined, 'سعر صرف يدوي', 'Manual exchange rate',
              manualRate),
          menu(Icons.currency_exchange, 'تحديث الأسعار', 'Update prices',
              () => refreshMarket()),
          SwitchListTile(
              title: DisplayText(
                  tr('التحديث التلقائي (15 دقيقة)', 'Auto refresh (15 min)')),
              value: w.s['live'] != 0,
              onChanged: (v) =>
                  change(() => w.s['live'] = v ? 1 : 0, undo: false))
        ]),
        card([
          heading('الحماية', 'Security'),
          menu(
              Icons.lock_outline,
              widget.app.security['hash'] == null
                  ? 'تعيين رمز دخول'
                  : 'تغيير رمز الدخول',
              widget.app.security['hash'] == null ? 'Set PIN' : 'Change PIN',
              setupPin),
          if (widget.app.security['hash'] != null) ...[
            SwitchListTile(
                title: DisplayText(tr('فتح بالبصمة', 'Biometric unlock')),
                value: widget.app.security['bio'] == true,
                onChanged: (v) async {
                  try {
                    if (v) {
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
                    if (mounted) setState(() {});
                  } catch (e) {
                    message('$e', error: true);
                  }
                }),
            menu(Icons.lock_open, 'إزالة رمز الدخول', 'Remove PIN', () async {
              if (await verifyPin()) {
                await widget.app.setSecurity({});
                if (mounted) setState(() {});
              }
            })
          ],
          SwitchListTile(
              title: DisplayText(tr('منع تصوير الشاشة', 'Prevent screenshots')),
              value: w.s['secureScreen'] == true,
              onChanged: (v) async {
                try {
                  await const MethodChannel('mywallet/platform')
                      .invokeMethod('secure', v);
                  await change(() => w.s['secureScreen'] = v, undo: false);
                } catch (e) {
                  message('$e', error: true);
                }
              })
        ]),
        card([
          heading('البيانات والنسخ الاحتياطي', 'Data & backups'),
          menu(Icons.file_download_outlined, 'تصدير JSON', 'Export JSON',
              () async {
            try {
              widget.app.allowExternalFlow();
              await exportJson(w);
            } catch (e) {
              message('$e', error: true);
            }
          }),
          menu(Icons.table_view_outlined, 'تصدير Excel', 'Export Excel',
              () async {
            try {
              widget.app.allowExternalFlow();
              await exportExcel(w);
            } catch (e) {
              message('$e', error: true);
            }
          }),
          menu(Icons.file_upload_outlined, 'استيراد JSON أو Excel',
              'Import JSON / Excel', importData)
        ]),
        card([
          DisplayText(
              tr('MyWallet · الإصدار 3.0.24', 'MyWallet · Version 3.0.24')),
          DisplayText(tr(
              'نقل البيانات من النسخة الأصلية عبر تصدير JSON ثم استيراده هنا.',
              'Transfer data by exporting JSON from the original app and importing it here.'))
        ])
      ];
  Future<void> manualRate() async {
    final r = await form(tr('تعديل الأسعار يدويًا', 'Set manual prices'), [
      field('cur', 'العملة', 'Currency',
          value: w.base, options: currencyOptions()),
      field('rate', 'عدد وحدات العملة لكل دولار', 'Currency units per USD',
          number: true),
      field('gold', 'سعر جرام الذهب عيار 24 بالدولار (اختياري)',
          'USD per 24K gram (optional)',
          number: true)
    ]);
    if (r == null) return;
    try {
      final v = n(asciiDigits(r['rate']));
      if (v <= 0) throw StateError('Invalid rate');
      await change(() {
        w.s['rates'] = {...w.s['rates'], r['cur']: v, 'USD': 1};
        if (r['gold'] != '') {
          final p = n(asciiDigits(r['gold']));
          if (p <= 0) throw StateError('Invalid gold price');
          w.s['gold'] = {'c': 'USD', 'p': p, 'source': 'manual'};
        }
        w.s['src'] = 'Manual';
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
    final nextSecurity = await Security.setup(pin);
    if (!mounted) return;
    await widget.app.setSecurity(
        {...nextSecurity, 'delay': widget.app.security['delay'] ?? 0});
    widget.app.lockNow();
  }

  Future<void> importData() async {
    try {
      widget.app.allowExternalFlow();
      final f = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: ['json', 'xlsx'],
          withData: true);
      if (f == null) return;
      final selected = f.files.single;
      final bytes = selected.bytes ?? await File(selected.path!).readAsBytes();
      final next = selected.extension?.toLowerCase() == 'xlsx'
          ? importExcel(bytes)
          : Wallet.decode(utf8.decode(bytes));
      if (!mounted) return;
      if (!await confirm(tr('معاينة الاستيراد', 'Import preview'),
          '${tr('حسابات', 'Accounts')}: ${next.accounts.length}\n${tr('حركات', 'Transactions')}: ${next.transactions.length}\n${tr('سيتم استبدال بيانات نسخة Flutter الحالية.', 'This replaces the current Flutter wallet.')}')) {
        return;
      }
      await change(() => widget.app.wallet = next);
      try {
        await Reminders.sync(next);
      } catch (_) {}
    } catch (e) {
      message('${tr('تعذر الاستيراد', 'Import failed')}: $e');
    }
  }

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
                openDynamic(tr('الإعدادات', 'Settings'), settingsPage);
              } else if (target == 'alr') {
                openDynamic(tr('الإشعارات', 'Notifications'), notifications);
              }
            }));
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
