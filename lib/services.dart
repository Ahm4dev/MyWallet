import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'engine.dart';
import 'excel_wallet.dart';
import 'entry_rules.dart';

class Storage {
  final Directory dir;
  Storage(this.dir);
  static Future<Storage> open() async =>
      Storage(await getApplicationSupportDirectory());
  File get file => File('${dir.path}/wallet.json');
  Future<Wallet> load() async {
    if (!await file.exists()) return Wallet();
    return Wallet.decode(await file.readAsString());
  }

  Future<void> save(Wallet w) async {
    w.validate();
    final temp = File('${dir.path}/wallet.pending');
    await temp.writeAsString(jsonEncode(w.s), flush: true);
    await temp.rename(file.path);
  }

  Future<Data> security() async {
    final f = File('${dir.path}/security.json');
    return await f.exists()
        ? Map<String, dynamic>.from(jsonDecode(await f.readAsString()))
        : {};
  }

  Future<void> saveSecurity(Data s) async {
    final f = File('${dir.path}/security.pending');
    await f.writeAsString(jsonEncode(s), flush: true);
    await f.rename('${dir.path}/security.json');
  }
}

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
      'hash': await originalHash(pin, salt),
      'bio': false,
      'delay': 0,
      'failures': 0,
      'retryAt': 0
    };
  }

  static Future<bool> verify(String pin, Data state) async {
    final x = state['version'] == 2
            ? await originalHash(pin, '${state['salt']}')
            : await hash(pin, base64Decode(state['salt'])),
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
        ? [
            'https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@latest/v1/currencies/usd.json',
            'https://latest.currency-api.pages.dev/v1/currencies/usd.json'
          ]
        : provider == 'erapi'
            ? ['https://open.er-api.com/v6/latest/USD']
            : <String>[];
    for (final url in urls) {
      try {
        final value = await fetch(url),
            rates = provider == 'api' ? value['usd'] : value['rates'];
        if (rates is! Map)
          throw const FormatException('Invalid currency rates');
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

Future<bool> exportJson(Wallet w) async {
  w.validate();
  final d = await getTemporaryDirectory();
  final f = File('${d.path}/wallet-$today.json');
  await f.writeAsString(
      const JsonEncoder.withIndent('  ').convert(walletJsonBackup(w)));
  final result =
      await Share.shareXFiles([XFile(f.path)], subject: 'MyWallet backup');
  return result.status == ShareResultStatus.success;
}

Future<bool> exportExcel(Wallet w) async {
  final d = await getTemporaryDirectory(),
      f = File('${d.path}/MyWallet_$today.xlsx');
  await f.writeAsBytes(WalletExcel.encode(w), flush: true);
  final result = await Share.shareXFiles([XFile(f.path)]);
  return result.status == ShareResultStatus.success;
}

Wallet importExcel(Uint8List bytes) => WalletExcel.decode(bytes);

class Reminders {
  static final plugin = FlutterLocalNotificationsPlugin();
  static Future<void> init() async {
    tzdata.initializeTimeZones();
    await plugin.initialize(const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher')));
  }

  static Future<void> sync(Wallet w) async {
    final android = plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await android?.requestNotificationsPermission();
    await plugin.cancelAll();
    int i = 1;
    for (final t in w
        .list('tasks')
        .where((t) => n(t['d']) == 0 && validDate(t['due']))) {
      final time = '${t['tm'] ?? '09:00'}';
      final d =
          DateTime.tryParse('${t['due']}T${time.isEmpty ? '09:00' : time}:00');
      if (d == null || !d.isAfter(DateTime.now())) continue;
      final target = tz.TZDateTime.from(d.toUtc(), tz.UTC);
      await plugin.zonedSchedule(
          i++,
          'MyWallet',
          '${t['t']}',
          target,
          const NotificationDetails(
              android: AndroidNotificationDetails(
                  'wallet_tasks', 'المهام / Tasks',
                  importance: Importance.high, priority: Priority.high)),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime);
    }
  }
}
