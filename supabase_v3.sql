-- ==========================================================
--  اختبرني — تحديث السيرفر v3: حذف الحساب (متطلب Google Play)  © عمر كريم
-- ==========================================================
create or replace function public.delete_my_account()
returns text language plpgsql security definer
set search_path = public, auth
as $$
declare v uuid := auth.uid();
begin
  if v is null then return 'not_authenticated'; end if;
  delete from public.user_data where user_id = v;
  update public.question_reports set user_id = null where user_id = v;
  delete from public.profiles where id = v;   -- يحذف الأجهزة والاستهلاك تلقائياً
  delete from auth.users where id = v;
  return 'ok';
end $$;
revoke all on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;
