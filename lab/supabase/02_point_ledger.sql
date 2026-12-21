-- =====================================================================
-- ขั้นที่ 2: สมุดบัญชีแต้ม (แต้มจิตอาสา/รางวัล) — รันหลังไฟล์ 01
-- หลัก: ไม่มีช่อง "ยอดคงเหลือ" ให้แก้ ยอด = ผลรวมของทุกรายการในสมุด
--       เพิ่ม/หักแต้มได้ผ่านฟังก์ชันที่เช็กสิทธิ์เท่านั้น และแก้/ลบรายการเก่าไม่ได้
-- =====================================================================

create table if not exists public.point_ledger (
  id          bigint generated always as identity primary key,
  student_id  uuid not null references public.profiles(id) on delete cascade,
  amount      int  not null check (amount <> 0 and amount between -100 and 100),
  kind        text not null check (kind in ('volunteer','reward','spend','adjust')),
  reason      text not null check (length(trim(reason)) between 1 and 200),
  created_by  uuid not null references public.profiles(id),
  created_at  timestamptz not null default now()
);
create index if not exists point_ledger_student_idx on public.point_ledger(student_id);
alter table public.point_ledger enable row level security;

revoke all on public.point_ledger from anon, authenticated;
grant select on public.point_ledger to authenticated;   -- อ่านได้อย่างเดียว

drop policy if exists ledger_select_own_or_teacher on public.point_ledger;
create policy ledger_select_own_or_teacher
on public.point_ledger for select to authenticated
using (student_id = (select auth.uid()) or (select public.is_teacher()));

-- ---------- ยอดแต้ม (คำนวณสด ไม่มีที่เก็บให้แก้) ----------
create or replace function public.point_balance(p_student uuid default null)
returns int
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_target uuid := coalesce(p_student, auth.uid());
begin
  if v_target <> auth.uid() and not public.is_teacher() then
    raise exception 'ดูแต้มของคนอื่นได้เฉพาะครู';
  end if;
  return coalesce((select sum(amount) from public.point_ledger where student_id = v_target), 0);
end;
$$;
revoke all on function public.point_balance(uuid) from public, anon;
grant execute on function public.point_balance(uuid) to authenticated;

-- ---------- ครูเพิ่ม/หักแต้ม ----------
create or replace function public.teacher_add_points(
  p_student uuid, p_amount int, p_reason text, p_kind text default 'volunteer')
returns int   -- คืนยอดใหม่
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_balance int;
begin
  if not public.is_teacher() then
    raise exception 'เฉพาะครูเท่านั้น';
  end if;
  if p_reason is null or length(trim(p_reason)) = 0 then
    raise exception 'กรุณาใส่เหตุผล เช่น ช่วยงานกีฬาสี';
  end if;
  if length(trim(p_reason)) > 200 then raise exception 'เหตุผลยาวเกิน 200 ตัวอักษร'; end if;
  if p_amount is null or p_amount = 0 or p_amount not between -100 and 100 then
    raise exception 'จำนวนแต้มต้องอยู่ระหว่าง -100 ถึง 100 และไม่เป็น 0';
  end if;
  if p_kind not in ('volunteer','reward','adjust') then
    raise exception 'ประเภทแต้มไม่ถูกต้อง';   -- 'spend' ใช้ได้เฉพาะระบบร้านค้า
  end if;
  if not exists (select 1 from public.profiles where id = p_student and role = 'student') then
    raise exception 'ไม่พบนักเรียนคนนี้';
  end if;

  -- ล็อกแถวนักเรียนคนนี้ไว้ระหว่างคำนวณ กันกดพร้อมกันแล้วยอดเพี้ยน
  perform 1 from public.profiles where id = p_student for update;

  v_balance := coalesce((select sum(amount) from public.point_ledger where student_id = p_student), 0);
  if v_balance + p_amount < 0 then
    raise exception 'หักแต้มเกินยอดที่มี (มี % แต้ม)', v_balance;
  end if;

  insert into public.point_ledger (student_id, amount, kind, reason, created_by)
  values (p_student, p_amount, p_kind, trim(p_reason), auth.uid());

  return v_balance + p_amount;
end;
$$;
revoke all on function public.teacher_add_points(uuid, int, text, text) from public, anon;
grant execute on function public.teacher_add_points(uuid, int, text, text) to authenticated;
