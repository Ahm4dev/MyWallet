import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/services.dart';
import 'package:mywallet_flutter/note_editor.dart';
import 'package:mywallet_flutter/reference_ui.dart';

void main() {
  test(
      'JSON storage preserves account, transaction, historical rate and unknown fields',
      () async {
    final fixture = jsonDecode(
            File('test/mutation_parity_fixtures.json').readAsStringSync()),
        state = Map<String, dynamic>.from(fixture['cases'][0]['input']);
    state['customExportMetadata'] = {
      'origin': 'original',
      'columns': ['a', 'b'],
      'nested': {'value': 123.45}
    };
    state['accs'][0]['customAccountLabel'] = 'retained';
    final wallet = Wallet.decode(state),
        expected = wallet.copy(),
        dir = await Directory.systemTemp.createTemp('wallet_roundtrip_');
    try {
      final storage = Storage(dir);
      await storage.save(wallet);
      final restored = await storage.load();
      expect(restored.copy(), equals(expected));
      expect(restored.transactions.map((t) => t['id']).toList(),
          equals(wallet.transactions.map((t) => t['id']).toList()));
      expect(await File('${dir.path}/wallet.pending').exists(), false);
      expect(jsonDecode(await storage.file.readAsString()), equals(expected));
    } finally {
      await dir.delete(recursive: true);
    }
  });
  testWidgets(
      'Note autosave persists long text and flushes immediately on closing',
      (tester) async {
    Data? saved;
    await tester.binding.setSurfaceSize(const Size(393, 852));
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
                builder: (c) => TextButton(
                    onPressed: () => showModalBottomSheet<void>(
                        context: c,
                        isScrollControlled: true,
                        builder: (_) => NoteEditor(
                            english: true,
                            save: (value) async {
                              saved = value;
                              return true;
                            },
                            remove: (_) async => true)),
                    child: const Text('open'))))));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Important note');
    final text = List.filled(100, 'تفاصيل طويلة محفوظة').join('\n');
    await tester.enterText(find.byType(TextField).last, text);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(saved?['body'], text);
    await tester.enterText(
        find.byType(TextField).last, 'Last edit before closing');
    Navigator.of(tester.element(find.byType(NoteEditor))).pop();
    await tester.pumpAndSettle();
    expect(saved?['body'], 'Last edit before closing');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
  testWidgets(
      'Cumulative chart shows cumulative values and opens its selected day',
      (tester) async {
    walletClock = () => DateTime(2026, 12, 9);
    String? day;
    await tester.binding.setSurfaceSize(const Size(393, 852));
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: ReferenceFlowChart(
                daily: const [
          {'date': '2026-12-01', 'i': 100, 'o': 40},
          {'date': '2026-12-02', 'i': 200, 'o': 80}
        ],
                cumulative: true,
                english: true,
                format: (v) => v.toInt().toString(),
                onDay: (value) => day = value))));
    final plot = find.byType(CustomPaint).last;
    final box = tester.getRect(plot);
    await tester.tapAt(Offset(box.right - 25, box.center.dy));
    await tester.pump();
    // Each amount carries its own name.
    expect(find.text('Income '), findsOneWidget);
    expect(find.textContaining('300'), findsOneWidget);
    expect(find.text('Expenses '), findsOneWidget);
    expect(find.textContaining('120'), findsOneWidget);
    await tester.tap(find.text('View transactions'));
    expect(day, '2026-12-02');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
}
