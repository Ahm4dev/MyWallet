import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/reference_ui.dart';
import 'ui319_test.dart' show launch;

void main() {
  testWidgets('All six home bar settings, month marker and budget colors',
      (t) async {
    final dynamic h = await launch(t);
    for (final mode in ['inc', 'bud', 'sav', 'mon', 'goal', 'off']) {
      h.refreshView(() => h.w.s['hbar'] = mode);
      await t.pumpAndSettle();
      final finder = find.byKey(const Key('home-hero-progress'));
      if (mode == 'off') {
        expect(finder, findsNothing);
      } else {
        final bar = t.widget<ReferenceProgress>(finder);
        expect(bar.value, inInclusiveRange(0, 1));
        if (mode == 'mon') expect(bar.value, closeTo(12 / 31, .00001));
      }
    }
    h.refreshView(() {
      h.w.s['hbar'] = 'bud';
      h.w.s['bud'] = [
        {'id': 'b1', 'cat': 'طعام', 'amt': 10000, 'cur': 'USD', 'per': 'm'}
      ];
      h.w.s['tx'] = [
        {
          'id': 't1',
          'type': 'out',
          'acc': 'a',
          'cat': 'طعام',
          'amt': 8500,
          'cur': 'USD',
          'date': '2026-12-12'
        }
      ];
    });
    await t.pumpAndSettle();
    var bar = t
        .widget<ReferenceProgress>(find.byKey(const Key('home-hero-progress')));
    expect(bar.value, closeTo(.85, .0001));
    expect(bar.color, const Color(0xfffb923c));
    h.refreshView(() => h.w.s['tx'][0]['amt'] = 11000);
    await t.pumpAndSettle();
    bar = t
        .widget<ReferenceProgress>(find.byKey(const Key('home-hero-progress')));
    expect(bar.value, 1);
    expect(bar.color, const Color(0xfff87171));
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
  });

  testWidgets('Back leaves account detail, then the section, before root exit',
      (t) async {
    final dynamic h = await launch(t);
    h.refreshView(() {
      h.tab = 2;
      h.detail = 'a';
    });
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(h.detail, isNull);
    expect(h.tab, 2);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(h.tab, 0);
    // A single back on home only warns; the app stays open.
    await t.binding.handlePopRoute();
    await t.pump();
    expect(find.text('اضغط رجوع مرة أخرى للخروج'), findsOneWidget);
    expect(find.byType(WalletHome), findsOneWidget);
    await t.pumpAndSettle(const Duration(seconds: 5));
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
  });

  testWidgets('Lock now dismisses secondary content and shows lock screen',
      (t) async {
    final dynamic h = await launch(t);
    h.openDynamic(
        'private content', () => <Widget>[const Text('sensitive page')]);
    await t.pumpAndSettle();
    final app = t.state<WalletAppState>(find.byType(WalletApp));
    app.lockNow();
    await t.pumpAndSettle();
    expect(find.byType(LockScreen), findsOneWidget);
    expect(find.text('sensitive page'), findsNothing);
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
  });
  testWidgets(
      'Gold summary metrics center captions and values in both languages',
      (t) async {
    for (final weight in [400, 600, 700, 800]) {
      final font = FontLoader('Cairo')
        ..addFont(rootBundle.load('assets/Cairo-$weight.ttf'));
      await t.runAsync(font.load);
    }
    final dynamic h = await launch(t);
    h.w.s['accs'].add({
      'id': 'gold323',
      'name': 'Gold',
      'type': 'gold',
      'cur': 'USD',
      'lots': [
        {
          'id': 'lot323',
          'n': 'Gold',
          'g': 4,
          'k': 24,
          'p': 100,
          'd': '2026-01-01'
        }
      ]
    });
    for (final english in [false, true]) {
      h.refreshView(() {
        h.tab = 2;
        h.accTab = 2;
        h.w.s['lang'] = english ? 'en' : 'ar';
        h.w.s['gold'] = {'c': 'USD', 'p': 100};
      });
      await t.pumpAndSettle();
      final caption = find.text(english ? 'Gold value' : 'قيمة الذهب');
      final card = find
          .ancestor(of: caption, matching: find.byType(ReferenceCard))
          .first;
      final value = t.widget<ReferenceMoneyText>(find
          .descendant(of: card, matching: find.byType(ReferenceMoneyText))
          .first);
      expect(value.textAlign, TextAlign.center);
      expect(t.widget<Text>(caption).textAlign, TextAlign.center);
      expect(t.takeException(), isNull);
    }
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
  });
}
