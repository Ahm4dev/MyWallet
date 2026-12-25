import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'engine.dart';
import 'alerts.dart';
import 'debt_plan.dart';
import 'hijri_date.dart';
import 'zakat.dart';
import 'excel_wallet.dart';
import 'entry_rules.dart';
import 'backup_crypto.dart';

/// Single source for the version shown in the app and written to backups.
const appVersion = '3.1.214';

/// Logs an error that is intentionally not shown to the user.
void logQuiet(String where, Object error) {
  if (kDebugMode) debugPrint('[MyWallet] $where: $error');
}

/// Returns the 256-bit data key protected by the Android Keystore.
Future<List<int>> platformWalletKey() async {
  final key = await const MethodChannel('mywallet/platform')
      .invokeMethod<Uint8List>('walletKey');
  if (key == null || key.length != 32) {
    throw StateError('تعذر فتح مفتاح التشفير / Encryption key unavailable');
  }
  return key;
}

/// Leaves for the phone's home screen but keeps the app in memory, as newer
/// Android versions do themselves, so the next opening is immediate. The lock
/// follows its own setting, as for any other way of leaving.
Future<void> leaveApp() async {
  try {
    if (await const MethodChannel('mywallet/platform')
            .invokeMethod<bool>('toBackground') ==
        true) return;
  } catch (e) {
    logQuiet('toBackground', e);
  }
  await SystemNavigator.pop();
}

Future<void>? _otherPlugins;

/// While the app opens, Android starts only the plugins the first screen
/// needs. The others (files, sharing, speech, notifications) are started
/// here, once that screen is up.
Future<void> loadOtherPlugins() => _otherPlugins ??= () async {
      try {
        await const MethodChannel('mywallet/platform')
            .invokeMethod<void>('otherPlugins');
      } catch (e) {
        logQuiet('otherPlugins', e);
      }
    }();

/// The decrypted content of one of the app's own encrypted files. The phone
/// decrypts it with its hardware, many times faster than Dart, and starts on
/// the wallet file before Flutter is even up.
Future<Uint8List?> platformOpenFile(String path) =>
    const MethodChannel('mywallet/platform')
        .invokeMethod<Uint8List>('openFile', path);

const _magic = [0x4d, 0x57, 0x45, 0x31]; // "MWE1"

Future<Uint8List> encryptWalletText(String text, List<int> key) async {
  final box = await AesGcm.with256bits()
      .encrypt(utf8.encode(text), secretKey: SecretKey(key));
  return Uint8List.fromList(
      [..._magic, ...box.nonce, ...box.cipherText, ...box.mac.bytes]);
}

Future<String> decryptWalletText(Uint8List bytes, List<int> key) async {
  if (bytes.length < 4 + 12 + 16 ||
      !List.generate(4, (i) => bytes[i] == _magic[i]).every((x) => x)) {
    throw const FormatException('ملف مشفر غير صالح / Invalid encrypted file');
  }
  final box = SecretBox(bytes.sublist(16, bytes.length - 16),
      nonce: bytes.sublist(4, 16), mac: Mac(bytes.sublist(bytes.length - 16)));
  return utf8.decode(
      await AesGcm.with256bits().decrypt(box, secretKey: SecretKey(key)));
}

Future<Uint8List> _encryptJob(List<Object> args) =>
    encryptWalletText(args[0] as String, args[1] as List<int>);

/// Background-isolate entry point for [decodeImport]: [bytes, extension].
Wallet decodeImportJob(List<Object> args) =>
    decodeImport(args[0] as Uint8List, args[1] as String);

/// Encrypted (on device) or plain (tests) storage. Writes are serialized and
/// the previous generation of the wallet is kept as `.bak`.
class Storage {
  final Directory dir;
  final Future<List<int>> Function()? keyLoader;

  /// Fast decryption by the phone. Only a shortcut: when it gives nothing or
  /// fails, the file is decrypted here with [key] as before.
  final Future<Uint8List?> Function(String path)? opener;
  Storage(this.dir, {this.keyLoader, this.opener});
  static Future<Storage> open() async =>
      Storage(await getApplicationSupportDirectory(),
          keyLoader: platformWalletKey, opener: platformOpenFile);

