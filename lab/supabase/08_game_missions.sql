-- =====================================================================
-- ขั้นที่ 8: ด่านแบบภารกิจของเกมร้านก๋วยเตี๋ยว (ด่าน 5–12 ใช้เครื่องเล่นเดียวกัน) — รันหลังไฟล์ 07
-- หลัก: เกมส่ง "คำตอบที่นักเรียนเลือก" ทีละข้อ → เซิร์ฟเวอร์เทียบเฉลยเอง เก็บเฉพาะคำตอบแรกของข้อในแต่ละรอบ
--       คะแนนเกม = คะแนนรอบที่ดีที่สุด (เล่นซ้ำได้แบบเดิม) · งานเขียนสรุปให้ครูตรวจ
--       คะแนนด่าน = (เกมดีที่สุด + งานที่ครูให้) ปรับสัดส่วนตามคะแนนเต็มที่ครูตั้ง แล้วปัดเป็น .0/.5
-- =====================================================================

alter table public.game_levels drop constraint if exists game_levels_grader_check;
alter table public.game_levels add constraint game_levels_grader_check check (grader in ('answer_key', 'missions'));
alter table public.game_levels add column if not exists design_total numeric(4,1);   -- คะแนนเต็มตามแบบเดิม (เกม + งานครูตรวจ)

-- ---------- โครงด่าน (เฉลยมองไม่เห็นสำหรับนักเรียน) ----------
create table if not exists public.level_missions (
  level_no   int not null references public.game_levels(level_no) on delete cascade,
  mission_id text not null,
  max        numeric(4,1) not null check (max > 0),
  n          int not null check (n > 0),
  primary key (level_no, mission_id)
);
create table if not exists public.level_items (
  level_no   int not null,
  mission_id text not null,
  item_id    text not null,
  answer     jsonb not null,
  primary key (level_no, mission_id, item_id),
  foreign key (level_no, mission_id) references public.level_missions(level_no, mission_id) on delete cascade
);
create table if not exists public.level_parts (
  level_no  int not null references public.game_levels(level_no) on delete cascade,
  part_key  text not null,
  title     text not null,
  max       numeric(4,1) not null check (max >= 0),
  min_chars int not null default 40,
  primary key (level_no, part_key)
);
alter table public.level_missions enable row level security;
alter table public.level_items    enable row level security;
alter table public.level_parts    enable row level security;
revoke all on public.level_missions, public.level_items, public.level_parts from anon, authenticated;

-- ---------- ข้อมูลการเล่นของนักเรียน (ใช้ผ่านฟังก์ชันเท่านั้น) ----------
create table if not exists public.game_runs (
  id         bigint generated always as identity primary key,
  student_id uuid not null references public.profiles(id) on delete cascade,
  level_no   int  not null references public.game_levels(level_no) on delete cascade,
  is_current boolean not null default true,
  started_at timestamptz not null default now()
);
create unique index if not exists game_runs_one_current on public.game_runs(student_id, level_no) where is_current;
create table if not exists public.game_run_answers (
  run_id     bigint not null references public.game_runs(id) on delete cascade,
  mission_id text not null,
  item_id    text not null,
  answer     jsonb not null,
  correct    boolean not null,
  answered_at timestamptz not null default now(),
  primary key (run_id, mission_id, item_id)          -- คำตอบแรกของข้อในรอบนั้นเท่านั้น
);
create table if not exists public.level_part_subs (
  id           bigint generated always as identity primary key,
  student_id   uuid not null references public.profiles(id) on delete cascade,
  level_no     int  not null,
  part_key     text not null,
  content      jsonb not null,
  submitted_at timestamptz not null default now(),
  score        numeric(4,1),
  graded_by    uuid references public.profiles(id),
  graded_at    timestamptz,
  foreign key (level_no, part_key) references public.level_parts(level_no, part_key) on delete cascade
);
create table if not exists public.level_states (
  student_id uuid not null references public.profiles(id) on delete cascade,
  level_no   int  not null references public.game_levels(level_no) on delete cascade,
  state      jsonb,
  updated_at timestamptz not null default now(),
  primary key (student_id, level_no)
);
create table if not exists public.level_hint_uses (
  student_id uuid not null references public.profiles(id) on delete cascade,
  level_no   int  not null references public.game_levels(level_no) on delete cascade,
  used       int  not null default 0 check (used >= 0),
  primary key (student_id, level_no)
);
create table if not exists public.level_completions (
  student_id   uuid not null references public.profiles(id) on delete cascade,
  level_no     int  not null references public.game_levels(level_no) on delete cascade,
  completed_at timestamptz not null default now(),
  on_time      boolean not null,
  primary key (student_id, level_no)
);
alter table public.game_runs         enable row level security;
alter table public.game_run_answers  enable row level security;
alter table public.level_part_subs   enable row level security;
alter table public.level_states      enable row level security;
alter table public.level_hint_uses   enable row level security;
alter table public.level_completions enable row level security;
revoke all on public.game_runs, public.game_run_answers, public.level_part_subs,
              public.level_states, public.level_hint_uses, public.level_completions from anon, authenticated;

