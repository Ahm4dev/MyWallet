import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/services.dart';
import 'package:mywallet_flutter/spending_forecast.dart';
import 'ui_sweep_test.dart' as sweep;

void main() {
  final key = List.filled(32, 9);
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('wallet'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('the phone opens the file; the app reads it itself when it cannot',
      () async {
    final w = sweep.sampleWallet('ar', 'light');
    await Storage(dir, keyLoader: () async => key).save(w);
    final asked = <String>[];
    var keys = 0;
    Future<Data> read(Future<Uint8List?> Function(String) opener) async =>
        (await Storage(dir, keyLoader: () async {
          keys++;
          return key;
        }, opener: (path) {
          asked.add(path);
          return opener(path);
        }).load())
            .s;
    final own = await read((_) async => null);
    expect(keys, 1);
    expect(await read((_) async => throw StateError('keystore')), own);
    expect(await read((_) async => Uint8List.fromList([0xff, 0xfe])), own);
    expect(keys, 3);
    final plain = utf8.encode(jsonEncode(w.s));
    expect(await read((_) async => plain), own);
    expect(keys, 3, reason: 'no key needed when the phone opened the file');
    expect(asked.toSet(), {'${dir.path}/wallet.enc'});
  });

  test('a damaged file is still reported', () async {
    final storage = Storage(dir,
        keyLoader: () async => key, opener: (_) async => throw StateError('x'));
    await storage.save(sweep.sampleWallet('ar', 'light'));
    final bytes = storage.file.readAsBytesSync();
    bytes[40] ^= 1;
    storage.file.writeAsBytesSync(bytes);
    expect(storage.load(), throwsA(anything));
  });

  test('due work is seen exactly when posting would change something', () {
    walletClock = () => DateTime(2026, 12, 24, 9);
    addTearDown(() => walletClock = DateTime.now);
    Wallet wallet(Map<String, Object?> rule) {
      final w = sweep.sampleWallet('ar', 'light');
      w.s['rec'] = [
        {
          'id': 'r', 'type': 'out', 'amt': 100, 'acc': 'bank', 'cat': 'فواتير',
          'per': 'm', 'day': 24, 'on': 1, ...rule
        }
      ];
      for (final a in rows(w.s['accs'])) {
        w.putAccount(a..remove('amortPlans'));
      }
      return w;
    }

    for (final (rule, due) in [
      ({'next': '2026-12-24'}, true),
      ({'next': '2026-10-24'}, true),
      ({'next': '2026-12-25'}, false),
      ({'next': '2026-12-24', 'on': 0}, false),
    ]) {
      final w = wallet(rule), before = jsonEncode(w.s);
      expect(w.mayHaveDueWork, due, reason: '$rule');
      w.processRecurring();
      w.processPlans();
      expect(jsonEncode(w.s) != before, due, reason: '$rule');
    }
  });

  test('dates and months are the calendar ones', () {
    for (final d in ['2024-02-29', '2000-02-29', '2026-12-31', '2026-04-30']) {
      expect(validDate(d), isTrue, reason: d);
    }
    for (final d in ['2026-02-29', '1900-02-29', '2026-04-31', '2026-13-01',
        '2026-00-10', '2026-01-00', '2026-1-01', '2026-01-01 ', '٢٠٢٦-٠١-٠١',
        '', null, 20260101]) {
      expect(validDate(d), isFalse, reason: '$d');
    }
    expect(SpendingForecast.shift('2026-01', -1), '2025-12');
    expect(SpendingForecast.shift('2026-12', 1), '2027-01');
    expect(SpendingForecast.shift('2026-12', -12), '2025-12');
    expect(SpendingForecast.days('2028-02'), 29);
    expect(SpendingForecast.weekday('2026-12-24'), 4);
  });
}
