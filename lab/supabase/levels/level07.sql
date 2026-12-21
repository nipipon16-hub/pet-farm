-- ด่าน 7 โรงช่าง (ย้ายจาก GameL7 ของ Apps Script) — รันหลังไฟล์ 08
-- คะแนนตามแบบเดิม: เกม 6.5 (3 ภารกิจ) + งานครูตรวจ 1.5 = 8 · ตั้งต้น 7 เพื่อให้ด่าน 7–12 รวมไม่เกิน 35 (คิดตามสัดส่วน)
-- เฉลยดึงอัตโนมัติจากโค้ดเกมเดิม (รูปแบบเดียวกับที่เกมส่งมาตอนนักเรียนตอบ)

insert into public.game_levels (level_no, title, max_score, max_attempts, grader, design_total)
values (7, 'ด่าน 7 โรงช่าง', 7, null, 'missions', 8)
on conflict (level_no) do update set grader = 'missions', design_total = 8;

insert into public.level_missions (level_no, mission_id, max, n) values
  (7, 'm1', 2, 6),   -- เรียงขั้นตอนสร้าง (sortTap)
  (7, 'm2', 2.5, 6),   -- เครื่องมือและความปลอดภัย (quiz)
  (7, 'm3', 2, 5)   -- ประกอบชั้นวาง (place)
on conflict (level_no, mission_id) do update set max = excluded.max, n = excluded.n;

delete from public.level_items where level_no = 7;
insert into public.level_items (level_no, mission_id, item_id, answer) values
  (7, 'm1', 'p0', '0'),
  (7, 'm1', 'p1', '1'),
  (7, 'm1', 'p2', '2'),
  (7, 'm1', 'p3', '3'),
  (7, 'm1', 'p4', '4'),
  (7, 'm1', 'p5', '5'),
  (7, 'm2', 'q0', '0'),
  (7, 'm2', 'q1', '0'),
  (7, 'm2', 'q2', '0'),
  (7, 'm2', 'q3', '0'),
  (7, 'm2', 'q4', '0'),
  (7, 'm2', 'q5', '0'),
  (7, 'm3', 'sL', '"side"'),
  (7, 'm3', 'sR', '"side"'),
  (7, 'm3', 'top', '"shelf"'),
  (7, 'm3', 'back', '"back"'),
  (7, 'm3', 'mid', '"shelf"');

insert into public.level_parts (level_no, part_key, title, max, min_chars) values
  (7, 'sum', 'กิจกรรม 2.5 ความปลอดภัยในการสร้าง (สรุปสั้น)', 1.5, 40)
on conflict (level_no, part_key) do update set title = excluded.title, max = excluded.max, min_chars = excluded.min_chars;
