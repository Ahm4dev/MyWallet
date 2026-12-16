# استئناف العمل

الإصدار 3.0.50+450. المصدر والاختبارات موجودة في هذه الحزمة. التغييرات في RELEASE_NOTES_AR.md ونتائج التحقق في VALIDATION_AR.md. التوقيع ومعرف التطبيق لم يتغيرا، ومحركات الحسابات المالية لم تتغير.

أهم الملفات في هذا الإصدار:
- services.dart: التخزين المشفر، وتسلسل الحفظ، والنسخة السابقة، وفحص أسعار العملات.
- main.dart: حالة الشاشة الرئيسية وقائمة انتظار التعديلات والنماذج. صفحاتها في ملفات `part` مستقلة: home_page.dart وtransactions_page.dart وaccounts_pages.dart وgoals_gold_pages.dart وbudget_report_pages.dart وsecondary_pages.dart.
- app_shell.dart: التشغيل والتخزين والقفل وشاشة الاستعادة.
- backup_crypto.dart وbackup_password_ui.dart: تشفير النسخ الاحتياطية بكلمة مرور.
- transaction_editor.dart: الاستهلاك من المصروف المقدم.
- secondary_pages.dart: أرشيف المصروفات المقدمة والمستحقة.
- MainActivity.kt: مفتاح Android Keystore.

اختبارات هذا الإصدار في test/release350_test.dart. أدوات المقارنة مع JavaScript الأصلي في tool/*_parity.dart (تعمل بتوقيت UTC+3 تلقائيًا).

يحتاج البناء إلى Flutter 3.24.5 وJDK 17 الكامل وAndroid SDK 35، وقد تتطلب بعض الاعتماديات SDK 34.