  bool get encrypted => keyLoader != null;
  Future<List<int>>? _key;

  /// The data key, loaded once. A failed load (for example a Keystore that is
  /// briefly unavailable) is not remembered, so the next read tries again.
  Future<List<int>> get key {
    final pending = _key ??= keyLoader!();
    pending.then((_) {}, onError: (Object e) {
      if (identical(_key, pending)) _key = null;
    });
    return pending;
  }

  Completer<void>? _busy;

  /// Runs file jobs one at a time so two saves never share a temp file.
  Future<T> serial<T>(Future<T> Function() job) async {
    while (_busy != null) {
      await _busy!.future;
    }
    final done = _busy = Completer<void>();
    try {
      return await job();
    } finally {
      _busy = null;
      done.complete();
    }
  }

  String _path(String name) => '${dir.path}/$name';
  File get file => File(_path(encrypted ? 'wallet.enc' : 'wallet.json'));
  File get backup => File('${file.path}.bak');
  File get _securityFile =>
      File(_path(encrypted ? 'security.enc' : 'security.json'));

  Future<String> _readText(File f) async {
    if (!encrypted) return f.readAsString();
    if (opener != null) {
      try {
        final plain = await opener!(f.path);
        if (plain != null) return utf8.decode(plain);
      } catch (e) {
        logQuiet('openFile', e);
      }
    }
    return decryptWalletText(await f.readAsBytes(), await key);
  }

  Future<void> _writeText(File target, String text,
      {bool keepBackup = false}) async {
    final temp =
        File('${target.path.replaceAll(RegExp(r'\.[a-z]+$'), '')}.pending');
    if (encrypted) {
      final k = await key;
      final bytes = text.length > 200000
          ? await compute(_encryptJob, [text, k])
          : await encryptWalletText(text, k);
      await temp.writeAsBytes(bytes, flush: true);
    } else {
      await temp.writeAsString(text, flush: true);
    }
    if (keepBackup && await target.exists()) {
      await target.rename('${target.path}.bak');
    }
    await temp.rename(target.path);
  }

  /// Moves unencrypted files from older versions into encrypted storage.
  Future<void> _migratePlain() async {
    if (!encrypted || _migrated) return;
    for (final pair in [
      ['wallet.json', 'wallet.enc'],
      ['security.json', 'security.enc']
    ]) {
      final plain = File(_path(pair[0])), target = File(_path(pair[1]));
      if (plain.existsSync()) {
        if (!target.existsSync()) {
          final text = await plain.readAsString();
          jsonDecode(text);
          await _writeText(target, text);
        }
        await plain.delete();
      }
    }
    for (final name in [
      'wallet.json.bak',
      'wallet.pending',
      'security.pending'
    ]) {
      final f = File(_path(name));
      if (f.existsSync()) await f.delete();
    }
    _migrated = true;
  }

  bool _migrated = false;

  /// The phone stopped between moving the old file aside and putting the new
  /// one in its place: the new one is complete and holds the last change.
  Future<void> _finishSave() async {
    final pending = File(_path('wallet.pending'));
    if (file.existsSync() || !pending.existsSync()) return;
    try {
      Wallet.decode(await _readText(pending));
      await pending.rename(file.path);
    } catch (e) {
      logQuiet('pending save', e);
    }
  }

  Future<Wallet> load() => serial(() async {
        await _finishSave();
        await _migratePlain();
        if (!file.existsSync()) {
          if (backup.existsSync()) {
            return Wallet.decode(await _readText(backup));
          }
          return Wallet();
        }
        return Wallet.decode(await _readJson(file));
      });

  /// The content of [f], read straight from its bytes when the phone has
  /// opened it: quicker than making one long text of it first.
  Future<dynamic> _readJson(File f) async {
    if (encrypted && opener != null) {
      try {
        final plain = await opener!(f.path);
        if (plain != null) return utf8.decoder.fuse(json.decoder).convert(plain);
      } catch (e) {
        logQuiet('openFile', e);
      }
      return decryptWalletText(await f.readAsBytes(), await key);
    }
    return _readText(f);
  }

