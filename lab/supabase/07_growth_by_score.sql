-- =====================================================================
-- ขั้นที่ 7: สัตว์โตตามคะแนนเรียน — รันหลังไฟล์ 06
-- คะแนนรวม 100 = เกม 70 (ผลรวมคะแนนดีที่สุดของแต่ละด่าน) + สอบ 30 (ครูกรอก)
-- เกณฑ์ (ตั้งต้น, ครูแก้ได้): ขั้น 1 ≥ 0.5 (ได้คะแนนครั้งแรกก็ฟัก) · ขั้น 2 ≥ 20 · ขั้น 3 ≥ 40 · ขั้น 4 ≥ 60 · ขั้น 5 ≥ 80
-- สัตว์โตแล้วไม่ถอยกลับ (ถ้าคะแนนลด ขั้นคงเดิม) · คำนวณที่ฐานข้อมูลอัตโนมัติทุกครั้งที่คะแนนเปลี่ยน
-- =====================================================================

create table if not exists public.growth_thresholds (
  stage     int primary key check (stage between 1 and 5),
  min_score numeric(4,1) not null check (min_score between 0 and 100)
);
alter table public.growth_thresholds enable row level security;
revoke all on public.growth_thresholds from anon, authenticated;
grant select on public.growth_thresholds to authenticated;
drop policy if exists growth_thresholds_read on public.growth_thresholds;
create policy growth_thresholds_read on public.growth_thresholds for select to authenticated using (true);
insert into public.growth_thresholds values (1, 0.5), (2, 20), (3, 40), (4, 60), (5, 80)
on conflict (stage) do nothing;

create table if not exists public.exam_scores (
  student_id uuid primary key references public.profiles(id) on delete cascade,
  score      numeric(4,1) not null check (score between 0 and 30 and score * 2 = trunc(score * 2)),
  updated_by uuid not null references public.profiles(id),
  updated_at timestamptz not null default now()
);
alter table public.exam_scores enable row level security;
revoke all on public.exam_scores from anon, authenticated;   -- อ่าน/เขียนผ่านฟังก์ชันเท่านั้น

-- ---------- คะแนนรวมของนักเรียน ----------
create or replace function public.course_scores(p_student uuid)
returns table (game numeric, exam numeric, total numeric)
language sql stable security definer set search_path = ''
as $$
  with g as (
    select coalesce(sum(best), 0) as game from (
      select max(score) as best from public.level_attempts
      where student_id = p_student group by level_no) b
  ), e as (
    select coalesce((select score from public.exam_scores where student_id = p_student), 0) as exam
  )
  select g.game, e.exam, g.game + e.exam from g, e;
$$;
revoke all on function public.course_scores(uuid) from public, anon, authenticated;

-- ---------- คำนวณขั้นใหม่ (ขึ้นได้อย่างเดียว) ----------
create or replace function public.recompute_stage(p_student uuid)
returns int
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_total numeric;
  v_stage int;
begin
  select total into v_total from public.course_scores(p_student);
  select coalesce(max(stage), 0) into v_stage from public.growth_thresholds where min_score <= v_total;
  update public.profiles set pet_stage = greatest(pet_stage, v_stage)
  where id = p_student and role = 'student'
  returning pet_stage into v_stage;
  return v_stage;
end;
$$;
revoke all on function public.recompute_stage(uuid) from public, anon, authenticated;

-- ทริกเกอร์: ส่งงานด่าน / ครูกรอกคะแนนสอบ → คำนวณขั้นใหม่ทันที
create or replace function public.trg_recompute_stage()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  perform public.recompute_stage(new.student_id);
  return null;
end;
$$;
revoke all on function public.trg_recompute_stage() from public, anon, authenticated;

drop trigger if exists level_attempts_growth on public.level_attempts;
create trigger level_attempts_growth after insert on public.level_attempts
  for each row execute function public.trg_recompute_stage();
