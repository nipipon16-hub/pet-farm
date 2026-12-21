-- ด่าน 6 โต๊ะออกแบบ (ย้ายจาก GameL6 ของ Apps Script) — รันหลังไฟล์ 08
-- คะแนนตามแบบเดิม: เกม 4.5 (3 ภารกิจ) + งานสรุปครูตรวจ 1.5 = 6  · ครูแก้คะแนนเต็มได้ในหน้าตั้งค่าด่าน (คิดตามสัดส่วน)
-- เฉลย = ลำดับตัวเลือกเดิมในโค้ดเกม (เกมสลับตำแหน่งปุ่มบนจอ แต่ส่งหมายเลขตัวเลือกเดิมมา)

insert into public.game_levels (level_no, title, max_score, max_attempts, grader, design_total)
values (6, 'ด่าน 6 โต๊ะออกแบบ', 6, null, 'missions', 6)
on conflict (level_no) do update set grader = 'missions', design_total = 6;

insert into public.level_missions (level_no, mission_id, max, n) values
  (6, 'm1', 2,   4),   -- อ่านภาพสามด้าน
  (6, 'm2', 1.5, 4),   -- แบบนี้ผิดตรงไหน
  (6, 'm3', 1,   4)    -- กระดานหกสมดุล
on conflict (level_no, mission_id) do update set max = excluded.max, n = excluded.n;

insert into public.level_items (level_no, mission_id, item_id, answer) values
  (6, 'm1', 'q0', '0'), (6, 'm1', 'q1', '0'), (6, 'm1', 'q2', '0'), (6, 'm1', 'q3', '0'),
  (6, 'm2', 'q0', '0'), (6, 'm2', 'q1', '1'), (6, 'm2', 'q2', '2'), (6, 'm2', 'q3', '0'),
  (6, 'm3', 'r0', '1'), (6, 'm3', 'r1', '3'), (6, 'm3', 'r2', '0'), (6, 'm3', 'c',  '0')
on conflict (level_no, mission_id, item_id) do update set answer = excluded.answer;

insert into public.level_parts (level_no, part_key, title, max, min_chars) values
  (6, 'sum', 'กิจกรรม 2.4 ทำไมต้องเขียนแบบ (สรุปสั้น)', 1.5, 40)
on conflict (level_no, part_key) do update set title = excluded.title, max = excluded.max, min_chars = excluded.min_chars;
