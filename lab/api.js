// ตัวกลางระหว่างหน้าเว็บ/เกมร้านก๋วยเตี๋ยว กับระบบหลังบ้าน
// ทุกหน้าเรียก LabAPI.xxx() เท่านั้น ภายหลังจะใส่ AppsScriptAPI ที่มีชื่อฟังก์ชันเดียวกันได้
(function () {
  const cfg = window.LAB_CONFIG || {};
  const ready = !!(cfg.SUPABASE_URL && cfg.SUPABASE_ANON_KEY && window.supabase);
  const sb = ready ? window.supabase.createClient(cfg.SUPABASE_URL, cfg.SUPABASE_ANON_KEY) : null;

  const SupabaseAPI = {
    isConfigured: () => ready,

    async signIn() {
      const { error } = await sb.auth.signInWithOAuth({
        provider: 'google',
        options: {
          redirectTo: location.origin + location.pathname,
          queryParams: { hd: cfg.SCHOOL_DOMAIN, prompt: 'select_account' } // แค่ช่วยกรองหน้าเลือกบัญชี ตัวกั้นจริงอยู่ใน SQL
        }
      });
      if (error) throw error;
    },

    async signOut() { await sb.auth.signOut(); },

    async getSession() {
      const { data } = await sb.auth.getSession();
      return data.session;
    },

    onAuthChange(cb) { sb.auth.onAuthStateChange((_e, session) => cb(session)); },

    async getMyProfile() {
      const { data: { user } } = await sb.auth.getUser();
      if (!user) return null;
      const { data, error } = await sb.from('profiles').select('*').eq('id', user.id).single();
      if (error) throw error;
      return data;
    },

    // ครูเท่านั้นที่ได้ทุกแถว (RLS ตัดสิน ไม่ใช่หน้าเว็บ)
    async listProfiles() {
      const { data, error } = await sb.from('profiles').select('*').order('email');
      if (error) throw error;
      return data;
    },

    async getPointBalance(studentId) {
      const { data, error } = await sb.rpc('point_balance', studentId ? { p_student: studentId } : {});
      if (error) throw error;
      return data;
    },

    async getMyLedger() {
      const { data, error } = await sb.from('point_ledger')
        .select('amount, kind, reason, created_at').order('created_at', { ascending: false }).limit(20);
      if (error) throw error;
      return data;
    },

    async teacherAddPoints(studentId, amount, reason, kind = 'volunteer') {
      const { data, error } = await sb.rpc('teacher_add_points',
        { p_student: studentId, p_amount: amount, p_reason: reason, p_kind: kind });
      if (error) throw error;
      return data; // ยอดใหม่
    },

    async getShopItems() {
      const { data, error } = await sb.from('shop_items').select('*').order('code');
      if (error) throw error;
      return data;
    },

    async buyHatchPotion() {
      const { data, error } = await sb.rpc('buy_hatch_potion');
      if (error) throw error;
      return data; // { balance, pet_stage }
    },

    async teacherSetItem(code, price, active = true) {
      const { error } = await sb.rpc('teacher_set_item', { p_code: code, p_price: price, p_active: active });
      if (error) throw error;
    },

    // ===== เกมร้านก๋วยเตี๋ยว: เกมเรียกแค่ 3 ฟังก์ชันนี้ =====
    async getMyLevels() {
      const { data, error } = await sb.rpc('my_level_summary');
      if (error) throw error;
      return data;
    },

    // ส่ง "คำตอบ/สิ่งที่นักเรียนทำ" เท่านั้น ห้ามส่งคะแนน — เซิร์ฟเวอร์ตรวจเอง
    async submitLevel(levelNo, answers) {
      const { data, error } = await sb.rpc('submit_level', { p_level: levelNo, p_answers: answers });
      if (error) throw error;
      return data; // { score, best, max_score, attempt_no, attempts_left, on_time, volunteer_awarded }
    },

    async teacherGetAttempts() {
      const { data, error } = await sb.from('level_attempts')
        .select('student_id, level_no, attempt_no, score, on_time, submitted_at').order('submitted_at');
      if (error) throw error;
      return data;
    },

    // ===== ประกวดสัตว์ =====
    async getPetShow(month) {
      const { data, error } = await sb.rpc('pet_show_board', month ? { p_month: month } : {});
      if (error) throw error;
      return data;
    },

    async getStarsLeft() {
      const { data, error } = await sb.rpc('my_stars_left_today');
      if (error) throw error;
      return data;
    },

    async giveStar(receiverId) {
      const { data, error } = await sb.rpc('give_star', { p_receiver: receiverId });
      if (error) throw error;
      return data; // { stars_left_today }
    },

    // ===== คะแนนรวม + การเติบโต =====
    async getMyCourseScore() {
      const { data, error } = await sb.rpc('my_course_score');
      if (error) throw error;
      return data[0];
    },

    async getThresholds() {
      const { data, error } = await sb.from('growth_thresholds').select('*').order('stage');
      if (error) throw error;
      return data;
    },

    async teacherScoreTable() {
      const { data, error } = await sb.rpc('teacher_score_table');
      if (error) throw error;
      return data;
    },

    async teacherSetExamScore(studentId, score) {
      const { data, error } = await sb.rpc('teacher_set_exam_score', { p_student: studentId, p_score: score });
      if (error) throw error;
      return data; // ขั้นสัตว์ใหม่
    },

    async teacherSetThreshold(stage, minScore) {
      const { error } = await sb.rpc('teacher_set_threshold', { p_stage: stage, p_min: minScore });
      if (error) throw error;
    },

    // ===== ดวลสัตว์ =====
    async duel(opponentId) {
      const { data, error } = await sb.rpc('duel', { p_opponent: opponentId });
      if (error) throw error;
      return data; // { won, win_prob, opponent_name, my_stage, opponent_stage }
    },

    async getDuelBoard(weekStart) {
      const { data, error } = await sb.rpc('duel_board', weekStart ? { p_week_start: weekStart } : {});
      if (error) throw error;
      return data;
    },

    async getMyRecentDuels() {
      const { data, error } = await sb.rpc('my_recent_duels');
      if (error) throw error;
      return data;
    },

    async getLevels() {
      const { data, error } = await sb.from('game_levels').select('*').order('level_no');
      if (error) throw error;
      return data;
    },

    // ครูตั้งค่าด่าน (ไม่แตะเฉลย: ส่ง p_answer_key = null)
    async teacherUpsertLevel(l) {
      const { error } = await sb.rpc('teacher_upsert_level', {
        p_level: l.level_no, p_title: l.title, p_max_score: l.max_score, p_max_attempts: l.max_attempts,
        p_opens_at: l.opens_at, p_due_at: l.due_at, p_answer_key: null });
      if (error) throw error;
    },

    // ===== งานเขียนที่ครูตรวจ (ด่านแบบภารกิจ) =====
    async teacherPartSubs(levelNo) {
      const { data, error } = await sb.rpc('teacher_part_subs', levelNo ? { p_level: levelNo } : {});
      if (error) throw error;
      return data;
    },

    async teacherGradePart(subId, score) {
      const { error } = await sb.rpc('teacher_grade_part', { p_sub: subId, p_score: score });
      if (error) throw error;
    },

    async teacherGrantAttempt(studentId, levelNo, extra = 1) {
      const { data, error } = await sb.rpc('teacher_grant_attempt', { p_student: studentId, p_level: levelNo, p_extra: extra });
      if (error) throw error;
      return data;
    }
  };

  window.LabAPI = SupabaseAPI;
})();
