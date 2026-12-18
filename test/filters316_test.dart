import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/main.dart';
import 'package:mywallet_flutter/transaction_filters.dart';
import 'package:mywallet_flutter/reference_ui.dart';
import 'reference_ui_test.dart' show ReferenceMemoryStorage;

void main(){
 testWidgets('Transaction categories all build in the parent scroll without a nested viewport',(t)async{
  final w=Wallet();w.s['cat']=[for(var i=0;i<35;i++){'n':'تصنيف $i','en':'Category $i','t':i.isEven?'out':'in','i':'📦'}];
  await t.pumpWidget(MaterialApp(home:Scaffold(body:TransactionFilters(wallet:w,initial:{},english:false,type:'all',baseSymbol:r'$',categoryName:(s)=>s,calculator:(s)async=>s))));await t.pumpAndSettle();
  expect(find.byType(SingleChildScrollView),findsOneWidget);
  for(var i=0;i<35;i++)expect(find.text('تصنيف $i'),findsOneWidget);
  expect(t.takeException(),isNull);
  await t.pumpWidget(const SizedBox());await t.pumpAndSettle();
 });
 testWidgets('Report account and category chips carry their corresponding icons',(t)async{
  final w=Wallet();w.s['setup']=1;w.s['live']=0;w.s['accs']=[{'id':'bank','name':'NBK','type':'bank','cur':'USD','open':0,'ic':'bank:nbk'}];
  w.s['cat']=[{'n':'اختبار','en':'Test','t':'out','i':'🏠'}];
  await t.pumpWidget(WalletApp(storageOverride:ReferenceMemoryStorage(w),testMode:true));await t.pumpAndSettle();final dynamic home=t.state(find.byType(WalletHome));
  showModalBottomSheet(context:t.element(find.byType(Scaffold)),isScrollControlled:true,builder:(_)=>SingleChildScrollView(child:home.reportFilterCard()));await t.pumpAndSettle();
  for(final label in ['NBK','اختبار']){final chip=t.widget<ReferenceChoice>(find.ancestor(of:find.text(label),matching:find.byType(ReferenceChoice)));expect(chip.leading,isNotNull,reason:label);expect(chip.minHeight,44);}
  expect(t.takeException(),isNull);
  await t.pumpWidget(const SizedBox());await t.pumpAndSettle();
 });
}
