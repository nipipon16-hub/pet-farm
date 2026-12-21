-- ด่าน 2 อู่รถส่งของไฟฟ้า (ย้ายจาก GameL2 ของ Apps Script) — รันหลัง level01.sql
-- เกมจำลอง: ประกอบรถ → ทายระยะวิ่ง → รับ/ปฏิเสธงาน → เลือกที่ชาร์จ 2 สถานการณ์ → เลือกเซนเซอร์
-- คะแนนเกม (เต็ม 3) คิดที่เซิร์ฟเวอร์จาก "ตัวเลือกของนักเรียน" ด้วยสูตรเดียวกับเกมเดิมทุกตัว:
--   p1 ทายระยะ: คลาด ≤10% = 1, ≤25% = 0.5        p2 ตัดสินใจงานถูก n/3 (ปัด .5)
--   p3 = 0.25×ชาร์จถูก(สถานการณ์1) + 0.25×ชาร์จถูก(สถานการณ์2) + 0.5×เซนเซอร์ (มีคอมพิวเตอร์กลาง: อัลตราโซนิก 0.5 + เรดาร์ 0.5)
--   รวม ปัดเป็น .0/.5     ด่านนี้ไม่มีส่วนเล่นแบบจับเวลา → เซิร์ฟเวอร์ตรวจได้ทั้งหมด
-- งานครูตรวจ: กิจกรรม 1.2 = 0 คะแนน (ตามแบบเดิม) → รวม 3

create or replace function public.l2_score_(p_run bigint)
returns numeric
language plpgsql stable security definer set search_path = ''
as $$
declare
  a jsonb; bat text; mot text; n int; pred float8;
  bw float8; bp float8; be float8; mw float8; mp float8; mmul float8; mclimb float8;
  capE float8; carW float8; cost float8; realR float8; err float8;
  p1 numeric := 0; p2 numeric := 0; p3 numeric := 0;
  j jsonb; g float8; needE float8; ok boolean; took boolean; right_ int := 0;
  c jsonb; s jsonb; i int; k int; pick int; best int; E float8; needC float8; p float8; mins float8; top float8;
  bestCost float8; bestMin float8; okFound boolean; ch numeric := 0; sens jsonb; sp numeric := 0; scost int := 0;
  v_jobs constant jsonb := '[{"id":"A","km":40,"kg":80,"hill":false},{"id":"B","km":60,"kg":150,"hill":true},{"id":"C","km":120,"kg":100,"hill":false}]';
  v_st   constant jsonb := '[{"kw":7,"pr":4,"wait":0,"dc":false},{"kw":50,"pr":8,"wait":0,"dc":true},{"kw":120,"pr":10,"wait":25,"dc":true}]';
  v_cases constant jsonb := '[{"from":0.2,"to":0.7,"limit":40,"hot":false},{"from":0.6,"to":1,"limit":600,"hot":true}]';
  v_senp constant jsonb := '{"cpu":100,"cam":80,"ultra":80,"radar":80}';
