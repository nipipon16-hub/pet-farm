// ค่าตั้งของฉบับทดลอง Supabase — ใส่ 2 ค่าจาก Supabase Dashboard > Project Settings > API
// ทั้งสองค่านี้เปิดเผยในหน้าเว็บได้ตามปกติ (ความปลอดภัยอยู่ที่ RLS ในฐานข้อมูล)
// ห้ามใส่ service_role key / secret key ที่นี่เด็ดขาด
window.LAB_CONFIG = {
  SUPABASE_URL: '',          // เช่น 'https://abcdefgh.supabase.co'
  SUPABASE_ANON_KEY: '',     // publishable key หรือ anon key
  SCHOOL_DOMAIN: 'warin.ac.th'
};