  /// Last good generation, offered by the recovery screen.
  Future<Wallet?> loadBackup() => serial(() async {
        if (!await backup.exists()) return null;
        try {
          return Wallet.decode(await _readText(backup));
        } catch (e) {
          logQuiet('loadBackup', e);
          return null;
        }
      });

  /// The unreadable file as text (raw bytes as Base64 if it cannot even be
  /// decrypted) so it can be shared for manual recovery.
  Future<File?> exportDamaged() => serial(() async {
        if (!await file.exists()) return null;
        String text;
        try {
          text = await _readText(file);
        } catch (_) {
          text = base64Encode(await file.readAsBytes());
        }
        final out = File(
            '${(await getTemporaryDirectory()).path}/wallet-damaged-$today.txt');
        await out.writeAsString(text, flush: true);
        return out;
      });

  Future<void> save(Wallet w) {
    w.validate();
    final text = jsonEncode(w.s);
    return serial(() => _writeText(file, text, keepBackup: true));
  }

  Future<Data> security() => serial(() async {
        await _migratePlain();
        final f = _securityFile;
        return f.existsSync()
            ? Map<String, dynamic>.from(jsonDecode(await _readText(f)))
            : <String, dynamic>{};
      });

  Future<void> saveSecurity(Data s) {
    final text = jsonEncode(s);
    return serial(() => _writeText(_securityFile, text));
  }

  /// Key for password-protected backups (see backup_crypto.dart). Kept in
  /// its own file, apart from the PIN settings, so changing or removing the
  /// PIN never drops it.
  File get _backupKeyFile => File(_path('backupkey.enc'));

  /// Plain storage exists only for tests; it keeps the backup key in memory.
  Data? _plainBackupKey;

  Future<Data?> backupKey() async {
    if (!encrypted) return _plainBackupKey;
    return serial(() async {
      final f = _backupKeyFile;
      // No file: backups are not password protected.
      if (!await f.exists()) return null;
      // A key file that cannot be read now (Keystore briefly unavailable,
      // damaged file) must never look like "no password": that would write
      // the next backups unencrypted. Fail instead; the caller retries later.
      Object? value;
      try {
        value = jsonDecode(await _readText(f));
      } catch (e) {
        logQuiet('backupKey', e);
        throw const BackupKeyUnavailable();
      }
      if (value is! Map || !validBackupKey(Map<String, dynamic>.from(value))) {
        throw const BackupKeyUnavailable();
      }
      return Map<String, dynamic>.from(value);
    });
  }

  /// Stores [value], or deletes the key when it is null.
  Future<void> saveBackupKey(Data? value) async {
    if (!encrypted) {
      _plainBackupKey = value;
      return;
    }
    return serial(() async {
      if (value == null) {
        if (await _backupKeyFile.exists()) await _backupKeyFile.delete();
        return;
      }
      await _writeText(_backupKeyFile, jsonEncode(value));
    });
  }
}

/// Runs slow key derivation in a background isolate so the keypad and the
/// progress bar keep moving (PBKDF2 here is pure Dart and takes seconds on a
/// phone). Widget tests run it inline, where background isolates cannot
/// finish under the fake test clock.
Future<R> runOffUiThread<Q, R>(ComputeCallback<Q, R> job, Q input) =>
    !kIsWeb && Platform.environment['FLUTTER_TEST'] == 'true'
        ? Future.sync(() => job(input))
        : compute(job, input);

Future<String> _originalHashJob(List<String> args) =>
    Security.originalHash(args[0], args[1]);
Future<String> _hashJob(List<Object> args) =>
    Security.hash(args[0] as String, args[1] as List<int>);

