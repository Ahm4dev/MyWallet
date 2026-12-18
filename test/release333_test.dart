import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/integrity.dart';
import 'package:mywallet_flutter/domain_updates.dart';
import 'package:mywallet_flutter/reference_ui.dart';
import 'package:mywallet_flutter/transaction_editor.dart';
import 'reference_ui_test.dart' show ReferenceMemoryStorage;

void commit(Wallet w, void Function() f) {
  f();
  w.reconcileRecords();
  w.validate();
  w.validateFinancialIntegrity();
}

void main() {
  setUp(() {
    var c = 0;
    walletIdOverride = () => 'r333_${c++}';
    walletClock = () => DateTime(2026, 12, 14, 12);
  });

  test('archived prepaid with funding, consumption and a plan deletes with its history', () {
    final w = Wallet()..s['setup'] = 1;
    w.putAccount({'id': 'cash', 'name': 'Cash', 'type': 'cash', 'cur': 'USD', 'open': 100000});
    w.putAccount({'id': 'pre', 'name': 'Rent', 'type': 'pre', 'cur': 'USD', 'open': 0, 'pcat': 'إيجار'});
    w.putAccount({'id': 'pre2', 'name': 'Ins', 'type': 'pre', 'cur': 'USD', 'open': 0, 'pcat': 'تأمينات'});
    commit(w, () => w.putTx({'id': 'f1', 'type': 'tr', 'acc': 'cash', 'to': 'pre', 'amt': 30000, 'amt2': 0, 'date': '2026-12-01', 'tm': '10:00', 'cat': '', 'note': ''}));
    commit(w, () => w.putTx({'id': 'u1', 'type': 'out', 'acc': 'pre', 'amt': 10000, 'date': '2026-12-05', 'tm': '10:00', 'cat': 'إيجار', 'to': '', 'amt2': 0, 'note': ''}));
    commit(w, () => w.putTx({'id': 'f2', 'type': 'tr', 'acc': 'cash', 'to': 'pre2', 'amt': 60000, 'amt2': 0, 'date': '2026-09-01', 'tm': '10:00', 'cat': '', 'note': ''}));
    commit(w, () => w.createPlan('pre2', 60000, 6, '2026-09-15'));
    commit(w, () => w.processPlans());
    expect(w.transactions.where((t) => t['acc'] == 'pre2'), isNotEmpty);
    for (final id in ['pre', 'pre2']) {
      commit(w, () => w.putAccount({...w.account(id)!, 'arch': 1}));
      commit(w, () => w.deleteAccountWithHistory(id));
      expect(w.account(id), isNull);
    }
    expect(w.transactions, isEmpty);
    expect(w.balance(w.account('cash')!), 100000);
  });

  testWidgets('every part of the + button opens the editor, including the part above the bar',
      (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(393, 800);
    addTearDown(t.view.reset);
    final w = Wallet.decode(jsonDecode(File('test/audit308_fixture.json').readAsStringSync()));
    await t.pumpWidget(WalletApp(storageOverride: ReferenceMemoryStorage(w), testMode: true));
    await t.pumpAndSettle();
    for (final dy in [-22.0, -12.0, -4.0, 12.0, 34.0]) {
      final bar = t.getRect(find.byType(ReferenceNavigation));
      await t.tapAt(Offset(bar.center.dx, bar.top + dy));
      await t.pumpAndSettle();
      expect(find.byType(TransactionEditor), findsOneWidget, reason: 'offset $dy');
      Navigator.of(t.element(find.byType(TransactionEditor))).pop();
      await t.pumpAndSettle();
    }
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
  });
}
