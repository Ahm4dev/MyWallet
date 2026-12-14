import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/services.dart';

void main() {
  test('Automatic FX mode fills missing currencies from the second provider',
      () async {
    final calls = <String>[];
    final result = await fetchRates(request: (url) async {
      calls.add(url);
      return url.contains('er-api')
          ? {
              'rates': {'USD': 1, 'EGP': 51, 'JPY': 150}
            }
          : {
              'usd': {'usd': 1, 'egp': 50, 'eur': .9},
              'date': '2026-12-10'
            };
    });
    expect(result['rates']['EGP'], 50);
    expect(result['rates']['EUR'], .9);
    expect(result['rates']['JPY'], 150);
    expect(result['providers']['EGP'], 'currency-api');
    expect(result['providers']['JPY'], 'ExchangeRate-API');
    expect(calls.length, 2);
  });
  test('Manual ExchangeRate provider uses only that provider', () async {
    final calls = <String>[];
    final result = await fetchRates(
        selection: 'erapi',
        request: (url) async {
          calls.add(url);
          return {
            'rates': {'USD': 1, 'EGP': 51, 'SAR': 3.75}
          };
        });
    expect(result['rates']['EGP'], 51);
    expect(calls.length, 1);
    expect(calls.single, contains('open.er-api.com'));
  });
  test(
      'Manual currency-api mode retries its mirror and does not use another provider',
      () async {
    final calls = <String>[];
    final result = await fetchRates(
        selection: 'api',
        request: (url) async {
          calls.add(url);
          if (url.contains('cdn.jsdelivr')) throw Exception('Unavailable');
          return {
            'usd': {'usd': 1, 'egp': 50}
          };
        });
    expect(result['rates']['EGP'], 50);
    expect(calls.length, 2);
    expect(calls.any((url) => url.contains('er-api')), false);
  });
  test('Failure of all FX sources leaves the wallet unchanged', () async {
    await expectLater(
        fetchRates(request: (_) async => throw Exception('Offline')),
        throwsA(isA<StateError>()));
  });
  test('Invalid currency rates are rejected rather than applied', () async {
    final result = await fetchRates(
        selection: 'erapi',
        request: (_) async => {
              'rates': {'USD': 1, 'EGP': 50, 'EUR': -1, 'SAR': 0, 'JPY': 'bad'}
            });
    expect(result['rates'], {'USD': 1, 'EGP': 50});
  });
}
