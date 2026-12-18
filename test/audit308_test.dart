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
import 'package:mywallet_flutter/reference_palette.dart';
import 'package:mywallet_flutter/transaction_editor.dart';
import 'reference_ui_test.dart' show ReferenceMemoryStorage;

Wallet fixture() => Wallet.decode(Map<String, dynamic>.from(
    jsonDecode(File('test/audit308_fixture.json').readAsStringSync())));
Future<void> fonts(WidgetTester t) async {
  for (final weight in [400, 600, 700, 800]) {
    final f = FontLoader('Cairo')
      ..addFont(rootBundle.load('assets/Cairo-$weight.ttf'));
    await t.runAsync(() => f.load());
  }
}

void main() {
  testWidgets(
      'Continuous progress has no Material gaps and honors inline start, empty and overflowing values',
      (t) async {
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetDevicePixelRatio);
    for (final dir in [TextDirection.rtl, TextDirection.ltr])
      for (final fraction in [0.0, .5, 1.0, 1.5, -.1, double.nan]) {
        await t.pumpWidget(MaterialApp(
            home: Directionality(
                textDirection: dir,
                child: Center(
                    child: RepaintBoundary(
                        key: const Key('meter'),
                        child: SizedBox(
                            width: 200,
                            child: ReferenceProgress(
                                value: fraction,
                                color: Colors.green,
                                backgroundColor: Colors.red,
                                minHeight: 10,
                                radius: 6,
                                fillRadius: 6)))))));
        await t.pumpAndSettle();
        final boundary = t.renderObject<RenderRepaintBoundary>(
            find.byKey(const Key('meter')));
        expect(boundary.size, const Size(200, 10));
        await t.runAsync(() async {
          final img = await boundary.toImage(pixelRatio: 1),
              data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
          final bytes = data!.buffer.asUint8List();
          final f = fraction.isFinite ? fraction.clamp(0, 1) : 0;
          for (final x in [25, 75, 125, 175]) {
            final painted =
                dir == TextDirection.ltr ? x < 200 * f : x >= 200 * (1 - f);
            final offset = (5 * 200 + x) * 4;
            final expected = painted ? Colors.green : Colors.red;
            expect(bytes[offset], (expected.r * 255).round());
            expect(bytes[offset + 1], (expected.g * 255).round());
            expect(bytes[offset + 2], (expected.b * 255).round());
          }
          img.dispose();
        });
      }
  });
  testWidgets(
      'Budget meters match original CSS dimensions, fill values and colors',
      (t) async {
    Directory('$inspectionDir/audit308').createSync(recursive: true);
    await t.binding.setSurfaceSize(const Size(393, 852));
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetDevicePixelRatio);
    walletClock = () => DateTime(2026, 12, 10, 12);
    await fonts(t);
    await t.pumpWidget(RepaintBoundary(
        key: const Key('frame308'),
        child: WalletApp(
            storageOverride: ReferenceMemoryStorage(fixture()),
            testMode: true)));
    await t.pumpAndSettle();
    final dynamic h = t.state(find.byType(WalletHome));
    h.refreshView(() {
      h.tab = 3;
      h.month = '2026-12';
    });
    await t.pumpAndSettle();
    final card = t
        .widgetList<ReferenceCard>(find.byType(ReferenceCard))
        .firstWhere((x) => x.hero);
    // 3.0.41: the budget hero follows the home hero card style.
    expect(card.radius, isNull);
    expect(
        card.padding, const EdgeInsets.symmetric(vertical: 12, horizontal: 14));
    final bars = t
        .widgetList<ReferenceProgress>(find.byType(ReferenceProgress))
        .toList();
    final expected =
        jsonDecode(File('test/audit308_budget_styles.json').readAsStringSync())
            as List;
    expect(bars.length, expected.length);
    final metrics = <Data>[];
    for (var i = 0; i < bars.length; i++) {
      final item = expected[i] as Map;
      final size = t.getSize(find.byType(ReferenceProgress).at(i));
      if (i == 0) {
        // Home-style hero meter: 4px gold-family bar on a translucent track.
        expect(size.height, 4);
        expect(bars[0].value, closeTo(item['fraction'], .00001));
        expect(bars[0].color, const Color(0xfffde68a));
        expect(bars[0].backgroundColor, Colors.white.withValues(alpha: .2));
        metrics.add({'width': size.width, 'height': size.height});
        continue;
      }
      expect(size.width, closeTo(item['width'], 1), reason: 'bar $i width');
      expect(size.height, item['height']);
      expect(bars[i].value, closeTo(item['fraction'], .00001),
          reason: 'bar $i fill');
      final palette =
          ReferencePalette.of(t.element(find.byType(ReferenceProgress).at(i)));
      expect(bars[i].color, palette.color(item['color']));
      expect(bars[i].backgroundColor,
          i == 0 ? const Color(0x33ffffff) : palette.color('s3'));
      metrics.add({
        'width': size.width,
        'height': size.height,
        'value': bars[i].value,
        'fill': bars[i].color?.toARGB32(),
        'track': bars[i].backgroundColor?.toARGB32()
      });
    }
    File('$inspectionDir/audit308/native-budget-meters.json')
        .writeAsStringSync(jsonEncode(metrics));
    await t.runAsync(() async {
      final b = t.renderObject<RenderRepaintBoundary>(
              find.byKey(const Key('frame308'))),
          img = await b.toImage(pixelRatio: 1),
          data = await img.toByteData(format: ui.ImageByteFormat.png);
      File('$inspectionDir/audit308/native-budget.png')
          .writeAsBytesSync(data!.buffer.asUint8List());
      img.dispose();
    });
    h.refreshView(() {
      h.tab = 4;
      h.reportTab = 0;
    });
    await t.pumpAndSettle();
    final reportValues = t
        .widgetList<ReferenceMoneyText>(find.byType(ReferenceMoneyText))
        .map((x) => x.value)
        .toList();
    expect(reportValues, contains('(65)'));
    expect(reportValues.any((x) => x.contains('((')), false);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
  });
  testWidgets(
      'Report and budget drilldowns navigate to transactions with original attribution and exclusions',
      (t) async {
    await t.binding.setSurfaceSize(const Size(393, 852));
    walletClock = () => DateTime(2026, 12, 10, 12);
    await t.pumpWidget(WalletApp(
        storageOverride: ReferenceMemoryStorage(fixture()), testMode: true));
    await t.pumpAndSettle();
    final dynamic h = t.state(find.byType(WalletHome));
    h.reportOptions = {
      'period': 'c',
      'from': '2026-11-01',
      'to': '2026-12-10',
      'accs': <String>['a'],
      'cats': <String>[],
      'curs': <String>['USD'],
      'archived': false
    };
    h.drillTransactions(type: 'out', category: 'أخرى');
    await t.pumpAndSettle();
    expect(h.tab, 1);
    expect(h.filter, 'out');
    expect(h.txOptions['from'], '2026-11-01');
    expect(h.txOptions['accs'], ['a']);
    expect(h.txOptions['incomePeriod'], 1);
    expect(h.txOptions['regular'], 1);
    expect(h.txOptions['cat'], 'أخرى');
    expect(h.txOptions['archived'], false);
    h.drillTransactions(from: '2026-11', to: '2026-11');
    await t.pumpAndSettle();
    expect(h.txOptions['from'], '2026-11-01');
    expect(h.txOptions['to'], '2026-11-30');
    h.w.s['bc'] = {'ex': 1};
    h.month = '2026-12';
    h.budgetTransactions('أخرى');
    await t.pumpAndSettle();
    expect(h.txOptions['excludePrepaid'], isNull);
    expect(h.txOptions['from'], '2026-12-01');
    expect(h.txOptions['to'], '2026-12-31');
    expect(h.txOptions['archived'], true);
    expect(h.filter, 'out');
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
  });
  testWidgets(
      'Creating a category inside the editor preserves draft values and saves the new category',
      (t) async {
    await t.binding.setSurfaceSize(const Size(430, 1000));
    walletClock = () => DateTime(2026, 12, 10, 12);
    final w = Wallet();
    w.s.addAll({'setup': 1, 'live': 0, 'theme': 'light'});
    w.putAccount({
      'id': 'a',
      'name': 'Bank',
      'type': 'bank',
      'cur': 'USD',
      'open': 100000
    });
    await t.pumpWidget(
        WalletApp(storageOverride: ReferenceMemoryStorage(w), testMode: true));
    await t.pumpAndSettle();
    final dynamic h = t.state(find.byType(WalletHome));
    h.transactionForm();
    await t.pumpAndSettle();
    expect(find.byType(TransactionEditor), findsOneWidget);
    await t.ensureVisible(find.text('+ تصنيف'));
    await t.tap(find.text('+ تصنيف'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('form-n')), 'تصنيف جديد');
    await t.tap(find.text('حفظ').last);
    await t.pumpAndSettle();
    expect(find.byType(TransactionEditor), findsOneWidget);
    expect(
        h.w.list('cat').any((c) => c['n'] == 'تصنيف جديد' && c['t'] == 'out'),
        true);
    expect(h.w.transactions, isEmpty);
    expect(t.takeException(), isNull);
    Navigator.of(t.element(find.byType(Scaffold).last)).pop();
    await t.pumpAndSettle();
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
  });
  testWidgets(
      'Every main and secondary route renders with resolved text styles and keeps the wallet intact',
      (t) async {
    Directory('$inspectionDir/audit308').createSync(recursive: true);
    await t.binding.setSurfaceSize(const Size(393, 852));
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(393, 852);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    walletClock = () => DateTime(2026, 12, 10, 12);
    for (final weight in [400, 600, 700, 800]) {
      final loader = FontLoader('Cairo')
        ..addFont(rootBundle.load('assets/Cairo-$weight.ttf'));
      await t.runAsync(() => loader.load());
    }
    for (final entry in {
      'Noto Color Emoji': emojiFontPath,
      'MaterialIcons':
          materialIconsPath
    }.entries) {
      final loader = FontLoader(entry.key)
        ..addFont(Future.value(
            ByteData.sublistView(File(entry.value).readAsBytesSync())));
      await t.runAsync(() => loader.load());
    }
    await t.pumpWidget(RepaintBoundary(
        key: const Key('route-frame'),
        child: WalletApp(
            storageOverride: ReferenceMemoryStorage(fixture()),
            testMode: true)));
    await t.pumpAndSettle();
    final dynamic h = t.state(find.byType(WalletHome));
    final before = jsonEncode(h.w.s);
    final all = <String, dynamic>{};
    Future<void> capture(String route) async {
      await t.pumpAndSettle();
      expect(t.takeException(), isNull, reason: route);
      final metrics = <String, Data>{};
      ScrollPosition? position;
      for (final element in find.byType(Scrollable).evaluate()) {
        final state = (element as StatefulElement).state as ScrollableState;
        if (state.position.axis == Axis.vertical &&
            state.position.viewportDimension > 300) {
          position = state.position;
          break;
        }
      }
      for (var page = 0; page < 30; page++) {
        for (final element in find.byType(RichText).evaluate()) {
          if (element.findAncestorWidgetOfExactType<ReferenceNavigation>() !=
              null) continue;
          final render = element.renderObject;
          if (render is! RenderParagraph || !render.hasSize) continue;
          final text = render.text.toPlainText(),
              style = (render.text as TextSpan).style;
          if (text.trim().isEmpty) continue;
          final metric = <String, dynamic>{
            'text': text,
            'font': style?.fontFamily,
            'size': render.textScaler.scale(style?.fontSize ?? 14),
            // The weight's position in FontWeight.values (w100 = 0).
            'weight': style?.fontWeight == null
                ? null
                : style!.fontWeight!.value ~/ 100 - 1,
            'color': style?.color?.toARGB32()
          };
          metrics[jsonEncode(metric)] = metric;
        }
        if (position == null || position.pixels >= position.maxScrollExtent)
          break;
        position.jumpTo((position.pixels + position.viewportDimension * .8)
            .clamp(0, position.maxScrollExtent));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: route);
      }
      all[route] = metrics.values.toList();
      position?.jumpTo(0);
      await t.pumpAndSettle();
      await t.runAsync(() async {
        final render = t.renderObject<RenderRepaintBoundary>(
                find.byKey(const Key('route-frame'))),
            img = await render.toImage(pixelRatio: 1),
            data = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$inspectionDir/audit308/native-$route.png')
            .writeAsBytesSync(data!.buffer.asUint8List());
        img.dispose();
      });
    }

    for (final route in [
      'home',
      'tx',
      'acc',
      'goals',
      'gold',
      'bud',
      'rep-summary',
      'rep-cash',
      'rep-wealth',
      'money',
      'st',
      'alr'
    ]) {
      h.refreshView(() {
        h.detail = route == 'st' ? 'a' : null;
        h.tab = route == 'home'
            ? 0
            : route == 'tx'
                ? 1
                : ['acc', 'goals', 'gold', 'st'].contains(route)
                    ? 2
                    : route == 'bud'
                        ? 3
                        : route.startsWith('rep-')
                            ? 4
                            : 5;
        h.accTab = route == 'goals'
            ? 1
            : route == 'gold'
                ? 2
                : 0;
        h.reportTab = route == 'rep-cash'
            ? 1
            : route == 'rep-wealth'
                ? 2
                : 0;
      });
      if (route == 'alr')
        h.openDynamic('التنبيهات', () => List<Widget>.from(h.notifications()));
      await capture(route);
      if (route == 'alr') {
        Navigator.of(t.element(find.byType(Scaffold).last)).pop();
        await t.pumpAndSettle();
      }
    }
    h.refreshView(() {
      h.detail = null;
      h.tab = 5;
    });
    for (final entry in {
      'root': 'الإعدادات',
      'gen': 'اللغة والمظهر',
      'home': 'تخصيص الصفحة الرئيسية',
      'cur': 'العملات والأسعار',
      'voice': 'الإدخال الصوتي',
      'sec': 'الأمان والخصوصية',
      'data': 'النسخ الاحتياطي',
      'cat': 'التصنيفات',
      'debt': 'الحقوق والالتزامات',
      'pe': 'المصروف المقدم والمستحق',
      'rcn': 'تسويات الأرصدة',
      'rec': 'الحركات المتكررة',
      'notes': 'المهام والملاحظات',
      'tasks': 'المهام والملاحظات'
    }.entries) {
      h.notesTab = entry.key == 'notes' ? 1 : 0;
      h.openDynamic(
          entry.value,
          () => List<Widget>.from(
              h.secondaryPage(entry.key == 'tasks' ? 'notes' : entry.key)));
      await capture(
          {'root': 'set', 'home': 'home-settings'}[entry.key] ?? entry.key);
      Navigator.of(t.element(find.byType(Scaffold).last)).pop();
      await t.pumpAndSettle();
    }
    expect(jsonEncode(h.w.s), before);
    File('$inspectionDir/audit308/native-route-styles.json')
        .writeAsStringSync(jsonEncode(all));
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
  });
}