class Security {
  static Future<String> hash(String pin, List<int> salt) async {
    final key =
        await Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: 120000, bits: 256)
            .deriveKey(secretKey: SecretKey(utf8.encode(pin)), nonce: salt);
    return base64Encode(await key.extractBytes());
  }

  static Future<String> originalHash(String pin, String salt) async {
    final key =
        await Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: 210000, bits: 256)
            .deriveKey(
                secretKey: SecretKey(utf8.encode(pin)),
                nonce: utf8.encode('mywallet:$salt'));
    return (await key.extractBytes())
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
  }

  static Future<Data> setup(String pin) async {
    final salt = base64Encode(SecretKeyData.random(length: 24).bytes);
    return {
      'version': 2,
      'len': pin.length,
      'salt': salt,
      'hash': await runOffUiThread(_originalHashJob, [pin, salt]),
      'bio': false,
      'delay': 0,
      'failures': 0,
      'retryAt': 0
    };
  }

  static Future<bool> verify(String pin, Data state) async {
    final x = state['version'] == 2
            ? await runOffUiThread(_originalHashJob, [pin, '${state['salt']}'])
            : await runOffUiThread(
                _hashJob, <Object>[pin, base64Decode(state['salt'])]),
        a = utf8.encode(x),
        b = utf8.encode('${state['hash']}');
    var diff = a.length ^ b.length;
    for (var i = 0; i < a.length && i < b.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}

Future<dynamic> getJson(String url) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
  try {
    final req = await client
        .getUrl(Uri.parse(url))
        .timeout(const Duration(seconds: 15));
    req.headers.set('User-Agent', 'MyWalletFlutter/3.0');
    final response = await req.close().timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw HttpException('HTTP ${response.statusCode}');
    }
    final data = await response
        .transform(utf8.decoder)
        .join()
        .timeout(const Duration(seconds: 20));
    return jsonDecode(data);
  } finally {
    client.close(force: true);
  }
}

/// currency-api endpoints (latest release, CDN then mirror).
List<String> currencyApiUrls() => const [
      'https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@latest/v1/currencies/usd.json',
      'https://latest.currency-api.pages.dev/v1/currencies/usd.json'
    ];

Future<Data> fetchRates(
    {String selection = 'auto',
    Future<dynamic> Function(String)? request}) async {
  final fetch = request ?? getJson,
      all = <String, dynamic>{'USD': 1},
      providers = <String, dynamic>{},
      sources = <String>{};
  Object? error;
  String? published;
  for (final provider in selection == 'auto' ? ['api', 'erapi'] : [selection]) {
    if (currencies.every(all.containsKey)) break;
    final urls = provider == 'api'
        ? currencyApiUrls()
        : provider == 'erapi'
            ? ['https://open.er-api.com/v6/latest/USD']
            : <String>[];
    for (final url in urls) {
      try {
        final value = await fetch(url),
            rates = provider == 'api' ? value['usd'] : value['rates'];
        if (rates is! Map) {
          throw const FormatException('Invalid currency rates');
        }
        final source = provider == 'api' ? 'currency-api' : 'ExchangeRate-API';
        var count = 0;
        for (final code in currencies) {
          final number =
              n(rates[provider == 'api' ? code.toLowerCase() : code]);
          if (number > 0 && number.isFinite && !all.containsKey(code)) {
            all[code] = number;
            providers[code] = source;
            count++;
          }
        }
        if (count == 0) throw const FormatException('Empty currency rates');
        sources.add(source);
        published ??= value['date']?.toString();
        break;
      } catch (e) {
        error = e;
      }
    }
  }
  if (all.length < 2) throw StateError('تعذّر تحديث العملات / $error');
  return {
    'rates': all,
    'date': published,
    'source': sources.join(' + '),
    'providers': providers
  };
}

/// A rate that moves more than [limit] from the stored rate is applied only
/// when the other provider confirms it within 3%; otherwise it is held and
/// the stored rate stays. A single provider can no longer move a rate alone.
Future<Data> fetchRatesChecked(Map current,
    {String selection = 'auto',
    double limit = .2,
    Future<dynamic> Function(String)? request}) async {
  final result = await fetchRates(selection: selection, request: request),
      rates = Map<String, dynamic>.from(result['rates']),
      providers = Map<String, dynamic>.from(result['providers']);
  bool jump(String code, double v) {
    final old = n(current[code]);
    return code != 'USD' && old > 0 && (v / old - 1).abs() > limit;
  }

  final suspicious = [
    for (final e in rates.entries)
      if (jump(e.key, n(e.value))) e.key
  ];
  final held = <String>[];
  if (suspicious.isNotEmpty) {
    final byProvider = <String, List<String>>{};
    for (final code in suspicious) {
      byProvider.putIfAbsent('${providers[code]}', () => []).add(code);
    }
    for (final group in byProvider.entries) {
      Data? other;
      try {
        other = await fetchRates(
            selection: group.key == 'currency-api' ? 'erapi' : 'api',
            request: request);
      } catch (e) {
        logQuiet('fx cross-check', e);
      }
      for (final code in group.value) {
        final second = n(other?['rates']?[code]);
        if (!(second > 0 && (n(rates[code]) / second - 1).abs() < .03)) {
          held.add(code);
          rates.remove(code);
        }
      }
    }
  }
  return {...result, 'rates': rates, 'held': held};
}

