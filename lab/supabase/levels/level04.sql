-- ด่าน 4 ครัววุ่นวายของลุงชัย (ย้ายจาก GameL4 ของ Apps Script) — รันหลัง level03.sql
-- คะแนนเกม (เต็ม 4) เซิร์ฟเวอร์คิดใหม่ทั้งหมดจากสิ่งที่นักเรียนเลือก ด้วยสูตรเดียวกับเกมเดิม (คำนวณแบบทศนิยม double ลำดับเดียวกับ JS)
--   ส่วน 1 ดูภาพย้อนหลัง (1.5): ป้ายที่ติดแต่ละจุด ตรวจกับเฉลยบนเซิร์ฟเวอร์ · จำนวนแตะพลาดเป็นค่าจากการเล่นจริง บังคับ 0–100
--   ส่วน 2 จัดผังครัว (1): เซิร์ฟเวอร์ตรวจกติกาผัง (เตาติดท่อแก๊ส อ่างติดท่อน้ำ จุดเสิร์ฟแถวล่าง ไม่วางทับ) แล้วคิดเวลาที่ลดได้เอง
--   ส่วน 3 สัมภาษณ์หาต้นเหตุ (1.5): ตรวจว่าบันทึก/เส้นเชื่อม/หลักฐาน อ้างถึงบันทึกที่มีอยู่จริง แล้วคิดคะแนนตามสูตรเดิม
-- งานครูตรวจ: แผนสัมภาษณ์คนจริง 1 → รวม 5

create or replace function public.l4_score_(p_run bigint)
returns numeric
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_ev   constant jsonb := '{"wait":"การรอคอย","over":"ผลิตมากเกินไป","move":"การเคลื่อนไหว","redo":"งานที่ต้องแก้ไข","inv":"สินค้าคงคลังมากเกินไป","carry":"การขนย้าย","steps":"ขั้นตอนมากเกินไป","people":"ใช้คนไม่ตรงกับงาน","clean":null,"serve":null}';
  v_role constant jsonb := '{"pile":1,"dup":0,"app":0,"batch":1,"rwait":1,"notseen":1,"cwait":2,"cpile":1,"lazy":9,"walk":9,"cam":9,"notlazy":9,"screen":9}';
  v_fact constant text[] := array['pile','dup','app','batch','rwait','notseen','cwait','cpile'];
  v_base constant jsonb := '{"fridge":[7,0],"prep":[0,3],"stove":[3,0],"serve":[6,4],"sink":[7,3]}';
  a jsonb; k text; t text; right_ int := 0; ff int := 0; wrong float8 := 0; raw float8;
  p1 float8 := 0; p2 float8 := 0; p3 float8 := 0;
  L jsonb; keys text[] := array['fridge','prep','stove','serve','sink']; ok boolean; x int; y int; i int; j int;
  t0 float8; t1 float8; cut float8;
  notes text[]; who text[]; forms text[]; ev text[]; w3 text; lk jsonb;
  links text[][] := '{}'; frontier text[]; seen text[]; chain boolean := false; backward int := 0;
  deep int; lead int; s_plan float8; s_ask float8; s_board float8; s_ev float8; s_write float8; tot float8;
