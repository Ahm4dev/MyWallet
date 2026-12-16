import 'dart:convert';
import 'dart:io';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/domain_updates.dart';
import 'package:mywallet_flutter/integrity.dart';
import 'analytics_parity.dart' show compare;
import 'fixture_zone.dart';

void main(List<String> args) {
  if (runInFixtureZone(args)) return;
  final f =
      jsonDecode(File('test/domain_parity_fixtures.json').readAsStringSync());
  walletClock = () => DateTime(2026, 12, 9, 15);
  var passed = 0, failed = 0;
  for (final x in f['cases']) {
    final w = Wallet.decode(Map<String, dynamic>.from(x['input'])),
        before = w.copy();
    var i = 0;
    walletIdOverride = () => 'generated_${++i}';
    Object? error;
    dynamic actual;
    try {
      if (x['op'] == 'debt') {
        w.editDebt('debt', Map<String, dynamic>.from(x['value']));
      } else if (x['op'] == 'external') {
        w.updateExternalPayment('debt', 'external',
            x['value'] == null ? null : Map<String, dynamic>.from(x['value']));
      } else if (x['op'] == 'gold') {
        final sale = w.recordGoldSale(
            'lot', Map<String, dynamic>.from(x['value']),
            saleId: x['sid']);
        compare(
            w.goldSaleCost(
                Map<String, dynamic>.from(w.goldLot('lot')!['lot']), sale),
            x['cost'],
            '${x['name']}.cost');
      } else {
        final month = x['month'],
            model = w.statement(
                w.account(x['account'])!,
                '$month-01',
                dateKey(DateTime(int.parse(month.substring(0, 4)),
                    int.parse(month.substring(5, 7)) + 1, 0)),
                all: x['all']);
        actual = {
          for (final key in ['open', 'end', 'tin', 'tout', 'fut'])
            key: model[key],
          'per': rows(model['per'])
              .map((e) => {'id': e['t']['id'], 'd': e['d'], 'run': e['run']})
              .toList()
        };
      }
      if (x['op'] != 'statement') {
        w.reconcileRecords();
        w.validateFinancialIntegrity();
      }
    } catch (e) {
      error = e;
      w.s = before;
    }
    try {
      if ((error == null) != (x['error'] == null)) {
        throw StateError('Expected ${x['error']}; actual $error');
      }
      if (error == null) {
        if (x['op'] == 'statement') {
          compare(actual, x['expected'], x['name']);
        } else
          for (final key in ['tx', 'debts', 'accs', 'cat', 'rcn']) {
            {
              compare(w.s[key], x['expected'][key], '${x['name']}.$key');
            }
          }
      }
      passed++;
      print('PASS ${x['name']}');
    } catch (e) {
      failed++;
      print('FAIL ${x['name']}: $e');
    }
  }
  walletIdOverride = null;
  print('$passed passed; $failed failed');
  if (failed > 0) exitCode = 1;
}
