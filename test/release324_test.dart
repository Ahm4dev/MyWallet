import 'dart:convert';
import 'support/test_paths.dart';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth_platform_interface/local_auth_platform_interface.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/pin_screen.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/services.dart';
import 'package:mywallet_flutter/reference_forms.dart';
import 'package:mywallet_flutter/entry_sheet.dart';
import 'reference_ui_test.dart' show ReferenceMemoryStorage;
import 'audit312_test.dart' show clean;

class UnsupportedBiometrics extends LocalAuthPlatform {
  @override Future<bool> deviceSupportsBiometrics() async => false;
}

class PinMemory extends ReferenceMemoryStorage {
  Data sec = {};
  PinMemory(super.wallet);
  @override
  Future<Data> security() async => {...sec};
  @override
  Future<void> saveSecurity(Data value) async {
    sec = {...value};
  }
}

Future<dynamic> start(WidgetTester t, {double width = 393}) async {
  walletClock = () => DateTime(2026, 12, 12, 12);
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = Size(width, 852);
  await t.binding.setSurfaceSize(Size(width, 852));
  await t.pumpWidget(RepaintBoundary(
      key: const Key('frame324'),
      child: WalletApp(storageOverride: PinMemory(clean()), testMode: true)));
  await t.pumpAndSettle();
  return t.state(find.byType(WalletHome));
}

Future<void> end(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.pumpAndSettle();
}