Future<void> cleanExports() async {
  try {
    final d = await getTemporaryDirectory();
    await for (final f in d.list()) {
      final name = f.uri.pathSegments.last;
      if (f is File &&
          RegExp(r'^(wallet-.*\.json|MyWallet_.*\.xlsx|wallet-damaged-.*\.txt)$')
              .hasMatch(name)) {
        await f.delete();
      }
    }
  } catch (e) {
    logQuiet('cleanExports', e);
  }
}

/// The JSON backup of [w], encrypted when a backup password is set.
Future<Uint8List> walletBackupBytes(Wallet w, Data? backupKey) async {
  // A key that is present but unusable never falls back to a plain backup.
  if (backupKey != null && !validBackupKey(backupKey)) {
    throw const BackupKeyUnavailable();
  }
  final text = const JsonEncoder.withIndent('  ').convert(walletJsonBackup(w));
  return backupKey != null
      ? encryptBackupOffUi(text, backupKey)
      : Uint8List.fromList(utf8.encode(text));
}

Future<bool> exportJson(Wallet w, {Data? backupKey}) async {
  w.validate();
  await cleanExports();
  final d = await getTemporaryDirectory();
  final f = File('${d.path}/wallet-$today.json');
  await f.writeAsBytes(await walletBackupBytes(w, backupKey), flush: true);
  final result =
      await SharePlus.instance.share(
          ShareParams(files: [XFile(f.path)], subject: 'MyWallet backup'));
  return result.status == ShareResultStatus.success;
}

Future<bool> exportExcel(Wallet w) async {
  await cleanExports();
  final d = await getTemporaryDirectory(),
      f = File('${d.path}/MyWallet_$today.xlsx');
  await f.writeAsBytes(WalletExcel.encode(w), flush: true);
  final result =
      await SharePlus.instance.share(ShareParams(files: [XFile(f.path)]));
  return result.status == ShareResultStatus.success;
}

Wallet importExcel(Uint8List bytes) => WalletExcel.decode(bytes);

const maxImportBytes = 25 * 1024 * 1024;

/// Decodes an import file. Heavy work: run it off the UI isolate.
Wallet decodeImport(Uint8List bytes, String extension) {
  if (bytes.length > maxImportBytes) {
    throw const FormatException(
        'الملف أكبر من 25 ميجابايت / File is larger than 25 MB');
  }
  if (isEncryptedBackup(bytes)) {
    throw const FormatException(
        'النسخة محمية بكلمة مرور / This backup is password protected');
  }
  return extension == 'xlsx'
      ? importExcel(bytes)
      : Wallet.decode(utf8.decode(bytes));
}

class Reminders {
  static final plugin = FlutterLocalNotificationsPlugin();
  static bool _asked = false;
  static const maxScheduled = 400;
  static Future<void>? _ready;

  /// Starts the notifications plugin the first time it is needed instead of
  /// while the app opens. A failed start is tried again next time. (Times
  /// are given in UTC, which needs no time zone tables.)
  static Future<void> ready() {
    final pending = _ready ??= () async {
      await loadOtherPlugins();
      await plugin.initialize(
          settings: const InitializationSettings(
              android: AndroidInitializationSettings('@mipmap/ic_launcher')));
    }();
    pending.then((_) {}, onError: (Object _) {
      if (identical(_ready, pending)) _ready = null;
    });
    return pending;
  }

