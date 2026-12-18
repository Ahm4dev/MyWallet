import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/review_queries.dart';
import 'reference_ui_test.dart' show ReferenceMemoryStorage;

class ScanWallet extends Wallet {
  ScanWallet(super.state);
  int reads = 0;
  @override
  List<Data> get transactions {
    reads++;
    return super.transactions;
  }
}

void main() {
  testWidgets('Large transaction lists use one snapshot per sort and filter',
      (t) async {
    final storage = ReferenceMemoryStorage(Wallet.decode(
        jsonDecode(File('test/audit308_fixture.json').readAsStringSync())));
    await t.pumpWidget(WalletApp(storageOverride: storage, testMode: true));
    await t.pumpAndSettle();
    final app = t.state<WalletAppState>(find.byType(WalletApp));
    final dynamic home = t.state(find.byType(WalletHome));
    final w = ScanWallet(app.wallet.copy());
    app.wallet = w;
    for (final size in [500, 1000, 2000, 4000, 10000]) {
      w.s['tx'] = List.generate(
          size,
          (i) => {
                'id': 't$i',
                'date': '2026-12-01',
                'amt': 1000,
                'type': 'out',
                'acc': 'a',
                'tm': '12:00',
                'av': 1000,
                'cur': 'USD',
                'cat': 'Food'
              });
      w.reads = 0;
      final sw = Stopwatch()..start();
      final List<Data> sorted = home.sortedTx();
      final sortUs = sw.elapsedMicroseconds;
      expect(w.reads, 1);
      sw.reset();
      final filtered = w.filteredTransactions('2026-12-01', '2026-12-31',
          options: {'type': 'out'});
      debugPrint(
          'count=$size sortUs=$sortUs filterUs=${sw.elapsedMicroseconds}');
      // 3.0.48: filtering scans the stored list read-only (no full copy)
      // and copies only the matching records.
      expect(w.reads, 1);
      expect(sorted.length, size);
      expect(filtered.map((e) => e['id']), sorted.map((e) => e['id']));
      expect(sorted.first['id'], 't${size - 1}');
      expect(w.s['tx'].first['id'], 't0');
    }
    await t.pumpWidget(const SizedBox());
  });
}