begin
  select answer into a from public.game_run_answers where run_id = p_run and mission_id = 'garage' and item_id = 'plan';
  if a is null or jsonb_typeof(a) <> 'object' then return 0; end if;
  bat := a->>'bat'; mot := a->>'mot'; n := (a->>'n')::int; pred := nullif(a->>'pred', '')::float8;
  select x.w, x.p, x.e into bw, bp, be from (values ('nimh', 30, 40, 1.0), ('li', 15, 70, 2.0), ('na', 22, 45, 1.3)) x(k, w, p, e) where x.k = bat;
  select x.w, x.p, x.mul, x.climb into mw, mp, mmul, mclimb from (values ('s', 20, 60, 1.0, 550), ('m', 30, 100, 1.0, 9999), ('l', 45, 160, 1.1, 9999)) x(k, w, p, mul, climb) where x.k = mot;
  if bw is null or mw is null or n is null or n < 2 or n > 10 then return 0; end if;       -- ประกอบรถไม่ครบ/ผิดกติกา
  cost := 200 + bp * n + mp;
  if cost > 800 then return 0; end if;                                                         -- เกินงบ (เกมไม่ให้ไปต่อ)
  capE := round((be * n)::numeric, 1)::float8;                                                 -- +(e*n).toFixed(1)
  carW := 300 + bw * n + mw;

  -- p1: ทายระยะวิ่ง
  realR := capE / ((0.05 + carW / 10000) * mmul);
  if pred is not null and pred > 0 then
    err := abs(pred - realR) / realR;
    p1 := case when err <= 0.1 then 1 when err <= 0.25 then 0.5 else 0 end;
  end if;

  -- p2: รับ/ปฏิเสธงาน (ถูก = ตรงกับว่ารถทำงานนั้นได้จริงไหม)
  for j in select * from jsonb_array_elements(v_jobs) loop
    took := (a->'jobs'->>(j->>'id')) = 'y';
    g := carW + (j->>'kg')::float8;
    if g > 700 then ok := false;
    elsif (j->>'hill')::boolean and g > mclimb then ok := false;
    else
      needE := (j->>'km')::float8 * ((0.05 + g / 10000) * mmul) + (case when (j->>'hill')::boolean then g * 0.004 else 0 end) * (1 - 0.6);
      ok := needE <= capE;
    end if;
    if a->'jobs'->>(j->>'id') in ('y', 'n') and took = ok then right_ := right_ + 1; end if;
  end loop;
  p2 := round(right_ / 3.0 * 2) / 2;

  -- p3 ส่วนชาร์จ: ที่ชาร์จที่ "ทันเวลาและถูกที่สุด" (ถ้าไม่มีที่ทัน = เร็วที่สุด)
  E := capE;
  for i in 0..1 loop
    c := v_cases->i; pick := nullif(a->'ch'->>i, '')::int;
    if pick is null then continue; end if;
    needC := ((c->>'to')::float8 - (c->>'from')::float8) * E;
    best := null; bestCost := null; bestMin := null; okFound := false;
    for k in 0..2 loop
      s := v_st->k; p := (s->>'kw')::float8;
      if (c->>'hot')::boolean and (s->>'dc')::boolean then p := p / 2; end if;
      mins := needC / p * 60;
      if (c->>'to')::float8 > 0.8 then top := ((c->>'to')::float8 - 0.8) * E; mins := mins + top / p * 60 * 0.5; end if;
      mins := round((mins + (s->>'wait')::float8)::numeric);
      if mins <= (c->>'limit')::float8 then
        if not okFound or round((needC * (s->>'pr')::float8)::numeric) < bestCost then
          best := k; bestCost := round((needC * (s->>'pr')::float8)::numeric); okFound := true;
        end if;
      elsif not okFound and (bestMin is null or mins < bestMin) then
        best := k; bestMin := mins;
      end if;
    end loop;
    if pick = best then ch := ch + 0.25; end if;
  end loop;

  -- p3 ส่วนเซนเซอร์ (งบ 270)
  sens := coalesce(a->'sens', '[]');
  select coalesce(sum((v_senp->>x)::int), 0) into scost from (select distinct jsonb_array_elements_text(sens) x) t where v_senp ? x;
  if scost <= 270 and sens ? 'cpu' then
    sp := (case when sens ? 'ultra' then 0.5 else 0 end) + (case when sens ? 'radar' then 0.5 else 0 end);
  end if;
  p3 := round((ch + 0.5 * sp) * 2) / 2;

  return least(3, round((p1 + p2 + p3) * 2) / 2);
end;
$$;
revoke all on function public.l2_score_(bigint) from public, anon, authenticated;

create or replace function public.run_score_(p_run bigint)
returns numeric
language plpgsql stable security definer set search_path = ''
as $$
declare v_scorer text;
begin
  select l.scorer into v_scorer from public.game_runs r join public.game_levels l on l.level_no = r.level_no where r.id = p_run;
  if v_scorer = 'l1_eras' then return public.l1_score_(p_run); end if;
  if v_scorer = 'l2_garage' then return public.l2_score_(p_run); end if;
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
values (2, 'ด่าน 2 อู่รถส่งของไฟฟ้า', 3, null, 'missions', 3, 'l2_garage')
on conflict (level_no) do update set grader = 'missions', design_total = 3, scorer = 'l2_garage';

insert into public.level_missions (level_no, mission_id, max, n) values (2, 'garage', 3, 1)
on conflict (level_no, mission_id) do update set max = excluded.max, n = excluded.n;
delete from public.level_items where level_no = 2;
insert into public.level_items (level_no, mission_id, item_id, answer) values (2, 'garage', 'plan', '{}');

insert into public.level_parts (level_no, part_key, title, max, min_chars) values
  (2, 'w12', 'กิจกรรม 1.2 ยากแค่ไหนกว่าจะได้ใช้รถยนต์ไฟฟ้า', 0, 40)
on conflict (level_no, part_key) do update set title = excluded.title, max = excluded.max, min_chars = excluded.min_chars;
