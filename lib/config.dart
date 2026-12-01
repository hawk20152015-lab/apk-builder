// إعدادات السيرفر (Supabase).
// اتركها فارغة لتشغيل التطبيق بدون تسجيل دخول (وضع محلي للتجربة).
// بعد إنشاء مشروعك في supabase.com: Project Settings → API
//   supabaseUrl  = Project URL
//   supabaseKey  = Publishable key (أو anon public key) — آمن وضعه داخل التطبيق
const supabaseUrl = '';
const supabaseKey = '';

bool get cloudEnabled => supabaseUrl.isNotEmpty && supabaseKey.isNotEmpty;