begin
  -- ส่วน 1
  select answer into a from public.game_run_answers where run_id = p_run and mission_id = 'tag' and item_id = 'tags';
  if a is not null and jsonb_typeof(a->'tagged') = 'object' then
    for k in select jsonb_object_keys(v_ev) loop
      if not (a->'tagged' ? k) then continue; end if;
      t := case when jsonb_typeof(a->'tagged'->k) = 'string' then a->'tagged'->>k end;   -- null = เลือกว่างานปกติ
      if v_ev->>k is not null then
        if t = v_ev->>k then right_ := right_ + 1; end if;
      elsif coalesce(t, '') <> '' then ff := ff + 1;
      end if;
    end loop;
    wrong := least(100, greatest(0, coalesce(case when jsonb_typeof(a->'wrong') = 'number' then floor((a->>'wrong')::float8 * 2) / 2 end, 0)));
    raw := greatest(0, (right_ - ff - wrong * 0.5) / 8);
    p1 := floor(floor(raw * 1.5 * 10 + 0.5) / 10 * 2 + 0.5) / 2;
  end if;

  -- ส่วน 2
  select answer into L from public.game_run_answers where run_id = p_run and mission_id = 'layout' and item_id = 'layout';
  if L is not null and jsonb_typeof(L) = 'object' then
    ok := true;
    foreach k in array keys loop
      if jsonb_typeof(L->k) <> 'array' or jsonb_array_length(L->k) <> 2
         or jsonb_typeof(L->k->0) <> 'number' or jsonb_typeof(L->k->1) <> 'number' then ok := false; exit; end if;
      if (L->k->>0)::numeric not in (0,1,2,3,4,5,6,7) or (L->k->>1)::numeric not in (0,1,2,3,4) then ok := false; exit; end if;
    end loop;
    if ok then
      x := (L->'stove'->>0)::int; y := (L->'stove'->>1)::int;
      ok := exists (select 1 from (values (2,0),(3,0),(4,0),(5,0)) g(gx, gy) where abs(x - gx) + abs(y - gy) <= 1);
      x := (L->'sink'->>0)::int; y := (L->'sink'->>1)::int;
      ok := ok and exists (select 1 from (values (7,2),(7,3),(7,4)) g(gx, gy) where abs(x - gx) + abs(y - gy) <= 1);
      ok := ok and (L->'serve'->>1)::int = 4;
      for i in 1..5 loop for j in i+1..5 loop
        if L->keys[i] = L->keys[j] then ok := false; end if;
      end loop; end loop;
    end if;
    if ok then
      t0 := public.l4_time_(v_base); t1 := public.l4_time_(L); cut := (t0 - t1) / t0;
      p2 := case when cut >= 0.3 then 1 when cut >= 0.2 then 0.5 else 0 end;
    end if;
  end if;

  -- ส่วน 3
  select answer into a from public.game_run_answers where run_id = p_run and mission_id = 'interview' and item_id = 'inv';
  if a is not null and jsonb_typeof(a) = 'object' then
    select coalesce(array_agg(distinct v), '{}') into notes
      from jsonb_array_elements_text(case when jsonb_typeof(a->'notes') = 'array' then a->'notes' else '[]' end) v where v_role ? v;
    select coalesce(array_agg(distinct v), '{}') into who
      from jsonb_array_elements_text(case when jsonb_typeof(a->'who') = 'array' then a->'who' else '[]' end) v where v in ('cook','rider','owner','cust');
    if cardinality(who) > 2 then who := '{}'; end if;
    select coalesce(array_agg(v), '{}') into forms
      from (select v from jsonb_array_elements_text(case when jsonb_typeof(a->'forms') = 'array' then a->'forms' else '[]' end) v
            where v in ('open','why','closed','lead') limit 60) f;
    select coalesce(array_agg(distinct v), '{}') into ev
      from jsonb_array_elements_text(case when jsonb_typeof(a->'ev') = 'array' then a->'ev' else '[]' end) v where v = any(notes) and v = any(v_fact);
    w3 := left(coalesce(case when jsonb_typeof(a->'w3') = 'string' then a->>'w3' end, ''), 3000);

    -- เส้นเชื่อม: นับเฉพาะคู่ที่ทั้งสองปลายอยู่ในบันทึก
    for lk in select e from jsonb_array_elements(case when jsonb_typeof(a->'links') = 'array' then a->'links' else '[]' end) e limit 60 loop
      if jsonb_typeof(lk) = 'array' and jsonb_array_length(lk) = 2 and lk->>0 = any(notes) and lk->>1 = any(notes) then
        links := links || array[[lk->>0, lk->>1]];
        if (v_role->>(lk->>0))::int > (v_role->>(lk->>1))::int then backward := backward + 1; end if;
      end if;
    end loop;
    -- มีทางจากบันทึกต้นเหตุ (role 0) ไปถึงอาการ cwait หรือไม่
    select coalesce(array_agg(n), '{}') into frontier from unnest(notes) n where (v_role->>n)::int = 0;
    seen := frontier;
    while cardinality(frontier) > 0 and not chain loop
      if 'cwait' = any(frontier) then chain := true; exit; end if;
      select coalesce(array_agg(distinct links[g.ix][2]), '{}') into frontier
        from generate_subscripts(links, 1) g(ix) where links[g.ix][1] = any(frontier) and not (links[g.ix][2] = any(seen));
      seen := seen || frontier;
    end loop;

    if cardinality(ev) >= 2 and char_length(trim(w3)) >= 10 then
      deep := (select count(*) from unnest(forms) f where f = 'why');
      lead := (select count(*) from unnest(forms) f where f = 'lead');
      s_plan := (case when a->>'obj' = 'a' then 0.1::float8 else 0::float8 end) + (case when a->>'open' = 'a' then 0.1::float8 else 0::float8 end)
              + (case when 'cook' = any(who) or 'rider' = any(who) then 0.1::float8 else 0::float8 end);
      s_ask := greatest(0::float8, least(0.3::float8, deep * 0.1::float8) - lead * 0.1::float8);
      s_board := (case when chain then 0.4::float8 else 0::float8 end) + (case when backward > 0::float8 then 0::float8 else 0.1::float8 end);
      s_ev := case when exists (select 1 from unnest(ev) e where (v_role->>e)::int = 0::float8) then 0.2::float8 else 0.05::float8 end;
      s_write := (case when w3 ~ '(จด|ออร์เดอร์|แอป|ซ้ำ|ระบบ|ใบสั่ง)' then 0.2::float8 else 0::float8 end) + (case when w3 ~ '(ขี้เกียจ|อู้)' then -0.1::float8 else 0::float8 end);
      tot := s_plan + s_ask + s_board + s_ev + s_write;
      p3 := floor(greatest(0, least(1.5, floor(tot * 10 + 0.5) / 10)) * 2 + 0.5) / 2;
    end if;
  end if;

  return least(4, (p1 + p2 + p3)::numeric);
