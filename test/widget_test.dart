import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/services.dart';
import 'package:mywallet_flutter/reference_ui.dart';
import 'package:mywallet_flutter/setup_screen.dart';

class MemoryStorage extends Storage {
  Data data;
  MemoryStorage(Wallet w)
      : data = w.copy(),
        super(Directory.systemTemp);
  @override
  Future<Wallet> load() async => Wallet.decode(data);
  @override
  Future<void> save(Wallet w) async {
    w.validate();
    data = w.copy();
  }

  @override
  Future<Data> security() async => {};
}

void main() {
  testWidgets('First run requires setup and offers language and base currency',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    await tester.pumpWidget(
        WalletApp(storageOverride: MemoryStorage(Wallet()), testMode: true));
    await tester.pumpAndSettle();
    expect(find.byType(SetupScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
  testWidgets('English dark mode opens every destination with stored data',
      (tester) async {
    final w = Wallet();
    w.s['setup'] = 1;
    w.s['lang'] = 'en';
    w.s['theme'] = 'dark';
    w.s['accs'] = [
      {'id': 'a', 'name': 'Cash', 'cur': 'USD', 'type': 'cash', 'open': 100000}
    ];
    await tester.binding.setSurfaceSize(const Size(393, 852));
    await tester.pumpWidget(
        WalletApp(storageOverride: MemoryStorage(w), testMode: true));
    await tester.pumpAndSettle();
    final nav =
        tester.widget<ReferenceNavigation>(find.byType(ReferenceNavigation));
    for (var i = 0; i < 6; i++) {
      nav.onChanged(i);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'destination $i');
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
}
