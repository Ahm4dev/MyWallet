import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/source_panel.dart';

void main() {
  testWidgets(
      'Source tiles persist quote, history and intervals and preserve unrelated wallet data',
      (t) async {
    final w = Wallet();
    final before = w.copy();
    await t.binding.setSurfaceSize(const Size(393, 852));
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: ReferenceSourcePanel(
                    wallet: () => w,
                    mutate: (f) async => f(),
                    refresh: () async {},
                    clearHistory: () async {},
                    money: (v, c) => '$v $c')))));
    Future<void> tap(String key) async {
      final f = find.byKey(Key(key));
      await t.ensureVisible(f);
      await t.tap(f);
      await t.pumpAndSettle();
    }

    await tap('source-sg-goldapi');
    expect(w.s['sg'], 'goldapi');
    await tap('source-gu-5.0');
    expect(w.s['gu'], 5);
    await tap('source-ghs-gpbars');
    expect(w.s['ghs'], 'gpbars');
    await tap('source-ghui-30.0');
    expect(w.s['ghui'], 30);
    await tap('source-unified-auto');
    expect(w.s['sg'], 'auto');
    expect(w.s['ghs'], 'auto');
    for (final key in ['accs', 'tx', 'goals', 'bud', 'debts'])
      expect(w.s[key], before[key]);
    expect(t.takeException(), isNull);
  });
  testWidgets(
      'Source cards and fallback controls render at narrow widths in both languages and themes',
      (t) async {
    for (final size in [320.0, 430.0])
      for (final english in [false, true])
        for (final dark in [false, true]) {
          final w = Wallet();
          await t.binding.setSurfaceSize(Size(size, 852));
          await t.pumpWidget(MaterialApp(
              theme: ThemeData(
                  brightness: dark ? Brightness.dark : Brightness.light),
              home: Scaffold(
                  body: SingleChildScrollView(
                      child: Directionality(
                          textDirection:
                              english ? TextDirection.ltr : TextDirection.rtl,
                          child: ReferenceSourcePanel(
                              wallet: () => w,
                              mutate: (f) async => f(),
                              refresh: () async {},
                              clearHistory: () async {},
                              money: (v, c) => '$v $c',
                              english: english))))));
          await t.pumpAndSettle();
          await t.drag(find.byType(Scrollable).first, const Offset(0, -2300));
          await t.pumpAndSettle();
          expect(t.takeException(), isNull, reason: '$size/$english/$dark');
        }
  });
}
