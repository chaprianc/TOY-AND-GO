-- ============================================================
-- TOY-AND-GO — סכמה והרשאות (RLS)
-- הרץ את כל הקובץ ב־Supabase: SQL Editor -> New query -> Run
-- לפני ההרצה: החלף את YOUR_ADMIN_EMAIL למטה במייל המנהל שלך
-- (אותו מייל שתיצור ב־Authentication -> Users).
-- ============================================================

create extension if not exists pgcrypto;

-- ---------- טבלת צעצועים ----------
create table if not exists public.toys (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 2 and 80),
  category text not null default 'אחר',
  age_min int check (age_min between 0 and 18),
  age_max int check (age_max between 0 and 99),
  condition text check (condition in ('כמו חדש','טוב מאוד','טוב','עם סימני שימוש')),
  price numeric not null check (price >= 0 and price <= 10000),
  city text not null check (char_length(city) between 2 and 40),
  phone text not null check (phone ~ '^0[0-9]{8,9}$'),
  image_url text,
  image_urls text[] not null default '{}',
  status text not null default 'pending'
    check (status in ('pending','approved','sold','rejected')),
  -- גיבוב SHA-256 של טוקן הניהול של המוכר (הטוקן עצמו לא נשמר)
  manage_token_hash text check (manage_token_hash ~ '^[0-9a-f]{64}$'),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default (now() + interval '30 days'),
  approved_at timestamptz
);

-- ---------- דיווחים ----------
create table if not exists public.reports (
  id bigint generated always as identity primary key,
  toy_id uuid not null references public.toys(id) on delete cascade,
  reason text not null check (char_length(reason) between 2 and 200),
  resolved boolean not null default false,
  created_at timestamptz not null default now()
);

-- ---------- מנהלים ----------
create table if not exists public.admin_users (
  email text primary key
);
-- החלף במייל שלך:
insert into public.admin_users (email) values ('YOUR_ADMIN_EMAIL')
on conflict (email) do nothing;

create or replace function public.is_admin()
returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (
    select 1 from public.admin_users
    where email = (auth.jwt() ->> 'email')
  );
$$;

-- ---------- RLS ----------
alter table public.toys enable row level security;
alter table public.reports enable row level security;
alter table public.admin_users enable row level security;

-- אין לציבור SELECT ישיר על toys (כדי שהטלפון לא ידלוף).
-- הציבור קורא רק מהתצוגה toys_public למטה, בלי טלפון ובלי טוקן.
drop policy if exists toys_public_insert on public.toys;
create policy toys_public_insert on public.toys
  for insert to anon, authenticated
  with check (
    status = 'pending'
    and expires_at <= now() + interval '31 days'
    and array_length(image_urls, 1) <= 3
  );

drop policy if exists toys_admin_all on public.toys;
create policy toys_admin_all on public.toys
  for all to authenticated
  using (public.is_admin())
  with check (public.is_admin());

drop policy if exists reports_public_insert on public.reports;
create policy reports_public_insert on public.reports
  for insert to anon, authenticated
  with check (resolved = false);

drop policy if exists reports_admin_all on public.reports;
create policy reports_admin_all on public.reports
  for all to authenticated
  using (public.is_admin())
  with check (public.is_admin());

drop policy if exists admin_users_self_read on public.admin_users;
create policy admin_users_self_read on public.admin_users
  for select to authenticated
  using (email = (auth.jwt() ->> 'email'));

-- ---------- תצוגה ציבורית: רק מאושר, לא פג, בלי טלפון ----------
create or replace view public.toys_public as
  select id, name, category, age_min, age_max, condition, price, city,
         image_url, image_urls, created_at, expires_at
  from public.toys
  where status = 'approved' and expires_at > now();

grant select on public.toys_public to anon, authenticated;

-- ---------- חשיפת טלפון רק בלחיצה מפורשת, רק למודעה מאושרת ----------
create or replace function public.get_toy_phone(p_id uuid)
returns text
language sql stable security definer set search_path = public
as $$
  select phone from public.toys
  where id = p_id and status = 'approved' and expires_at > now();
$$;
grant execute on function public.get_toy_phone(uuid) to anon, authenticated;

-- ---------- ניהול מוכר בלי חשבון: קישור פרטי עם טוקן ----------
create or replace function public.mark_toy_sold(p_id uuid, p_token text)
returns boolean
language plpgsql security definer set search_path = public
as $$
declare n int;
begin
  update public.toys set status = 'sold'
  where id = p_id
    and manage_token_hash = encode(digest(p_token, 'sha256'), 'hex')
    and status in ('pending','approved');
  get diagnostics n = row_count;
  return n > 0;
end;
$$;

create or replace function public.delete_own_toy(p_id uuid, p_token text)
returns boolean
language plpgsql security definer set search_path = public
as $$
declare n int;
begin
  delete from public.toys
  where id = p_id
    and manage_token_hash = encode(digest(p_token, 'sha256'), 'hex');
  get diagnostics n = row_count;
  return n > 0;
end;
$$;

grant execute on function public.mark_toy_sold(uuid, text) to anon, authenticated;
grant execute on function public.delete_own_toy(uuid, text) to anon, authenticated;

-- ---------- אחסון תמונות ----------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('images', 'images', true, 5242880, array['image/jpeg','image/png','image/webp'])
on conflict (id) do update
  set public = true,
      file_size_limit = 5242880,
      allowed_mime_types = array['image/jpeg','image/png','image/webp'];

drop policy if exists images_public_read on storage.objects;
create policy images_public_read on storage.objects
  for select to anon, authenticated
  using (bucket_id = 'images');

-- העלאה ציבורית (המודעה עצמה ממתינה לאישור מנהל לפני פרסום)
drop policy if exists images_public_upload on storage.objects;
create policy images_public_upload on storage.objects
  for insert to anon, authenticated
  with check (bucket_id = 'images');

drop policy if exists images_admin_delete on storage.objects;
create policy images_admin_delete on storage.objects
  for delete to authenticated
  using (bucket_id = 'images' and public.is_admin());

-- ---------- ניקוי אופציונלי של מודעות פגות ----------
-- המודעות מוסתרות אוטומטית אחרי 30 יום (expires_at בתצוגה).
-- למחיקה פיזית, הפעל pg_cron ב־Database -> Extensions והרץ:
-- select cron.schedule('expire-toys', '0 3 * * *',
--   $$delete from public.toys where expires_at < now() - interval '7 days'$$);
