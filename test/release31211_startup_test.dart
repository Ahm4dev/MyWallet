import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/alerts.dart';
import 'package:mywallet_flutter/services.dart';
import 'package:mywallet_flutter/zakat.dart';
import 'ui_sweep_test.dart' as sweep;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel('mywallet/platform');

  test('leaving keeps the app in memory, or closes it when that fails',
      () async {
    final closed = <String>[];
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      closed.add(call.method);
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      messenger.setMockMethodCallHandler(channel, null);
    });
    for (final (answer, pops) in [(true, 0), (false, 1)]) {
      closed.clear();
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'toBackground');
        return answer;
      });
      await leaveApp();
      expect(closed, List.filled(pops, 'SystemNavigator.pop'));
    }
    closed.clear();
    messenger.setMockMethodCallHandler(channel, null);
    await leaveApp();
    expect(closed, ['SystemNavigator.pop']);
  });

  test('kept alerts are counted again when the zakat prices arrive', () {
    final w = sweep.sampleWallet('ar', 'light');
    addTearDown(() => ZakatPrices.pending = false);
    ZakatPrices.pending = true;
    bool zakat() => w.readScope(() =>
        w.alertList().any((a) => '${a['k']}'.startsWith('zk')));
    expect(zakat(), isFalse);
    ZakatPrices.pending = false;
    // The same as a wallet that never waited for the prices.
    final fresh = sweep.sampleWallet('ar', 'light');
    expect(w.readScope(() => w.alertList()), fresh.alertList());
  });
}
