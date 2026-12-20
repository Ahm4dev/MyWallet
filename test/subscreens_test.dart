import 'dart:io';import 'dart:convert';
import 'package:material_ui/material_ui.dart';import 'package:flutter/services.dart';import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/engine.dart';import 'package:mywallet_flutter/main.dart';import 'package:mywallet_flutter/reference_ui.dart';
import 'reference_ui_test.dart' show ReferenceMemoryStorage;
void main(){testWidgets('More domain screens and settings render and return without losing wallet data',(tester)async{
 await tester.binding.setSurfaceSize(const Size(393,852));walletClock=()=>DateTime(2026,12,9,12);
 final input=jsonDecode(File('test/mutation_parity_fixtures.json').readAsStringSync())['cases'][0]['input'],wallet=Wallet.decode(Map<String,dynamic>.from(input));wallet.s['setup']=1;wallet.s['theme']='light';wallet.s['lang']='ar';
 final font=FontLoader('Cairo')..addFont(rootBundle.load('assets/Cairo-400.ttf'))..addFont(rootBundle.load('assets/Cairo-700.ttf'));await tester.runAsync(()=>font.load());
 final storage=ReferenceMemoryStorage(wallet);
 await tester.pumpWidget(WalletApp(storageOverride:storage,testMode:true));await tester.pumpAndSettle();
 tester.widget<ReferenceNavigation>(find.byType(ReferenceNavigation)).onChanged(5);await tester.pumpAndSettle();
 for(final label in ['المقدم والمستحق','الحقوق والالتزامات','تسويات الأرصدة','الحركات المتكررة','المهام والملاحظات','اللغة والمظهر','النسخ الاحتياطي']){
   final link=find.text(label).first;await tester.ensureVisible(link);await tester.tap(link);await tester.pumpAndSettle();expect(tester.takeException(),isNull,reason:label);
   if(label=='المهام والملاحظات'){await tester.tap(find.text('📝 الملاحظات'));await tester.pumpAndSettle();expect(tester.takeException(),isNull);}
   Navigator.of(tester.element(find.byType(Scaffold).last)).pop();await tester.pumpAndSettle();
 }
 expect(storage.saved['accs'].length,wallet.accounts.length);expect(storage.saved['tx'].length,wallet.transactions.length);expect(tester.takeException(),isNull);
 await tester.pumpWidget(const SizedBox());await tester.pumpAndSettle();
});}
