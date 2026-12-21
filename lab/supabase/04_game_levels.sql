-- =====================================================================
-- ขั้นที่ 4: ส่งงานด่านเกมร้านก๋วยเตี๋ยว — รันหลังไฟล์ 03
-- หลัก: เกมส่ง "คำตอบ/สิ่งที่ทำ" เท่านั้น เซิร์ฟเวอร์ตรวจและคิดคะแนนเอง (นักเรียนส่งตัวเลขคะแนนไม่ได้)
-- ค่าตั้งต่อด่าน: คะแนนเต็ม (.0/.5, ด่าน 1–6 รวม ≤ 35 และด่าน 7–12 รวม ≤ 35), ส่งได้กี่ครั้ง (ค่าเริ่มต้น = ไม่จำกัด, นับครั้งที่ดีที่สุด), วันเปิด/กำหนดส่ง
-- ส่งตรงเวลาครั้งแรกของด่าน → +1 แต้มจิตอาสา (ด่านละครั้งเดียว) ส่งช้ายังได้คะแนนแต่ไม่ได้แต้ม
-- =====================================================================

-- ---------- ด่าน ----------
create table if not exists public.game_levels (
  level_no     int primary key check (level_no between 1 and 12),
  title        text not null,
  max_score    numeric(4,1) not null check (max_score > 0 and max_score * 2 = trunc(max_score * 2)),
  max_attempts int check (max_attempts between 1 and 20),  -- null = ส่งได้ไม่จำกัด
  grader       text not null default 'answer_key' check (grader in ('answer_key')), -- ด่านจำลองจะเพิ่มตัวตรวจภายหลัง
  opens_at     timestamptz,             -- null = เปิดแล้ว
  due_at       timestamptz,             -- null = ไม่มีกำหนดส่ง (นับว่าตรงเวลาเสมอ)
  active       boolean not null default true
);
-- สำหรับฐานข้อมูลที่สร้างจากเวอร์ชันก่อน (ส่งได้ 3 ครั้ง) → เปลี่ยนเป็นไม่จำกัดเป็นค่าเริ่มต้น
alter table public.game_levels alter column max_attempts drop not null;
alter table public.game_levels alter column max_attempts drop default;
alter table public.game_levels enable row level security;
revoke all on public.game_levels from anon, authenticated;
grant select on public.game_levels to authenticated;
drop policy if exists game_levels_read on public.game_levels;
create policy game_levels_read on public.game_levels for select to authenticated using (true);

-- คะแนนเต็มแบ่ง 2 ครึ่ง: ด่าน 1–6 รวมไม่เกิน 35 และด่าน 7–12 รวมไม่เกิน 35
create or replace function public.check_levels_total()
returns trigger language plpgsql set search_path = '' as $$
declare v1 numeric; v2 numeric;
begin
  select coalesce(sum(max_score) filter (where level_no <= 6), 0),
         coalesce(sum(max_score) filter (where level_no >= 7), 0)
    into v1, v2 from public.game_levels;
  if v1 > 35 then raise exception 'คะแนนเต็มด่าน 1–6 รวมกันเกิน 35 (ตอนนี้ %)', v1; end if;
  if v2 > 35 then raise exception 'คะแนนเต็มด่าน 7–12 รวมกันเกิน 35 (ตอนนี้ %)', v2; end if;
  return null;
end; $$;
drop trigger if exists game_levels_total on public.game_levels;
create constraint trigger game_levels_total after insert or update on public.game_levels
  deferrable initially deferred for each row execute function public.check_levels_total();

-- ---------- เฉลย (นักเรียนมองไม่เห็นเลย: ไม่มี GRANT) ----------
create table if not exists public.level_answer_keys (
  level_no int primary key references public.game_levels(level_no) on delete cascade,
  answer_key jsonb not null      -- {"items":[{"id":"q1","answer":"B","points":1}, ...]}
);
alter table public.level_answer_keys enable row level security;
revoke all on public.level_answer_keys from anon, authenticated;

-- ---------- การส่งงาน (เก็บทุกครั้ง) ----------
create table if not exists public.level_attempts (
  id           bigint generated always as identity primary key,
  student_id   uuid not null references public.profiles(id) on delete cascade,
  level_no     int  not null references public.game_levels(level_no),
  attempt_no   int  not null,
  answers      jsonb not null,
  score        numeric(4,1) not null check (score >= 0 and score * 2 = trunc(score * 2)),
  on_time      boolean not null,
  submitted_at timestamptz not null default now(),
  unique (student_id, level_no, attempt_no)
);
alter table public.level_attempts enable row level security;
revoke all on public.level_attempts from anon, authenticated;
grant select on public.level_attempts to authenticated;
drop policy if exists attempts_select_own_or_teacher on public.level_attempts;
create policy attempts_select_own_or_teacher on public.level_attempts for select to authenticated
using (student_id = (select auth.uid()) or (select public.is_teacher()));

