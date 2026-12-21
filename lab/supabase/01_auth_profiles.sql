-- =====================================================================
-- ฟาร์มสัตว์เลี้ยง (ฉบับทดลอง Supabase) — ขั้นที่ 1: ล็อกอิน + profiles + สุ่มไข่
-- วิธีใช้: Supabase Dashboard > SQL Editor > New query > วางทั้งไฟล์ > Run
-- รันซ้ำได้ (ไม่สร้างของซ้ำ)
-- =====================================================================

-- ---------- 1) รายชื่อครู (นักเรียนแก้/อ่านไม่ได้เลย) ----------
create table if not exists public.teacher_emails (
  email text primary key check (email = lower(email))
);
alter table public.teacher_emails enable row level security;
-- ไม่ GRANT ให้ anon/authenticated = หน้าเว็บมองไม่เห็นตารางนี้
-- เพิ่มครูได้ใน SQL Editor เช่น:
--   insert into public.teacher_emails values ('ชื่อครู@warin.ac.th');

-- ---------- 2) profiles ----------
create table if not exists public.profiles (
  id          uuid primary key references auth.users(id) on delete cascade,
  email       text not null unique,
  full_name   text,
  role        text not null default 'student' check (role in ('student','teacher')),
  egg_species int  not null check (egg_species between 1 and 10),  -- 10 สายพันธุ์
  pet_stage   int  not null default 0 check (pet_stage between 0 and 5), -- 0 = ยังเป็นไข่, 1–5 = ขั้นการเติบโต
  created_at  timestamptz not null default now()
);
alter table public.profiles enable row level security;

-- กฎปี 2026: ตารางใหม่ต้อง GRANT เอง ให้เฉพาะ "อ่าน" แก่ผู้ที่ล็อกอินแล้ว
revoke all on public.profiles from anon, authenticated;
grant select on public.profiles to authenticated;

-- ฟังก์ชันเช็กว่าเป็นครูไหม (security definer = อ่านตาราง profiles ได้โดยไม่วนลูป RLS)
create or replace function public.is_teacher()
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from public.profiles p
                 where p.id = auth.uid() and p.role = 'teacher');
$$;
revoke all on function public.is_teacher() from public, anon;
grant execute on function public.is_teacher() to authenticated;

drop policy if exists profiles_select_own_or_teacher on public.profiles;
-- นโยบาย: อ่านของตัวเอง หรือครูอ่านได้ทั้งหมด
create policy profiles_select_own_or_teacher
on public.profiles for select to authenticated
using (id = (select auth.uid()) or (select public.is_teacher()));
-- ไม่มี policy insert/update/delete = หน้าเว็บเขียนตารางนี้ไม่ได้เลย
-- (การเปลี่ยนขั้นสัตว์/ฟักไข่ จะทำผ่านฟังก์ชัน RPC ในขั้นถัดไป)

-- ---------- 3) ด่านกั้น: รับเฉพาะ @warin.ac.th + สร้าง profile + สุ่มไข่ ----------
create or replace function public.handle_new_user()
returns trigger
language plpgsql security definer set search_path = ''
as $$
declare
  v_email text := lower(coalesce(new.email, ''));
begin
  -- ค่า hd ของ Google เป็นแค่คำแนะนำ จึงต้องเช็กที่ฐานข้อมูลอีกชั้น
  if v_email not like '%@warin.ac.th' then
    raise exception 'อนุญาตเฉพาะบัญชี @warin.ac.th';
  end if;

  insert into public.profiles (id, email, full_name, role, egg_species)
  values (
    new.id,
    v_email,
    coalesce(new.raw_user_meta_data->>'full_name', new.raw_user_meta_data->>'name'),
    case when exists (select 1 from public.teacher_emails t where t.email = v_email)
         then 'teacher' else 'student' end,
    1 + floor(random() * 10)::int     -- สุ่มที่เซิร์ฟเวอร์ ไม่ใช่หน้าเว็บ
  );
  return new;
end;
$$;

-- เป็นฟังก์ชันของ trigger เท่านั้น ไม่ให้เรียกผ่าน API
revoke all on function public.handle_new_user() from public, anon, authenticated;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users  -- ถ้าโดเมนผิด error จะยกเลิกการสร้างบัญชีทั้งหมด (ไม่มีบัญชีค้าง)
  for each row execute function public.handle_new_user();
