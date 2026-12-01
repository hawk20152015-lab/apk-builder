-- ==========================================================
--  أوامر المدير — الصق الأمر المطلوب في SQL Editor وغيّر القيم
-- ==========================================================

-- 1) تفعيل باقة لطالب برقم هاتفه (مثال: طالب لمدة 30 يوم)
update public.profiles
set plan = 'student', plan_expires = now() + interval '30 days', note = 'زين كاش — 2026/12'
where phone = '07701234567';

-- 2) تمديد اشتراك شهر إضافي
update public.profiles
set plan_expires = greatest(coalesce(plan_expires, now()), now()) + interval '30 days'
where phone = '07701234567';

-- 3) إرجاع حساب للباقة المجانية
update public.profiles set plan = 'free', plan_expires = null where phone = '07701234567';

-- 4) حظر حساب / فك الحظر
update public.profiles set status = 'banned' where phone = '07701234567';
update public.profiles set status = 'active' where phone = '07701234567';

-- 5) طالب غيّر هاتفه: حذف أجهزته القديمة ليدخل من الجديد
delete from public.devices where user_id = (select id from public.profiles where phone = '07701234567');

-- 6) السماح لحساب بعدد أجهزة أكبر
update public.profiles set max_devices = 3 where phone = '07701234567';

-- 7) البحث عن صاحب بطاقة وطنية (رقم كامل)
select * from private.find_by_nid('199012345678');

-- 8) قائمة المشتركين الفعالين وتواريخ الانتهاء
select full_name, phone, plan, plan_expires, note
from public.profiles where plan <> 'free' order by plan_expires;

-- 9) اشتراكات تنتهي خلال 3 أيام (للتذكير)
select full_name, phone, plan_expires from public.profiles
where plan <> 'free' and plan_expires between now() and now() + interval '3 days';

-- 10) حسابات تدخل من أجهزة كثيرة (اشتباه مشاركة)
select p.full_name, p.phone, count(d.*) as devices
from public.profiles p join public.devices d on d.user_id = p.id
group by p.id having count(d.*) >= 2 order by devices desc;

-- 11) إحصائية سريعة
select plan, count(*) from public.profiles group by plan;
