import 'dart:io';
import 'dart:convert';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/integrity.dart';
import 'analytics_parity.dart' show compare;
import 'fixture_zone.dart';

void main(List<String> args) {
  if (runInFixtureZone(args)) return;
  final f = jsonDecode(
      File('test/recurring_parity_fixtures.json').readAsStringSync());
  walletClock = () => DateTime(2026, 12, 9, 15);
  var passed = 0, failed = 0;
  for (final x in f['cases']) {
    final w = Wallet.decode(Map<String, dynamic>.from(x['input']));
    var i = 0;
    walletIdOverride = () => 'generated_${++i}';
    try {
      final count =
          w.processRecurring(validateSnapshot: w.validateFinancialIntegrity);
      compare(count, x['count'], x['name']);
      for (final k in ['tx', 'rec']) {
        compare(w.s[k], x['expected'][k], '${x['name']}.$k');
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
