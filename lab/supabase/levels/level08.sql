-- ด่าน 8 ห้องทดสอบ (ย้ายจาก GameL8 ของ Apps Script) — รันหลังไฟล์ 08
-- คะแนนตามแบบเดิม: เกม 3.5 (3 ภารกิจ) + งานครูตรวจ 1.5 = 5
-- เฉลยดึงอัตโนมัติจากโค้ดเกมเดิม (รูปแบบเดียวกับที่เกมส่งมาตอนนักเรียนตอบ)

insert into public.game_levels (level_no, title, max_score, max_attempts, grader, design_total)
values (8, 'ด่าน 8 ห้องทดสอบ', 5, null, 'missions', 5)
on conflict (level_no) do update set grader = 'missions', design_total = 5;

insert into public.level_missions (level_no, mission_id, max, n) values
  (8, 'm1', 1.5, 3),   -- ไฟฉายเสียตรงไหน (quiz)
  (8, 'm2', 1, 5),   -- ทดสอบแบบไหน (quiz)
  (8, 'm3', 1, 3)   -- อ่านผลทดสอบ (quiz)
on conflict (level_no, mission_id) do update set max = excluded.max, n = excluded.n;

delete from public.level_items where level_no = 8;
insert into public.level_items (level_no, mission_id, item_id, answer) values
  (8, 'm1', 'q0', '1'),
  (8, 'm1', 'q1', '0'),
  (8, 'm1', 'q2', '2'),
  (8, 'm2', 'q0', '0'),
  (8, 'm2', 'q1', '1'),
  (8, 'm2', 'q2', '2'),
  (8, 'm2', 'q3', '0'),
  (8, 'm2', 'q4', '2'),
  (8, 'm3', 'q0', '1'),
  (8, 'm3', 'q1', '0'),
  (8, 'm3', 'q2', '0');

insert into public.level_parts (level_no, part_key, title, max, min_chars) values
  (8, 'sum', 'กิจกรรม 2.6 ทำไมต้องทดสอบ (สรุปสั้น)', 1.5, 40)
on conflict (level_no, part_key) do update set title = excluded.title, max = excluded.max, min_chars = excluded.min_chars;
