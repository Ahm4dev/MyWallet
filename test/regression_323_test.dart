import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet_flutter/number_pad.dart';
import 'package:mywallet_flutter/reference_forms.dart';
import 'package:mywallet_flutter/scrolling_page.dart';

void main() {
  test('integral amounts have no fractional suffix, fractions survive', () {
    expect(evaluateEntryNumber('100.0'), '100');
    expect(evaluateEntryNumber('0.0'), '0');
    expect(evaluateEntryNumber('100.25'), '100.25');
    expect(evaluateEntryNumber('-10.0'), '-10');
    expect(evaluateEntryNumber('0.125'), '0.125');
    expect(formatEntryValue('0.123456789123'), '0.123456789123');
    expect(formatEntryValue('100.000'), '100');
    expect(formatEntryValue('123.4500'), '123.45');
  });

  testWidgets('Android back returns to home before exiting the root',
      (tester) async {
    int page = 1;
    late StateSetter update;
    await tester
        .pumpWidget(MaterialApp(home: StatefulBuilder(builder: (context, set) {
      update = set;
      return ScrollingPageScaffold(
        appBar: AppBar(title: Text('Page $page')),
        onBack: page == 0 ? null : () => update(() => page = 0),
        children: const [Text('content')],
      );
    })));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(page, 0);
    expect(
        tester
            .widget<PopScope>(find.byWidgetPredicate((w) => w is PopScope))
            .canPop,
        isTrue);
  });

  testWidgets('captions and note hint are separate from entered text',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
          body: Builder(
              builder: (context) => Column(children: [
                    entryRow(context, 'الاحتساب', const Text('الشهر الحالي')),
                    entryRow(
                        context,
                        'الملاحظة',
                        TextField(
                            decoration: entryDecoration(context,
                                hint: 'ملاحظة (اختياري)'))),
                  ]))),
    )));
    final label = tester.widget<Text>(find.text('الاحتساب'));
    expect(label.maxLines, 1);
    expect(label.softWrap, isFalse);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.decoration!.hintStyle!.fontWeight, FontWeight.w400);
    expect(field.decoration!.hintStyle!.color!.a, lessThan(.6));
    expect(tester.takeException(), isNull);
  });
}
