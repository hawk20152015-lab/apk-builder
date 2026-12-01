-- ==========================================================
--  اختبرني — إعداد السيرفر (Supabase)  © عمر كريم
--  الصق هذا الملف كاملاً في: Supabase → SQL Editor → Run
-- ==========================================================

create extension if not exists pgcrypto with schema extensions;

-- ---------- مكان سري لا يصل إليه التطبيق ----------
create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

create table if not exists private.secrets (
  key   text primary key,
  value text not null
);
-- مفتاح سري عشوائي لتشفير رقم البطاقة الوطنية (يُنشأ مرة واحدة)
insert into private.secrets (key, value)
values ('nid_pepper', encode(extensions.gen_random_bytes(32), 'hex'))
on conflict (key) do nothing;

-- ---------- الحسابات ----------
create table if not exists public.profiles (
  id           uuid primary key references auth.users on delete cascade,
  full_name    text not null,
  phone        text unique,
  email        text,
  nid_hash     text unique not null,      -- بصمة مشفرة للبطاقة، وليس الرقم نفسه
  nid_last4    text,                      -- آخر 4 أرقام فقط للبحث اليدوي
  plan         text not null default 'free',   -- free | student | plus | teacher
  plan_expires timestamptz,
  status       text not null default 'active', -- active | banned
  max_devices  int  not null default 2,
  note         text,                      -- ملاحظات المدير (طريقة الدفع، الوكيل...)
  created_at   timestamptz not null default now()
);

create table if not exists public.devices (
  user_id    uuid not null references public.profiles(id) on delete cascade,
  device_id  text not null,
  model      text,
  first_seen timestamptz not null default now(),
  last_seen  timestamptz not null default now(),
  primary key (user_id, device_id)
);

alter table public.profiles enable row level security;
alter table public.devices  enable row level security;

drop policy if exists "own profile" on public.profiles;
create policy "own profile" on public.profiles for select using (auth.uid() = id);
drop policy if exists "own devices" on public.devices;
create policy "own devices" on public.devices for select using (auth.uid() = user_id);
-- لا توجد صلاحيات كتابة للتطبيق: كل الكتابة عبر الدوال التالية فقط

-- ---------- تسجيل الجهاز ----------
create or replace function public.touch_device(p_device_id text, p_model text)
returns text
language plpgsql security definer
set search_path = public
as $$
declare v_status text; v_max int; v_count int;
begin
  if auth.uid() is null then return 'not_authenticated'; end if;
  select status, max_devices into v_status, v_max from profiles where id = auth.uid();
  if v_status is null then return 'no_profile'; end if;
  if v_status = 'banned' then return 'banned'; end if;
  if exists (select 1 from devices where user_id = auth.uid() and device_id = p_device_id) then
    update devices set last_seen = now(), model = coalesce(p_model, model)
     where user_id = auth.uid() and device_id = p_device_id;
    return 'ok';
  end if;
  select count(*) into v_count from devices where user_id = auth.uid();
  if v_count >= v_max then return 'device_limit'; end if;
  insert into devices (user_id, device_id, model) values (auth.uid(), p_device_id, p_model);
  return 'ok';
end $$;

-- ---------- إنشاء الحساب مع منع تكرار البطاقة والهاتف ----------
create or replace function public.register_account(
  p_full_name text, p_phone text, p_national_id text, p_device_id text, p_model text)
returns text
language plpgsql security definer
set search_path = public, private, extensions
as $$
declare v_pepper text; v_hash text;
begin
  if auth.uid() is null then return 'not_authenticated'; end if;
  if exists (select 1 from profiles where id = auth.uid()) then
    return public.touch_device(p_device_id, p_model);
  end if;
  if p_national_id !~ '^[0-9]{12}$' then return 'nid_invalid'; end if;
  if p_phone !~ '^07[0-9]{9}$' then return 'phone_invalid'; end if;

  select value into v_pepper from private.secrets where key = 'nid_pepper';
  v_hash := encode(extensions.hmac(p_national_id, v_pepper, 'sha256'), 'hex');

  if exists (select 1 from profiles where nid_hash = v_hash) then return 'nid_taken'; end if;
  if exists (select 1 from profiles where phone = p_phone) then return 'phone_taken'; end if;

  insert into profiles (id, full_name, phone, email, nid_hash, nid_last4)
  values (auth.uid(), trim(p_full_name), p_phone,
          (select email from auth.users where id = auth.uid()),
          v_hash, right(p_national_id, 4));
  insert into devices (user_id, device_id, model) values (auth.uid(), p_device_id, p_model);
  return 'ok';
end $$;

-- ---------- قراءة الحساب (مع إنهاء الاشتراك المنتهي تلقائياً) ----------
create or replace function public.my_profile()
returns json
language plpgsql security definer
set search_path = public
as $$
declare r profiles;
begin
  select * into r from profiles where id = auth.uid();
  if r.id is null then return null; end if;
  if r.plan <> 'free' and r.plan_expires is not null and r.plan_expires < now() then
    update profiles set plan = 'free' where id = r.id;
    r.plan := 'free';
  end if;
  return json_build_object(
    'full_name', r.full_name, 'phone', r.phone, 'email', r.email,
    'plan', r.plan, 'plan_expires', r.plan_expires, 'status', r.status,
    'nid_last4', r.nid_last4);
end $$;

revoke all on function public.register_account(text,text,text,text,text) from public, anon;
revoke all on function public.touch_device(text,text) from public, anon;
revoke all on function public.my_profile() from public, anon;
grant execute on function public.register_account(text,text,text,text,text) to authenticated;
grant execute on function public.touch_device(text,text) to authenticated;
grant execute on function public.my_profile() to authenticated;

-- ---------- أداة المدير: البحث عن حساب ببطاقة وطنية كاملة ----------
-- (تُستخدم من SQL Editor فقط، لا يستطيع التطبيق استدعاءها)
create or replace function private.find_by_nid(p_national_id text)
returns setof public.profiles
language sql security definer
set search_path = public, private, extensions
as $$
  select p.* from public.profiles p
  where p.nid_hash = encode(extensions.hmac(p_national_id,
        (select value from private.secrets where key = 'nid_pepper'), 'sha256'), 'hex');
$$;
