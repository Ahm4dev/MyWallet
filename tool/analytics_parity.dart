import 'dart:convert';
import 'dart:io';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/gold_engine.dart';
import 'package:mywallet_flutter/spending_forecast.dart';
import 'fixture_zone.dart';

void compare(dynamic actual, dynamic expected, [String path = 'root']) {
  if (expected == null) {
    if (actual != null) throw StateError('$path expected null got $actual');
    return;
  }
  if (expected is num) {
    if (actual is! num ||
        !actual.isFinite ||
        (actual - expected).abs() > 1e-8 * (1 + expected.abs())) {
      throw StateError('$path expected $expected got $actual');
    }
    return;
  }
  if (expected is List) {
    if (actual is! List || actual.length != expected.length) {
      throw StateError('$path list length');
    }
    for (var i = 0; i < expected.length; i++) {
      compare(actual[i], expected[i], '$path[$i]');
    }
    return;
  }
  if (expected is Map) {
    if (actual is! Map) throw StateError('$path expected map');
    for (final k in expected.keys) {
      compare(actual[k], expected[k], '$path.$k');
    }
    return;
  }
  if (actual != expected) {
    throw StateError('$path expected $expected got $actual');
  }
}

void main(List<String> args) {
  if (runInFixtureZone(args)) return;
  var passed = 0;
  for (final f in jsonDecode(
      File('test/gold_parity_fixtures.json').readAsStringSync())) {
    final bars = rows(f['bars']), p = n(f['anchor']);
    compare({
      'indicators': GoldEngine.indicators(bars),
      'levels': GoldEngine.levels(bars, p),
      'trend': GoldEngine.trend(bars, p, 63),
      'forecast': GoldEngine.forecast(bars, p),
      'backtest': GoldEngine.backtest(bars),
      'periodReturns': GoldEngine.periodReturns(bars),
      'annualReturns': GoldEngine.annualReturns(bars)
    }, f['expected'], 'Gold ${f['spec']}');
    stdout.writeln('PASS Gold ${f['spec']}');
    passed++;
  }
  for (final f in jsonDecode(
      File('test/forecast_parity_fixtures.json').readAsStringSync())) {
    final input = f['input'];
    compare(
        SpendingForecast.compute(
            records: rows(input['rows']),
            scheduled: rows(input['scheduled']),
            month: input['month'],
            asOf: input['today']),
        f['expected'],
        'Forecast ${f['scenario']}');
    stdout.writeln('PASS Forecast ${f['scenario']}');
    passed++;
  }
  stdout.writeln('$passed parity scenarios passed');
}
