import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/alerts.dart';
import 'package:mywallet_flutter/services.dart';
import 'package:mywallet_flutter/transaction_editor.dart';

Wallet twoCurrencies() {
  final w = Wallet();
  w.s['setup'] = 1;
  w.s['on'] = ['USD', 'EGP'];
  w.s['rates'] = {'USD': 1, 'EGP': 50};
  final cat = w.list('cat').where((c) => c['t'] == 'out').toList()[3]['n'];
  w.s['accs'] = [
    {'id': 'cash', 'name': 'Cash', 'type': 'cash', 'cur': 'USD', 'open': 100000},
    {'id': 'bank', 'name': 'Bank', 'type': 'bank', 'cur': 'EGP', 'open': 500000},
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

Future<void> openEditor(WidgetTester tester, Wallet w, String acc) async {
  await tester.binding.setSurfaceSize(const Size(393, 852));
  await tester.pumpWidget(MaterialApp(
      home: Scaffold(
          body: Builder(
              builder: (c) => TextButton(
                  onPressed: () => showModalBottomSheet<Data>(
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
                                  'options': {'out': 'out', 'in': 'in', 'tr': 'tr'}
                                },
                                {'k': 'amt', 'value': '', 'number': true},
                                {
                                  'k': 'acc',
                                  'value': acc,
                                  'options': {'cash': 'Cash', 'bank': 'Bank'}
                                },
                                {
                                  'k': 'to',
                                  'value': '',
                                  'options': {'': '-', 'cash': 'Cash'}
                                },
                                {'k': 'amt2', 'value': 0, 'number': true},
                                {'k': 'cat', 'value': ''},
                                {'k': 'date', 'value': today},
                                {'k': 'tm', 'value': '12:00'},
                                {'k': 'note', 'value': ''},
                                {
                                  'k': 'incomeMonthOffset',
                                  'value': '0',
                                  'options': {'0': 'c', '1': 'n'}
                                }
                              ])),
                  child: const Text('open'))))));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  group('Prepaid expenses follow the selected currency', () {
    testWidgets('shown with an account in their own currency',
        (tester) async {
      await openEditor(tester, twoCurrencies(), 'cash');
      expect(find.text('Cash'), findsOneWidget);
      expect(find.text('Rent prepaid'), findsOneWidget);
      expect(find.text('Bank'), findsNothing);
    });

    testWidgets('hidden with an account in another currency', (tester) async {
      await openEditor(tester, twoCurrencies(), 'bank');
      expect(find.text('Bank'), findsOneWidget);
      expect(find.text('Rent prepaid'), findsNothing);
      expect(find.text('Cash'), findsNothing);
    });
  });

  group('Task reminders as the time approaches', () {
    final day = DateTime.parse(today), tomorrow = dateKey(day.add(const Duration(days: 1)));
    Wallet tasks(List<Data> list) {
      final w = Wallet();
      w.s['setup'] = 1;
      w.s['tasks'] = list;
      return w;
    }

    test('a timed task: the evening before, an hour before and on time', () {
      final w = tasks([
        {'id': 't1', 't': 'Pay rent', 'due': tomorrow, 'tm': '15:00', 'd': 0},
        {'id': 't2', 't': 'Done one', 'due': tomorrow, 'tm': '15:00', 'd': 1}
      ]);
      final now = day.add(const Duration(hours: 10));
      final r = Reminders.taskReminders(w, now);
      expect(r.map((e) => e.value).toList(), [
        day.add(const Duration(hours: 20)),
        day.add(const Duration(days: 1, hours: 14)),
        day.add(const Duration(days: 1, hours: 15))
      ]);
      expect(r.every((e) => '${e.key['t']}'.contains('Pay rent')), isTrue);
      expect('${r.first.key['t']}', contains('مهمة غدًا'));
      expect('${r[1].key['t']}', contains('بعد ساعة'));
    });

    test('a date-only task: the evening before and 09:00 on the day', () {
      final w = tasks([
        {'id': 't1', 't': 'Call', 'due': tomorrow, 'tm': '', 'd': 0}
      ]);
      final r = Reminders.taskReminders(w, day.add(const Duration(hours: 21)));
      // The evening reminder has passed; only the day itself is left.
      expect(r.map((e) => e.value).toList(),
          [day.add(const Duration(days: 1, hours: 9))]);
    });

    test('tomorrow\'s unfinished task shows an in-app alert', () {
      final w = tasks([
        {'id': 't1', 't': 'Call', 'due': tomorrow, 'tm': '08:30', 'd': 0},
        {'id': 't2', 't': 'Done', 'due': tomorrow, 'tm': '', 'd': 1}
      ]);
      final keys = w.alertList().map((a) => '${a['k']}').toList();
      expect(keys, contains('tks:t1:$tomorrow'));
      expect(keys.any((k) => k.startsWith('tks:t2')), isFalse);
    });
  });

  group('Alerts posted to the notification shade', () {
    test('unread, not posted, without a scheduled reminder, urgent first', () {
      final w = twoCurrencies();
      final tomorrow = dateKey(DateTime.parse(today).add(const Duration(days: 1)));
      w.s['tasks'] = [
        {'id': 't1', 't': 'Call', 'due': tomorrow, 'tm': '', 'd': 0},
        {'id': 't2', 't': 'Old', 'due': '2020-01-01', 'tm': '', 'd': 0}
      ];
      w.s['nf'] = [
        {'id': 'n1', 'x': 'Hello', 'lv': 'info', 'ts': 1}
      ];
      w.markChanged();
      final all = Reminders.alertsToPush(w, {});
      final keys = all.map((a) => '${a['k']}').toList();
      expect(keys, contains('tko:t2:2020-01-01'));
      expect(keys, contains('nf:n1'));
      expect(keys.any((k) => k.startsWith('tks:')), isFalse);
      expect(keys.first, startsWith('tko:'));
      w.markAlerts(['nf:n1']);
      w.markChanged();
      final rest = Reminders.alertsToPush(w, {'tko:t2:2020-01-01'})
          .map((a) => '${a['k']}');
      expect(rest, isNot(contains('nf:n1')));
      expect(rest, isNot(contains('tko:t2:2020-01-01')));
      expect(Reminders.alertsToPush(w, {}, limit: 1), hasLength(1));
    });

    test('on unless turned off; ids never meet scheduled reminders', () {
      final w = Wallet();
      expect(Reminders.pushEnabled(w), isTrue);
      w.s['pushAlerts'] = false;
      expect(Reminders.pushEnabled(w), isFalse);
      expect(Reminders.alertId('neg:a'), greaterThan(Reminders.maxScheduled));
    });
  });
}
