import 'dart:convert';
import 'support/test_paths.dart';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/account_appearance.dart';
import 'package:mywallet_flutter/account_icon_data.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/reference_ui.dart';
import 'reference_ui_test.dart' show ReferenceMemoryStorage;

void main() {
  test('Original account symbols and requested bank assets are complete', () {
    expect(accountSymbols, containsAll(['💵', '⃁', '💳', 'ج.م']));
    for (final bank in ['nbk', 'enbd', 'mada', 'post', 'blom']) {
      expect(bankIconAssets[bank], isNotNull);
      expect(File(bankIconAssets[bank]!).existsSync(), isTrue);
    }
    expect(bankIconAssets['nbk'], endsWith('.svg'));
    expect(bankIconAssets['enbd'], endsWith('.svg'));
    expect(cleanAccountSymbol('ABCD'), 'ABC');
    expect(cleanAccountSymbol('👨‍👩‍👧AB'), '👨‍👩‍👧AB');
    expect(cleanAccountSymbol('🐷'), '');
    expect(cleanAccountColor('#AbCdEf'), '#abcdef');
    expect(cleanAccountColor('#wrong'), '');
  });
  testWidgets(
      'Requested bank logos and Saudi currency SVG render without fallback',
      (tester) async {
    for (final weight in [400, 700]) {
      final loader = FontLoader('Cairo')
        ..addFont(rootBundle.load('assets/Cairo-$weight.ttf'));
      await tester.runAsync(loader.load);
    }
    final emoji = FontLoader('Noto Color Emoji')
      ..addFont(Future.value(ByteData.sublistView(
          File(emojiFontPath)
              .readAsBytesSync())));
    await tester.runAsync(emoji.load);
    await tester.pumpWidget(RepaintBoundary(
        key: const Key('bank-proof'),
        child: MaterialApp(
            theme: ThemeData(
                fontFamily: 'Cairo',
                fontFamilyFallback: const ['Noto Color Emoji']),
            home: Scaffold(
                body: Wrap(children: [
              for (final key in ['nbk', 'enbd', 'mada', 'post', 'blom'])
                ReferenceAccountIcon({'ic': 'bank:$key', 'type': 'bank'},
                    size: 48),
              const ReferenceAccountIcon({'ic': '⃁', 'type': 'cash'}, size: 48),
              const ReferenceAccountIcon({'ic': '💵', 'type': 'cash'},
                  size: 48),
              const ReferenceAccountIcon(
                  {'ic': 'ABC', 'icc': '#ffffff', 'type': 'cash'},
                  size: 48)
            ])))));
    await tester.runAsync(() async {
      final context = tester.element(find.byType(Scaffold));
      for (final bank in ['blom']) {
        await precacheImage(AssetImage(bankIconAssets[bank]!), context);
      }
    });
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.runAsync(() async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
              find.byKey(const Key('bank-proof'))),
          picture = await boundary.toImage(pixelRatio: 2),
          bytes = await picture.toByteData(format: ui.ImageByteFormat.png);
      Directory('$inspectionDir/icons306').createSync(recursive: true);
      File('$inspectionDir/icons306/requested-icons.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());
      picture.dispose();
    });
    expect(find.byType(SvgPicture), findsNWidgets(5));
    expect(find.text('ABC'), findsOneWidget);
    expect(tester.widget<Text>(find.text('ABC')).style?.color,
        const Color(0xff111827));
  });
  testWidgets(
      'Appearance picker supports bank, riyal, cash, arbitrary name and arbitrary color',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    Data? result;
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (context) => Scaffold(
                body: TextButton(
                    onPressed: () async {
                      result = await showModalBottomSheet<Data>(
                          context: context,
                          isScrollControlled: true,
                          showDragHandle: true,
                          builder: (_) => const AccountAppearanceEditor(
                                  account: {
                                    'name': 'Account',
                                    'type': 'bank',
                                    'ic': 'bank:nbk',
                                    'icc': '#abcdef'
                                  }));
                    },
                    child: const Text('open'))))));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    for (final value in [
      'bank:enbd',
      'bank:nbk',
      'bank:mada',
      'bank:post',
      'bank:blom',
      '💵',
      '⃁'
    ]) {
      final button = find.byKey(ValueKey('account-icon-$value'));
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: value);
    }
    final text = find.byKey(const Key('custom-account-symbol'));
    await tester.ensureVisible(text);
    await tester.enterText(text, 'مدى');
    final color = find.byKey(const Key('custom-account-color'));
    await tester.ensureVisible(color);
    await tester.enterText(color, '#FefE12');
    await tester.tap(find.text('اعتماد الرمز واللون'));
    await tester.pumpAndSettle();
    expect(result, {'ic': 'مدى', 'icc': '#fefe12'});
  });
  testWidgets(
      'Editing appearance preserves all financial records and custom colors after reopening',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    walletClock = () => DateTime(2026, 12, 10, 12);
    final wallet = Wallet.decode(Map<String, dynamic>.from(jsonDecode(
            File('test/subpage_reference_fixture.json').readAsStringSync()))),
        storage = ReferenceMemoryStorage(wallet);
    await tester
        .pumpWidget(WalletApp(storageOverride: storage, testMode: true));
    await tester.pumpAndSettle();
    final dynamic home = tester.state(find.byType(WalletHome));
    final Wallet live = home.w;
    final aid = live.accounts.first['id'],
        before = live.copy(),
        balance = live.balance(live.accounts.first);
    home.accountForm(live.account(aid));
    await tester.pumpAndSettle();
    await tester.tap(find.text('أيقونة الحساب ولونها'));
    await tester.pumpAndSettle();
    final symbol = find.byKey(const Key('custom-account-symbol'));
    await tester.ensureVisible(symbol);
    await tester.enterText(symbol, 'AB');
    final color = find.byKey(const Key('custom-account-color'));
    await tester.ensureVisible(color);
    await tester.enterText(color, '#abcdef');
    await tester.tap(find.text('حفظ').last);
    await tester.pumpAndSettle();
    expect(live.account(aid)?['ic'], 'AB');
    expect(live.account(aid)?['icc'], '#abcdef');
    expect(live.s['accCols'], contains('#abcdef'));
    final reloaded = Wallet.decode(storage.saved);
    expect(reloaded.account(aid)?['ic'], 'AB');
    expect(reloaded.account(aid)?['icc'], '#abcdef');
    expect(live.balance(live.account(aid)!), balance);
    for (final key in ['tx', 'bud', 'goals', 'debts', 'rec', 'rcn', 'plans'])
      expect(live.s[key], before[key], reason: key);
    home.accountForm(live.account(aid));
    await tester.pumpAndSettle();
    await tester.tap(find.text('أيقونة الحساب ولونها'));
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<TextField>(find.byKey(const Key('custom-account-symbol')))
            .controller
            ?.text,
        'AB');
    expect(
        tester
            .widget<TextField>(find.byKey(const Key('custom-account-color')))
            .controller
            ?.text,
        '#abcdef');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
}