  /// System reminders for unfinished tasks as their time approaches: the
  /// evening before (20:00), an hour before a timed task, and at the time
  /// itself (09:00 for a task with a date only).
  static List<MapEntry<Data, DateTime>> taskReminders(Wallet w,
      [DateTime? now]) {
    final at = now ?? DateTime.now(), english = w.s['lang'] == 'en';
    final due = <MapEntry<Data, DateTime>>[];
    for (final t in w
        .list('tasks')
        .where((t) => n(t['d']) == 0 && validDate(t['due']))) {
      final time = '${t['tm'] ?? ''}', timed = time.isNotEmpty;
      final d =
          DateTime.tryParse('${t['due']}T${timed ? time : '09:00'}:00');
      if (d == null || !d.isAfter(at)) continue;
      final title = '${t['t']}', clock = timed ? ' · $time' : '';
      final eve = _clock('${t['due']}', -1, 20);
      if (eve.isAfter(at)) {
        due.add(MapEntry({
          't': english
              ? '🔔 Task tomorrow: $title$clock'
              : '🔔 مهمة غدًا: $title$clock',
          'ch': 'task'
        }, eve));
      }
      final hour = d.subtract(const Duration(hours: 1));
      if (timed && hour.isAfter(at)) {
        due.add(MapEntry({
          't': english
              ? '⏰ In an hour: $title ($time)'
              : '⏰ بعد ساعة: $title ($time)',
          'ch': 'task'
        }, hour));
      }
      due.add(MapEntry({
        't': english
            ? '📌 Task due now: $title$clock'
            : '📌 حان موعد المهمة: $title$clock',
        'ch': 'task'
      }, d));
    }
    return due;
  }

  /// Zakat: at 9:00 a month, a week and a day before the end of the year,
  /// and on the day itself.
  static List<MapEntry<Data, DateTime>> zakatReminders(Wallet w,
      [DateTime? now]) {
    final at = now ?? DateTime.now(), english = w.s['lang'] == 'en';
    if (!w.zakatOn || ZakatPrices.pending) return [];
    final z = w.zakat();
    if ((z['missing'] as List).isNotEmpty || z['due'] == null) return [];
    final due = '${z['due']}',
        day = DateTime.parse(due),
        when = '${hijriLabel(due, english: english)} ($due)',
        about = '${zakatAbout(n(z['expectedLeft']))} ${w.base}';
    return [
      for (final before in [30, 7, 1, 0])
        if (DateTime(day.year, day.month, day.day - before, 9) case final t
            when t.isAfter(at))
          MapEntry({
            't': before == 0
                ? english
                    ? '🕌 Your zakat year ends today — about $about. Open the app for the exact amount.'
                    : '🕌 حال الحول على أموالك اليوم — الزكاة نحو $about. افتح التطبيق لمعرفة القيمة الدقيقة.'
                : english
                    ? '🕌 Zakat falls due in $before ${before == 1 ? 'day' : 'days'}, on $when — about $about'
                    : '🕌 موعد زكاتك ${before == 1 ? 'غدًا' : before == 7 ? 'بعد أسبوع' : 'بعد 30 يومًا'}، $when — نحو $about',
            'ch': 'zakat'
          }, t)
    ];
  }

  /// Hundredths → text with three significant digits: a scheduled reminder
  /// is written ahead, so it gives an estimate.
  static String zakatAbout(double value) {
    final v = value / 100;
    if (v < 100) return v.toStringAsFixed(0);
    var unit = 1;
    while (v / unit >= 1000) {
      unit *= 10;
    }
    return '${(v / unit).round() * unit}';
  }

  /// [hour] o'clock on the day [shift] days from [date], also when the clocks
  /// change in between (a day is not always 24 hours).
  static DateTime _clock(String date, int shift, int hour) {
    final d = DateTime.parse(date);
    return DateTime(d.year, d.month, d.day + shift, hour);
  }

  static String? _zakatPlan;

  /// Schedules again when the date or the estimate moved (new entries, new
  /// gold prices), not on every save.
  static Future<void> syncZakat(Wallet w) async {
    final plan = [
      for (final r in zakatReminders(w)) '${r.value}|${r.key['t']}'
    ].join('\n');
    if (plan == _zakatPlan) return;
    _zakatPlan = plan;
    try {
      await sync(w);
    } catch (_) {
      _zakatPlan = null; // Tried again next time.
      rethrow;
    }
  }

