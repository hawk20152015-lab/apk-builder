# اختبرني 3.0 (Flutter) — © عمر كريم

## طريقة البناء عبر GitHub Actions
1. أنشئ مستودعاً جديداً على GitHub وارفع كل الملفات (مجلد lib و assets و pubspec.yaml و analysis_options.yaml).
2. ملف `build.yml` موجود في الجذر: من تبويب Actions اختر "set up a workflow yourself" والصق محتواه (أو ارفع المجلد المخفي .github كما هو).
3. شغّل الـ workflow، وبعد انتهائه حمّل `ikhtabirni-apk` من قسم Artifacts.
   - استخدم ملف `app-arm64-v8a-release.apk` لأغلب الهواتف الحديثة.
4. ملفات أندرويد (android/) تُنشأ تلقائياً داخل الـ workflow، فلا تحتاج لرفعها.

## ملاحظة
إذا فشل البناء أرسل صورة أو نص الخطأ من خطوة "Analyze" أو "Build APK".
