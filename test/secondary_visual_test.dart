import 'dart:convert';import 'dart:io';import 'dart:ui' as ui;
import 'package:flutter/material.dart';import 'package:flutter/rendering.dart';import 'package:flutter/services.dart';import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/engine.dart';import 'package:mywallet_flutter/main.dart';
import 'reference_ui_test.dart' show ReferenceMemoryStorage;
void main(){testWidgets('Reference secondary pages preserve data, render navigation and capture all thirteen routes',(tester)async{
 await tester.binding.setSurfaceSize(const Size(393,852));tester.view.devicePixelRatio=1;addTearDown(()=>tester.view.resetDevicePixelRatio());walletClock=()=>DateTime(2026,12,10,12);
 final wallet=Wallet.decode(Map<String,dynamic>.from(jsonDecode(File('test/subpage_reference_fixture.json').readAsStringSync())));
 for(final weight in [400,600,700,800]){final loader=FontLoader('Cairo')..addFont(rootBundle.load('assets/Cairo-$weight.ttf'));await tester.runAsync(()=>loader.load());}
 for(final entry in {'Noto Color Emoji':'/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf','MaterialIcons':'../toolchain/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'}.entries){final loader=FontLoader(entry.key)..addFont(Future.value(ByteData.sublistView(File(entry.value).readAsBytesSync())));await tester.runAsync(()=>loader.load());}
 final storage=ReferenceMemoryStorage(wallet);await tester.pumpWidget(RepaintBoundary(key:const Key('frame'),child:WalletApp(storageOverride:storage,testMode:true)));await tester.pumpAndSettle();final dynamic home=tester.state(find.byType(WalletHome));
 final routes={'root':'الإعدادات','gen':'اللغة والمظهر','home':'تخصيص الصفحة الرئيسية','cur':'العملات والأسعار','voice':'الإدخال الصوتي','sec':'الأمان والخصوصية','data':'النسخ الاحتياطي','cat':'التصنيفات','debt':'الديون والحقوق','pe':'المصروف المقدم والمستحق','rcn':'تسويات الأرصدة','rec':'الحركات المتكررة','notes':'المهام والملاحظات'};
 for(final route in routes.entries){home.openDynamic(route.value,()=>List<Widget>.from(home.secondaryPage(route.key)));await tester.pumpAndSettle();expect(tester.takeException(),isNull,reason:route.key);await tester.runAsync(()async{final boundary=tester.renderObject<RenderRepaintBoundary>(find.byKey(const Key('frame')));final image=await boundary.toImage(pixelRatio:1),data=await image.toByteData(format:ui.ImageByteFormat.png);File('../inspection/subpages/native-${route.key}.png').writeAsBytesSync(data!.buffer.asUint8List());image.dispose();});Navigator.of(tester.element(find.byType(Scaffold).last)).pop();await tester.pumpAndSettle();}
 expect(storage.saved['tx'].length,wallet.transactions.length);expect(storage.saved['accs'].length,wallet.accounts.length);await tester.pumpWidget(const SizedBox());await tester.pumpAndSettle();
});}