Future<void> capture(WidgetTester t, String name) async {
  if (find.byKey(const Key('frame324')).evaluate().isEmpty) return;
  await t.runAsync(() async {
    final boundary = t
        .renderObject<RenderRepaintBoundary>(find.byKey(const Key('frame324')));
    final image = await boundary.toImage(pixelRatio: 1);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    Directory('$inspectionDir/audit324').createSync(recursive: true);
    File('$inspectionDir/audit324/$name.png')
        .writeAsBytesSync(data!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final entry in {
      'Noto Color Emoji': emojiFontPath,
      'MaterialIcons':
          materialIconsPath
    }.entries) {
      await (FontLoader(entry.key)
            ..addFont(Future.value(
                ByteData.sublistView(File(entry.value).readAsBytesSync()))))
          .load();
    }
    for (final weight in [400, 600, 700, 800]) {
      await (FontLoader('Cairo')
            ..addFont(rootBundle.load('assets/Cairo-$weight.ttf')))
          .load();
    }
  });
  testWidgets(
      'Setting a four-digit PIN uses the full keypad, locks, then unlocks without changing data',
      (t) async {
    final dynamic h = await start(t);
    final app = t.state<WalletAppState>(find.byType(WalletApp));
    final before = jsonEncode(app.wallet.s);
    final Future<void> flow = h.setupPin();
    await t.pumpAndSettle();
    await t.tap(find.text('٤ أرقام'));
    await t.pumpAndSettle();
    expect(find.byType(NewPinScreen), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    for (var pass = 0; pass < 2; pass++) {
      for (final digit in ['1', '3', '5', '7']) {
        await t.tap(find.byKey(ValueKey('pin-key-$digit')));
        await t.pump();
      }
      await t.pumpAndSettle();
    }
    await t.runAsync(() async {
      await flow;
    });
    await t.pumpAndSettle();
    expect(app.security['len'], 4);
    expect(find.byType(LockScreen), findsOneWidget);
    expect(
        DefaultTextStyle.of(t.element(find.text('نسيت الرمز؟')))
            .style
            .fontFamily,
        'Cairo');
    await capture(t, 'pin-lock');
    expect(
        await t.runAsync(() => Security.verify('1357', app.security)), isTrue);
    final dynamic lock = t.state(find.byType(LockScreen));
    lock.pin = '1357';
    await t.runAsync(() async {
      await lock.check();
    });
    await t.pumpAndSettle();
    expect(find.byType(WalletHome), findsOneWidget);
    expect(jsonEncode(app.wallet.s), before);
    final dynamic unlockedHome = t.state(find.byType(WalletHome));
    final Future<bool> verified = unlockedHome.verifyPin();
    await t.pumpAndSettle();
    expect(find.byType(PinSurface), findsOneWidget);
    final dynamic verifier = t.state(find.byType(LockScreen));
    verifier.pin = '1357';
    await t.runAsync(() async {
      await verifier.check();
    });
    await t.pumpAndSettle();
    expect(await verified, isTrue);
    final store = app.storage!;
    await end(t);
    await t.pumpWidget(WalletApp(storageOverride: store, testMode: true));
    await t.pumpAndSettle();
    expect(find.byType(LockScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('pin-dot-3')), findsOneWidget);
    expect(find.byKey(const ValueKey('pin-dot-4')), findsNothing);
    await end(t);
  });
  testWidgets(
      'PIN mismatch restarts setup and never returns an unconfirmed PIN',
      (t) async {
    await t.pumpWidget(const MaterialApp(home: NewPinScreen(length: 6)));
    for (final code in ['123456', '654321']) {
      for (final digit in code.split('')) {
        await t.tap(find.byKey(ValueKey('pin-key-$digit')));
        await t.pump();
      }
    }
    expect(find.text('PINs do not match'), findsOneWidget);
    expect(find.text('Create a PIN'), findsOneWidget);
    await end(t);
  });
  testWidgets(
      'Wrong attempts accumulate inside verifier and retry countdown expires',
      (t) async {
    var now = DateTime(2026, 12, 12, 12);
    var uptime = Duration.zero;
    walletClock = () => now;
    walletUptime = () => uptime;
    Data stored = (await t.runAsync(() => Security.setup('1234')))!;
    var unlocked = false;
    await t.pumpWidget(MaterialApp(
        home: LockScreen(
            security: stored,
            allowBiometrics: false,
            save: (value) async {
              stored = {...value};
            },
            onUnlock: () async {
              unlocked = true;
            })));
    await t.pumpAndSettle();
    final dynamic state = t.state(find.byType(LockScreen));
    for (var attempt = 0; attempt < 5; attempt++) {
      state.pin = '9999';
      await t.runAsync(() async {
        await state.check();
      });
      await t.pump();
    }
    expect(stored['failures'], 5);
    expect(n(stored['retryAt']), greaterThan(now.millisecondsSinceEpoch));
    state.key('1');
    expect(state.pin, isEmpty);
    // Moving only the wall clock forward must not end the lockout.
    now = now.add(const Duration(seconds: 31));
    await t.pump(const Duration(seconds: 1));
    expect(n(state.currentSecurity['retryAt']), greaterThan(0));
    state.key('1');
    expect(state.pin, isEmpty);
    // Real elapsed (monotonic) time does.
    uptime += const Duration(seconds: 31);
    await t.pump(const Duration(seconds: 1));
    expect(state.currentSecurity['retryAt'], 0);
    state.pin = '1234';
    await t.runAsync(() async {
      await state.check();
    });
    await t.pump();
    expect(unlocked, isTrue);
    expect(stored['failures'], 0);
    await end(t);
  });
  testWidgets(
      'Savings and budget keep the amount geometrically centered and captions visible',
      (t) async {
    final dynamic h = await start(t);
    h.savingsForm(h.w.account('a'));
    await t.pumpAndSettle();
    Future<void> centered(String caption) async {
      final field = find.byKey(const ValueKey('form-amt'));
      await t.ensureVisible(field);
      await t.pumpAndSettle();
      final box =
          find.ancestor(of: field, matching: find.byType(EntryAmountBox)).first;
      expect(t.getCenter(field).dx, closeTo(t.getCenter(box).dx, .01));
      expect(t.widget<TextField>(field).textAlign, TextAlign.center);
      expect(t.getBottomLeft(find.text(caption)).dy,
          lessThanOrEqualTo(t.getTopLeft(box).dy + 2));
    }

    await centered('المبلغ المدخر');
    await capture(t, 'savings-amount');
    Navigator.pop(t.element(find.byKey(const Key('form-amt'))));
    await t.pumpAndSettle();
    h.openReferenceEntry(EntryKind.budget, (Data _) async => null);
    await t.pumpAndSettle();
    await centered('مبلغ الموازنة');
    await capture(t, 'budget-amount');
    expect(t.takeException(), isNull);
    await end(t);
  });
  testWidgets(
      'Tasks and notes swipe in both languages and preserve search at boundaries',
      (t) async {
    final dynamic h = await start(t);
    h.w.s['notes'] = [
      for (var i = 0; i < 4; i++)
        {
          'id': 'search$i',
          'title': 'Note $i',
          'body': 'Search example',
          'pin': 0,
          'upd': walletClock().millisecondsSinceEpoch
        }
    ];
    for (final english in [false, true]) {
      h.refreshView(() {
        h.w.s['lang'] = english ? 'en' : 'ar';
        h.notesTab = 0;
      });
      await t.pumpAndSettle();
      h.openDynamic('Notes swipe', () => List<Widget>.from(h.notesHub()),
          onSwipe: h.notesSwipe);
      await t.pumpAndSettle();
      final list = find.byType(ListView).last;
      await t.timedDrag(list, Offset(english ? -140 : 140, 0),
          const Duration(milliseconds: 200));
      await t.pumpAndSettle();
      expect(h.notesTab, 1);
      h.noteSearch = 'keep';
      h.notesSwipe(english ? -150.0 : 150.0);
      expect(h.noteSearch, 'keep');
      await t.timedDrag(find.byType(TextField), Offset(english ? 140 : -140, 0),
          const Duration(milliseconds: 200));
      await t.pumpAndSettle();
      expect(h.notesTab, 1, reason: 'editing search must not switch tabs');
      await t.timedDrag(list, Offset(english ? 140 : -140, 0),
          const Duration(milliseconds: 200));
      await t.pumpAndSettle();
      expect(h.notesTab, 0);
      Navigator.pop(t.element(find.byType(Scaffold).last));
      await t.pumpAndSettle();
    }
    await end(t);
  });
  testWidgets('Market uses the gold timestamp and integer gold prices',
      (t) async {
    final dynamic h = await start(t);
    h.refreshView(() {
      h.w.s['gold'] = {
        'p': 120.6,
        'c': 'USD',
        'ts': walletClock().millisecondsSinceEpoch - 300000
      };
      h.w.s['upd'] = walletClock().millisecondsSinceEpoch;
      h.w.s['rates'] = {...h.w.s['rates'], 'GBP': 1 / 1.23456};
      h.w.s['mkc'] = ['GBP', 'EUR', 'SAR'];
    });
    await t.pumpAndSettle();
    expect(h.relativeMarketUpdate(), '5 دقيقة');
    expect(h.priceNumber(120.6, digits: 0), '121');
    h.openDynamic('Market', () => <Widget>[h.marketCard()]);
    await t.pumpAndSettle();
    expect(find.text('121'), findsOneWidget);
    expect(find.text('106'), findsOneWidget);
    expect(find.text('90'), findsOneWidget);
    expect(find.text('1.235'), findsOneWidget);
    expect(find.text('آخر تحديث · 5 دقيقة'), findsOneWidget);
    await capture(t, 'market-rounded');
    await end(t);
  });
  testWidgets(
      'Gold lot details fit narrow Arabic and English viewports without changing records',
      (t) async {
    final dynamic h = await start(t, width: 320);
    final Data lot = {
      'id': 'lot324',
      'n': 'قطعة اختبار',
      'g': 4,
      'k': 24,
      'p': 100,
      'd': '2026-01-01',
      'sales': <Data>[]
    };
    h.w.s['accs'].add({
      'id': 'gold324',
      'name': 'Gold',
      'type': 'gold',
      'cur': 'USD',
      'open': 0,
      'lots': [lot]
    });
    h.w.s['gold'] = {'p': 125, 'c': 'USD'};
    final before = jsonEncode(h.w.s);
    for (final english in [false, true]) {
      h.refreshView(() => h.w.s['lang'] = english ? 'en' : 'ar');
      await t.pumpAndSettle();
      h.openDynamic('Gold details',
          () => List<Widget>.from(h.goldLotDetails(lot).skip(1)),
          navigationIndex: 2);
      await t.pumpAndSettle();
      expect(find.text(english ? 'Current value' : 'القيمة الحالية'),
          findsOneWidget);
      expect(find.text(english ? 'Remaining weight' : 'الوزن المتبقي'),
          findsOneWidget);
      expect(t.takeException(), isNull);
      await capture(t, english ? 'gold-detail-en' : 'gold-detail-ar');
      Navigator.pop(t.element(find.byType(Scaffold).last));
      await t.pumpAndSettle();
    }
    h.w.s['lang'] = 'ar';
    expect(jsonEncode(h.w.s), before);
    await end(t);
  });
  testWidgets(
      'Biometric failure ends the native flow and leaves PIN fallback available',
      (t) async {
    var unlocked = false;
    final previousPlatform = LocalAuthPlatform.instance;
    LocalAuthPlatform.instance = UnsupportedBiometrics();
    addTearDown(() => LocalAuthPlatform.instance = previousPlatform);
    final activity = <bool>[];
    final Data security = {
      ...(await t.runAsync(() => Security.setup('1234')))!,
      'bio': true
    };
    await t.pumpWidget(MaterialApp(
        home: LockScreen(
            security: security,
            onAuthenticationActivity: activity.add,
            save: (_) async {},
            onUnlock: () async {
              unlocked = true;
            })));
    await t.pumpAndSettle();
    final dynamic state = t.state(find.byType(LockScreen));
    await t.runAsync(() async {
      await Future<void>.delayed(Duration.zero);
    });
    await t.pumpAndSettle();
    expect(activity, [true, false]);
    expect(unlocked, isFalse);
    expect(state.busy, isFalse);
    expect(find.text('Could not verify biometrics. Enter your PIN.'),
        findsOneWidget);
    state.pin = '1234';
    await t.runAsync(() async {
      await state.check();
    });
    await t.pump();
    expect(unlocked, isTrue);
    await end(t);
  });
}