-- สิทธิ์ส่งเพิ่มที่ครูให้รายคน
create table if not exists public.level_extra_attempts (
  student_id uuid not null references public.profiles(id) on delete cascade,
  level_no   int  not null references public.game_levels(level_no) on delete cascade,
  extra      int  not null default 0 check (extra between 0 and 20),
  primary key (student_id, level_no)
);
alter table public.level_extra_attempts enable row level security;
revoke all on public.level_extra_attempts from anon, authenticated;

-- กันแต้มจิตอาสาซ้ำ: 1 คน 1 ด่าน ได้ครั้งเดียว
create table if not exists public.level_volunteer_awards (
  student_id uuid not null references public.profiles(id) on delete cascade,
  level_no   int  not null references public.game_levels(level_no) on delete cascade,
  awarded_at timestamptz not null default now(),
  primary key (student_id, level_no)
);
alter table public.level_volunteer_awards enable row level security;
revoke all on public.level_volunteer_awards from anon, authenticated;

-- ---------- ตัวตรวจแบบเฉลย ----------
create or replace function public.grade_answer_key(p_level int, p_answers jsonb, p_max numeric)
returns numeric
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_key   jsonb;
  v_item  jsonb;
  v_got   numeric := 0;
  v_total numeric := 0;
begin
  select answer_key into v_key from public.level_answer_keys where level_no = p_level;
  if v_key is null then raise exception 'ด่านนี้ยังไม่มีเฉลย'; end if;
  for v_item in select * from jsonb_array_elements(v_key->'items') loop
    v_total := v_total + (v_item->>'points')::numeric;
    if lower(trim(coalesce(p_answers->>(v_item->>'id'), ''))) = lower(trim(v_item->>'answer')) then
      v_got := v_got + (v_item->>'points')::numeric;
    end if;
  end loop;
  if v_total <= 0 then return 0; end if;
  -- ย่อสเกลให้เท่าคะแนนเต็มของด่าน แล้วปัดเป็น .0/.5
  return least(p_max, round(v_got / v_total * p_max * 2) / 2);
end;
$$;
revoke all on function public.grade_answer_key(int, jsonb, numeric) from public, anon, authenticated;

-- ---------- นักเรียนส่งงานด่าน ----------
create or replace function public.submit_level(p_level int, p_answers jsonb)
returns jsonb
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_me      public.profiles%rowtype;
  v_lv      public.game_levels%rowtype;
  v_used    int;
  v_allowed int;
  v_score   numeric(4,1);
  v_best    numeric(4,1);
  v_on_time boolean;
  v_awarded boolean := false;
begin
  select * into v_me from public.profiles where id = auth.uid() for update;   -- ส่งทีละครั้ง
  if not found or v_me.role <> 'student' then raise exception 'ส่งงานได้เฉพาะนักเรียน'; end if;

  select * into v_lv from public.game_levels where level_no = p_level;
  if not found or not v_lv.active then raise exception 'ไม่พบด่านนี้'; end if;
  if v_lv.opens_at is not null and now() < v_lv.opens_at then raise exception 'ด่านนี้ยังไม่เปิด'; end if;

  if p_answers is null or jsonb_typeof(p_answers) <> 'object' or pg_column_size(p_answers) > 20000 then
    raise exception 'รูปแบบคำตอบไม่ถูกต้อง';
  end if;

  select count(*) into v_used from public.level_attempts where student_id = v_me.id and level_no = p_level;
  v_allowed := v_lv.max_attempts + coalesce(
    (select extra from public.level_extra_attempts where student_id = v_me.id and level_no = p_level), 0);
  if v_allowed is not null and v_used >= v_allowed then raise exception 'ใช้สิทธิ์ส่งครบ % ครั้งแล้ว ขอครูเพิ่มสิทธิ์ได้', v_allowed; end if;

  v_score := case v_lv.grader
               when 'answer_key' then public.grade_answer_key(p_level, p_answers, v_lv.max_score)
             end;
  v_on_time := v_lv.due_at is null or now() <= v_lv.due_at;     -- เวลาของเซิร์ฟเวอร์ ไม่ใช่ของเครื่องนักเรียน

  insert into public.level_attempts (student_id, level_no, attempt_no, answers, score, on_time)
  values (v_me.id, p_level, v_used + 1, p_answers, v_score, v_on_time);

  if v_on_time then
    insert into public.level_volunteer_awards (student_id, level_no) values (v_me.id, p_level)
    on conflict do nothing;
    if found then
      insert into public.point_ledger (student_id, amount, kind, reason, created_by)
      values (v_me.id, 1, 'volunteer', 'ส่งด่าน ' || p_level || ' ตรงเวลา', v_me.id);
      v_awarded := true;
    end if;
  end if;

  select max(score) into v_best from public.level_attempts where student_id = v_me.id and level_no = p_level;
  return jsonb_build_object('score', v_score, 'best', v_best, 'max_score', v_lv.max_score,
    'attempt_no', v_used + 1, 'attempts_left', v_allowed - v_used - 1,   -- null = ไม่จำกัด
    'on_time', v_on_time, 'volunteer_awarded', v_awarded);