-- ---------- ตัวช่วยภายใน ----------
create or replace function public.half_(x numeric) returns numeric
language sql immutable set search_path = '' as $$ select (round(coalesce(x, 0) * 2) / 2)::numeric(5,1) $$;

create or replace function public.game_me_(p_level int, p_need_open boolean default true)
returns public.profiles
language plpgsql stable security definer set search_path = ''
as $$
declare v_me public.profiles%rowtype; v_lv public.game_levels%rowtype;
begin
  select * into v_me from public.profiles where id = auth.uid();
  if not found then raise exception 'not_allowed'; end if;
  select * into v_lv from public.game_levels where level_no = p_level and active;
  if not found or v_lv.grader <> 'missions' then raise exception 'bad_level'; end if;
  if p_need_open and v_me.role = 'student' and v_lv.opens_at is not null and now() < v_lv.opens_at then
    raise exception 'not_open';
  end if;
  return v_me;
end;
$$;

create or replace function public.current_run_(p_student uuid, p_level int)
returns bigint
language plpgsql volatile security definer set search_path = ''
as $$
declare v_id bigint;
begin
  select id into v_id from public.game_runs where student_id = p_student and level_no = p_level and is_current;
  if v_id is null then
    insert into public.game_runs (student_id, level_no) values (p_student, p_level)
    on conflict do nothing returning id into v_id;
    if v_id is null then   -- อีกคำขอสร้างไปพร้อมกัน
      select id into v_id from public.game_runs where student_id = p_student and level_no = p_level and is_current;
    end if;
  end if;
  return v_id;
end;
$$;

create or replace function public.run_score_(p_run bigint)
returns numeric
language sql stable security definer set search_path = ''
as $$
  select coalesce(public.half_(sum(least(m.max, m.max * coalesce(c.ok, 0) / m.n))), 0)
  from public.game_runs r
  join public.level_missions m on m.level_no = r.level_no
  left join (select mission_id, count(*) filter (where correct) as ok
             from public.game_run_answers where run_id = p_run group by mission_id) c on c.mission_id = m.mission_id
  where r.id = p_run;
$$;

create or replace function public.level_auto_best_(p_student uuid, p_level int)
returns numeric
language sql stable security definer set search_path = ''
as $$
  select coalesce(max(public.run_score_(id)), 0)::numeric(5,1) from public.game_runs
  where student_id = p_student and level_no = p_level;
$$;

-- คะแนนด่านของนักเรียน (ใช้ได้ทั้งด่านแบบเฉลยและแบบภารกิจ) · null = ยังไม่เคยทำ
create or replace function public.level_total_(p_student uuid, p_level int)
returns numeric
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_lv public.game_levels%rowtype; v_auto numeric; v_parts numeric; v_any boolean; v_raw numeric;
begin
  select * into v_lv from public.game_levels where level_no = p_level;
  if not found then return null; end if;
  if v_lv.grader = 'answer_key' then
    return (select max(score) from public.level_attempts where student_id = p_student and level_no = p_level)::numeric(5,1);
  end if;
  v_any := exists (select 1 from public.game_runs where student_id = p_student and level_no = p_level)
        or exists (select 1 from public.level_part_subs where student_id = p_student and level_no = p_level);
  if not v_any then return null; end if;
  v_auto := public.level_auto_best_(p_student, p_level);
  select coalesce(sum(least(p.max, coalesce(s.score, 0))), 0) into v_parts
  from public.level_parts p
  left join lateral (select score from public.level_part_subs x
                     where x.student_id = p_student and x.level_no = p_level and x.part_key = p.part_key and x.score is not null
                     order by x.graded_at desc limit 1) s on true
  where p.level_no = p_level;
  v_raw := v_auto + v_parts;
  if v_lv.design_total is not null and v_lv.design_total > 0 then
    v_raw := least(v_raw, v_lv.design_total) * v_lv.max_score / v_lv.design_total;   -- ครูเปลี่ยนคะแนนเต็ม → คิดตามสัดส่วน
  end if;
  return greatest(0, least(v_lv.max_score, public.half_(v_raw)))::numeric(5,1);
