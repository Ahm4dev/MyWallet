import 'dart:io';
import 'dart:convert';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/entry_rules.dart';
import 'analytics_parity.dart' show compare;
import 'fixture_zone.dart';

void main(List<String> args) {
  if (runInFixtureZone(args)) return;
  final root =
      jsonDecode(File('test/entry309_fixtures.json').readAsStringSync());
  walletClock = () => DateTime.parse(root['asOf']);
  var passed = 0;
  for (final x in root['cases']) {
    final w = Wallet.decode(Map<String, dynamic>.from(root['input']));
    dynamic actual;
    if (x['op'] == 'convert') {
      final vals = Map<String, String>.from(x['values']);
      var cur = x['from'];
      try {
        final z = convertedEntryValues(w, x['from'], x['to'], vals);
        vals.addAll(z);
        cur = x['to'];
      } catch (_) {}
      actual = {'cur': cur, ...vals};
    } else if (x['op'] == 'suggestion') {
      final v = budgetEntrySuggestion(w, 'أخرى', x['cur'], x['period']);
      actual = {
        'average': v['average'],
        'amount': entryNumber(n(v['amount']), x['cur'])
      };
    } else if (x['op'] == 'gold') {
      final v = goldEntryValues(w,
          grams: x['grams'],
          karat: x['karat'],
          currency: x['cur'],
          price: x['price'],
          noPrice: false);
      actual = {
        for (final k in ['p', 'oc', 'equivalent', 'cost']) k: v[k]
      };
    } else if (x['op'] == 'purchase') {
      final data = {
        ...goldEntryValues(w,
            grams: '7.12345',
            karat: 21,
            currency: x['cur'],
            price: '54.12345678',
            noPrice: x['noPrice']),
        'n': 'سبيكة',
        'd': '2026-10-01',
        'acc': x['noPrice'] ? '' : 'a'
      };
      w.saveGoldEntry(data,
          existing: x['edit']
              ? Map<String, dynamic>.from(w.goldLot('lot')!['lot'])
              : null);
      final lots =
              rows(w.accounts.firstWhere((a) => a['type'] == 'gold')['lots']),
          l = x['edit'] ? lots.firstWhere((l) => l['id'] == 'lot') : lots.last;
      final tx = w.transactions.where((t) => t['lot'] == l['id']).firstOrNull;
      actual = {
        'lot': {
          for (final k in ['g', 'k', 'p', 'oc', 'n', 'd']) k: l[k],
          'bx': l['bx'] == null ? null : {'b': l['bx']['b'], 'r': l['bx']['r']}
        },
        'tx': tx == null
            ? null
            : {
                for (final k in ['amt', 'amt2', 'cur', 'acc', 'to', 'date'])
                  k: tx[k]
              }
      };
    } else {
      w.s['accs'] = [
        ...w.accounts,
        {
          'id': 'recv',
          'name': 'Receive',
          'type': 'bank',
          'cur': x['sale']['cur'],
          'open': 0
        }
      ];
      final s = x['sale'];
      actual = goldSaleEntryPreview(w, Map<String, dynamic>.from(x['lot']),
          '${s['g']}', '${n(s['amt']) / 100}', 'recv');
    }
    compare(actual, x['expected'], 'entry.$passed.${x['op']}');
    passed++;
  }
  print('$passed entry-form cases matched original JavaScript');
}
