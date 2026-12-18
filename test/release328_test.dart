import 'dart:io';
import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/integrity.dart';
import 'package:mywallet_flutter/services.dart';
import 'package:mywallet_flutter/transaction_editor.dart';

Wallet prepaidWallet() {
  final w = Wallet();
  w.s['setup'] = 1;
  final cat = w.list('cat').where((c) => c['t'] == 'out').toList()[3]['n'];
  w.s['accs'] = [
    {'id': 'cash', 'name': 'Cash', 'type': 'cash', 'cur': 'USD', 'open': 100000},
    {
      'id': 'pre1',
      'name': 'Rent prepaid',
      'type': 'pre',
      'cur': 'USD',
      'open': 0,
      'pcat': cat
    }
  ];
  w.s['tx'] = [
    {
      'id': 'fund1',
      'type': 'tr',
      'amt': 30000,
      'av': 30000,
      'amt2': 30000,
      'cur': 'USD',
      'acc': 'cash',
      'to': 'pre1',
      'cat': '',
      'date': '2026-01-05',
      'note': ''
    }
  ];
  return Wallet.decode(w.copy());
}

void main() {
  group('Encrypted storage', () {
    final key = List<int>.generate(32, (i) => i * 7 % 256);
    late Directory dir;
    setUp(() async => dir = await Directory.systemTemp.createTemp('mw328_'));
    tearDown(() async => dir.delete(recursive: true));

    test('wallet is not readable as plain text and round-trips', () async {
      final storage = Storage(dir, keyLoader: () async => key),
          wallet = prepaidWallet();
      await storage.save(wallet);
      final raw = await storage.file.readAsBytes();
      expect(String.fromCharCodes(raw).contains('Rent prepaid'), isFalse);
      expect((await storage.load()).copy(), equals(wallet.copy()));
      final wrong = Storage(dir, keyLoader: () async => List.filled(32, 1));
      await expectLater(wrong.load(), throwsA(anything));
    });

    test('plain files from older versions are migrated and removed', () async {
      final plain = Storage(dir), wallet = prepaidWallet();
      await plain.save(wallet);
      await plain.saveSecurity({'hash': 'x', 'len': 4});
      final storage = Storage(dir, keyLoader: () async => key);
      expect((await storage.load()).copy(), equals(wallet.copy()));
      expect((await storage.security())['hash'], 'x');
      expect(await File('${dir.path}/wallet.json').exists(), isFalse);
      expect(await File('${dir.path}/security.json').exists(), isFalse);
      expect(await File('${dir.path}/wallet.enc').exists(), isTrue);
    });

    test('previous generation is kept and recoverable after damage', () async {
      final storage = Storage(dir, keyLoader: () async => key),
          first = prepaidWallet();
      await storage.save(first);
      final second = Wallet.decode(first.copy())..s['lang'] = 'en';
      await storage.save(second);
      await storage.file.writeAsBytes(Uint8List.fromList([1, 2, 3]));
      await expectLater(storage.load(), throwsA(anything));
      final recovered = await storage.loadBackup();
      expect(recovered!.s['lang'], 'ar');
    });

    test('concurrent saves are serialized and the last one wins', () async {
      final storage = Storage(dir, keyLoader: () async => key);
      final saves = <Future<void>>[];
      for (var i = 0; i < 12; i++) {
        final w = prepaidWallet()..s['marker'] = i;
        saves.add(storage.save(w));
      }
      await Future.wait(saves);
      expect((await storage.load()).s['marker'], 11);
      expect(await File('${dir.path}/wallet.pending').exists(), isFalse);
    });
  });

  group('Exchange rates', () {
    test('currency-api uses the @latest release with its mirror', () {
      final urls = currencyApiUrls();
      expect(urls.first, contains('currency-api@latest/'));
      expect(urls.last, contains('latest.currency-api.pages.dev'));
    });

    test('a large jump is held unless the other provider confirms it',
        () async {
      Future<dynamic> request(String url) async => url.contains('er-api')
          ? {
              'rates': {'USD': 1, 'EGP': 50, 'SAR': 3.75}
            }
          : {
              'usd': {'usd': 1, 'egp': 500, 'sar': 4.6}
            };
      final r = await fetchRatesChecked({'USD': 1, 'EGP': 50, 'SAR': 3.75},
          request: request);
      expect(r['rates'].containsKey('EGP'), isFalse);
      expect(r['rates'].containsKey('SAR'), isFalse);
      expect(r['held'], containsAll(['EGP', 'SAR']));
    });

    test('a large jump confirmed by both providers is applied', () async {
      Future<dynamic> request(String url) async => url.contains('er-api')
          ? {
              'rates': {'USD': 1, 'EGP': 70.5}
            }
          : {
              'usd': {'usd': 1, 'egp': 70}
            };
      final r = await fetchRatesChecked({'USD': 1, 'EGP': 50},
          request: request);
      expect(r['rates']['EGP'], 70);
      expect(r['held'], isEmpty);
    });
  });

  group('Prepaid expenses', () {
    test('archived prepaid account can be deleted with its history', () {
      final w = prepaidWallet();
      final before = w.balance(w.account('cash')!);
      w.putAccount({...w.account('pre1')!, 'arch': 1});
      w.deleteAccountWithHistory('pre1');
      w.validate();
      w.validateFinancialIntegrity();
      expect(w.account('pre1'), isNull);
      expect(w.transactions, isEmpty);
      expect(w.balance(w.account('cash')!), before + 30000);
    });

    testWidgets(
        'entry editor offers prepaid accounts and uses their category',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      final w = prepaidWallet(), pcat = w.account('pre1')!['pcat'];
      final other =
          w.list('cat').firstWhere((c) => c['t'] == 'out' && c['n'] != pcat);
      Data? saved;
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: Builder(
                  builder: (c) => TextButton(
                      onPressed: () async {
                        saved = await showModalBottomSheet<Data>(
                            context: c,
                            isScrollControlled: true,
                            builder: (_) => TransactionEditor(
                                    wallet: w,
                                    title: 'New',
                                    categoryName: (s) => s,
                                    fields: [
                                      {
                                        'k': 'type',
                                        'value': 'out',
                                        'options': {
                                          'out': 'out',
                                          'in': 'in',
                                          'tr': 'tr'
                                        }
                                      },
                                      {'k': 'amt', 'value': '', 'number': true},
                                      {
                                        'k': 'acc',
                                        'value': 'cash',
                                        'options': {'cash': 'Cash'}
                                      },
                                      {
                                        'k': 'to',
                                        'value': '',
                                        'options': {'': '-', 'cash': 'Cash'}
                                      },
                                      {'k': 'amt2', 'value': 0, 'number': true},
                                      {'k': 'cat', 'value': other['n']},
                                      {'k': 'date', 'value': today},
                                      {'k': 'tm', 'value': '12:00'},
                                      {'k': 'note', 'value': ''},
                                      {
                                        'k': 'incomeMonthOffset',
                                        'value': '0',
                                        'options': {'0': 'c', '1': 'n'}
                                      }
                                    ]));
                      },
                      child: const Text('open'))))));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Rent prepaid'), findsOneWidget);
      await tester.tap(find.text('Rent prepaid'));
      await tester.pumpAndSettle();
      // Over the prepaid balance (300) is refused.
      await tester.tap(find.text('5').last);
      await tester.tap(find.text('0').last);
      await tester.tap(find.text('0').last);
      await tester.pump();
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      expect(saved, isNull);
      expect(find.textContaining('رصيد المصروف المقدم'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.backspace_outlined).last);
      await tester.pump();
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      expect(saved!['acc'], 'pre1');
      expect(saved!['cat'], pcat);
      expect(amount(saved!['amt']), 5000);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
