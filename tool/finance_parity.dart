import 'dart:convert';
import 'dart:io';
import 'package:mywallet_flutter/engine.dart';
import 'analytics_parity.dart' show compare;
import 'fixture_zone.dart';

void main(List<String> args) {
  if (runInFixtureZone(args)) return;
  final root =
      jsonDecode(File('test/finance_parity_fixtures.json').readAsStringSync());
  walletClock = () => DateTime.parse(root['asOf']);
  var count = 0;
  for (final f in root['cases']) {
    final w = Wallet.decode(Map<String, dynamic>.from(f['input'])),
        options = f['options'],
        from = f['from'] as String,
        to = f['to'] as String;
    final accounts = List<String>.from(options['accs'] ?? []),
        currencies_ = List<String>.from(options['curs'] ?? []),
        categories = List<String>.from(options['cats'] ?? []),
        archived = options['archived'] != false;
    final expected = f['expected'];
    compare({for (final c in currencies) c: w.availableRate(c)},
        expected['rates'], '${f['scenario']}.rates');
    compare(
        w.query(from, to,
            accounts: accounts,
            categories: categories,
            currencies: currencies_,
            archived: archived,
            future: options['future'] == true),
        expected['query'],
        '${f['scenario']}.query');
    compare(
        w.cash(from, to,
            accounts: accounts,
            currencies: currencies_,
            archived: archived,
            future: options['future'] == true,
            includeSavings: options['includeSavings'] == true),
        expected['cash'],
        '${f['scenario']}.cash');
    compare(
        w.wealthParts(to,
            accounts: accounts, currencies: currencies_, archived: archived),
        expected['wealth'],
        '${f['scenario']}.wealth');
    count++;
  }
  stdout.writeln('$count financial report/rate/savings parity cases passed');
}