end;
$$;

-- คะแนนรวมรายวิชา: ใช้คะแนนด่านจาก level_total_ (แทนของไฟล์ 07)
create or replace function public.course_scores(p_student uuid)
returns table (game numeric, exam numeric, total numeric)
language sql stable security definer set search_path = ''
as $$
  with g as (
    select coalesce(sum(public.level_total_(p_student, l.level_no)), 0) as game from public.game_levels l
  ), e as (
    select coalesce((select score from public.exam_scores where student_id = p_student), 0) as exam
  )
  select g.game, e.exam, g.game + e.exam from g, e;
$$;

revoke all on function public.half_(numeric), public.game_me_(int, boolean), public.current_run_(uuid, int),
  public.run_score_(bigint), public.level_auto_best_(uuid, int), public.level_total_(uuid, int),
  public.course_scores(uuid) from public, anon, authenticated;

-- สรุปผลของฉัน (แทนของไฟล์ 04: รองรับด่านแบบภารกิจ)
drop function if exists public.my_level_summary();
create function public.my_level_summary()
returns table (level_no int, title text, max_score numeric, best numeric, used int, allowed int,
               opens_at timestamptz, due_at timestamptz, grader text)
language sql stable security definer set search_path = ''
as $$
  select l.level_no, l.title, l.max_score,
         public.level_total_(auth.uid(), l.level_no),
         case when l.grader = 'missions'
              then (select count(*)::int from public.game_runs r where r.student_id = auth.uid() and r.level_no = l.level_no)
              else (select count(*)::int from public.level_attempts a where a.student_id = auth.uid() and a.level_no = l.level_no) end,
         case when l.grader = 'missions' then null
              else l.max_attempts + coalesce((select e.extra from public.level_extra_attempts e
                                              where e.student_id = auth.uid() and e.level_no = l.level_no), 0) end,
         l.opens_at, l.due_at, l.grader
  from public.game_levels l where l.active order by l.level_no;
$$;
revoke all on function public.my_level_summary() from public, anon;
grant execute on function public.my_level_summary() to authenticated;

-- ---------- API ที่ตัวเกมเรียก (ชื่อตรงกับของเดิม game_*) ----------
create or replace function public.game_load(p_level int)
returns jsonb
language plpgsql volatile security definer set search_path = ''
as $$
declare v_me public.profiles; v_state jsonb; v_lv public.game_levels%rowtype;
begin
  v_me := public.game_me_(p_level);
  select * into v_lv from public.game_levels where level_no = p_level;
  select state into v_state from public.level_states where student_id = v_me.id and level_no = p_level;
  return jsonb_build_object('state', v_state, 'prev', null, 'teacher', v_me.role = 'teacher',
    'title', v_lv.title, 'due_at', v_lv.due_at);
end;
$$;

create or replace function public.game_save_state(p_level int, p_state jsonb)
returns void
language plpgsql volatile security definer set search_path = ''
as $$
declare v_me public.profiles;
begin
  v_me := public.game_me_(p_level);
  if v_me.role <> 'student' then return; end if;
  if pg_column_size(p_state) > 45000 then raise exception 'state_too_big'; end if;
  insert into public.level_states (student_id, level_no, state) values (v_me.id, p_level, p_state)
  on conflict (student_id, level_no) do update set state = excluded.state, updated_at = now();
end;
$$;

-- ตอบ 1 ข้อ: เซิร์ฟเวอร์ตรวจกับเฉลย · บันทึกเฉพาะคำตอบแรกของข้อในรอบนี้
create or replace function public.game_answer(p_level int, p_mission text, p_item text, p_answer jsonb)
returns jsonb
language plpgsql volatile security definer set search_path = ''
as $$
declare v_me public.profiles; v_key jsonb; v_ok boolean; v_run bigint; v_first boolean := false;
begin
  v_me := public.game_me_(p_level);
  select answer into v_key from public.level_items
  where level_no = p_level and mission_id = p_mission and item_id = p_item;
  if v_key is null then raise exception 'bad_item'; end if;
  v_ok := (p_answer = v_key);
  if v_me.role = 'student' then
    v_run := public.current_run_(v_me.id, p_level);
    insert into public.game_run_answers (run_id, mission_id, item_id, answer, correct)
    values (v_run, p_mission, p_item, p_answer, v_ok)
    on conflict do nothing;
    v_first := found;
  end if;
  return jsonb_build_object('correct', v_ok, 'first', v_first);
