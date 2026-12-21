-- ด่าน 5 ห้องประชุมนักประดิษฐ์ (ย้ายจาก GameL5 ของ Apps Script) — รันหลังไฟล์ 08
-- คะแนนตามแบบเดิม: เกม 5.5 (3 ภารกิจ) + งานครูตรวจ 1.5 = 7
-- เฉลยดึงอัตโนมัติจากโค้ดเกมเดิม (รูปแบบเดียวกับที่เกมส่งมาตอนนักเรียนตอบ)

insert into public.game_levels (level_no, title, max_score, max_attempts, grader, design_total)
values (5, 'ด่าน 5 ห้องประชุมนักประดิษฐ์', 7, null, 'missions', 7)
on conflict (level_no) do update set grader = 'missions', design_total = 7;

insert into public.level_missions (level_no, mission_id, max, n) values
  (5, 'm1', 2, 6),   -- คัดแหล่งข้อมูล (quiz)
  (5, 'm2', 2, 8),   -- ระดมความคิด (quiz, pickMany)
  (5, 'm3', 1.5, 3)   -- ตารางตัดสินใจ (quiz)
on conflict (level_no, mission_id) do update set max = excluded.max, n = excluded.n;

delete from public.level_items where level_no = 5;
insert into public.level_items (level_no, mission_id, item_id, answer) values
  (5, 'm1', 'q0', '0'),
  (5, 'm1', 'q1', '1'),
  (5, 'm1', 'q2', '0'),
  (5, 'm1', 'q3', '1'),
  (5, 'm1', 'q4', '1'),
  (5, 'm1', 'q5', '0'),
  (5, 'm2', 'r1', '0'),
  (5, 'm2', 'r2', '0'),
  (5, 'm2', 'k0', 'true'),
  (5, 'm2', 'k1', 'false'),
  (5, 'm2', 'k2', 'true'),
  (5, 'm2', 'k3', 'false'),
  (5, 'm2', 'k4', 'true'),
  (5, 'm2', 'k5', 'false'),
  (5, 'm3', 'q0', '1'),
  (5, 'm3', 'q1', '0'),
  (5, 'm3', 'q2', '0');

insert into public.level_parts (level_no, part_key, title, max, min_chars) values
  (5, 'sum', 'กิจกรรม 2.3 เลือกไอเดียแก้ปัญหา (สรุปสั้น)', 1.5, 40)
on conflict (level_no, part_key) do update set title = excluded.title, max = excluded.max, min_chars = excluded.min_chars;
