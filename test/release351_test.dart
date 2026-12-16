import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/backup_crypto.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/services.dart';

/// 3.0.51: once a backup password is set, a backup is never written
/// unencrypted, even when the stored key cannot be read.
void main() {
  late Directory dir;
  late Data key;
  setUpAll(() async => key = await createBackupKey('correct horse'));
  setUp(() => dir = Directory.systemTemp.createTempSync('mw351'));
  tearDown(() => dir.deleteSync(recursive: true));

  Wallet wallet() {
    final w = Wallet()..s['setup'] = 1;
    w.s['accs'] = [
      {'id': 'cash', 'name': 'Secret savings', 'type': 'cash', 'cur': 'USD', 'open': 100}
    ];
    return Wallet.decode(w.copy());
  }

  test('a key that is present but damaged never produces a plain backup', () async {
    for (final damaged in <Data>[
      {'key': 'short', 'salt': 'AAAA', 'iter': 210000},
      {'salt': key['salt'], 'iter': key['iter']},
      {...key, 'iter': 'x'},
    ]) {
      await expectLater(walletBackupBytes(wallet(), damaged),
          throwsA(isA<BackupKeyUnavailable>()));
    }
    // No key at all: plain, as before.
    final plain = utf8.decode(await walletBackupBytes(wallet(), null));
    expect(plain.contains('Secret savings'), isTrue);
    // A good key: encrypted.
    final sealed = utf8.decode(await walletBackupBytes(wallet(), key));
    expect(sealed.contains('Secret savings'), isFalse);
  });

  test('an unreadable key file is an error, not "no password"', () async {
    var keystoreUp = true;
    final storage = Storage(dir, keyLoader: () async {
      if (!keystoreUp) throw StateError('Keystore busy');
      return List<int>.generate(32, (i) => i);
    });
    await storage.saveBackupKey(key);
    expect(await storage.backupKey(), equals(key));

    // A fresh start while the Keystore is unavailable.
    keystoreUp = false;
    final restarted = Storage(dir, keyLoader: () async {
      if (!keystoreUp) throw StateError('Keystore busy');
      return List<int>.generate(32, (i) => i);
    });
    await expectLater(restarted.backupKey(), throwsA(isA<BackupKeyUnavailable>()));
    // Once it is back, the same storage reads the key again.
    keystoreUp = true;
    expect(await restarted.backupKey(), equals(key));

    // A damaged key file.
    File('${dir.path}/backupkey.enc').writeAsBytesSync([1, 2, 3, 4, 5]);
    final third = Storage(dir, keyLoader: () async => List<int>.generate(32, (i) => i));
    await expectLater(third.backupKey(), throwsA(isA<BackupKeyUnavailable>()));

    // No key file at all still means "no password".
    await third.saveBackupKey(null);
    expect(await third.backupKey(), isNull);
  });

  test('the error message is shown in the app language', () {
    final text = '${const BackupKeyUnavailable()}';
    expect(text.contains('لم تُحفظ نسخة غير مشفرة'), isTrue);
    expect(text.contains('no unencrypted backup was written'), isTrue);
  });
}
