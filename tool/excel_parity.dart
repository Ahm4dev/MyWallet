import 'dart:convert';
import 'dart:io';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/excel_wallet.dart';
import 'analytics_parity.dart' show compare;
import 'mutation_parity.dart' show canonical;

void main() {
  final fixture =
      jsonDecode(File('test/excel_parity_fixtures.json').readAsStringSync());
  walletClock = () => DateTime.parse(fixture['asOf']);
  for (final c in fixture['cases']) {
    var sequence = 0;
    walletIdOverride = () => 'generated_${++sequence}';
    final tables = <String, List<List<dynamic>>>{};
    for (final sheet in c['model']) {
      tables[sheet['name']] = [
        List<dynamic>.from(sheet['head']),
        for (final row in sheet['rows'])
          [
            for (final v in row)
              v is Map && v.containsKey('f') ? v['v'] : v ?? ''
          ]
      ];
    }
    final w = WalletExcel.fromTables(tables), expected = c['expected'];
    for (final key in [
      'accs',
      'tx',
      'bud',
      'goals',
      'cat',
      'debts',
      'rec',
      'rcn',
      'tasks',
      'notes',
      'rates',
      'gold',
      'base',
      'home',
      'mkc',
      'accCols',
      'fxMeta',
      'theme',
      'lang',
      'nfmt',
      'bc',
      'gu',
      'ghui',
      'sg',
      'ghs',
      'vc',
      'lastAcc',
      'lastCat'
    ]) {
      if (expected[key] != null) {
        compare(
            canonical(w.s[key]), canonical(expected[key]), '${c['lang']}.$key');
      }
    }
    final actual =
        WalletExcel.model(Wallet.decode(Map<String, dynamic>.from(c['input'])));
    final expectedModel = c['model'];
    for (var i = 0; i < expectedModel.length; i++) {
      compare(actual[i]['name'], expectedModel[i]['name'],
          '${c['lang']}.model[$i].name');
      compare(actual[i]['head'], expectedModel[i]['head'],
          '${c['lang']}.model[$i].head');
      compare(actual[i]['rows'], expectedModel[i]['rows'],
          '${c['lang']}.model[$i].rows');
    }
    sequence = 0;
    final bytes = WalletExcel.encode(
        Wallet.decode(Map<String, dynamic>.from(c['input'])));
    final out = Directory(
        '${Platform.environment['MYWALLET_INSPECTION'] ?? '${Directory.systemTemp.path}/mywallet_inspection'}/parity')
      ..createSync(recursive: true);
    File('${out.path}/native-excel-${c['lang']}.xlsx').writeAsBytesSync(bytes);
    final roundtrip = WalletExcel.decode(bytes);
    for (final key in [
      'accs',
      'tx',
      'bud',
      'goals',
      'cat',
      'debts',
      'rec',
      'rcn',
      'tasks',
      'notes',
      'rates',
      'gold',
      'base',
      'home',
      'mkc',
      'accCols',
      'fxMeta',
      'theme',
      'lang',
      'nfmt',
      'bc',
      'gu',
      'ghui',
      'sg',
      'ghs',
      'vc',
      'lastAcc',
      'lastCat'
    ]) {
      if (expected[key] != null) {
        compare(canonical(roundtrip.s[key]), canonical(expected[key]),
            '${c['lang']}.xlsx.$key');
      }
    }
    print(
        'PASS original ${c['lang']} readable Excel import with full linked metadata');
  }
  walletIdOverride = null;
}
