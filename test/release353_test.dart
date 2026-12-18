import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/engine.dart';
import 'reference_ui_test.dart' show ReferenceMemoryStorage;

/// Returning to the app: with a delayed PIN lock nothing of the data is
/// drawn before the lock is decided, and the cover never outlives it.
void main() {
  setUp(() => walletClock = () => DateTime(2026, 12, 15, 12));

  Future<dynamic> start(WidgetTester t) async {
    final w = Wallet()
      ..s['setup'] = 1
      ..s['live'] = 0;
    w.putAccount({'id': 'cash', 'name': 'Cash', 'type': 'cash', 'cur': 'USD', 'open': 123456});
    await t.pumpWidget(WalletApp(storageOverride: ReferenceMemoryStorage(w), testMode: true));
    await t.pumpAndSettle();
    final app = t.state(find.byType(WalletApp)) as dynamic;
    app.security = <String, dynamic>{'hash': 'h', 'salt': 's', 'delay': 60};
    return app;
  }

  Future<void> away(WidgetTester t) async {
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    await t.pump();
  }

  Future<void> back(WidgetTester t) async {
    for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
  }

  testWidgets('short absence: covered while away, data again on the first frame back', (t) async {
    final app = await start(t);
    await away(t);
    expect(app.veiled, isTrue);
    expect(app.locked, isFalse);
    walletClock = () => DateTime(2026, 12, 15, 12, 0, 20); // 20 s < 60 s
    await back(t);
    await t.pump();
    expect(app.veiled, isFalse);
    expect(app.locked, isFalse);
    expect(find.byType(WalletHome), findsOneWidget);
    await t.pumpAndSettle(const Duration(seconds: 2));
  });

  testWidgets('long absence: straight to the lock, never the data first', (t) async {
    final app = await start(t);
    await away(t);
    walletClock = () => DateTime(2026, 12, 15, 12, 5); // 5 min > 60 s
    await back(t);
    await t.pump();
    expect(app.locked, isTrue);
    expect(app.veiled, isFalse);
    expect(find.byType(WalletHome), findsNothing);
  });

  testWidgets('without a PIN nothing is covered', (t) async {
    final app = await start(t);
    app.security = <String, dynamic>{};
    await away(t);
    expect(app.veiled, isFalse);
    await back(t);
    await t.pump();
    expect(find.byType(WalletHome), findsOneWidget);
    await t.pumpAndSettle(const Duration(seconds: 2));
  });
}