drop trigger if exists exam_scores_growth on public.exam_scores;
create trigger exam_scores_growth after insert or update on public.exam_scores
  for each row execute function public.trg_recompute_stage();

-- ---------- ครูกรอกคะแนนสอบ ----------
create or replace function public.teacher_set_exam_score(p_student uuid, p_score numeric)
returns int     -- คืนขั้นสัตว์หลังคำนวณ
language plpgsql volatile security definer set search_path = ''
as $$
begin
  if not public.is_teacher() then raise exception 'เฉพาะครูเท่านั้น'; end if;
  if p_score is null or p_score < 0 or p_score > 30 or p_score * 2 <> trunc(p_score * 2) then
    raise exception 'คะแนนสอบต้องอยู่ระหว่าง 0–30 และลงท้าย .0 หรือ .5';
  end if;
  if not exists (select 1 from public.profiles where id = p_student and role = 'student') then
    raise exception 'ไม่พบนักเรียนคนนี้';
  end if;
  insert into public.exam_scores (student_id, score, updated_by) values (p_student, p_score, auth.uid())
  on conflict (student_id) do update set score = excluded.score, updated_by = excluded.updated_by, updated_at = now();
  return (select pet_stage from public.profiles where id = p_student);
end;
$$;
revoke all on function public.teacher_set_exam_score(uuid, numeric) from public, anon;
grant execute on function public.teacher_set_exam_score(uuid, numeric) to authenticated;

-- ---------- ครูแก้เกณฑ์ขั้น ----------
create or replace function public.teacher_set_threshold(p_stage int, p_min numeric)
returns void
language plpgsql volatile security definer set search_path = ''
as $$
begin
  if not public.is_teacher() then raise exception 'เฉพาะครูเท่านั้น'; end if;
  if p_min is null or p_min < 0 or p_min > 100 then raise exception 'เกณฑ์ต้องอยู่ระหว่าง 0–100'; end if;
  update public.growth_thresholds set min_score = p_min where stage = p_stage;
  if not found then raise exception 'ไม่มีขั้น %', p_stage; end if;
  if exists (select 1 from public.growth_thresholds a join public.growth_thresholds b
             on a.stage < b.stage and a.min_score >= b.min_score) then
    raise exception 'เกณฑ์ต้องเพิ่มขึ้นตามขั้น (ขั้นสูงต้องใช้คะแนนมากกว่า)';
  end if;
end;
$$;
revoke all on function public.teacher_set_threshold(int, numeric) from public, anon;
grant execute on function public.teacher_set_threshold(int, numeric) to authenticated;

-- ---------- นักเรียนดูคะแนนรวมของตัวเอง ----------
create or replace function public.my_course_score()
returns table (game numeric, exam numeric, total numeric, pet_stage int, next_stage int, next_min numeric)
language sql stable security definer set search_path = ''
as $$
  select c.game, c.exam, c.total, p.pet_stage,
         (select min(stage) from public.growth_thresholds where stage > p.pet_stage),
         (select min_score from public.growth_thresholds where stage =
            (select min(stage) from public.growth_thresholds where stage > p.pet_stage))
  from public.profiles p, public.course_scores(p.id) c
  where p.id = auth.uid();
$$;
revoke all on function public.my_course_score() from public, anon;
grant execute on function public.my_course_score() to authenticated;

-- ---------- ครูดูคะแนนรวมทุกคน ----------
create or replace function public.teacher_score_table()
returns table (student_id uuid, display_name text, game numeric, exam numeric, total numeric, pet_stage int)
language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.is_teacher() then raise exception 'เฉพาะครูเท่านั้น'; end if;
  return query
    select p.id, coalesce(p.full_name, p.email), c.game, c.exam, c.total, p.pet_stage
    from public.profiles p, public.course_scores(p.id) c
    where p.role = 'student' order by 2;
end;
$$;
revoke all on function public.teacher_score_table() from public, anon;
grant execute on function public.teacher_score_table() to authenticated;
