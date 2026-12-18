import 'dart:convert';
import 'support/test_paths.dart';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/reference_ui.dart';
import 'reference_ui_test.dart' show ReferenceMemoryStorage;

void main() {
  testWidgets(
      'Goals, portfolio, forms, filters and riyal typography preserve records',
      (tester) async {
    Directory('$inspectionDir/typography305').createSync(recursive: true);
    await tester.binding.setSurfaceSize(const Size(393, 852));
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    walletClock = () => DateTime(2026, 12, 10, 12);
    final wallet = Wallet.decode(Map<String, dynamic>.from(
        jsonDecode(File('test/typography_fixture.json').readAsStringSync())));
    for (final weight in [400, 600, 700, 800]) {
      final l = FontLoader('Cairo')
        ..addFont(rootBundle.load('assets/Cairo-$weight.ttf'));
      await tester.runAsync(l.load);
    }
    for (final entry in {
      'Noto Color Emoji': emojiFontPath,
      'MaterialIcons':
          materialIconsPath
    }.entries) {
      final l = FontLoader(entry.key)
        ..addFont(Future.value(
            ByteData.sublistView(File(entry.value).readAsBytesSync())));
      await tester.runAsync(l.load);
    }
    final storage = ReferenceMemoryStorage(wallet);
    await tester.pumpWidget(RepaintBoundary(
        key: const Key('frame'),
        child: WalletApp(storageOverride: storage, testMode: true)));
    await tester.pumpAndSettle();
    final dynamic home = tester.state(find.byType(WalletHome));
    final Wallet live = home.w;
    Future<void> capture(String name) async {
      expect(tester.takeException(), isNull, reason: name);
      await tester.runAsync(() async {
        final b = tester.renderObject<RenderRepaintBoundary>(
                find.byKey(const Key('frame'))),
            im = await b.toImage(pixelRatio: 1),
            bytes = await im.toByteData(format: ui.ImageByteFormat.png);
        File('$inspectionDir/typography305/native-$name.png')
            .writeAsBytesSync(bytes!.buffer.asUint8List());
        im.dispose();
      });
      final styles = <Map<String, dynamic>>[];
      for (final e in find.byType(RichText).evaluate()) {
        final p = e.renderObject as RenderParagraph, style = p.text.style;
        styles.add({
          'text': p.text.toPlainText(),
          'size': style?.fontSize,
          'weight': style?.fontWeight?.value,
          'font': style?.fontFamily,
          'letterSpacing': style?.letterSpacing
        });
      }
      File('$inspectionDir/typography305/native-$name.json')
          .writeAsStringSync(jsonEncode(styles));
    }

    for (final route in [
      'goals',
      'portfolio',
      'home-cumulative',
      'home-daily',
      'report-cumulative',
      'report-daily'
    ]) {
      home.refreshView(() {
        home.tab = route.startsWith('home')
            ? 0
            : route.startsWith('report')
                ? 4
                : 2;
        home.accTab = route == 'goals' ? 1 : 2;
        home.reportTab = 0;
        home.monthCumulative = !route.endsWith('daily');
        home.reportCumulative = !route.endsWith('daily');
      });
      await tester.pumpAndSettle();
      await capture(route);
      if (route == 'goals') {
        final text = tester.widget<Text>(find.text('هدف الادخار').first);
        expect(text.style?.fontSize, 15);
        expect(text.style?.fontWeight, FontWeight.w700);
      }
    }
    final before = jsonEncode(live.s);
    home.refreshView(() => home.tab = 1);
    await tester.pumpAndSettle();
    home.transactionFilters();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('transaction-filter-card')), findsOneWidget);
    expect(find.byType(DropdownButtonFormField<String>), findsNothing);
    expect(find.byType(ReferenceAccountIcon), findsWidgets);
    expect(find.byIcon(Icons.calendar_today_outlined), findsNothing);
    await capture('filters');
    await tester.tap(find.text('مخصص'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.calendar_today_outlined), findsNWidgets(2));
    home.transactionFilters();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('transaction-filter-card')), findsNothing);
    home.refreshView(() => home.tab = 0);
    await tester.pumpAndSettle();
    expect(jsonEncode(live.s), before);
    home.accountForm();
    await tester.pumpAndSettle();
    expect(find.text('أيقونة الحساب ولونها'), findsOneWidget);
    expect(find.text('لون الأيقونة'), findsNothing);
    await capture('account-form');
    Navigator.of(tester.element(find.byType(Scaffold).last)).pop();
    await tester.pumpAndSettle();
    expect(jsonEncode(live.s), before);
    for (final width in [320.0, 393.0, 430.0]) {
      await tester.binding.setSurfaceSize(Size(width, 852));
      for (final hindi in [false, true]) {
        home.refreshView(() {
          home.tab = 2;
          home.accTab = 0;
          live.s['base'] = 'SAR';
          live.s['nfmt'] = hindi ? 'hindi' : 'arabic';
          for (final a in live.accounts.where(live.liquid)) {
            a['cur'] = 'SAR';
            a['open'] = 123456789.0;
            a['savingsReserve'] = 34567800.0;
          }
        });
        await tester.pumpAndSettle();
        await capture('sar-${width.toInt()}-$hindi');
        for (final e in find.byType(ReferenceInlineMoney).evaluate()) {
          final texts = find.descendant(
              of: find.byWidget(e.widget), matching: find.byType(Text));
          expect(texts, findsNWidgets(2));
          final symbol = tester.getRect(texts.at(0)),
              amount = tester.getRect(texts.at(1));
          expect(symbol.right, lessThanOrEqualTo(amount.left));
          expect(symbol.bottom - amount.bottom, closeTo(0, .1));
        }
      }
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
}
