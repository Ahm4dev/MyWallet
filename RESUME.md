# استئناف العمل

الإصدار 3.0.73+473. المصدر والاختبارات موجودة في هذه الحزمة. التغييرات في RELEASE_NOTES_AR.md ونتائج التحقق في VALIDATION_AR.md. التوقيع ومعرف التطبيق لم يتغيرا. هذا الإصدار يحذف ربط أسماء الثيمات القديمة بالثيمات الحالية عند الاستيراد.

أهم الملفات في هذا الإصدار:
- services.dart: التخزين المشفر، وتسلسل الحفظ، والنسخة السابقة، وفحص أسعار العملات.
- main.dart: حالة الشاشة الرئيسية وقائمة انتظار التعديلات والنماذج. صفحاتها في ملفات `part` مستقلة: home_page.dart وtransactions_page.dart وaccounts_pages.dart وgoals_gold_pages.dart وbudget_report_pages.dart وsecondary_pages.dart.
- app_shell.dart: التشغيل والتخزين والقفل وشاشة الاستعادة.
- backup_crypto.dart وbackup_password_ui.dart: تشفير النسخ الاحتياطية بكلمة مرور.
- transaction_editor.dart: الاستهلاك من المصروف المقدم.
- secondary_pages.dart: أرشيف المصروفات المقدمة والمستحقة.
- MainActivity.kt: مفتاح Android Keystore.

اختبارات هذا الإصدار في test/release350_test.dart. أدوات المقارنة مع JavaScript الأصلي في tool/*_parity.dart (تعمل بتوقيت UTC+3 تلقائيًا).

يحتاج البناء إلى Flutter 3.50.3 (Dart 3.14.3) وJDK 25 الكامل وAndroid SDK 37.2 (compileSdk 37.2 وtargetSdk 36). الأدوات: Gradle 9.6.1 وAndroid Gradle Plugin 9.4.1 وKotlin 2.4.20، وهي أحدث ما يدعمه Flutter 3.50. أقل إصدار Android مدعوم: 7.0 (API 24).
