# بناء MyWallet على GitHub

## ١. رفع المشروع
أنشئ مستودعًا **خاصًا (Private)**، وفك ضغط حزمة المشروع، وارفع **محتويات** المجلد إلى جذر المستودع باستخدام GitHub Desktop أو git.
لا تستخدم السحب والإفلات في المتصفح: قد يُسقط مجلد `.github` المخفي، وله حد لعدد الملفات.

```sh
git init -b main
git add .
git update-index --chmod=+x android/gradlew
git commit -m "MyWallet 3.0.28"
git remote add origin https://github.com/USERNAME/REPO.git
git push -u origin main
```

## ٢. إضافة أسرار التوقيع
من Settings ← Secrets and variables ← Actions ← New repository secret، أضف:

| الاسم | القيمة |
|---|---|
| `KEYSTORE_BASE64` | ملف المفتاح بصيغة Base64 |
| `STORE_PASSWORD` | كلمة مرور المخزن |
| `KEY_PASSWORD` | كلمة مرور المفتاح |

القيم الثلاث جاهزة في حزمة التوقيع الخاصة. **لا ترفع تلك الحزمة إلى المستودع.**

## ٣. البناء
من Actions ← Build Android APK ← Run workflow (ويعمل تلقائيًا مع كل push إلى main أو master).
يعمل أولًا فحص التحليل والاختبارات (`verify`)، ولا يبدأ البناء إلا إذا نجح.
إذا فشل أول تشغيل بسبب عدم إضافة الأسرار بعد، فأضفها ثم أعد التشغيل.
بعد النجاح نزّل `MyWallet-apk` من قسم Artifacts أسفل صفحة التشغيل.

## البناء محليًا
ضع مجلد `signing` من حزمة التوقيع في جذر المشروع، ثم: `python3 tool/build_arm64.py`
بدون مجلد `signing` يتوقف بناء الإصدار برسالة خطأ بدل إنتاج APK غير موقّع.
