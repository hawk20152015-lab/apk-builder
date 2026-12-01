-- ==========================================================
--  اختبرني — تحديث السيرفر v2 (لوحة التحكم، المفاتيح، الحدود،
--  المزامنة، بنك الأسئلة، البلاغات)  © عمر كريم
--  يُشغَّل بعد supabase_setup.sql — آمن للتشغيل أكثر من مرة
-- ==========================================================

-- ---------- المدراء (بالبريد الإلكتروني المؤكَّد) ----------
create table if not exists private.admins (email text primary key);
alter table private.admins enable row level security;
insert into private.admins (email) values ('hawk.20152015@gmail.com') on conflict do nothing;

create or replace function public.is_admin()
returns boolean language sql stable security definer
set search_path = public, private
as $$
  select exists (
    select 1 from auth.users u
    join private.admins a on lower(a.email) = lower(u.email)
    where u.id = auth.uid() and u.email_confirmed_at is not null);
$$;
revoke all on function public.is_admin() from public, anon;
grant execute on function public.is_admin() to authenticated;

-- ---------- الإعدادات السرية (مفاتيح الذكاء الاصطناعي) ----------
create table if not exists private.config (key text primary key, value text not null default '');
alter table private.config enable row level security;
insert into private.config (key, value) values
  ('ai_provider', 'gemini'),
  ('gemini_key', ''),
  ('gemini_model', 'gemini-3.5-flash-lite'),
  ('claude_key', ''),
  ('claude_model', 'claude-haiku-5-5'),
  ('announce', '')
on conflict (key) do nothing;

-- ---------- الباقات وحدودها (تعدَّل من اللوحة) ----------
create table if not exists public.plans (
  key     text primary key,
  name    text not null,
  price   int  not null default 0,
  daily   int  not null default 2,
  monthly int  not null default 5,
  sort    int  not null default 0
);
insert into public.plans (key, name, price, daily, monthly, sort) values
  ('free', 'مجانية', 0, 2, 5, 0),
  ('student', 'طالب', 3000, 8, 60, 1),
  ('plus', 'بلس', 5000, 15, 120, 2),
  ('teacher', 'مدرّس', 12000, 30, 300, 3)
on conflict (key) do nothing;
alter table public.plans enable row level security;
drop policy if exists "plans read" on public.plans;
create policy "plans read" on public.plans for select to authenticated using (true);
drop policy if exists "plans admin" on public.plans;
create policy "plans admin" on public.plans for all to authenticated using (public.is_admin()) with check (public.is_admin());

-- ---------- الاستهلاك اليومي ----------
create table if not exists public.usage (
  user_id uuid not null references public.profiles(id) on delete cascade,
  day     date not null default current_date,
  n       int  not null default 0,
  primary key (user_id, day)
);
alter table public.usage enable row level security;
drop policy if exists "own usage" on public.usage;
create policy "own usage" on public.usage for select to authenticated using (auth.uid() = user_id or public.is_admin());

-- ---------- مزامنة بيانات الطالب ----------
create table if not exists public.user_data (
  user_id    uuid primary key references auth.users on delete cascade,
  data       jsonb not null,
  device     text,
  updated_at timestamptz not null default now()
);
alter table public.user_data enable row level security;
drop policy if exists "own data read" on public.user_data;
create policy "own data read" on public.user_data for select to authenticated using (auth.uid() = user_id);
drop policy if exists "own data insert" on public.user_data;
create policy "own data insert" on public.user_data for insert to authenticated with check (auth.uid() = user_id);
drop policy if exists "own data update" on public.user_data;
create policy "own data update" on public.user_data for update to authenticated using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- ---------- بلاغات الأخطاء في الأسئلة ----------
create table if not exists public.question_reports (
  id         bigint generated always as identity primary key,
  user_id    uuid default auth.uid() references auth.users on delete set null,
  subject    text,
  source     text,
  question   jsonb not null,
  reason     text,
  note       text,
  status     text not null default 'open',
  created_at timestamptz not null default now()
);
alter table public.question_reports enable row level security;
drop policy if exists "report insert" on public.question_reports;
create policy "report insert" on public.question_reports for insert to authenticated with check (auth.uid() = user_id);
drop policy if exists "report admin" on public.question_reports;
create policy "report admin" on public.question_reports for all to authenticated using (public.is_admin()) with check (public.is_admin());

