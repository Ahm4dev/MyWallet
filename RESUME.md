# استئناف العمل

الإصدار 3.1.214+507. المصدر والاختبارات موجودة في هذه الحزمة. التغييرات في RELEASE_NOTES_AR.md ونتائج التحقق في VALIDATION_AR.md. التوقيع ومعرف التطبيق لم يتغيرا. 

أهم الملفات في هذا الإصدار:
- services.dart: التخزين المشفر، وتسلسل الحفظ، والنسخة السابقة، وفحص أسعار العملات.
- main.dart: حالة الشاشة الرئيسية وقائمة انتظار التعديلات والنماذج. صفحاتها في ملفات `part` مستقلة: home_page.dart وtransactions_page.dart وaccounts_pages.dart وgoals_gold_pages.dart وbudget_report_pages.dart وsecondary_pages.dart.
- app_shell.dart: التشغيل والتخزين والقفل وشاشة الاستعادة.
- backup_crypto.dart وbackup_password_ui.dart: تشفير النسخ الاحتياطية بكلمة مرور.
- transaction_editor.dart: الاستهلاك من المصروف المقدم.
- zakat.dart وzakat_page.dart وzakat_history.dart: زكاة المال والذهب. flow_series.dart: أرقام رسم الإيرادات والمصروفات.
- secondary_pages.dart: أرشيف المصروفات المقدمة والمستحقة.
- MainActivity.kt: مفتاح Android Keystore.

اختبارات هذا الإصدار في test/release3100_test.dart وtest/review_random_test.dart. أدوات المقارنة مع JavaScript الأصلي في tool/*_parity.dart (تعمل بتوقيت UTC+3 تلقائيًا).

يحتاج البناء إلى Flutter 3.50.3 (Dart 3.14.3) وJDK 25 الكامل وAndroid SDK 37.2 (compileSdk 37.2 وtargetSdk 36). الأدوات: Gradle 9.6.1 وAndroid Gradle Plugin 9.4.1 وKotlin 2.4.20، وهي أحدث ما يدعمه Flutter 3.50. أقل إصدار Android مدعوم: 7.0 (API 24).
