import 'dart:convert';
import 'dart:io';
import 'package:mywallet_flutter/engine.dart';
import 'analytics_parity.dart' show compare;
import 'fixture_zone.dart';

void main(List<String> args) {
  if (runInFixtureZone(args)) return;
  final fixture = jsonDecode(
      File('test/budget_goal_parity_fixtures.json').readAsStringSync());
  walletClock = () => DateTime.parse(fixture['asOf']);
  var count = 0;
  for (final f in fixture['cases']) {
    final w = Wallet.decode(Map<String, dynamic>.from(f['input'])),
        b = w.budget(f['month']),
        expected = f['budget'];
    compare({
      'plan': b['plan'],
      'spent': b['spent'],
      'remaining': b['remaining'],
      'remainingPositive': b['remainingPositive']
    }, {
      'plan': expected['TM'],
      'spent': expected['sp'],
      'remaining': expected['rem'],
      'remainingPositive': expected['remPos']
    }, '$count.budget');
    for (final item in rows(expected['I'])) {
      final got =
          w.budgetItem(Map<String, dynamic>.from(item['b']), f['month']);
      compare({
        'plan': got['plan'],
        'spent': got['spent'],
        'remaining': got['remaining'],
        'forecast': got['forecast'],
        'pct': got['pct'],
        'pacePlan': got['pacePlan'],
        'paceDifference': got['paceDifference'],
        'status': got['status'],
        'fxMissing': got['fxMissing'],
        'exPlan': got['exPlan']
      }, {
        'plan': item['monthPlan'],
        'spent': item['actual'],
        'remaining': item['remaining'],
        'forecast': item['forecast'],
        'pct': item['pct'],
        'pacePlan': item['pacePlan'],
        'paceDifference': item['paceDifference'],
        'status': item['st'],
        'fxMissing': item['fxMissing'],
        'exPlan': item['calc']['exPlan']
      }, '$count.item.${item['b']['id']}');
    }
    final cap = w.goalCapacity();
    compare({
      ...cap,
      'saved': w.list('goals').map((g) => [g['id'], w.goalSaved(g)]).toList()
    }, f['goals'], '$count.goals');
    count++;
  }
  print('$count original budget and goal cases passed');
}
