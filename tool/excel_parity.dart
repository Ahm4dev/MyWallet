import 'dart:convert';
import 'dart:io';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/excel_wallet.dart';
import 'analytics_parity.dart' show compare;
import 'mutation_parity.dart' show canonical;
import 'fixture_zone.dart';

/// Sheet columns that exist only in the native app, keyed by sheet name in
/// both languages. Everything else must match the original JavaScript.
const nativeOnlyColumns = <String, List<List<String>>>{
  'الديون': _debtPlan,
  'Debts': _debtPlan,
  // 3.0.65: a fully saved account.
  'سجل تجنيب الادخار': _savingsMode,
  'Savings history': _savingsMode,
};
const _savingsMode = [
  ['الادخار', 'Savings mode']
];
/// Labels the native app renamed on purpose (3.0.38: «الحقوق والالتزامات»,
/// formerly «الحقوق والديون»). Applied to the expected values only.
const nativeRenames = {'الحقوق والديون': 'الحقوق والالتزامات'};

dynamic _renamed(dynamic v) => v is String
    ? nativeRenames[v] ?? v
    : v is List
        ? [for (final x in v) _renamed(x)]
        : v is Map
            ? {for (final e in v.entries) e.key: _renamed(e.value)}
            : v;

const _debtPlan = [
  ['عدد الأقساط', 'Installments'],
  ['تاريخ أول قسط', 'First installment'],
  ['تكرار الأقساط', 'Installment frequency']
];

void main(List<String> args) {
  if (runInFixtureZone(args)) return;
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
      final path = '${c['lang']}.model[$i]';
      compare(actual[i]['name'], expectedModel[i]['name'], '$path.name');
      final head = List<dynamic>.from(actual[i]['head']),
          rows = [
            for (final row in actual[i]['rows']) List<dynamic>.from(row)
          ],
          extra = head.length - (expectedModel[i]['head'] as List).length;
      if (extra > 0) {
        // Columns the native app adds after the original ones (3.0.38+:
        // installment plan of debts). They must be the documented ones and
        // stay empty for data written by the original app.
        final added = head.sublist(head.length - extra);
        final documented = [
          for (final column in nativeOnlyColumns[expectedModel[i]['name']] ??
              const <List<String>>[])
            ...column
        ];
        if (!added.every(documented.contains)) {
          throw StateError('$path.head unexpected columns $added');
        }
        for (final row in rows) {
          final tail = row.sublist(row.length - extra);
          if (tail.any((v) => v != null && v != '')) {
            throw StateError('$path.rows native-only columns not empty: $tail');
          }
          row.removeRange(row.length - extra, row.length);
        }
        head.removeRange(head.length - extra, head.length);
      }
      compare(head, expectedModel[i]['head'], '$path.head');
      compare(rows, _renamed(expectedModel[i]['rows']), '$path.rows');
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
