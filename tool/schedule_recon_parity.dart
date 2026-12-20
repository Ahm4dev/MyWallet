import 'dart:convert';
import 'dart:io';
import '../lib/engine.dart';
import '../lib/domain_updates.dart';
import '../lib/integrity.dart';
import 'analytics_parity.dart' show compare;
import 'mutation_parity.dart' show canonical;
import 'fixture_zone.dart';

void main(List<String> args) {
  if (runInFixtureZone(args)) return;
  final f = jsonDecode(
      File('test/schedule_recon_parity_fixtures.json').readAsStringSync());
  walletClock = () => DateTime.parse(f['asOf']).toLocal();
  var passed = 0, failed = 0;
  for (final x in f['cases']) {
    final w = Wallet.decode(Map<String, dynamic>.from(x['input'])),
        old = w.copy();
    var i = 500;
    walletIdOverride = () => 'generated_${++i}';
    Object? error;
    try {
      if (x['op'] == 'toggle')
        w.togglePlan('pre', 'plan');
      else if (x['op'] == 'schedule')
        w.createPlan('pre', 0, 3, x['start'], reschedule: true);
      else if (x['op'] == 'new')
        w.saveReconciliation('a', n(x['actual']), '2026-12-09', 'Count');
      else {
        final v = x['value'];
        w.saveReconciliation(v['acc'], n(v['actual']), v['date'], v['note'],
            recordId: 'recon1');
      }
      w.reconcileRecords();
      w.validateFinancialIntegrity();
    } catch (e) {
      error = e;
      w.s = old;
    }
    try {
      if ((error == null) != (x['error'] == null))
        throw StateError('expected ${x['error']}; actual $error');
      if (error == null)
        for (final k in ['accs', 'tx', 'rcn', 'cat'])
          compare(canonical(w.s[k]), canonical(automaticTime(k, x['expected'][k])),
              '${x['name']}.$k');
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

/// Since 3.0.65 automatic postings (prepaid installments) carry the time
/// they were posted, where the original posted them at 00:00.
Object? automaticTime(String key, Object? rows) => key != 'tx' || rows is! List
    ? rows
    : [
        for (final t in rows)
          t is Map && t['amortId'] != null && t['tm'] == '00:00'
              ? {...t, 'tm': nowTime()}
              : t
      ];
