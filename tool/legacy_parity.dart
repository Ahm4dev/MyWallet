import 'dart:io';
import 'dart:convert';
import '../lib/engine.dart';
import 'analytics_parity.dart' show compare;
import 'mutation_parity.dart' show canonical;
import 'fixture_zone.dart';

void main(List<String> args) {
  if (runInFixtureZone(args)) return;
  final f =
      jsonDecode(File('test/legacy_parity_fixtures.json').readAsStringSync());
  walletClock = () => DateTime.parse(f['asOf']);
  var passed = 0, failed = 0;
  for (final x in f['cases']) {
    try {
      final wallet = Wallet.decode(Map<String, dynamic>.from(x['input']));
      for (final key in ['accs', 'tx', 'gold', 'bud', 'debts'])
        compare(canonical(wallet.s[key]), canonical(x['expected'][key]),
            '${x['name']}.$key');
      passed++;
      print('PASS ${x['name']}');
    } catch (e) {
      failed++;
      print('FAIL ${x['name']}: $e');
    }
  }
  print('$passed passed; $failed failed');
  if (failed > 0) exitCode = 1;
}
