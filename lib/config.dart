// إعدادات السيرفر — اختبرني © عمر كريم
// المفتاح العام (publishable) مصمم ليكون داخل التطبيق؛ الحماية عبر RLS في القاعدة.
const supabaseUrl = 'https://fznnpnccdlzldfbtgblc.supabase.co';
const supabaseKey = 'sb_publishable_9MC9JA4k2B5x6Dlnb3WAFg_Oj7xJfDL';
bool get cloudEnabled => supabaseUrl.isNotEmpty && supabaseKey.isNotEmpty;