  static Future<void> _permission() async {
    if (_asked) return;
    _asked = true;
    final android = plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await android?.requestNotificationsPermission();
  }

  static Future<void> _syncing = Future.value();

  /// One at a time: every run clears the plan and writes it again, so two at
  /// once would leave reminders of the older one behind.
  static Future<void> sync(Wallet w) {
    final run = _syncing.then((_) => _sync(w));
    _syncing = run.then((_) {}, onError: (Object _) {});
    return run;
  }

  static Future<void> _sync(Wallet w) async {
    await ready();
    final due = taskReminders(w);
    // Debts: a reminder at 9:00 two days before the due date (or on the due
    // day itself when that is already closer).
    final english = w.s['lang'] == 'en';
    for (final d in w.list('debts')) {
      // Installments: a reminder at 9:00 the day before each unpaid one.
      if (d['arch'] != 1 && w.debtPlan(d) != null) {
        final receivable = d['dir'] == 'out', total = w.debtPlan(d)!['n'];
        var scheduled = 0;
        for (final e in w.debtSchedule(d)) {
          if (n(e['left']) <= 0.5 || scheduled >= 24) continue;
          final before = _clock('${e['date']}', -1, 9),
              same = _clock('${e['date']}', 0, 9);
          final at = before.isAfter(DateTime.now()) ? before : same;
          if (!at.isAfter(DateTime.now())) continue;
          scheduled++;
          final amount =
              '${(n(e['left']) / 100).toStringAsFixed(digits('${d['cur']}'))} ${d['cur']}';
          final first = n(e['i']) == 0;
          due.add(MapEntry({
            't': english
                ? first
                    ? '${d['who']}: ${receivable ? 'collection' : 'repayment'} starts on ${e['date']} — installment 1/$total: $amount'
                    : '${d['who']}: installment ${n(e['i']).toInt() + 1}/$total ${receivable ? 'to collect' : 'to pay'} on ${e['date']} — $amount'
                : first
                    ? '${d['who']}: ${receivable ? 'بدء التحصيل' : 'بدء السداد'} في ${e['date']} — القسط 1/$total: $amount'
                    : '${d['who']}: القسط ${n(e['i']).toInt() + 1}/$total ${receivable ? 'للتحصيل' : 'للسداد'} في ${e['date']} — $amount',
            'ch': 'debt'
          }, at));
        }
        continue;
      }
      if (d['arch'] == 1 || !validDate(d['due'])) continue;
      if (n(d['amt']) - n(d['paid']) <= 0) continue;
      final early = _clock('${d['due']}', -2, 9),
          sameDay = _clock('${d['due']}', 0, 9);
      final at = early.isAfter(DateTime.now()) ? early : sameDay;
      if (!at.isAfter(DateTime.now())) continue;
      final receivable = d['dir'] == 'out';
      due.add(MapEntry({
        't': english
            ? '${d['who']}: ${receivable ? 'receivable' : 'payment'} due on ${d['due']}'
            : '${d['who']}: ${receivable ? 'موعد استلام' : 'موعد سداد'} دين في ${d['due']}',
        'ch': 'debt'
      }, at));
    }
    due.addAll(zakatReminders(w));
    due.sort((a, b) => a.value.compareTo(b.value));
    if (due.isNotEmpty) await _permission();
    // Only the scheduled ones: alerts already in the notification shade stay.
    await plugin.cancelAllPendingNotifications();
    var i = 1;
    for (final e in due.take(maxScheduled)) {
      await plugin.zonedSchedule(
          id: i++,
          title: 'MyWallet',
          body: '${e.key['t']}',
          scheduledDate: tz.TZDateTime.from(e.value.toUtc(), tz.UTC),
          notificationDetails: e.key['ch'] == 'debt'
              ? const NotificationDetails(
                  android: AndroidNotificationDetails(
                      'wallet_debts', 'الديون / Debts',
                      importance: Importance.high, priority: Priority.high))
              : e.key['ch'] == 'zakat'
              ? const NotificationDetails(
                  android: AndroidNotificationDetails(
                      'wallet_zakat', 'الزكاة / Zakat',
                      importance: Importance.high, priority: Priority.high))
              : const NotificationDetails(
                  android: AndroidNotificationDetails(
                      'wallet_tasks', 'المهام / Tasks',
                      importance: Importance.high, priority: Priority.high)),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle);
    }
  }