end;
$$;

-- เริ่มรอบใหม่ (ปุ่ม "เล่นอีกรอบเพื่อเก็บคะแนน")
create or replace function public.game_new_run(p_level int)
returns void
language plpgsql volatile security definer set search_path = ''
as $$
declare v_me public.profiles;
begin
  v_me := public.game_me_(p_level);
  if v_me.role <> 'student' then return; end if;
  update public.game_runs set is_current = false where student_id = v_me.id and level_no = p_level and is_current;
  perform public.current_run_(v_me.id, p_level);
end;
$$;

-- คะแนนเกม (คิดจากคำตอบที่เซิร์ฟเวอร์ตรวจแล้วเท่านั้น)
create or replace function public.game_score(p_level int)
returns jsonb
language plpgsql volatile security definer set search_path = ''
as $$
declare v_me public.profiles; v_run bigint;
begin
  v_me := public.game_me_(p_level, false);
  if v_me.role <> 'student' then return jsonb_build_object('score', null); end if;
  select id into v_run from public.game_runs where student_id = v_me.id and level_no = p_level and is_current;
  return jsonb_build_object('score', case when v_run is null then 0 else public.run_score_(v_run) end,
                            'best', public.level_auto_best_(v_me.id, p_level),
                            'total', public.level_total_(v_me.id, p_level));
end;
$$;

-- ส่งงานเขียนให้ครู
create or replace function public.game_submit_part(p_level int, p_part text, p_content jsonb)
returns jsonb
language plpgsql volatile security definer set search_path = ''
as $$
declare v_me public.profiles; v_pt public.level_parts%rowtype; v_text text; v_id bigint;
begin
  v_me := public.game_me_(p_level);
  select * into v_pt from public.level_parts where level_no = p_level and part_key = p_part;
  if not found then raise exception 'bad_part'; end if;
  if v_me.role <> 'student' then return jsonb_build_object('ok', true, 'teacher', true); end if;
  if p_content is null or jsonb_typeof(p_content) <> 'object' then raise exception 'bad_content'; end if;
  v_text := trim(coalesce(p_content->>'text', ''));
  if char_length(v_text) < v_pt.min_chars then raise exception 'too_short'; end if;              -- งานเขียน
  if char_length(v_text) > 5000 or pg_column_size(p_content) > 30000 then raise exception 'too_long'; end if;
  insert into public.level_part_subs (student_id, level_no, part_key, content)   -- เก็บทั้งก้อน (เช่น การ์ดหน้าร้านด่าน 12)
  values (v_me.id, p_level, p_part, p_content)
  returning id into v_id;
  return jsonb_build_object('ok', true, 'id', v_id);
end;
$$;

-- ผ่านด่าน: ต้องส่งงานครูครบทุกส่วน · ส่งครบก่อนกำหนดครั้งแรก → +1 แต้มจิตอาสา (ด่านละครั้งเดียว)
create or replace function public.game_complete(p_level int)
returns jsonb
language plpgsql volatile security definer set search_path = ''
as $$
declare v_me public.profiles; v_lv public.game_levels%rowtype; v_missing text[]; v_ontime boolean;
        v_first boolean; v_awarded boolean := false;
begin
  v_me := public.game_me_(p_level);
  select * into v_lv from public.game_levels where level_no = p_level;
  if v_me.role <> 'student' then return jsonb_build_object('ok', true, 'teacher', true, 'first', true); end if;
  perform 1 from public.profiles where id = v_me.id for update;   -- ทีละคำขอ
  select array_agg(p.part_key) into v_missing from public.level_parts p
  where p.level_no = p_level and not exists (select 1 from public.level_part_subs s
        where s.student_id = v_me.id and s.level_no = p_level and s.part_key = p.part_key);
  if v_missing is not null then return jsonb_build_object('ok', false, 'missing', to_jsonb(v_missing)); end if;
  v_ontime := v_lv.due_at is null or now() <= v_lv.due_at;
  insert into public.level_completions (student_id, level_no, on_time) values (v_me.id, p_level, v_ontime)
  on conflict do nothing;
  v_first := found;
  if v_ontime then
    insert into public.level_volunteer_awards (student_id, level_no) values (v_me.id, p_level) on conflict do nothing;
    if found then
      insert into public.point_ledger (student_id, amount, kind, reason, created_by)
      values (v_me.id, 1, 'volunteer', 'ส่งด่าน ' || p_level || ' ตรงเวลา', v_me.id);
      v_awarded := true;
    end if;
  end if;
  return jsonb_build_object('ok', true, 'ontime', v_ontime, 'awarded', v_awarded, 'first', v_first, 'due_at', v_lv.due_at);