end;
$$;
revoke all on function public.submit_level(int, jsonb) from public, anon;
grant execute on function public.submit_level(int, jsonb) to authenticated;

-- ---------- สรุปผลของฉัน (ทุกด่าน) ----------
create or replace function public.my_level_summary()
returns table (level_no int, title text, max_score numeric, best numeric, used int, allowed int,
               opens_at timestamptz, due_at timestamptz)
language sql stable security definer set search_path = ''
as $$
  select l.level_no, l.title, l.max_score,
         (select max(a.score) from public.level_attempts a where a.student_id = auth.uid() and a.level_no = l.level_no),
         (select count(*)::int from public.level_attempts a where a.student_id = auth.uid() and a.level_no = l.level_no),
         l.max_attempts + coalesce((select e.extra from public.level_extra_attempts e
                                    where e.student_id = auth.uid() and e.level_no = l.level_no), 0),
         l.opens_at, l.due_at
  from public.game_levels l where l.active order by l.level_no;
$$;
revoke all on function public.my_level_summary() from public, anon;
grant execute on function public.my_level_summary() to authenticated;

-- ---------- ครู: ตั้งค่าด่าน + เฉลย ----------
create or replace function public.teacher_upsert_level(
  p_level int, p_title text, p_max_score numeric, p_max_attempts int,
  p_opens_at timestamptz, p_due_at timestamptz, p_answer_key jsonb default null)
returns void
language plpgsql volatile security definer set search_path = ''
as $$
begin
  if not public.is_teacher() then raise exception 'เฉพาะครูเท่านั้น'; end if;
  if p_max_score is null or p_max_score <= 0 or p_max_score * 2 <> trunc(p_max_score * 2) then
    raise exception 'คะแนนเต็มต้องลงท้าย .0 หรือ .5';
  end if;
  insert into public.game_levels (level_no, title, max_score, max_attempts, opens_at, due_at)
  values (p_level, p_title, p_max_score, p_max_attempts, p_opens_at, p_due_at)
  on conflict (level_no) do update set title = excluded.title, max_score = excluded.max_score,
    max_attempts = excluded.max_attempts, opens_at = excluded.opens_at, due_at = excluded.due_at;
  if p_answer_key is not null then
    insert into public.level_answer_keys values (p_level, p_answer_key)
    on conflict (level_no) do update set answer_key = excluded.answer_key;
  end if;
end;
$$;
revoke all on function public.teacher_upsert_level(int, text, numeric, int, timestamptz, timestamptz, jsonb) from public, anon;
grant execute on function public.teacher_upsert_level(int, text, numeric, int, timestamptz, timestamptz, jsonb) to authenticated;

-- ---------- ครู: เพิ่มสิทธิ์ส่งให้นักเรียนรายคน ----------
create or replace function public.teacher_grant_attempt(p_student uuid, p_level int, p_extra int default 1)
returns int
language plpgsql volatile security definer set search_path = ''
as $$
declare v_extra int;
begin
  if not public.is_teacher() then raise exception 'เฉพาะครูเท่านั้น'; end if;
  if p_extra not between 1 and 5 then raise exception 'เพิ่มได้ครั้งละ 1–5 สิทธิ์'; end if;
  insert into public.level_extra_attempts (student_id, level_no, extra) values (p_student, p_level, p_extra)
  on conflict (student_id, level_no) do update set extra = public.level_extra_attempts.extra + p_extra
  returning extra into v_extra;
  return v_extra;
end;
$$;
revoke all on function public.teacher_grant_attempt(uuid, int, int) from public, anon;
grant execute on function public.teacher_grant_attempt(uuid, int, int) to authenticated;

-- ---------- ด่านตัวอย่างสำหรับทดสอบ (แก้/ลบได้) ----------
insert into public.game_levels (level_no, title, max_score, max_attempts)
values (1, 'ด่าน 1 (ตัวอย่างทดสอบระบบ)', 5.0, null)
on conflict (level_no) do nothing;
insert into public.level_answer_keys (level_no, answer_key)
values (1, '{"items":[{"id":"q1","answer":"B","points":1},{"id":"q2","answer":"A","points":1},
                     {"id":"q3","answer":"C","points":1},{"id":"q4","answer":"A","points":1}]}')
on conflict (level_no) do nothing;
