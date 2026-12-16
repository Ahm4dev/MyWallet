import 'dart:convert';
import 'dart:io';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/integrity.dart';
import 'analytics_parity.dart' show compare;
import 'fixture_zone.dart';

dynamic canonical(dynamic v) {
  if (v is List) {
    final values = v.map(canonical).toList();
    if (values.every((v) => v is Map && v['id'] != null)) {
      values.sort((a, b) => '${a['id']}'.compareTo('${b['id']}'));
    }
    return values;
  }
  if (v is Map) {
    return {for (final k in v.keys) k: canonical(v[k])};
  }
  return v;
}

void main(List<String> args) {
  if (runInFixtureZone(args)) return;
  final f =
      jsonDecode(File('test/mutation_parity_fixtures.json').readAsStringSync());
  walletClock = () => DateTime.parse(f['asOf']);
  var passed = 0, failed = 0;
  for (final item in f['cases']) {
    final w = Wallet.decode(Map<String, dynamic>.from(item['input']));
    var sequence = 0;
    walletIdOverride = () => 'generated_${++sequence}';
    Object? error;
    final before = w.copy();
    try {
      if (item['op'] == 'edit') {
        w.editTx(item['tid'], Map<String, dynamic>.from(item['replacement']),
            options: Map<String, dynamic>.from(item['options']));
      } else {
        w.removeTx(item['tid'],
            accrue: item['options']['prepaidPolicy'] == 'accrue');
      }
      w.reconcileRecords();
      w.validateFinancialIntegrity();
    } catch (e) {
      error = e;
      w.s = before;
    }
    try {
      if ((error == null) != (item['error'] == null)) {
        throw StateError(
            'Expected error ${item['error']}; actual error $error');
      }
      if (error == null) {
        compare(canonical(w.s), canonical(item['expected']), item['name']);
      }
      passed++;
      print('PASS ${item['name']}');
    } catch (e) {
      failed++;
      print('FAIL ${item['name']}: $e');
    }
  }
  walletIdOverride = null;
  print('$passed passed; $failed failed');
  if (failed > 0) exitCode = 1;
}
