part of 'main.dart';

// App shell: startup, storage, locking and recovery. Split out of main.dart.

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

  /// Key of password-protected backups, or null when backups are plain.
  /// Read in the background at startup; anything that writes a backup awaits
  /// [loadedBackupKey] so a backup is never written plain by mistake.
  Data? backupKey;
  Future<Data?>? _backupKeyLoad;
  Future<Data?> loadedBackupKey() {
    final pending = _backupKeyLoad ??= storage!.backupKey().then((value) {
      backupKey = value;
      if (mounted) setState(() {});
      return value;
    });
    // A failed read is not remembered: the next backup reads the key again.
    pending.then((_) {}, onError: (Object _) {
      if (identical(_backupKeyLoad, pending)) _backupKeyLoad = null;
    });
    return pending;
  }
  bool loading = true, locked = false, saving = false;
  String? fatal;
  Timer? timer;
  DateTime? backgroundAt;
  bool externalFlow = false;
  bool authenticating = false;
  DateTime? externalAt;

  /// The next trip out of the app (file picker, share sheet) does not lock it.
  void allowExternalFlow() {
    externalFlow = true;
    externalAt = walletClock();
  }

  /// A picker that never opened must not leave the app unlocked later on.
  void expireExternalFlow() {
    final at = externalAt;
    if (externalFlow &&
        (at == null || walletClock().difference(at).inSeconds.abs() > 90)) {
      externalFlow = false;
    }
  }
  final nav = GlobalKey<NavigatorState>();
  final notices = AppNoticeController();
  final revision = ValueNotifier<int>(0);
  @override
  void initState() {
    super.initState();
    // Until the wallet is unlocked and read, the screen (loading, lock) uses
    // the light/dark mode and colour theme saved from the last run, so the
    // app never opens in light mode and then switches to dark.
    final boot = walletBootTheme;
    if (boot != null && !widget.testMode) {
      if (boot['mode'] != null) wallet.s['theme'] = boot['mode'];
      if (boot['pal'] != null && boot['pal']!.isNotEmpty) {
        wallet.s['pal'] = boot['pal'];
      }
    }
    WidgetsBinding.instance.addObserver(this);
    if (!widget.testMode) holdFirstFrame();
    init();
  }

  Timer? _firstFrame;
  final _themes = <(String, Brightness), ThemeData>{};

  /// Reading the wallet usually takes less time than drawing the grey
  /// loading page: Android's opening screen stays a moment longer and the
  /// first thing drawn is the wallet itself. A slow read shows the loading
  /// page after 400 ms, as before.
  void holdFirstFrame() {
    WidgetsBinding.instance.deferFirstFrame();
    _firstFrame = Timer(const Duration(milliseconds: 400), () {
      showFirstFrame();
      if (mounted) setState(() {});
    });
  }

  void showFirstFrame() {
    if (_firstFrame == null) return;
    _firstFrame!.cancel();
    _firstFrame = null;
    WidgetsBinding.instance.allowFirstFrame();
  }

  /// Every change to the wallet (user edits and background processing) runs
  /// through this queue, so they never interleave or overwrite each other.
  Completer<void>? _walletBusy;
  Future<T> exclusive<T>(Future<T> Function() job) async {
    while (_walletBusy != null) {
      await _walletBusy!.future;
    }
    final done = _walletBusy = Completer<void>();
    try {
      return await job();
    } finally {
      _walletBusy = null;
      done.complete();
    }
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
      unawaited(loadedBackupKey().then((_) {}, onError: (Object e) {
        logQuiet('backupKey', e);
      }));
      await applyScreenPrivacy();
      locked = security['hash'] != null;
      if (!locked) await autoProcess();
      ZakatPrices.pending = !widget.testMode && wallet.zakatOn;
    } catch (e) {
      fatal = '$e';
    }
    if (mounted) setState(() => loading = false);
    showFirstFrame();
    if (!widget.testMode) {
      unawaited(WidgetsBinding.instance.waitUntilFirstFrameRasterized
          .then((_) => Future<void>.delayed(const Duration(milliseconds: 400)))
          .then((_) => loadOtherPlugins())
          .then((_) => cleanExports()));
    }
    if (!widget.testMode && fatal == null) {
      // Not needed by the first screen: after it has been drawn.
      Timer(const Duration(milliseconds: 900), () {
        if (!mounted) return;
        if (wallet.zakatOn) {
          unawaited(loadZakatPrices(download: true));
        } else {
          pushAlerts();
        }
      });
    }
    if (!widget.testMode) {
      timer = Timer.periodic(const Duration(minutes: 1), (_) {
        if (!locked && !loading && fatal == null) {
          autoProcess(periodic: true).whenComplete(pushAlerts);
        }
      });
    }
  }

  /// Posts new app alerts to the Android notification shade while the app
  /// is open and unlocked (alert texts can show amounts).
  void pushAlerts() {
    if (widget.testMode || locked || loading || fatal != null) return;
    unawaited(Reminders.pushAlerts(wallet));
    unawaited(Reminders.syncZakat(wallet)
        .catchError((Object e) => logQuiet('zakat reminders', e)));
  }

  DateTime? _zakatDownload;

  /// Puts the gold prices of past days in memory for the zakat count: from
  /// the history kept on disk, and with [download] from the network when
  /// that history is missing or behind (once an hour at most).
  Future<void> loadZakatPrices({bool download = false}) async {
    final dir = storage?.dir;
    if (widget.testMode || dir == null) return;
    final before = (ZakatPrices.revision, ZakatPrices.pending);
    try {
      if (ZakatPrices.isEmpty) {
        ZakatPrices.load(await compute(readZakatCloses, dir.path));
      }
      final last = ZakatPrices.last, tried = _zakatDownload;
      if (download &&
          wallet.zakatOn &&
          wallet.s['live'] != 0 &&
          wallet.accounts.isNotEmpty &&
          (last == null || daysBetween(last, today) > 4) &&
          (tried == null || walletClock().difference(tried).inMinutes >= 60)) {
        _zakatDownload = walletClock();
        final history = await GoldMarket(getJson,
                cacheDirectory: dir,
                enabled: wallet.s['goldSources'] is Map
                    ? Map<String, dynamic>.from(wallet.s['goldSources'])
                    : null)
            .history();
        ZakatPrices.load(
            zakatCloses(rows(history['bars']), shiftDate(today, -15 * 366)));
      }
    } catch (e) {
      logQuiet('zakat prices', e);
    } finally {
      ZakatPrices.pending = false;
      // Every screen is drawn again only when the prices did change.
      if (before != (ZakatPrices.revision, false)) {
        // The totals kept for the screens stay valid: whatever depends on
        // these prices is kept under their revision.
        revision.value++;
        if (mounted) setState(() {});
      }
      pushAlerts();
    }
  }

  bool processing = false;
  String? processedDay;
  int? processedRevision;

  /// Posts due recurring items and prepaid installments. The minute timer
  /// ([periodic]) only does the work when the app is in front and the day
  /// or the data changed since the last run: due dates are whole days, and
  /// the full check copies and validates the whole wallet.
  Future<void> autoProcess({bool periodic = false}) async {
    if (saving || processing || storage == null || fatal != null) return;
    if (periodic &&
        (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed ||
            processedDay == today && processedRevision == revision.value)) {
      return;
    }
    if (!wallet.mayHaveDueWork) {
      processedDay = today;
      processedRevision = revision.value;
      if (mounted && !periodic) setState(() {});
      return;
    }
    processing = true;
    var changedAny = false;
    // Cached totals stay valid while nothing is posted (the cache also keys
    // on the data content, so an in-place posting is never served stale).
    try {
      await exclusive(() async {
        // Text only: decoded just if the posting has to be rolled back.
        final before = jsonEncode(wallet.s);
        try {
          final changed = wallet.processRecurring(
                  validateSnapshot: wallet.validateFinancialIntegrity) +
              wallet.processPlans();
          if (changed > 0 || before != jsonEncode(wallet.s)) {
            wallet.reconcileRecords();
            wallet.validateFinancialIntegrity();
            await storage!.save(wallet);
            changedAny = true;
          }
        } catch (e) {
          wallet.s = jsonDecode(before) as Data;
          if (mounted) {
            notices.show(cleanError(e, english: wallet.s['lang'] == 'en'), isError: true);
          }
        }
      });
    } finally {
      processing = false;
      if (changedAny) wallet.markChanged();
      processedDay = today;
      processedRevision = revision.value;
    }
    // Rebuild only when something was posted (or an error was shown);
    // an idle check no longer rebuilds every screen once a minute.
    if (mounted && (changedAny || !periodic)) setState(() {});
  }

  /// Recovery actions for an unreadable wallet file.
  Future<void> restoreBackup() async {
    final previous = await storage!.loadBackup();
    if (previous == null) {
      notices.show('لا توجد نسخة سابقة سليمة / No readable previous copy',
          isError: true);
      return;
    }
    await adoptRecovered(previous);
  }

  Future<void> adoptRecovered(Wallet next) async {
    next.validate();
    next.validateFinancialIntegrity();
    if (next.accounts.isNotEmpty || next.transactions.isNotEmpty) {
      next.s['setup'] = 1;
    }
    await storage!.save(next);
    wallet = next;
    security = await storage!.security();
    locked = security['hash'] != null;
    setState(() => fatal = null);
    if (!locked) await autoProcess();
  }

  Future<void> importRecovery() async {
    try {
      allowExternalFlow();
      final picked = await FilePicker.pickFiles(
          type: FileType.custom, allowedExtensions: ['json', 'xlsx']);
      if (picked.isEmpty) return;
      final selected = picked.single;
      var bytes = await selected.readAsBytes();
      final ext = '${selected.extension}'.toLowerCase();
      if (ext == 'json' && isEncryptedBackup(bytes)) {
        if (!mounted) return;
        final plain = await unlockEncryptedBackup(context, bytes,
            english: wallet.s['lang'] == 'en');
        if (plain == null) return;
        bytes = plain;
      }
      await adoptRecovered(await compute(decodeImportJob, [bytes, ext]));
    } catch (e) {
      notices.show(cleanError(e, english: wallet.s['lang'] == 'en'), isError: true);
    }
  }

  Future<void> shareDamaged() async {
    try {
      allowExternalFlow();
      final f = await storage!.exportDamaged();
      if (f != null) {
        await SharePlus.instance.share(ShareParams(files: [XFile(f.path)]));
      }
    } catch (e) {
      notices.show(cleanError(e, english: wallet.s['lang'] == 'en'), isError: true);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (authenticating) return;
    if (state == AppLifecycleState.paused) expireExternalFlow();
    if (state == AppLifecycleState.paused && security['hash'] != null) {
      backgroundAt ??= walletClock();
      if (!externalFlow && n(security['delay']) == 0) {
        nav.currentState?.popUntil((route) => route.isFirst);
        setState(() => locked = true);
      } else if (!externalFlow) {
        // The lock may be due on return: until that is decided the first
        // frame shows a plain background, never the data then the lock.
        setState(() => veiled = true);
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
      // Lock decided above: drop the cover in the same frame (frames drawn
      // before this event showed the plain background, never the data).
      if (veiled) setState(() => veiled = false);
      // Let the first frames after returning draw without heavy work; then
      // post due items only if the day or the data changed meanwhile.
      if (!locked) {
        Future.delayed(const Duration(milliseconds: 700), () {
          if (mounted && !locked) {
            autoProcess(periodic: true).whenComplete(pushAlerts);
          }
        });
      }
    }
  }

  Future<void> mutate(void Function() fn) async {
    if (saving || fatal != null) throw StateError('الحفظ غير متاح');
    saving = true;
    // Cached totals are dropped before the change (so nothing computed
    // during it is reused) and again after it, whether it saved or rolled back.
    wallet.markChanged();
    try {
      await exclusive(() async {
        // Text only: decoded just if the change has to be rolled back.
        final old = jsonEncode(wallet.s);
        try {
          fn();
          wallet.reconcileRecords();
          wallet.validate();
          wallet.validateFinancialIntegrity();
          await storage!.save(wallet);
        } catch (_) {
          wallet.s = jsonDecode(old) as Data;
          rethrow;
        }
      });
    } finally {
      saving = false;
      wallet.markChanged();
      revision.value++;
      if (mounted) setState(() {});
    }
  }

  String? _windowKey;

  /// Plain cover shown on return while a delayed PIN lock is decided.
  bool veiled = false;

  /// Keeps the Android window behind Flutter in the app's background colour
  /// (sent only when it changes).
  void syncWindowColor(ReferencePalette c) {
    final color = c.background;
    final mode = '${wallet.s['theme'] ?? 'auto'}',
        pal = '${wallet.s['pal'] ?? ''}';
    final key = '${color.toARGB32()}|$mode|$pal';
    if (widget.testMode || _windowKey == key) return;
    _windowKey = key;
    // Saved natively too, so a recreated screen starts in these colours, and
    // the next launch starts in this light/dark mode and colour theme.
    const MethodChannel('mywallet/platform').invokeMethod('windowColor', {
      'background': color.toARGB32(),
      'status': c.background.toARGB32(),
      'nav': c.surface.toARGB32(),
      'dark': c.dark,
      'mode': mode,
      'pal': pal
    })
        .catchError((Object e) {
      logQuiet('windowColor', e);
      return null;
    });
  }

  Future<void> setScreenPrivacy(bool enabled) async {
    final previous = screenPrivacy;
    const channel = MethodChannel('mywallet/platform');
    if (!widget.testMode) await channel.invokeMethod('secure', enabled);
    try {
      await mutate(() => wallet.s['secureScreen'] = enabled);
    } catch (_) {
      if (!widget.testMode) await channel.invokeMethod('secure', previous);
      rethrow;
    }
  }

  /// Screenshot/app-switcher protection. Unless the user has chosen
  /// explicitly, it is on whenever a PIN is set.
  bool get screenPrivacy => wallet.s['secureScreen'] is bool
      ? wallet.s['secureScreen'] == true
      : security['hash'] != null;

  Future<void> applyScreenPrivacy() async {
    if (widget.testMode) return;
    try {
      await const MethodChannel('mywallet/platform')
          .invokeMethod('secure', screenPrivacy);
    } catch (e) {
      logQuiet('secureScreen', e);
    }
  }

  Future<void> setBackupKey(Data? value) async {
    await storage!.saveBackupKey(value);
    _backupKeyLoad = Future.value(value);
    setState(() => backupKey = value);
  }

  Future<void> setSecurity(Data value) async {
    await storage!.saveSecurity(value);
    revision.value++;
    setState(() => security = value);
    if (value['hash'] == null) await applyScreenPrivacy();
  }

  @override
  void dispose() {
    timer?.cancel();
    showFirstFrame();
    notices.dispose();
    revision.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Nothing is shown before the wallet is read (see [holdFirstFrame]), so
    // the whole tree is built once, with the wallet, and not twice.
    if (loading && _firstFrame != null) return const SizedBox.shrink();
    final en = wallet.s['lang'] == 'en';
    final mode = wallet.s['theme'];
    ThemeData makeTheme(Brightness b) {
      final colors = ReferencePalette(
          referenceThemeId(wallet.s['pal']).isEmpty
              ? 'teal'
              : referenceThemeId(wallet.s['pal']),
          b == Brightness.dark);
      final text = TextStyle(
          fontFamily: 'Cairo',
          fontFamilyFallback: walletFontFallback,
          fontSize: 14,
          height: 1.55,
          letterSpacing: 0,
          wordSpacing: 0,
          fontWeight: FontWeight.w400,
          color: colors.text);
      return ThemeData(
          useMaterial3: true,
          fontFamily: 'Cairo',
          fontFamilyFallback: walletFontFallback,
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
          cardTheme: CardThemeData(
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
          dialogTheme: DialogThemeData(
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
          // Short slide-and-fade over the previous page (no zoom snapshot,
          // so no white flash between pages).
          pageTransitionsTheme: const PageTransitionsTheme(builders: {
            TargetPlatform.android: WalletSlideFadeTransitionsBuilder(),
          }),
          filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(foregroundColor: colors.onPrimary, backgroundColor: colors.primary, minimumSize: const Size(100, 40), textStyle: text.copyWith(fontSize: 14, fontWeight: FontWeight.w600), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)))));
    }

    // Kept: working out a theme's colours takes longer than drawing a page.
    ThemeData theme(Brightness b) => _themes.putIfAbsent(
        (referenceThemeId(wallet.s['pal']), b), () => makeTheme(b));
    // With a fixed mode the other theme is never shown.
    final light = theme(mode == 'dark' ? Brightness.dark : Brightness.light),
        dark = theme(mode == 'light' ? Brightness.light : Brightness.dark);

    return MaterialApp(
        builder: (context, child) {
          final media = MediaQuery.of(context),
              rootSize = referenceTextFactor(media.size.width) * 16;
          final background = Theme.of(context).scaffoldBackgroundColor;
          syncWindowColor(ReferencePalette.of(context));
          return MediaQuery(
              data: media.copyWith(
                  textScaler: ReferencePlatformTextScaler(
                      media.textScaler, rootSize / 16)),
              child: Stack(children: [
                AppNoticeHost(controller: notices, child: child!),
                if (veiled && !locked)
                  Positioned.fill(child: ColoredBox(color: background)),
              ]));
        },
        navigatorKey: nav,
        title: 'MyWallet',
        debugShowCheckedModeBanner: false,
        // Colours blend when switching light/dark or the colour theme.
        themeAnimationDuration: const Duration(milliseconds: 350),
        themeAnimationCurve: Curves.easeInOut,
        theme: light,
        darkTheme: dark,
        themeMode: mode == 'dark'
            ? ThemeMode.dark
            : mode == 'light'
                ? ThemeMode.light
                : ThemeMode.system,
        locale: Locale(en ? 'en' : 'ar'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: loading
            ? const WalletLoadingSkeleton()
            : fatal != null
                ? RecoveryScreen(
                    error: fatal!,
                    english: en,
                    canRecover: storage != null,
                    restoreBackup: restoreBackup,
                    importBackup: importRecovery,
                    shareDamaged: shareDamaged)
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

/// Shown when the wallet file cannot be read. Nothing is overwritten until
/// the user picks a recovery action.
class RecoveryScreen extends StatefulWidget {
  final String error;
  final bool english, canRecover;
  final Future<void> Function() restoreBackup, importBackup, shareDamaged;
  const RecoveryScreen(
      {super.key,
      required this.error,
      required this.english,
      required this.canRecover,
      required this.restoreBackup,
      required this.importBackup,
      required this.shareDamaged});
  @override
  State<RecoveryScreen> createState() => _RecoveryScreenState();
}

class _RecoveryScreenState extends State<RecoveryScreen> {
  bool busy = false;
  String tr(String ar, String en) => widget.english ? en : ar;
  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(
          title:
              DisplayText(tr('تعذّر قراءة البيانات', 'Unable to read data'))),
      body: ListView(padding: const EdgeInsets.all(24), children: [
        DisplayText(tr(
            'لم يتم حذف الملف الأصلي أو استبداله. اختر طريقة الاستعادة:',
            'The original file was not deleted or replaced. Choose how to recover:')),
        const SizedBox(height: 16),
        if (widget.canRecover) ...[
          FilledButton.icon(
              key: const ValueKey('recover-backup'),
              onPressed: busy ? null : () => run(widget.restoreBackup),
              icon: const Icon(Icons.history),
              label: Text(tr('استعادة آخر نسخة محفوظة سليمة',
                  'Restore the last good saved copy'))),
          const SizedBox(height: 10),
          OutlinedButton.icon(
              key: const ValueKey('recover-import'),
              onPressed: busy ? null : () => run(widget.importBackup),
              icon: const Icon(Icons.file_upload_outlined),
              label: Text(tr('استيراد نسخة احتياطية (JSON / Excel)',
                  'Import a backup (JSON / Excel)'))),
          const SizedBox(height: 10),
          TextButton.icon(
              key: const ValueKey('recover-share'),
              onPressed: busy ? null : () => run(widget.shareDamaged),
              icon: const Icon(Icons.share_outlined),
              label: Text(tr('مشاركة الملف التالف لاستعادته يدويًا',
                  'Share the damaged file for manual recovery'))),
        ],
        if (busy) const LinearProgressIndicator(),
        const SizedBox(height: 20),
        SelectableText(widget.error,
            style: TextStyle(
                fontSize: 12, color: Theme.of(context).colorScheme.error))
      ]));
}

/// Monotonic time since app start. Unlike the wall clock it cannot be moved
/// by changing the phone's date, so it bounds the PIN lockout.
final Stopwatch _uptime = Stopwatch()..start();
Duration Function() walletUptime = () => _uptime.elapsed;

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

  /// Lockout remaining at [lockStart] (monotonic uptime). The lock ends only
  /// when both the wall clock and the monotonic clock agree, so moving the
  /// phone's date forward no longer skips it.
  int lockMs = 0, ticks = 0;
  Duration? lockStart;
  int get lockDuration => n(currentSecurity['lockMs']) > 0
      ? n(currentSecurity['lockMs']).toInt()
      : 600000;
  int remaining() {
    final retryAt = n(currentSecurity['retryAt']);
    if (retryAt <= 0) return 0;
    final wall = (retryAt - walletClock().millisecondsSinceEpoch)
            .clamp(0, lockDuration)
            .toInt(),
        mono = lockStart == null
            ? 0
            : max(0, lockMs - (walletUptime() - lockStart!).inMilliseconds);
    return max(wall, mono);
  }

  void startLockClock() {
    final retryAt = n(currentSecurity['retryAt']);
    if (retryAt <= 0) return;
    final left = n(currentSecurity['lockLeft']);
    lockMs = (left > 0 ? left : retryAt - walletClock().millisecondsSinceEpoch)
        .clamp(0, lockDuration)
        .toInt();
    lockStart = walletUptime();
  }

  @override
  void initState() {
    super.initState();
    startLockClock();
    if (widget.allowBiometrics &&
        currentSecurity['bio'] == true &&
        remaining() <= 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) biometric();
      });
    }
    countdown = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || n(currentSecurity['retryAt']) <= 0) return;
      final left = remaining();
      if (left <= 0) {
        final next = {...currentSecurity, 'retryAt': 0, 'lockLeft': 0};
        setState(() => currentSecurity = next);
        widget.save(next).catchError((Object e) => logQuiet('lock', e));
      } else {
        setState(() {});
        if (++ticks % 3 == 0) {
          currentSecurity = {...currentSecurity, 'lockLeft': left};
          widget
              .save(currentSecurity)
              .catchError((Object e) => logQuiet('lock', e));
        }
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
    if (remaining() > 0) return;
    setState(() => busy = true);
    try {
      final verified = await Security.verify(pin, currentSecurity);
      if (!mounted) return;
      if (verified) {
        await persist(
            {...currentSecurity, 'failures': 0, 'retryAt': 0, 'lockLeft': 0});
        if (mounted) await widget.onUnlock();
        return;
      }
      final failures = n(currentSecurity['failures']).toInt() + 1,
          duration = failures % 5 == 0
              ? min(600, 30 * pow(2, failures ~/ 5 - 1)).toInt() * 1000
              : 0;
      await persist({
        ...currentSecurity,
        'failures': failures,
        'retryAt': duration > 0 ? now + duration : 0,
        'lockMs': duration,
        'lockLeft': duration
      });
      if (duration > 0) {
        lockMs = duration;
        lockStart = walletUptime();
      }
      if (mounted) setState(() => error = tr('رمز غير صحيح', 'Incorrect PIN'));
    } catch (e) {
      if (mounted) setState(() => error = cleanError(e, english: english));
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
              biometricOnly: true);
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
    if (busy || remaining() > 0) {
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
    final seconds = (remaining() / 1000).ceil();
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

/// Emoji first, then the bundled symbol font (a few arrows, ✓, ⌫, ☰ … from
/// DejaVu Sans that Cairo lacks), so they never show as empty boxes.
const walletFontFallback = ['Noto Color Emoji', 'WalletSymbols'];