end;
$$;

create or replace function public.l4_time_(L jsonb)
returns float8
language sql immutable set search_path = ''
as $$
  with p as (select (L->'fridge'->>0)::int fx, (L->'fridge'->>1)::int fy, (L->'prep'->>0)::int px, (L->'prep'->>1)::int py,
                    (L->'stove'->>0)::int sx, (L->'stove'->>1)::int sy, (L->'serve'->>0)::int vx, (L->'serve'->>1)::int vy,
                    (L->'sink'->>0)::int kx, (L->'sink'->>1)::int ky)
  select 40 + ((abs(fx-px)+abs(fy-py)) + (abs(px-sx)+abs(py-sy)) + (abs(sx-vx)+abs(sy-vy))
              + ((abs(vx-kx)+abs(vy-ky)) + (abs(kx-sx)+abs(ky-sy)))::float8 / 3) * 1.5
  from p;
$$;
revoke all on function public.l4_time_(jsonb) from public, anon, authenticated;
revoke all on function public.l4_score_(bigint) from public, anon, authenticated;

create or replace function public.run_score_(p_run bigint)
returns numeric
language plpgsql stable security definer set search_path = ''
as $$
declare v_scorer text;
begin
  select l.scorer into v_scorer from public.game_runs r join public.game_levels l on l.level_no = r.level_no where r.id = p_run;
  if v_scorer = 'l1_eras'    then return public.l1_score_(p_run); end if;
  if v_scorer = 'l2_garage'  then return public.l2_score_(p_run); end if;
  if v_scorer = 'l3_kitchen' then return public.l3_score_(p_run); end if;
  if v_scorer = 'l4_chai'    then return public.l4_score_(p_run); end if;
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
values (4, 'ด่าน 4 ครัววุ่นวายของลุงชัย', 5, null, 'missions', 5, 'l4_chai')
on conflict (level_no) do update set grader = 'missions', design_total = 5, scorer = 'l4_chai';

insert into public.level_missions (level_no, mission_id, max, n) values
  (4, 'tag', 1.5, 1), (4, 'layout', 1, 1), (4, 'interview', 1.5, 1)
on conflict (level_no, mission_id) do update set max = excluded.max, n = excluded.n;
delete from public.level_items where level_no = 4;
insert into public.level_items (level_no, mission_id, item_id, answer) values
  (4, 'tag', 'tags', '{}'), (4, 'layout', 'layout', '{}'), (4, 'interview', 'inv', '{}');

insert into public.level_parts (level_no, part_key, title, max, min_chars) values
  (4, 'plan', 'แผนสัมภาษณ์คนจริง', 1, 20)
on conflict (level_no, part_key) do update set title = excluded.title, max = excluded.max, min_chars = excluded.min_chars;
