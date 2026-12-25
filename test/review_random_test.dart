import 'dart:convert';
import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/domain_updates.dart';
import 'package:mywallet_flutter/entry_rules.dart';
import 'package:mywallet_flutter/integrity.dart';
import 'package:mywallet_flutter/excel_wallet.dart';
import 'package:mywallet_flutter/zakat.dart';
import 'package:mywallet_flutter/alerts.dart';

Wallet base0() {
  final w = Wallet();
  w.s['base'] = 'SAR';
  w.s['rates'] = {'USD': 1, 'SAR': 3.75, 'KWD': .3073, 'JPY': 155.3, 'EGP': 47.6};
  w.s['gold'] = {'c': 'USD', 'p': 140.0};
  var i = 0;
  for (final c in ['SAR', 'SAR', 'KWD', 'JPY', 'EGP']) {
    w.putAccount({'id': 'a$i', 'name': 'A$i', 'type': i.isEven ? 'bank' : 'cash', 'cur': c, 'open': moneyRound(100000.0 * (i + 1), c)});
    i++;
  }
  return w;
}

void main() {
  test('random use never breaks the wallet, its reports or its backups', () {
    final problems = <String>[];
    for (var seed = 0; seed < 40; seed++) {
      final r = Random(seed);
      var w = base0();
      String acc() => 'a${r.nextInt(5)}';
      String date() => shiftDate(today, -r.nextInt(400) + 20);
      double amt() => (r.nextInt(500000) + 1) / 100 * 10;
      final ops = <String, void Function()>{
        'tx': () => w.putTx({'id': id(), 'type': r.nextBool() ? 'in' : 'out', 'amt': amt(), 'acc': acc(), 'cat': 'أخرى', 'date': date(), 'note': ''}),
        'tr': () {
          final a = acc();
          var b = acc();
          while (b == a) b = acc();
          final t = {'id': id(), 'type': 'tr', 'amt': amt(), 'acc': a, 'to': b, 'cat': '', 'date': date(), 'note': ''};
          w.putTx(t);
          if (r.nextBool()) w.setTransferFee(w.transactions.firstWhere((x) => x['id'] == t['id']), 50);
        },
        'edit': () {
          if (w.transactions.isEmpty) return;
          final t = w.transactions[r.nextInt(w.transactions.length)];
          w.editTx(t['id'], {...t, 'amt': amt(), 'date': date(), if (r.nextBool() && t['type'] != 'tr') 'type': r.nextBool() ? 'in' : 'out', if (r.nextInt(3) == 0) 'acc': acc()});
        },
        'del': () {
          if (w.transactions.isEmpty) return;
          w.removeTx(w.transactions[r.nextInt(w.transactions.length)]['id'], accrue: r.nextBool());
        },
        'unlink': () {
          if (w.transactions.isEmpty) return;
          w.unlink(w.transactions[r.nextInt(w.transactions.length)]['id']);
        },
        'debt': () => w.newDebt({'id': id(), 'who': 'p', 'dir': r.nextBool() ? 'in' : 'out', 'amt': moneyRound(amt(), 'SAR'), 'cur': 'SAR', 'date': date()}, r.nextBool() ? acc() : null),
        'pay': () {
          final l = w.list('debts');
          if (l.isEmpty) return;
          final d = l[r.nextInt(l.length)], left = moneyRound(n(d['amt']) - n(d['paid']), d['cur']);
          if (left <= 0) return;
          final v = max(1.0, moneyRound(left * r.nextDouble(), d['cur']));
          r.nextBool() ? w.repay(d, v, acc(), today) : w.recordExternalPayment(d, v, today);
        },
        'gold': () => w.saveGoldEntry({...goldEntryValues(w, grams: '${r.nextInt(30) + 1}.${r.nextInt(9)}', karat: 21, currency: 'SAR', price: '${500 + r.nextInt(60)}', noPrice: false), 'n': 'g', 'd': date(), 'acc': r.nextBool() ? 'a0' : ''}),
        'sell': () {
          final lots = [for (final a in w.accounts) ...rows(a['lots'])];
          if (lots.isEmpty) return;
          final l = lots[r.nextInt(lots.length)];
          w.recordGoldSale(l['id'], {'g': w.remainingGold(l, '9999-12-31') * r.nextDouble(), 'amt': amt(), 'acc': acc(), 'date': today, 'note': ''});
        },
        'pre': () {
          final aid = id();
          w.putAccount({'id': aid, 'name': aid, 'type': 'pre', 'cur': 'SAR', 'open': 0, 'pcat': 'أخرى'});
          final v = moneyRound(amt() + 100, 'SAR'), d = shiftDate(today, -r.nextInt(200));
          w.putTx({'id': id(), 'type': 'tr', 'amt': v, 'acc': 'a0', 'to': aid, 'cat': '', 'date': d, 'note': ''});
          w.createPlan(aid, v, 1 + r.nextInt(14), d);
        },
        'acr': () {
          final aid = id();
          w.putAccount({'id': aid, 'name': aid, 'type': 'acr', 'cur': 'SAR', 'open': 0, 'pcat': 'أخرى'});
          final v = moneyRound(amt() + 100, 'SAR');
          w.putTx({'id': id(), 'type': 'out', 'amt': v, 'acc': aid, 'cat': 'أخرى', 'date': shiftDate(today, -20), 'note': ''});
          w.putTx({'id': id(), 'type': 'tr', 'amt': moneyRound(v * r.nextDouble() + 1, 'SAR'), 'acc': 'a0', 'to': aid, 'cat': '', 'date': today, 'note': ''});
        },
        'rcn': () => w.saveReconciliation(acc(), (r.nextInt(900000) - 100000) / 10, shiftDate(today, -r.nextInt(100)), ''),
        'rec': () {
          w.upsert('rec', {'id': id(), 'type': 'out', 'amt': 100, 'acc': 'a0', 'cat': 'أخرى', 'per': ['d', 'w', 'm', 'y'][r.nextInt(4)], 'next': shiftDate(today, -r.nextInt(60)), 'on': 1, 'day': 1 + r.nextInt(31)});
          w.processRecurring(validateSnapshot: w.validateFinancialIntegrity);
        },
        'sav': () {
          final a = w.account(acc())!;
          w.setSavings(a, moneyRound(max(0, w.balance(a)) * r.nextDouble(), a['cur']), shiftDate(today, -r.nextInt(50)), full: r.nextInt(4) == 0);
        },
        'delacc': () {
          final l = w.accounts.where((a) => ['pre', 'acr'].contains(a['type'])).toList();
          if (l.isNotEmpty) w.deleteAccountWithHistory(l[r.nextInt(l.length)]['id']);
        },
      };
      for (var step = 0; step < 60; step++) {
        final name = ops.keys.elementAt(r.nextInt(ops.length)), before = jsonEncode(w.s);
        try {
          ops[name]!();
          w.reconcileRecords();
          w.validate();
          w.validateFinancialIntegrity();
        } catch (e) {
          final k = '$name: ${'$e'.split('\n').first}';
          if (e is! StateError) problems.add('CRASH seed=$seed $k');
          w = Wallet(jsonDecode(before) as Data);
        }
      }
      // read-only consumers and round trips
      try {
        w.readScope(() => w.alertList());
        w.zakat();
        for (final a in w.accounts) {
          final s = w.statement(a, '', '', all: true, future: false);
          if ((n(s['end']) - w.balance(a)).abs() > .02) problems.add('STATEMENT mismatch seed=$seed ${a['id']} ${s['end']} ${w.balance(a)}');
        }
        final j = Wallet.decode(jsonEncode(walletJsonBackup(w)));
        j.validateFinancialIntegrity();
        final x = WalletExcel.decode(WalletExcel.encode(w));
        x.validateFinancialIntegrity();
        for (final a in w.accounts) {
          final b = x.account(a['id']) ?? x.accounts.where((b) => b['name'] == a['name'] && b['cur'] == a['cur']).firstOrNull;
          if (b == null) { problems.add('EXCEL lost account seed=$seed ${a['name']}'); continue; }
          if ((x.balance(b) - w.balance(a)).abs() > .02) problems.add('EXCEL balance seed=$seed ${a['name']} ${x.balance(b)} ${w.balance(a)}');
        }
        if (x.transactions.length != w.transactions.length) problems.add('EXCEL tx seed=$seed ${x.transactions.length} ${w.transactions.length}');
        if (x.list('debts').length != w.list('debts').length) problems.add('EXCEL debts seed=$seed');
        final wa = w.wealthParts(today), xa = x.wealthParts(today);
        if ((n(wa['net']) - n(xa['net'])).abs() > 1) problems.add('EXCEL net seed=$seed ${wa['net']} ${xa['net']}');
      } catch (e, st) {
        problems.add('READ FAIL seed=$seed $e ${'$st'.split('\n').take(4).join(' | ')}');
      }
    }
    expect(problems, isEmpty);
  }, timeout: const Timeout(Duration(minutes: 5)));
}
