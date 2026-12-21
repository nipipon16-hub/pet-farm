-- =====================================================================
-- ขั้นที่ 6: ดวลสัตว์ — รันหลังไฟล์ 05
-- กติกา (ตั้งต้น): ท้าเพื่อนแล้วผลออกทันที (ไม่ต้องรอรับ), เล่นได้ไม่จำกัด
--   โอกาสชนะ = 50% + 5% × (ขั้นของเรา − ขั้นของเพื่อน) จำกัดไว้ 20–80%  → สัตว์ที่โตกว่าได้เปรียบเล็กน้อย
--   สุ่มผลที่เซิร์ฟเวอร์เท่านั้น / ต้องฟักแล้วทั้งสองฝ่าย / ดวลตัวเองไม่ได้
--   ตารางรายสัปดาห์ (จันทร์–อาทิตย์ เวลาไทย) นับชนะ แต่ชนะเพื่อนคนเดิมนับได้สูงสุดวันละ 3 ครั้ง (กันปั๊มอันดับ)
--   กันสแปมเซิร์ฟเวอร์: ท้าได้สูงสุด 200 ครั้ง/วัน/คน
-- ครูให้แต้มรางวัลอันดับต้นๆ ด้วย teacher_add_points(kind='reward') เอง
-- =====================================================================

create table if not exists public.pet_duels (
  id            bigint generated always as identity primary key,
  challenger_id uuid not null references public.profiles(id) on delete cascade,
  opponent_id   uuid not null references public.profiles(id) on delete cascade,
  winner_id     uuid not null references public.profiles(id) on delete cascade,
  challenger_stage int not null,
  opponent_stage   int not null,
  win_prob      numeric(4,2) not null,
  played_on     date not null,
  created_at    timestamptz not null default now(),
  check (challenger_id <> opponent_id),
  check (winner_id in (challenger_id, opponent_id))
);
create index if not exists pet_duels_played_idx on public.pet_duels(played_on);
alter table public.pet_duels enable row level security;
revoke all on public.pet_duels from anon, authenticated;   -- ใช้ผ่านฟังก์ชันเท่านั้น

-- ---------- ท้าดวล ----------
create or replace function public.duel(p_opponent uuid)
returns jsonb
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_me    public.profiles%rowtype;
  v_opp   public.profiles%rowtype;
  v_prob  numeric;
  v_win   boolean;
  v_today date := public.bkk_today();
begin
  select * into v_me from public.profiles where id = auth.uid();
  if not found or v_me.role <> 'student' then raise exception 'ดวลได้เฉพาะนักเรียน'; end if;
  if v_me.pet_stage < 1 then raise exception 'ต้องฟักสัตว์ก่อนถึงจะดวลได้'; end if;
  if p_opponent = v_me.id then raise exception 'ดวลกับตัวเองไม่ได้'; end if;

  select * into v_opp from public.profiles where id = p_opponent and role = 'student' and pet_stage >= 1;
  if not found then raise exception 'สัตว์ของเพื่อนคนนี้ยังดวลไม่ได้ (ต้องฟักแล้ว)'; end if;

  if (select count(*) from public.pet_duels where challenger_id = v_me.id and played_on = v_today) >= 200 then
    raise exception 'วันนี้ดวลครบ 200 ครั้งแล้ว พักก่อนนะ';
  end if;

  v_prob := greatest(0.20, least(0.80, 0.50 + 0.05 * (v_me.pet_stage - v_opp.pet_stage)));
  v_win  := random() < v_prob;                       -- สุ่มที่เซิร์ฟเวอร์

  insert into public.pet_duels (challenger_id, opponent_id, winner_id, challenger_stage, opponent_stage, win_prob, played_on)
  values (v_me.id, v_opp.id, case when v_win then v_me.id else v_opp.id end,
          v_me.pet_stage, v_opp.pet_stage, v_prob, v_today);

  return jsonb_build_object('won', v_win, 'win_prob', v_prob,
    'opponent_name', coalesce(v_opp.full_name, split_part(v_opp.email, '@', 1)),
    'my_stage', v_me.pet_stage, 'opponent_stage', v_opp.pet_stage);
end;
$$;
revoke all on function public.duel(uuid) from public, anon;
grant execute on function public.duel(uuid) to authenticated;

-- ---------- ตารางอันดับรายสัปดาห์ ----------
create or replace function public.duel_board(p_week_start date default null)
returns table (student_id uuid, display_name text, pet_stage int, wins bigint, played bigint, rank bigint)
language sql stable security definer set search_path = ''
as $$
  with w as (
    select date_trunc('week', coalesce(p_week_start, public.bkk_today()))::date as d0   -- วันจันทร์
  ), d as (
    select x.* from public.pet_duels x, w where x.played_on >= w.d0 and x.played_on < w.d0 + 7
  ), wins_capped as (        -- ชนะคนเดิมนับได้สูงสุด 3 ครั้ง/วัน
    select winner_id, least(count(*), 3) as c
    from d
    group by winner_id, case when winner_id = challenger_id then opponent_id else challenger_id end, played_on
  ), wins as (
    select winner_id, sum(c)::bigint as wins from wins_capped group by winner_id
  ), played as (
    select pid, count(*) as n from (
      select challenger_id as pid from d union all select opponent_id from d) t group by pid
  )
  select p.id, coalesce(p.full_name, split_part(p.email, '@', 1)), p.pet_stage,
         coalesce(wins.wins, 0), coalesce(played.n, 0),
         rank() over (order by coalesce(wins.wins, 0) desc)
  from public.profiles p
  left join wins on wins.winner_id = p.id
  left join played on played.pid = p.id
  where p.role = 'student' and p.pet_stage >= 1 and auth.uid() is not null
  order by 4 desc, 2;
$$;
revoke all on function public.duel_board(date) from public, anon;
grant execute on function public.duel_board(date) to authenticated;

-- ---------- ประวัติการดวลของฉัน (10 ครั้งล่าสุด) ----------
create or replace function public.my_recent_duels()
returns table (played_at timestamptz, opponent_name text, i_challenged boolean, won boolean)
language sql stable security definer set search_path = ''
as $$
  select d.created_at,
         coalesce(o.full_name, split_part(o.email, '@', 1)),
         d.challenger_id = auth.uid(),
         d.winner_id = auth.uid()
  from public.pet_duels d
  join public.profiles o on o.id = case when d.challenger_id = auth.uid() then d.opponent_id else d.challenger_id end
  where auth.uid() in (d.challenger_id, d.opponent_id)
  order by d.created_at desc limit 10;
$$;
revoke all on function public.my_recent_duels() from public, anon;
grant execute on function public.my_recent_duels() to authenticated;
