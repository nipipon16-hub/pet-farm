-- ด่าน 1 ร้านครูเจข้ามยุค (ย้ายจาก GameL1 ของ Apps Script) — รันหลังไฟล์ 08
-- เกมจำลอง: แต่ละยุค (1G–5G) เลือกซื้ออุปกรณ์ แล้วเปิดร้าน
-- คะแนนเกม (เต็ม 3) คิดที่เซิร์ฟเวอร์ด้วยกติกาเดียวกับเกมเดิม:
--   ต่อยุค: ซื้อเทคโนโลยีหลักของยุคที่ใช้ได้จริง = 1 คะแนน, ซื้อของที่ยังใช้ไม่ได้ในยุคนั้น หักชิ้นละ 0.5 (ต่ำสุด 0)
--   รวม 5 ยุค แล้วย่อเป็นเต็ม 3 ปัดเป็นจำนวนเต็ม  (มินิเกมเสิร์ฟลูกค้าไม่มีผลต่อคะแนน เหมือนเดิม)
-- งานครูตรวจ: กิจกรรม 1.1 ร้านในยุคหน้า 2 คะแนน → รวม 5

alter table public.game_levels add column if not exists scorer text not null default 'missions';

-- กติกาด่าน 1: เทคโนโลยีหลักของแต่ละยุค + ยุคที่อุปกรณ์เริ่มใช้ได้ (99 = ยังไม่มีจริง)
create or replace function public.l1_score_(p_run bigint)
returns numeric
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_key  constant jsonb := '[["phone"],["sms"],["web","video"],["live","app"],["smart","mass"]]';
  v_from constant jsonb := '{"phone":0,"sign":0,"sms":1,"line":0,"video":2,"web":2,"live":3,"app":3,"sensor":4,"led":0,"smart":4,"mass":4,"holo":99}';
  v_shop constant jsonb := '[["phone","sign","sms","app"],["sms","line","video","live"],["web","video","live","sensor"],["live","app","sensor","led"],["smart","mass","holo","live"]]';
  e int; v_pick jsonb; v_hit boolean; v_traps int; v_total numeric := 0; k text;
begin
  for e in 0..4 loop
    select answer into v_pick from public.game_run_answers
    where run_id = p_run and mission_id = 'era' || e and item_id = 'buy';
    if v_pick is null or jsonb_typeof(v_pick) <> 'array' then continue; end if;
    v_hit := false; v_traps := 0;
    for k in select distinct x from jsonb_array_elements_text(v_pick) x loop
      if not (v_shop->e) ? k then continue; end if;                       -- ไม่มีขายในยุคนั้น: ไม่นับ
      if (v_from->>k)::int > e then v_traps := v_traps + 1;               -- ยังใช้ไม่ได้ในยุคนี้
      elsif (v_key->e) ? k then v_hit := true; end if;                    -- เทคโนโลยีหลักของยุค
    end loop;
    v_total := v_total + greatest(0, (case when v_hit then 1 else 0 end) - 0.5 * v_traps);
  end loop;
  return least(3, round(v_total / 5 * 3));
end;
$$;
revoke all on function public.l1_score_(bigint) from public, anon, authenticated;

-- run_score_: เลือกวิธีคิดคะแนนตามด่าน (แทนของไฟล์ 08)
create or replace function public.run_score_(p_run bigint)
returns numeric
language plpgsql stable security definer set search_path = ''
as $$
declare v_scorer text;
begin
  select l.scorer into v_scorer from public.game_runs r join public.game_levels l on l.level_no = r.level_no where r.id = p_run;
  if v_scorer = 'l1_eras' then return public.l1_score_(p_run); end if;
  return (select coalesce(public.half_(sum(least(m.max, m.max * coalesce(c.ok, 0) / m.n))), 0)
          from public.game_runs r
          join public.level_missions m on m.level_no = r.level_no
          left join (select mission_id, count(*) filter (where correct) as ok
                     from public.game_run_answers where run_id = p_run group by mission_id) c on c.mission_id = m.mission_id
          where r.id = p_run);
end;
$$;
revoke all on function public.run_score_(bigint) from public, anon, authenticated;

-- ด่าน 1 (เดิมเป็นด่านตัวอย่างแบบเฉลย → เปลี่ยนเป็นเกมจริง)
insert into public.game_levels (level_no, title, max_score, max_attempts, grader, design_total, scorer)
values (1, 'ด่าน 1 ร้านครูเจข้ามยุค', 5, null, 'missions', 5, 'l1_eras')
on conflict (level_no) do update set title = excluded.title, max_score = excluded.max_score, max_attempts = null,
  grader = 'missions', design_total = 5, scorer = 'l1_eras';

insert into public.level_missions (level_no, mission_id, max, n) values
  (1, 'era0', 0.6, 1), (1, 'era1', 0.6, 1), (1, 'era2', 0.6, 1), (1, 'era3', 0.6, 1), (1, 'era4', 0.6, 1)
on conflict (level_no, mission_id) do update set max = excluded.max, n = excluded.n;

-- รายการซื้อของแต่ละยุค (ค่า answer = ชุดที่ดีที่สุด ใช้แสดงเท่านั้น คะแนนคิดด้วย l1_score_)
delete from public.level_items where level_no = 1;
insert into public.level_items (level_no, mission_id, item_id, answer) values
  (1, 'era0', 'buy', '["phone"]'), (1, 'era1', 'buy', '["sms"]'), (1, 'era2', 'buy', '["video","web"]'),
  (1, 'era3', 'buy', '["app","live"]'), (1, 'era4', 'buy', '["mass","smart"]');

insert into public.level_parts (level_no, part_key, title, max, min_chars) values
  (1, 'f11', 'กิจกรรม 1.1 ร้านในยุคหน้า', 2, 20)
on conflict (level_no, part_key) do update set title = excluded.title, max = excluded.max, min_chars = excluded.min_chars;