  /// Whether app alerts are also posted to the Android notification shade
  /// (on unless turned off in settings).
  static bool pushEnabled(Wallet w) => w.s['pushAlerts'] != false;

  /// Alerts that have their own scheduled reminder (tasks due today or
  /// tomorrow, debts due soon) are not posted twice.
  static bool scheduledAlert(String key) =>
      ['tkd:', 'tks:', 'dsoon:', 'dinst:', 'zksoon:'].any(key.startsWith);

  /// Unread alerts not posted before, most urgent first, at most [limit].
  static List<Data> alertsToPush(Wallet w, Set<String> pushed,
      {int limit = 5}) {
    final read = w.s['al']?['r'] ?? {};
    final rank = {'danger': 0, 'warn': 1, 'info': 2, 'ok': 3};
    final fresh = w
        .visibleAlerts()
        .where((a) =>
            read[a['k']] != 1 &&
            !pushed.contains('${a['k']}') &&
            !scheduledAlert('${a['k']}'))
        .toList()
      ..sort((a, b) => (rank[a['lv']] ?? 2).compareTo(rank[b['lv']] ?? 2));
    return fresh.take(limit).toList();
  }

  static Set<String>? _pushed;
  static final _cleared = <String>{};
  static Future<void> _pushing = Future.value();

  /// Shade notification id of an alert (scheduled reminders use 1–400).
  static int alertId(String key) => 100000 + (key.hashCode & 0xFFFFF);

  /// Posts new unread app alerts to the Android notification shade, and
  /// removes from the shade the ones read or cleared in the app. The keys
  /// already posted are kept on this device only (not in the wallet).
  static Future<void> pushAlerts(Wallet w) =>
      _pushing = _pushing.then((_) => _push(w)).catchError((Object e) {
        logQuiet('pushAlerts', e);
      });

  static Future<void> _push(Wallet w) async {
    await ready();
    final file = File(
        '${(await getApplicationSupportDirectory()).path}/pushed_alerts.json');
    if (_pushed == null) {
      try {
        _pushed = await file.exists()
            ? {...(jsonDecode(await file.readAsString()) as List).map((e) => '$e')}
            : <String>{};
      } catch (_) {
        _pushed = <String>{};
      }
    }
    final pushed = _pushed!, before = {...pushed};
    final read = w.s['al']?['r'] ?? {};
    final current = {for (final a in w.visibleAlerts()) '${a['k']}'};
    // Read, cleared or resolved: off the shade, and forgotten once gone so
    // the same alert is posted again if it comes back.
    for (final k in pushed.toList()) {
      if ((!current.contains(k) || read[k] == 1) && _cleared.add(k)) {
        await plugin.cancel(id: alertId(k));
      }
      if (!current.contains(k)) {
        pushed.remove(k);
        _cleared.remove(k);
      }
    }
    if (pushEnabled(w)) {
      final fresh = alertsToPush(w, pushed);
      if (fresh.isNotEmpty) await _permission();
      for (final a in fresh) {
        await plugin.show(
            id: alertId('${a['k']}'),
            title: 'MyWallet',
            body: '${a['ic']} ${a['x']}',
            notificationDetails: const NotificationDetails(
                android: AndroidNotificationDetails(
                    'wallet_alerts', 'التنبيهات / Alerts',
                    importance: Importance.high,
                    priority: Priority.high,
                    visibility: NotificationVisibility.private)));
      }
      // Everything unread now counts as posted (beyond the limit too), so
      // a backlog never floods the shade later.
      pushed.addAll(current.where((k) => read[k] != 1));
    }
    if (pushed.length != before.length || !pushed.containsAll(before)) {
      await file.writeAsString(jsonEncode(pushed.toList()));
    }
  }
}
