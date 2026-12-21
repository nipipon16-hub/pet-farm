-- ด่าน 9 สำนักพิมพ์ (ย้ายจาก GameL9 ของ Apps Script) — รันหลังไฟล์ 08
-- คะแนนตามแบบเดิม: เกม 3.5 (3 ภารกิจ) + งานครูตรวจ 1.5 = 5
-- เฉลยดึงอัตโนมัติจากโค้ดเกมเดิม (รูปแบบเดียวกับที่เกมส่งมาตอนนักเรียนตอบ)

insert into public.game_levels (level_no, title, max_score, max_attempts, grader, design_total)
values (9, 'ด่าน 9 สำนักพิมพ์', 5, null, 'missions', 5)
on conflict (level_no) do update set grader = 'missions', design_total = 5;

insert into public.level_missions (level_no, mission_id, max, n) values
  (9, 'm1', 1.5, 7),   -- เรียงส่วนของรายงาน (sortTap)
  (9, 'm2', 1, 6),   -- ปากกาแดง (pickMany)
  (9, 'm3', 1, 5)   -- เติมรายงาน (fill)
on conflict (level_no, mission_id) do update set max = excluded.max, n = excluded.n;

delete from public.level_items where level_no = 9;
insert into public.level_items (level_no, mission_id, item_id, answer) values
  (9, 'm1', 'p0', '0'),
  (9, 'm1', 'p1', '1'),
  (9, 'm1', 'p2', '2'),
  (9, 'm1', 'p3', '3'),
  (9, 'm1', 'p4', '4'),
  (9, 'm1', 'p5', '5'),
  (9, 'm1', 'p6', '6'),
  (9, 'm2', 'k0', 'false'),
  (9, 'm2', 'k1', 'true'),
  (9, 'm2', 'k2', 'false'),
  (9, 'm2', 'k3', 'true'),
  (9, 'm2', 'k4', 'true'),
  (9, 'm2', 'k5', 'false'),
  (9, 'm3', 'b0', '"1"'),
  (9, 'm3', 'b1', '"0"'),
  (9, 'm3', 'b2', '"1"'),
  (9, 'm3', 'b3', '"1"'),
  (9, 'm3', 'b4', '"0"');

insert into public.level_parts (level_no, part_key, title, max, min_chars) values
  (9, 'sum', 'กิจกรรม 2.7 รายงานที่ดี (สรุปสั้น)', 1.5, 40)
on conflict (level_no, part_key) do update set title = excluded.title, max = excluded.max, min_chars = excluded.min_chars;