-- ---------- بنك الأسئلة الوزارية ----------
create table if not exists public.bank_questions (
  id         bigint generated always as identity primary key,
  stage      text not null,
  subject    text not null,
  chapter    text not null default '',
  year       int,
  round      text not null default '',
  question   jsonb not null,
  created_at timestamptz not null default now()
);
create index if not exists bank_stage_subject on public.bank_questions (stage, subject);
alter table public.bank_questions enable row level security;
drop policy if exists "bank read" on public.bank_questions;
create policy "bank read" on public.bank_questions for select to authenticated using (true);
drop policy if exists "bank admin" on public.bank_questions;
create policy "bank admin" on public.bank_questions for all to authenticated using (public.is_admin()) with check (public.is_admin());

-- ---------- صلاحيات المدير على الحسابات والأجهزة ----------
drop policy if exists "admin profiles" on public.profiles;
create policy "admin profiles" on public.profiles for all to authenticated using (public.is_admin()) with check (public.is_admin());
drop policy if exists "admin devices" on public.devices;
create policy "admin devices" on public.devices for all to authenticated using (public.is_admin()) with check (public.is_admin());

grant select on public.plans, public.bank_questions, public.usage to authenticated;
grant select, insert, update on public.user_data to authenticated;
grant insert on public.question_reports to authenticated;
grant select, update, delete on public.profiles, public.devices to authenticated;
grant insert, update, delete on public.plans, public.bank_questions to authenticated;
grant select, update, delete on public.question_reports to authenticated;

-- ---------- خطة المستخدم الحالية (مع الانتهاء التلقائي) ----------
create or replace function private.current_plan(p_id uuid)
returns text language plpgsql security definer set search_path = public as $$
declare r profiles;
begin
  select * into r from profiles where id = p_id;
  if r.id is null then return null; end if;
  if r.plan <> 'free' and r.plan_expires is not null and r.plan_expires < now() then
    update profiles set plan = 'free' where id = r.id;
    return 'free';
  end if;
  return r.plan;
end $$;

-- ---------- إعدادات التطبيق للطالب (المفتاح + حدود باقته) ----------
create or replace function public.get_app_config()
returns json language plpgsql security definer
set search_path = public, private
as $$
declare v_status text; v_plan text; p plans; v_day int; v_month int; v_prov text;
begin
  select status into v_status from profiles where id = auth.uid();
  if v_status is null or v_status <> 'active' then return null; end if;
  v_plan := private.current_plan(auth.uid());
  select * into p from plans where key = v_plan;
  if p.key is null then select * into p from plans where key = 'free'; end if;
  select coalesce(sum(n) filter (where day = current_date), 0),
         coalesce(sum(n) filter (where day >= date_trunc('month', current_date)), 0)
    into v_day, v_month from usage where user_id = auth.uid();
  select value into v_prov from private.config where key = 'ai_provider';
  return json_build_object(
    'provider', v_prov,
    'key',   (select value from private.config where key = case when v_prov = 'claude' then 'claude_key' else 'gemini_key' end),
    'model', (select value from private.config where key = case when v_prov = 'claude' then 'claude_model' else 'gemini_model' end),
    'plan', p.key, 'plan_name', p.name, 'daily', p.daily, 'monthly', p.monthly,
    'used_day', v_day, 'used_month', v_month,
    'announce', (select value from private.config where key = 'announce'));
end $$;

