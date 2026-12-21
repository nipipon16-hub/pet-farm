# ฟาร์มสัตว์เลี้ยง — ฉบับทดลอง Supabase

โฟลเดอร์นี้แยกจากตัวเปิดแอปของระบบจริง (Apps Script) โดยสิ้นเชิง แก้หรือลบได้โดยไม่กระทบระบบจริง

- ที่อยู่เว็บ: `https://nipipon16-hub.github.io/pet-farm/lab/`
- ขั้นที่ 1: ล็อกอิน Google เฉพาะ @warin.ac.th, profiles ครู/นักเรียน, สุ่มไข่ 1 ใน 10 ที่เซิร์ฟเวอร์, ปุ่มทดสอบโกงระบบ
- ขั้นที่ 2: สมุดบัญชีแต้ม (`supabase/02_point_ledger.sql`) ยอด = ผลรวมรายการ, ครูเพิ่ม/หักแต้มผ่านฟังก์ชันเท่านั้น, หักเกินยอดไม่ได้, แก้/ลบรายการเก่าไม่ได้
- ขั้นที่ 3: ร้านค้า + ยาเร่งฟัก (`supabase/03_shop_hatch_potion.sql`) ราคาเริ่ม 10 แต้ม ใช้ได้ตอนเป็นไข่เท่านั้น → ขั้น 1, ครูแก้ราคา/ปิดขายได้, กดซื้อพร้อมกันหลายครั้งก็หักครั้งเดียว
- ขั้นที่ 4: ส่งงานด่านเกม (`supabase/04_game_levels.sql`) เกมส่งคำตอบ เซิร์ฟเวอร์ตรวจเอง, คะแนน .0/.5, ด่าน 1–6 รวม ≤ 35 และ 7–12 รวม ≤ 35, ส่งได้ไม่จำกัด นับครั้งที่ดีที่สุด (ตั้งจำกัดรายด่านได้ + ครูเพิ่มสิทธิ์รายคน), ส่งตรงเวลาครั้งแรก +1 แต้มจิตอาสา, ด่าน 1 เป็นตัวอย่างทดสอบ
- ขั้นที่ 5: ประกวดสัตว์ประจำเดือน (`supabase/05_pet_show.sql`) ดาววันละ 3 ดวง เพื่อนคนเดิมวันละ 1 ดวง ให้ตัวเองไม่ได้ เฉพาะสัตว์ที่ฟักแล้ว ตัดวันตามเวลาไทย ครูให้แต้มรางวัลอันดับต้นๆ
- ขั้นที่ 6: ดวลสัตว์ (`supabase/06_pet_duel.sql`) ผลออกทันที เล่นไม่จำกัด (กันสแปม 200 ครั้ง/วัน) โอกาสชนะ 50% ± 5%/ขั้น (20–80%) สุ่มที่เซิร์ฟเวอร์ อันดับรายสัปดาห์นับชนะ (ชนะคนเดิมนับได้วันละ 3)
- ขั้นที่ 7: สัตว์โตตามคะแนน (`supabase/07_growth_by_score.sql`) รวม 100 = เกม 70 + สอบ 30 (ครูกรอก) เกณฑ์ขั้น 0.5/20/40/60/80 (ครูแก้ได้) โตแล้วไม่ถอย คำนวณอัตโนมัติด้วย trigger
- ขั้นที่ 8: ด่านแบบภารกิจ (`supabase/08_game_missions.sql`) เกมส่งคำตอบทีละข้อ เซิร์ฟเวอร์ตรวจเฉลยเอง นับคำตอบแรกของข้อ เล่นซ้ำนับรอบดีที่สุด งานเขียนครูตรวจ คำใบ้ 3 ครั้ง ผ่านด่านตรงเวลา +1 แต้มจิตอาสา
- ด่าน 1 ร้านครูเจข้ามยุค: `game/l1.html` + `supabase/levels/level01.sql` เซิร์ฟเวอร์คิดคะแนนจากของที่ซื้อแต่ละยุค (กติกาเดียวกับเกมเดิม)
- ด่าน 5–12 (แบบภารกิจ): `game/l5.html`–`game/l12.html` + `supabase/levels/level05.sql`–`level12.sql` ย้ายจาก GameL5–L12 เปลี่ยนเฉพาะตัวเชื่อมเซิร์ฟเวอร์และจุดส่งคำตอบ เฉลยดึงอัตโนมัติจากโค้ดเดิม · ตลาดนัดผลงานด่าน 12 ยังไม่เปิด
- โปรเจกต์ Supabase ที่ใช้อยู่: `pet-farm-lab` (องค์กร nipitpon, Singapore)

