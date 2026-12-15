import 'package:mywallet_flutter/reference_forms.dart';
import 'support/test_paths.dart';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/reference_ui.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/transaction_editor.dart';
import 'package:mywallet_flutter/voice_engine.dart';
import 'package:mywallet_flutter/voice_sheet.dart';

void main() {
  final w = Wallet();
  w.s['setup'] = 1;
  w.s['rates'] = {'USD': 1, 'EGP': 50};
  w.s['accs'] = [
    {'id': 'a', 'name': 'Cash', 'type': 'cash', 'cur': 'USD', 'open': 100000},
    {'id': 'b', 'name': 'Bank', 'type': 'bank', 'cur': 'EGP', 'open': 100000}
  ];
  List<Data> fields() => [
        {
          'k': 'type',
          'value': 'out',
          'options': {'out': 'out', 'in': 'in', 'tr': 'tr'}
        },
        {'k': 'amt', 'value': '', 'number': true},
        {
          'k': 'acc',
          'value': 'a',
          'options': {'a': 'Cash', 'b': 'Bank'}
        },
        {
          'k': 'to',
          'value': 'b',
          'options': {'a': 'Cash', 'b': 'Bank'}
        },
        {'k': 'amt2', 'value': 0, 'number': true},
        {
          'k': 'cat',
          'value': w.list('cat').firstWhere((c) => c['t'] == 'out')['n']
        },
        {'k': 'date', 'value': today},
        {'k': 'tm', 'value': '12:00'},
        {'k': 'note', 'value': ''},
        {
          'k': 'incomeMonthOffset',
          'value': '0',
          'options': {'0': 'current', '1': 'next'}
        }
      ];
  testWidgets(
      'Inline calculator keeps Save visible and returns evaluated amount',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    tester.view.devicePixelRatio = 1;
    final font = FontLoader('Cairo')
      ..addFont(rootBundle.load('assets/Cairo-400.ttf'))
      ..addFont(rootBundle.load('assets/Cairo-700.ttf'));
    await tester.runAsync(() => font.load());
    Data? saved;
    await tester.pumpWidget(RepaintBoundary(
        key: const Key('frame'),
        child: MaterialApp(
            theme: ThemeData(fontFamily: 'Cairo'),
            home: Scaffold(
                body: Builder(
                    builder: (c) => TextButton(
                        onPressed: () async {
                          saved = await showModalBottomSheet<Data>(
                              context: c,
                              isScrollControlled: true,
                              showDragHandle: true,
                              useSafeArea: true,
                              builder: (_) => TransactionEditor(
                                  wallet: w,
                                  fields: fields(),
                                  title: 'حركة جديدة',
                                  categoryName: (s) => s));
                        },
                        child: const Text('open')))))));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(EntryGlyph), findsWidgets);
    await tester.tap(find.text('1').last);
    await tester.tap(find.text('+').last);
    await tester.tap(find.text('2').last);
    await tester.pump();
    await tester.runAsync(() async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
              find.byKey(const Key('frame'))),
          image = await boundary.toImage(pixelRatio: 1),
          data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$inspectionDir/parity/native-editor.png')
          .writeAsBytesSync(data!.buffer.asUint8List());
      image.dispose();
    });
    expect(tester.getBottomRight(find.text('حفظ')).dy, lessThan(852));
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(amount(saved!['amt']), 300);
    expect(saved!['acc'], 'a');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    tester.view.resetDevicePixelRatio();
  });
  testWidgets(
      'Typed queries work without microphone permission and review does not save automatically',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    var writes = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: VoiceSheet(
                wallet: w,
                apply: (items, management) async {
                  writes++;
                  return true;
                },
                edit: (x) async => x,
                navigate: (_) {}))));
    await tester.enterText(find.byType(TextField), 'رصيدي');
    await tester.tap(find.text('تحليل'));
    await tester.pumpAndSettle();
    expect(find.byType(SelectableText), findsOneWidget);
    expect(writes, 0);
    await tester.enterText(find.byType(TextField), 'صرفت 50 دولار قهوة');
    await tester.tap(find.text('تحليل'));
    await tester.pumpAndSettle();
    expect(find.text('حفظ المحدد'), findsOneWidget);
    expect(writes, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
  test('Voice batch saves both entries with independent account currencies',
      () {
    final copy = Wallet.decode(w.copy()),
        engine = VoiceEngine(copy),
        result = engine.parse('صرفت 50 دولار قهوة و 20 دولار بنزين');
    expect((result['items'] as List).length, 2);
    expect(engine.saveItems(rows(result['items'])), 2);
    expect(copy.transactions.length, 2);
  });
}