-- ---------- تسجيل عملية ذكاء اصطناعي مع فحص الحد ----------
create or replace function public.consume_ai()
returns json language plpgsql security definer
set search_path = public, private
as $$
declare v_status text; v_plan text; p plans; v_day int; v_month int;
begin
  select status into v_status from profiles where id = auth.uid();
  if v_status is null then return json_build_object('ok', false, 'reason', 'no_profile'); end if;
  if v_status <> 'active' then return json_build_object('ok', false, 'reason', 'banned'); end if;
  v_plan := private.current_plan(auth.uid());
  select * into p from plans where key = v_plan;
  if p.key is null then select * into p from plans where key = 'free'; end if;
  select coalesce(sum(n) filter (where day = current_date), 0),
         coalesce(sum(n) filter (where day >= date_trunc('month', current_date)), 0)
    into v_day, v_month from usage where user_id = auth.uid();
  if v_month >= p.monthly then return json_build_object('ok', false, 'reason', 'month', 'used_day', v_day, 'used_month', v_month, 'daily', p.daily, 'monthly', p.monthly); end if;
  if v_day >= p.daily then return json_build_object('ok', false, 'reason', 'day', 'used_day', v_day, 'used_month', v_month, 'daily', p.daily, 'monthly', p.monthly); end if;
  insert into usage (user_id, day, n) values (auth.uid(), current_date, 1)
  on conflict (user_id, day) do update set n = usage.n + 1;
  return json_build_object('ok', true, 'used_day', v_day + 1, 'used_month', v_month + 1, 'daily', p.daily, 'monthly', p.monthly);
end $$;

-- ---------- أدوات المدير ----------
create or replace function public.admin_get_config()
returns json language plpgsql security definer set search_path = public, private as $$
begin
  if not public.is_admin() then raise exception 'not_admin'; end if;
  return (select json_object_agg(key, value) from private.config);
end $$;

create or replace function public.admin_set_config(p_key text, p_value text)
returns void language plpgsql security definer set search_path = public, private as $$
begin
  if not public.is_admin() then raise exception 'not_admin'; end if;
  insert into private.config (key, value) values (p_key, coalesce(p_value, ''))
  on conflict (key) do update set value = excluded.value;
end $$;

create or replace function public.admin_stats()
returns json language plpgsql security definer set search_path = public, private as $$
begin
  if not public.is_admin() then raise exception 'not_admin'; end if;
  return json_build_object(
    'users',        (select count(*) from profiles),
    'new_today',    (select count(*) from profiles where created_at >= current_date),
    'new_week',     (select count(*) from profiles where created_at >= current_date - 7),
    'paid',         (select count(*) from profiles where plan <> 'free' and (plan_expires is null or plan_expires > now())),
    'banned',       (select count(*) from profiles where status = 'banned'),
    'expiring',     (select count(*) from profiles where plan <> 'free' and plan_expires between now() and now() + interval '3 days'),
    'ai_today',     (select coalesce(sum(n), 0) from usage where day = current_date),
    'ai_month',     (select coalesce(sum(n), 0) from usage where day >= date_trunc('month', current_date)),
    'active_today', (select count(*) from usage where day = current_date),
    'reports_open', (select count(*) from question_reports where status = 'open'),
    'bank',         (select count(*) from bank_questions),
    'by_plan',      (select json_object_agg(plan, c) from (select plan, count(*) c from profiles group by plan) x),
    'daily',        (select json_agg(json_build_object('day', d, 'n', coalesce(n, 0)) order by d)
                     from (select g::date d from generate_series(current_date - 13, current_date, '1 day') g) days
                     left join (select day, sum(n) n from usage group by day) u on u.day = days.d));
end $$;

create or replace function public.admin_find_nid(p_national_id text)
returns setof public.profiles language plpgsql security definer set search_path = public, private as $$
begin
  if not public.is_admin() then raise exception 'not_admin'; end if;
  return query select * from private.find_by_nid(p_national_id);
end $$;

revoke all on function public.get_app_config() from public, anon;
revoke all on function public.consume_ai() from public, anon;
revoke all on function public.admin_get_config() from public, anon;
revoke all on function public.admin_set_config(text, text) from public, anon;
revoke all on function public.admin_stats() from public, anon;
revoke all on function public.admin_find_nid(text) from public, anon;
grant execute on function public.get_app_config() to authenticated;
grant execute on function public.consume_ai() to authenticated;
grant execute on function public.admin_get_config() to authenticated;
grant execute on function public.admin_set_config(text, text) to authenticated;
grant execute on function public.admin_stats() to authenticated;
grant execute on function public.admin_find_nid(text) to authenticated;
