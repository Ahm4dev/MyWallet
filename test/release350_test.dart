import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/backup_crypto.dart';
import 'package:mywallet_flutter/backup_password_ui.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/services.dart';

Wallet sampleWallet() {
  final w = Wallet();
  w.s['setup'] = 1;
  w.s['accs'] = [
    {
      'id': 'cash',
      'name': 'Secret savings',
      'type': 'cash',
      'cur': 'USD',
      'open': 123400
    }
  ];
  return Wallet.decode(w.copy());
}

Future<String> _originalHashInIsolate(List<String> a) =>
    Security.originalHash(a[0], a[1]);

void main() {
  group('Password-protected backups', () {
    late Data key;
    setUpAll(() async => key = await createBackupKey('correct horse'));

    test('round-trip, and the file does not contain the data', () async {
      final w = sampleWallet(),
          bytes = await walletBackupBytes(w, key),
          text = utf8.decode(bytes);
      expect(text.contains('Secret savings'), isFalse);
      expect(text.contains('correct horse'), isFalse);
      expect(text.contains(key['key']), isFalse, reason: 'key never written');
      expect(isEncryptedBackup(bytes), isTrue);
      final plain = await decryptBackup(bytes, 'correct horse');
      final restored = decodeImport(plain, 'json');
      expect(restored.accounts, equals(w.accounts));
      expect(restored.transactions, equals(w.transactions));
    });

    test('each backup uses a fresh nonce', () async {
      final a = encryptedBackupEnvelope(
              await walletBackupBytes(sampleWallet(), key))!,
          b = encryptedBackupEnvelope(
              await walletBackupBytes(sampleWallet(), key))!;
      expect(a['nonce'], isNot(b['nonce']));
      expect(a['salt'], b['salt']);
    });

    test('wrong password and changed files are refused', () async {
      final bytes = await walletBackupBytes(sampleWallet(), key);
      await expectLater(decryptBackup(bytes, 'wrong password'),
          throwsA(isA<WrongBackupPassword>()));
      final e = encryptedBackupEnvelope(bytes)!;
      final data = base64Decode(e['data']);
      data[5] ^= 1;
      final changed = Uint8List.fromList(
          utf8.encode(jsonEncode({...e, 'data': base64Encode(data)})));
      await expectLater(decryptBackup(changed, 'correct horse'),
          throwsA(isA<WrongBackupPassword>()));
    });

    test('crafted iteration counts are rejected before deriving', () async {
      final e = encryptedBackupEnvelope(
          await walletBackupBytes(sampleWallet(), key))!;
      for (final iter in [10, 999999999, '210000']) {
        final crafted =
            Uint8List.fromList(utf8.encode(jsonEncode({...e, 'iter': iter})));
        await expectLater(decryptBackup(crafted, 'correct horse'),
            throwsA(isA<FormatException>()));
      }
    });

    test('plain backups stay plain and import as before', () async {
      final bytes = await walletBackupBytes(sampleWallet(), null);
      expect(isEncryptedBackup(bytes), isFalse);
      expect(utf8.decode(bytes).contains('Secret savings'), isTrue);
      expect(decodeImport(bytes, 'json').accounts.single['name'],
          'Secret savings');
    });

    test('an encrypted file is never parsed as a wallet without the password',
        () async {
      final bytes = await walletBackupBytes(sampleWallet(), key);
      expect(
          () => decodeImport(bytes, 'json'),
          throwsA(isA<FormatException>()
              .having((e) => e.message, 'message', contains('password'))));
    });

    test('short passwords are refused; matching checks the stored key',
        () async {
      await expectLater(
          createBackupKey('short'), throwsA(isA<FormatException>()));
      expect(await backupPasswordMatches('correct horse', key), isTrue);
      expect(await backupPasswordMatches('Correct horse', key), isFalse);
    });
  });

  group('Storage', () {
    late Directory dir;
    setUp(() async => dir = await Directory.systemTemp.createTemp('mw350_'));
    tearDown(() async => dir.delete(recursive: true));

    test('backup key is stored encrypted, apart from the PIN settings',
        () async {
      final storage =
          Storage(dir, keyLoader: () async => List<int>.generate(32, (i) => i));
      expect(await storage.backupKey(), isNull);
      final key = await createBackupKey('correct horse');
      await storage.saveBackupKey(key);
      final raw = await File('${dir.path}/backupkey.enc').readAsBytes();
      expect(latin1.decode(raw).contains(key['key']), isFalse);
      // Removing the PIN replaces the security file; the backup key stays.
      await storage.saveSecurity({});
      expect(await storage.backupKey(), equals(key));
      await storage.saveBackupKey(null);
      expect(await storage.backupKey(), isNull);
    });

    test('a failed key load is retried on the next read', () async {
      var calls = 0;
      final storage = Storage(dir, keyLoader: () async {
        calls++;
        if (calls == 1) throw StateError('Keystore busy');
        return List<int>.generate(32, (i) => i);
      });
      await expectLater(
          storage.save(sampleWallet()), throwsA(isA<StateError>()));
      await storage.save(sampleWallet());
      expect((await storage.load()).accounts.single['name'], 'Secret savings');
      expect(calls, 2);
    });
  });

  test('PIN hashing gives the same result on a background isolate', () async {
    final state = await Security.setup('2468');
    expect(await compute(_originalHashInIsolate, ['2468', '${state['salt']}']),
        state['hash']);
    expect(await Security.verify('2468', state), isTrue);
    expect(await Security.verify('2469', state), isFalse);
  });

  group('Password dialogs', () {
    Future<BuildContext> host(WidgetTester t) async {
      late BuildContext context;
      await t.pumpWidget(MaterialApp(home: Builder(builder: (c) {
        context = c;
        return const Scaffold();
      })));
      return context;
    }

    testWidgets('new password: length and repeat are checked', (t) async {
      final context = await host(t);
      String? result = 'unset';
      askBackupPassword(context, english: true, create: true)
          .then((v) => result = v);
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const ValueKey('backup-password')), 'short');
      await t.tap(find.byKey(const ValueKey('backup-password-ok')));
      await t.pump();
      expect(find.text('Use at least 8 characters'), findsOneWidget);
      await t.enterText(
          find.byKey(const ValueKey('backup-password')), 'long enough');
      await t.enterText(
          find.byKey(const ValueKey('backup-password-confirm')), 'different');
      await t.tap(find.byKey(const ValueKey('backup-password-ok')));
      await t.pump();
      expect(find.text('Passwords do not match'), findsOneWidget);
      await t.enterText(
          find.byKey(const ValueKey('backup-password-confirm')), 'long enough');
      await t.tap(find.byKey(const ValueKey('backup-password-ok')));
      await t.pumpAndSettle();
      expect(result, 'long enough');
    });

    testWidgets('opening a backup asks again after a wrong password',
        (t) async {
      final bytes = (await t.runAsync(() async => walletBackupBytes(
          sampleWallet(), await createBackupKey('correct horse'))))!;
      final context = await host(t);
      Uint8List? opened;
      var done = false;
      unlockEncryptedBackup(context, bytes, english: true).then((v) {
        opened = v;
        done = true;
      });
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const ValueKey('backup-password')), 'nope');
      await t.tap(find.byKey(const ValueKey('backup-password-ok')));
      await t.runAsync(() => Future.delayed(const Duration(seconds: 3)));
      await t.pumpAndSettle();
      expect(find.text('Wrong password, or the file was changed.'),
          findsOneWidget);
      await t.enterText(
          find.byKey(const ValueKey('backup-password')), 'correct horse');
      await t.tap(find.byKey(const ValueKey('backup-password-ok')));
      for (var i = 0; i < 10 && !done; i++) {
        await t.runAsync(() => Future.delayed(const Duration(seconds: 1)));
        await t.pumpAndSettle();
      }
      expect(done, isTrue);
      expect(decodeImport(opened!, 'json').accounts.single['name'],
          'Secret savings');
    });
  });
}
