import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/gold_engine.dart';
import 'package:mywallet_flutter/spending_forecast.dart';

void compare(dynamic actual, dynamic expected, [String path = 'root']) {
  if (expected == null) {
    expect(actual, isNull, reason: path);
    return;
  }
  if (expected is num) {
    expect(actual, isA<num>(), reason: path);
    expect((actual as num).toDouble(),
        closeTo(expected.toDouble(), 1e-8 * (1 + expected.abs())),
        reason: path);
    return;
  }
  if (expected is List) {
    expect(actual, isA<List>(), reason: path);
    expect((actual as List).length, expected.length, reason: path);
    for (var i = 0; i < expected.length; i++) {
      compare(actual[i], expected[i], '$path[$i]');
    }
    return;
  }
  if (expected is Map) {
    expect(actual, isA<Map>(), reason: path);
    for (final key in expected.keys) {
      compare(actual[key], expected[key], '$path.$key');
    }
    return;
  }
  expect(actual, expected, reason: path);
}

void main() {
  final gold =
      jsonDecode(File('test/gold_parity_fixtures.json').readAsStringSync())
          as List;
  for (final f in gold) {
    test('Original GoldEngine parity ${f['spec']}', () {
      final bars = rows(f['bars']), p = n(f['anchor']);
      compare({
        'indicators': GoldEngine.indicators(bars),
        'levels': GoldEngine.levels(bars, p),
        'trend': GoldEngine.trend(bars, p, 63),
        'forecast': GoldEngine.forecast(bars, p),
        'backtest': GoldEngine.backtest(bars),
        'periodReturns': GoldEngine.periodReturns(bars),
        'annualReturns': GoldEngine.annualReturns(bars)
      }, f['expected']);
    });
  }
  final forecasts =
      jsonDecode(File('test/forecast_parity_fixtures.json').readAsStringSync())
          as List;
  for (final f in forecasts) {
    test('Original WalletForecast parity ${f['scenario']}', () {
      final input = f['input'];
      compare(
          SpendingForecast.compute(
              records: rows(input['rows']),
              scheduled: rows(input['scheduled']),
              month: input['month'],
              asOf: input['today']),
          f['expected']);
    });
  }
}