## ตั้งค่าครั้งแรก (ทำครั้งเดียว ประมาณ 20 นาที)

### A) สร้างโปรเจกต์ Supabase
1. https://supabase.com/dashboard → New project (ตั้งชื่อเช่น `pet-farm-lab`, Region: Singapore)
2. ตอนสร้าง ปล่อยช่อง "Automatically expose new tables" ไว้ **ไม่ติ๊ก** (SQL ของเรา GRANT เองแล้ว)
3. SQL Editor → New query → วางไฟล์ `supabase/01_auth_profiles.sql` ทั้งไฟล์ → Run
4. เพิ่มอีเมลครูของคุณ (รันใน SQL Editor):
   ```sql
   insert into public.teacher_emails values ('อีเมลครู@warin.ac.th');
   ```
   ต้องทำ **ก่อน** ล็อกอินครั้งแรก (ถ้าล็อกอินไปแล้ว ดูหัวข้อ "แก้บทบาท" ด้านล่าง)

### B) เปิดล็อกอิน Google
1. Google Cloud Console → APIs & Services → Credentials → Create credentials → OAuth client ID → Web application
   - ถ้าสร้างด้วยบัญชี @warin.ac.th ตั้ง OAuth consent screen เป็น **Internal** ได้ (คนนอกโรงเรียนเข้าไม่ได้ตั้งแต่ชั้น Google)
   - Authorized redirect URI: `https://<project-ref>.supabase.co/auth/v1/callback` (คัดลอกจาก Supabase > Authentication > Sign In / Providers > Google)
2. Supabase → Authentication → Sign In / Providers → Google → เปิด แล้ววาง Client ID และ Client Secret
3. Supabase → Authentication → URL Configuration
   - Site URL: `https://nipipon16-hub.github.io/pet-farm/lab/`
   - Redirect URLs: เพิ่ม `https://nipipon16-hub.github.io/pet-farm/lab/`

### C) ใส่ค่าในเว็บ
แก้ `lab/config.js` ใส่ Project URL และ publishable (anon) key จาก Project Settings > API
**ห้ามใส่ service_role / secret key**

## ตรวจว่าถูกต้อง (เช็กลิสต์)
- [ ] ล็อกอินด้วยบัญชีครู → เห็น "บทบาท: ครู" และตารางรายชื่อทั้งหมด
- [ ] ล็อกอินด้วยบัญชีนักเรียน → เห็นแค่ข้อมูลตัวเอง
- [ ] กด "เริ่มทดสอบ" ด้วยบัญชีนักเรียน → ทุกข้อขึ้น "กันได้ ✓"
- [ ] ลองบัญชี @gmail.com → ต้องเข้าไม่ได้ (ถ้าตั้ง consent เป็น Internal จะโดนกันตั้งแต่ Google, ถ้าไม่ จะโดน SQL กันและขึ้นข้อความเตือน)
- [ ] Supabase > Advisors > Security Advisor ไม่มีคำเตือนสีแดง

## แก้บทบาท (ถ้าล็อกอินก่อนเพิ่มอีเมลครู)
```sql
update public.profiles set role = 'teacher' where email = 'อีเมลครู@warin.ac.th';
```

## หมายเหตุแพ็กเกจฟรี
ถ้าไม่มีคนใช้ 7 วัน Supabase จะพักโปรเจกต์ (มีอีเมลเตือนก่อน) เข้า Dashboard เพื่อเปิดใหม่ได้
