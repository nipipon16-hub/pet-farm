-- ด่าน 10 งานแสดงสินค้า (ย้ายจาก GameL10 ของ Apps Script) — รันหลังไฟล์ 08
-- คะแนนตามแบบเดิม: เกม 2.5 (3 ภารกิจ) + งานครูตรวจ 1.5 = 4
-- เฉลยดึงอัตโนมัติจากโค้ดเกมเดิม (รูปแบบเดียวกับที่เกมส่งมาตอนนักเรียนตอบ)

insert into public.game_levels (level_no, title, max_score, max_attempts, grader, design_total)
values (10, 'ด่าน 10 งานแสดงสินค้า', 4, null, 'missions', 4)
on conflict (level_no) do update set grader = 'missions', design_total = 4;

insert into public.level_missions (level_no, mission_id, max, n) values
  (10, 'm1', 1, 3),   -- ตอบกรรมการ (quiz)
  (10, 'm2', 1, 7),   -- จัดโปสเตอร์ (place)
  (10, 'm3', 0.5, 3)   -- นำเสนอปากเปล่า (quiz)
on conflict (level_no, mission_id) do update set max = excluded.max, n = excluded.n;

delete from public.level_items where level_no = 10;
insert into public.level_items (level_no, mission_id, item_id, answer) values
  (10, 'm1', 'q0', '0'),
  (10, 'm1', 'q1', '0'),
  (10, 'm1', 'q2', '0'),
  (10, 'm2', 'title', '"title"'),
  (10, 'm2', 'who', '"who"'),
  (10, 'm2', 'obj', '"obj"'),
  (10, 'm2', 'how', '"how"'),
  (10, 'm2', 'res', '"res"'),
  (10, 'm2', 'sum', '"sum"'),
  (10, 'm2', 'ref', '"ref"'),
  (10, 'm3', 'q0', '0'),
  (10, 'm3', 'q1', '0'),
  (10, 'm3', 'q2', '0');

insert into public.level_parts (level_no, part_key, title, max, min_chars) values
  (10, 'sum', 'การนำเสนอผลงาน (สรุปสั้น)', 1.5, 40)
on conflict (level_no, part_key) do update set title = excluded.title, max = excluded.max, min_chars = excluded.min_chars;
