-- ด่าน 3 ครัวกลางและระบบส่งของ (ย้ายจาก GameL3 ของ Apps Script) — รันหลัง level02.sql
-- เกมจำลอง 3 วัน: พยากรณ์ยอด → สั่งวัตถุดิบ → ตรวจรับ → บริหารการส่งแบบเรียลไทม์
-- คะแนนเกม (เต็ม 2) = เฉลี่ย 3 วันของ (พยากรณ์ fs) + เฉลี่ย 3 วันของ (บริหาร ops) แล้วปัดเป็น .0/.5 — สูตรเดียวกับเกมเดิม
--   fs (เซิร์ฟเวอร์ตรวจ): คลาด ≤10% = 1, ≤20% = 0.5 — ยอดจริงต้องอยู่ในช่วงที่เกมสุ่มได้จริง (±4% ของค่าคาดการณ์)
--                         ถ้าค่าที่ส่งมาอยู่นอกช่วง เซิร์ฟเวอร์ใช้ค่าคาดการณ์แทน (กันแก้ยอดจริงให้ตรงกับที่ทาย)
--   ops (มาจากการเล่นเรียลไทม์ในเครื่องนักเรียน): ส่งทันเวลา, ความพอใจ, ของเสีย, ใช้รถไฟฟ้า — บังคับให้อยู่ใน 0–1 แต่ตรวจย้อนหลังไม่ได้
-- งานครูตรวจ: กิจกรรมท้ายบท 5G ชีวิตฉันเปลี่ยน 2 + เทคโนโลยีเปลี่ยนโลก 3 → รวม 7

create or replace function public.l3_score_(p_run bigint)
returns numeric
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_days constant jsonb := '[{"base":150,"wx":0,"hol":false},{"base":190,"wx":1,"hol":false},{"base":180,"wx":0,"hol":true}]';
  d int; a jsonb; dd jsonb; e float8; lo float8; hi float8; act float8; fc float8; err float8;
  fs numeric; ops numeric; fs_sum numeric := 0; ops_sum numeric := 0;
  cl0 float8; cl1 float8; cl2 float8; cl3 float8;
begin
  for d in 0..2 loop
    select answer into a from public.game_run_answers where run_id = p_run and mission_id = 'day' || d and item_id = 'log';
    if a is null or jsonb_typeof(a) <> 'object' then continue; end if;
    dd := v_days->d;
    e := (dd->>'base')::float8 * (case when (dd->>'wx')::int = 1 then 1.2 else 1 end) * (case when (dd->>'hol')::boolean then 1.3 else 1 end);
    lo := round((e * 0.96)::numeric); hi := round((e * 1.04)::numeric);
    act := case when jsonb_typeof(a->'actual') = 'number' and (a->>'actual')::float8 between lo and hi then (a->>'actual')::float8 else round(e::numeric) end;
    fc := case when jsonb_typeof(a->'fc') = 'number' then (a->>'fc')::float8 else 0 end;
    fs := 0;
    if fc > 0 then
      err := abs(fc - act) / act;
      fs := case when err <= 0.1 then 1 when err <= 0.2 then 0.5 else 0 end;
    end if;
    -- ค่าจากการเล่นเรียลไทม์: บังคับช่วง 0–1
    cl0 := least(1, greatest(0, coalesce(case when jsonb_typeof(a->'onTime') = 'number' then (a->>'onTime')::float8 end, 0)));
    cl1 := least(1, greatest(0, coalesce(case when jsonb_typeof(a->'sat')    = 'number' then (a->>'sat')::float8 end, 0)));
    cl2 := least(1, greatest(0, coalesce(case when jsonb_typeof(a->'wasteR') = 'number' then (a->>'wasteR')::float8 end, 1)));
    cl3 := least(1, greatest(0, coalesce(case when jsonb_typeof(a->'clean')  = 'number' then (a->>'clean')::float8 end, 0)));
    ops := ((cl0 + cl1 + (1 - cl2) + cl3) / 4)::numeric;
    fs_sum := fs_sum + fs; ops_sum := ops_sum + ops;
  end loop;
  return least(2, round((fs_sum / 3 + ops_sum / 3) * 2) / 2);
end;
$$;
revoke all on function public.l3_score_(bigint) from public, anon, authenticated;

create or replace function public.run_score_(p_run bigint)
returns numeric
language plpgsql stable security definer set search_path = ''
as $$
declare v_scorer text;
begin
  select l.scorer into v_scorer from public.game_runs r join public.game_levels l on l.level_no = r.level_no where r.id = p_run;
  if v_scorer = 'l1_eras'   then return public.l1_score_(p_run); end if;
  if v_scorer = 'l2_garage' then return public.l2_score_(p_run); end if;
  if v_scorer = 'l3_kitchen' then return public.l3_score_(p_run); end if;
  return (select coalesce(public.half_(sum(least(m.max, m.max * coalesce(c.ok, 0) / m.n))), 0)
          from public.game_runs r
          join public.level_missions m on m.level_no = r.level_no
          left join (select mission_id, count(*) filter (where correct) as ok
                     from public.game_run_answers where run_id = p_run group by mission_id) c on c.mission_id = m.mission_id
          where r.id = p_run);
end;
$$;
revoke all on function public.run_score_(bigint) from public, anon, authenticated;

insert into public.game_levels (level_no, title, max_score, max_attempts, grader, design_total, scorer)
values (3, 'ด่าน 3 ครัวกลางและระบบส่งของ', 7, null, 'missions', 7, 'l3_kitchen')
on conflict (level_no) do update set grader = 'missions', design_total = 7, scorer = 'l3_kitchen';

insert into public.level_missions (level_no, mission_id, max, n) values
  (3, 'day0', 0.7, 1), (3, 'day1', 0.7, 1), (3, 'day2', 0.6, 1)
on conflict (level_no, mission_id) do update set max = excluded.max, n = excluded.n;
delete from public.level_items where level_no = 3;
insert into public.level_items (level_no, mission_id, item_id, answer) values
  (3, 'day0', 'log', '{}'), (3, 'day1', 'log', '{}'), (3, 'day2', 'log', '{}');

insert into public.level_parts (level_no, part_key, title, max, min_chars) values
  (3, 'g5',    'กิจกรรมท้ายบท 5G ชีวิตฉันเปลี่ยน', 2, 40),
  (3, 'world', 'กิจกรรมท้ายบท เทคโนโลยีเปลี่ยนโลก', 3, 80)
on conflict (level_no, part_key) do update set title = excluded.title, max = excluded.max, min_chars = excluded.min_chars;
