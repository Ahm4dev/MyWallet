# استئناف العمل

الإصدار 3.0.26+426. المصدر والاختبارات والمرجع الحالي موجودون في هذه الحزمة. راجع RELEASE_NOTES_AR.md وVALIDATION_AR.md، وسجلات verification. التوقيع ومعرف التطبيق محفوظان. محركات الحسابات المالية لم تتغير.

أهم الملفات الحالية: pin_screen.dart، main.dart، reference_forms.dart، entry_sheet.dart، scrolling_page.dart، secondary_pages.dart، services.dart. اختبارات التعديل في test/release326_test.dart (and regression checks in test/release324_test.dart).

يحتاج البناء إلى Flutter 3.24.5 وJDK 17 الكامل وAndroid SDK 35، وقد تتطلب بعض الاعتماديات SDK 34. استخدم CI=true لتجنب كشف بيئة الاستضافة أثناء تهيئة Flutter.