end;
$$;

-- คำใบ้ครูเจ: ด่านละ 3 ครั้งต่อคน นับที่เซิร์ฟเวอร์ (โหลดหน้าใหม่ก็ไม่รีเซ็ต)
create or replace function public.game_hint(p_level int, p_peek boolean default false)
returns jsonb
language plpgsql volatile security definer set search_path = ''
as $$
declare v_me public.profiles; v_used int; v_max constant int := 3;
begin
  v_me := public.game_me_(p_level);
  if v_me.role <> 'student' then return jsonb_build_object('left', 99); end if;
  insert into public.level_hint_uses (student_id, level_no) values (v_me.id, p_level) on conflict do nothing;
  select used into v_used from public.level_hint_uses where student_id = v_me.id and level_no = p_level for update;
  if p_peek then return jsonb_build_object('left', greatest(0, v_max - v_used)); end if;
  if v_used >= v_max then return jsonb_build_object('left', 0, 'denied', true); end if;
  update public.level_hint_uses set used = used + 1 where student_id = v_me.id and level_no = p_level;
  return jsonb_build_object('left', v_max - v_used - 1);
end;
$$;

-- ---------- ครู: ตรวจงานเขียน ----------
create or replace function public.teacher_part_subs(p_level int default null)
returns table (id bigint, student_id uuid, display_name text, level_no int, part_key text, part_title text,
               part_max numeric, text text, submitted_at timestamptz, score numeric, graded_at timestamptz)
language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.is_teacher() then raise exception 'เฉพาะครูเท่านั้น'; end if;
  return query
    select s.id, s.student_id, coalesce(p.full_name, p.email), s.level_no, s.part_key, lp.title, lp.max,
           s.content->>'text', s.submitted_at, s.score, s.graded_at
    from public.level_part_subs s
    join public.profiles p on p.id = s.student_id
    join public.level_parts lp on lp.level_no = s.level_no and lp.part_key = s.part_key
    where p_level is null or s.level_no = p_level
    order by (s.score is not null), s.submitted_at desc;
end;
$$;

create or replace function public.teacher_grade_part(p_sub bigint, p_score numeric)
returns void
language plpgsql volatile security definer set search_path = ''
as $$
declare v_max numeric;
begin
  if not public.is_teacher() then raise exception 'เฉพาะครูเท่านั้น'; end if;
  select lp.max into v_max from public.level_part_subs s
    join public.level_parts lp on lp.level_no = s.level_no and lp.part_key = s.part_key where s.id = p_sub;
  if v_max is null then raise exception 'ไม่พบงานนี้'; end if;
  if p_score is null or p_score < 0 or p_score > v_max or p_score * 2 <> trunc(p_score * 2) then
    raise exception 'คะแนนต้องอยู่ระหว่าง 0–% และลงท้าย .0 หรือ .5', v_max;
  end if;
  update public.level_part_subs set score = p_score, graded_by = auth.uid(), graded_at = now() where id = p_sub;
end;
$$;

do $$ declare f text; begin
  foreach f in array array['game_load(int)', 'game_save_state(int, jsonb)', 'game_answer(int, text, text, jsonb)',
    'game_new_run(int)', 'game_score(int)', 'game_submit_part(int, text, jsonb)', 'game_complete(int)',
    'game_hint(int, boolean)', 'teacher_part_subs(int)', 'teacher_grade_part(bigint, numeric)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

-- ---------- คะแนนเปลี่ยน → สัตว์โตอัตโนมัติ ----------
create or replace function public.trg_growth_from_run_answer()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform public.recompute_stage((select student_id from public.game_runs where id = new.run_id));
  return null;
end; $$;
drop trigger if exists game_run_answers_growth on public.game_run_answers;
create trigger game_run_answers_growth after insert on public.game_run_answers
  for each row execute function public.trg_growth_from_run_answer();
drop trigger if exists level_part_subs_growth on public.level_part_subs;
create trigger level_part_subs_growth after update of score on public.level_part_subs
  for each row execute function public.trg_recompute_stage();
revoke all on function public.trg_growth_from_run_answer() from public, anon, authenticated;
