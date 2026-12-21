-- ด่าน 11 สงครามคู่แข่ง (ย้ายจาก GameL11 ของ Apps Script) — รันหลังไฟล์ 08
-- คะแนนตามแบบเดิม: เกม 6.5 (3 ภารกิจ) + งานครูตรวจ 1.5 = 8 · ตั้งต้น 7 เพื่อให้ด่าน 7–12 รวมไม่เกิน 35 (คิดตามสัดส่วน)
-- เฉลยดึงอัตโนมัติจากโค้ดเกมเดิม (รูปแบบเดียวกับที่เกมส่งมาตอนนักเรียนตอบ)

insert into public.game_levels (level_no, title, max_score, max_attempts, grader, design_total)
values (11, 'ด่าน 11 สงครามคู่แข่ง', 7, null, 'missions', 8)
on conflict (level_no) do update set grader = 'missions', design_total = 8;

insert into public.level_missions (level_no, mission_id, max, n) values
  (11, 'm1', 2, 6),   -- เพิ่มมูลค่าแบบไหน (quiz)
  (11, 'm2', 3, 8),   -- ประทับตราคุ้มครอง (quiz)
  (11, 'm3', 1.5, 4)   -- ศาลทรัพย์สินทางปัญญา (quiz)
on conflict (level_no, mission_id) do update set max = excluded.max, n = excluded.n;

delete from public.level_items where level_no = 11;
insert into public.level_items (level_no, mission_id, item_id, answer) values
  (11, 'm1', 'q0', '0'),
  (11, 'm1', 'q1', '1'),
  (11, 'm1', 'q2', '2'),
  (11, 'm1', 'q3', '3'),
  (11, 'm1', 'q4', '1'),
  (11, 'm1', 'q5', '3'),
  (11, 'm2', 'q0', '2'),
  (11, 'm2', 'q1', '3'),
  (11, 'm2', 'q2', '0'),
  (11, 'm2', 'q3', '1'),
  (11, 'm2', 'q4', '1'),
  (11, 'm2', 'q5', '0'),
  (11, 'm2', 'q6', '1'),
  (11, 'm2', 'q7', '3'),
  (11, 'm3', 'q0', '0'),
  (11, 'm3', 'q1', '0'),
  (11, 'm3', 'q2', '0'),
  (11, 'm3', 'q3', '0');

insert into public.level_parts (level_no, part_key, title, max, min_chars) values
  (11, 'sum', 'กิจกรรม 3.1 เพิ่มมูลค่าให้เทคโนโลยี', 1.5, 40)
on conflict (level_no, part_key) do update set title = excluded.title, max = excluded.max, min_chars = excluded.min_chars;
