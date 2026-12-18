import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/alerts.dart';
import 'package:mywallet_flutter/auto_backup.dart';
import 'package:mywallet_flutter/domain_updates.dart';
import 'package:mywallet_flutter/transaction_editor.dart';
import 'reference_ui_test.dart' show ReferenceMemoryStorage;

Wallet base() {
  var c = 0;
  walletIdOverride = () => 'g${c++}';
  final w = Wallet()
    ..s['setup'] = 1
    ..s['live'] = 0;
  w.putAccount({'id': 'cash', 'name': 'Cash', 'type': 'cash', 'cur': 'USD', 'open': 500000});
  w.putAccount({'id': 'bank', 'name': 'Bank', 'type': 'bank', 'cur': 'USD', 'open': 500000});
  return w;
}

void main() {
  setUp(() => walletClock = () => DateTime(2026, 12, 15, 12));

  group('Automatic backup', () {
    test('due by interval and overdue reminder after a month', () {
      final w = base();
      final now = walletClock();
      expect(autoBackupDue(w, now), isFalse);
      w.s['abk'] = {'uri': 'content://x', 'every': 7, 'last': 0};
      expect(autoBackupDue(w, now), isTrue);
      w.s['abk']['last'] = now.subtract(const Duration(days: 3)).millisecondsSinceEpoch;
      expect(autoBackupDue(w, now), isFalse);
      w.s['abk']['last'] = now.subtract(const Duration(days: 8)).millisecondsSinceEpoch;
      expect(autoBackupDue(w, now), isTrue);
      w.s.remove('abk');
      expect(backupOverdue(w, now), isTrue);
      w.s['bk'] = now.subtract(const Duration(days: 10)).millisecondsSinceEpoch;
      expect(backupOverdue(w, now), isFalse);
      expect(autoBackupName(DateTime(2026, 1, 2, 3, 4)), 'MyWallet-auto-2026-01-02-0304.json');
    });

    testWidgets('choosing a folder writes a backup there; lost access is reported',
        (t) async {
      final writes = <Map>[];
      var fail = false;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel('mywallet/platform'), (call) async {
        if (call.method == 'pickBackupFolder') {
          return {'uri': 'content://tree/backups', 'name': 'Backups'};
        }
        if (call.method == 'writeBackup') {
          if (fail) throw PlatformException(code: 'BACKUP', message: 'NO_ACCESS');
          writes.add(Map.from(call.arguments as Map));
          return true;
        }
        return null;
      });
      addTearDown(() => t.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('mywallet/platform'), null));
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(393, 1200);
      addTearDown(t.view.reset);
      await t.pumpWidget(WalletApp(storageOverride: ReferenceMemoryStorage(base()), testMode: true));
      await t.pumpAndSettle();
      final home = t.state(find.byType(WalletHome)) as dynamic;
      home.openDynamic('Backups', () => home.secondaryPage('data') as List<Widget>);
      await t.pumpAndSettle();
      await t.tap(find.text('اختيار مجلد'));
      await t.pumpAndSettle();
      expect(writes, hasLength(1));
      expect('${writes.first['uri']}', 'content://tree/backups');
      expect('${writes.first['name']}', startsWith('MyWallet-auto-'));
      final json = jsonDecode(utf8.decode(writes.first['bytes'] as List<int>));
      expect(jsonEncode(json), contains('Cash'));
      final w = home.w as Wallet;
      expect(autoBackupSettings(w)['label'], 'Backups');
      expect(n(autoBackupSettings(w)['last']), greaterThan(0));
      expect(find.text('📁 Backups'), findsOneWidget);
      fail = true;
      await t.tap(find.text('نسخ الآن'));
      await t.pumpAndSettle();
      expect('${autoBackupSettings(w)['err']}', contains('أعد اختيار المجلد'));
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 30));
    });
  });

  test('alerts: debt due soon or overdue, prepaid balance below next installment', () {
    final w = base();
    w.newDebt({'id': 'd1', 'who': 'Ali', 'dir': 'out', 'amt': 10000, 'cur': 'USD',
      'date': '2026-12-01', 'due': '2026-12-16', 'note': ''}, 'cash');
    w.newDebt({'id': 'd2', 'who': 'Omar', 'dir': 'in', 'amt': 10000, 'cur': 'USD',
      'date': '2026-11-01', 'due': '2026-12-10', 'note': ''}, 'cash');
    w.newDebt({'id': 'd3', 'who': 'Far', 'dir': 'in', 'amt': 10000, 'cur': 'USD',
      'date': '2026-11-01', 'due': '2027-02-10', 'note': ''}, 'cash');
    w.putAccount({'id': 'pre', 'name': 'Rent', 'type': 'pre', 'cur': 'USD', 'open': 0, 'pcat': 'إيجار'});
    w.putTx({'id': 'fund', 'type': 'tr', 'acc': 'cash', 'to': 'pre', 'amt': 30000, 'amt2': 0,
      'date': '2026-10-01', 'tm': '09:00', 'cat': '', 'note': ''});
    w.createPlan('pre', 30000, 4, '2026-10-15');
    w.processPlans();
    final keys = w.alertList().map((a) => '${a['k']}').toList();
    expect(keys.any((k) => k.startsWith('dsoon:d1')), isTrue);
    expect(keys.any((k) => k.startsWith('dover:d2')), isTrue);
    expect(keys.any((k) => k.contains('d3')), isFalse);
    // Three of four installments (75 each) recorded; 75 left covers the last.
    expect(keys.any((k) => k.startsWith('plow:')), isFalse);
    w.putTx({'id': 'extra', 'type': 'out', 'acc': 'pre', 'amt': 5000, 'date': '2026-12-01',
      'tm': '09:00', 'cat': 'إيجار', 'to': '', 'amt2': 0, 'note': ''});
    expect(w.alertList().any((a) => '${a['k']}'.startsWith('plow:')), isTrue);
  });

  testWidgets('editor lists the most used accounts first, prepaid last; empty list offers + add',
      (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(393, 900);
    addTearDown(t.view.reset);
    final w = base();
    for (var i = 0; i < 3; i++) {
      w.putTx({'id': 'b$i', 'type': 'out', 'acc': 'bank', 'amt': 100, 'date': '2026-12-0${i + 1}',
        'tm': '09:00', 'cat': 'أخرى', 'to': '', 'amt2': 0, 'note': ''});
    }
    w.putAccount({'id': 'pre', 'name': 'Rent', 'type': 'pre', 'cur': 'USD', 'open': 0, 'pcat': 'إيجار'});
    w.putTx({'id': 'fund', 'type': 'tr', 'acc': 'cash', 'to': 'pre', 'amt': 30000, 'amt2': 0,
      'date': '2026-11-01', 'tm': '09:00', 'cat': '', 'note': ''});
    await t.pumpWidget(WalletApp(storageOverride: ReferenceMemoryStorage(w), testMode: true));
    await t.pumpAndSettle();
    final home = t.state(find.byType(WalletHome)) as dynamic;
    home.transactionForm();
    await t.pumpAndSettle();
    // Prepaid uses its category's icon; picking it shows the category with icon.
    expect(find.descendant(of: find.ancestor(of: find.text('Rent'), matching: find.byType(Row)).first,
        matching: find.text('🏠')), findsOneWidget);
    await t.ensureVisible(find.text('Rent'));
    await t.tap(find.text('Rent'));
    await t.pumpAndSettle();
    expect(find.textContaining('🏠'), findsWidgets);
    expect(find.text('🏠 إيجار'), findsOneWidget);
    await t.ensureVisible(find.text('Bank').last);
    await t.tap(find.text('Bank').last);
    await t.pumpAndSettle();
    double x(String name) => t.getCenter(find.text(name).last).dx;
    // Arabic is right-to-left: first in the strip is the right-most.
    expect(x('Bank'), greaterThan(x('Cash')));
    expect(x('Cash'), greaterThan(x('Rent')));
    Navigator.of(t.element(find.byType(TransactionEditor))).pop();
    await t.pumpAndSettle();
    home.openDynamic('Recurring', () => home.secondaryPage('rec') as List<Widget>);
    await t.pumpAndSettle();
    expect(find.text('+ إضافة حركة متكررة'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
  });
}
