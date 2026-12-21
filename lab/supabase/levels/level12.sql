-- ด่าน 12 ตลาดนัดผลงาน (ย้ายจาก GameL12 ของ Apps Script) — รันหลังไฟล์ 08
-- คะแนนตามแบบเดิม: เกม 5.5 (3 ภารกิจ) + งานครูตรวจ 1.5 = 7
-- เฉลยดึงอัตโนมัติจากโค้ดเกมเดิม (รูปแบบเดียวกับที่เกมส่งมาตอนนักเรียนตอบ)

insert into public.game_levels (level_no, title, max_score, max_attempts, grader, design_total)
values (12, 'ด่าน 12 ตลาดนัดผลงาน', 7, null, 'missions', 7)
on conflict (level_no) do update set grader = 'missions', design_total = 7;

insert into public.level_missions (level_no, mission_id, max, n) values
  (12, 'm1', 2, 4),   -- แผนเพิ่มมูลค่า (quiz)
  (12, 'm2', 1.5, 4),   -- แผนคุ้มครอง (quiz)
  (12, 'm3', 2, 6)   -- การ์ดหน้าร้าน (pickMany)
on conflict (level_no, mission_id) do update set max = excluded.max, n = excluded.n;

delete from public.level_items where level_no = 12;
insert into public.level_items (level_no, mission_id, item_id, answer) values
  (12, 'm1', 'q0', '0'),
  (12, 'm1', 'q1', '2'),
  (12, 'm1', 'q2', '3'),
  (12, 'm1', 'q3', '1'),
  (12, 'm2', 'q0', '0'),
  (12, 'm2', 'q1', '0'),
  (12, 'm2', 'q2', '0'),
  (12, 'm2', 'q3', '0'),
  (12, 'm3', 'k0', 'true'),
  (12, 'm3', 'k1', 'false'),
  (12, 'm3', 'k2', 'true'),
  (12, 'm3', 'k3', 'false'),
  (12, 'm3', 'k4', 'false'),
  (12, 'm3', 'k5', 'true');

insert into public.level_parts (level_no, part_key, title, max, min_chars) values
  (12, 'card', 'หน้าร้าน (วางขายในตลาด)', 0, 0),
  (12, 'sum', 'แผนเพิ่มมูลค่าและคุ้มครอง (สรุปสั้น)', 1.5, 40)
on conflict (level_no, part_key) do update set title = excluded.title, max = excluded.max, min_chars = excluded.min_chars;
