-- =====================================================================
-- ขั้นที่ 5: ประกวดสัตว์ประจำเดือน — รันหลังไฟล์ 04
-- กติกา (ตั้งต้น): ให้ดาวได้วันละ 3 ดวง, ให้เพื่อนคนเดิมได้วันละ 1 ดวง, ให้ตัวเองไม่ได้,
--                 ให้ได้เฉพาะสัตว์ที่ฟักแล้ว, วันตัดตามเวลาไทย, อันดับนับใหม่ทุกเดือน
-- ครูให้แต้มรางวัลอันดับต้นๆ ผ่าน teacher_add_points(kind='reward') ที่มีอยู่แล้ว
-- =====================================================================

create table if not exists public.pet_show_stars (
  id          bigint generated always as identity primary key,
  giver_id    uuid not null references public.profiles(id) on delete cascade,
  receiver_id uuid not null references public.profiles(id) on delete cascade,
  given_on    date not null,                 -- วันที่ตามเวลาไทย
  created_at  timestamptz not null default now(),
  check (giver_id <> receiver_id),
  unique (giver_id, receiver_id, given_on)   -- คนเดิมได้วันละ 1 ดวง
);
create index if not exists pet_show_stars_month_idx on public.pet_show_stars(given_on);
alter table public.pet_show_stars enable row level security;
revoke all on public.pet_show_stars from anon, authenticated;   -- ไม่มีสิทธิ์ตรง ใช้ผ่านฟังก์ชันเท่านั้น

create or replace function public.bkk_today()
returns date language sql stable set search_path = '' as $$
  select (now() at time zone 'Asia/Bangkok')::date;
$$;

-- ---------- นักเรียนให้ดาว ----------
create or replace function public.give_star(p_receiver uuid)
returns jsonb
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_me    public.profiles%rowtype;
  v_today date := public.bkk_today();
  v_used  int;
begin
  select * into v_me from public.profiles where id = auth.uid() for update;   -- กดรัวๆ ก็ทำทีละครั้ง
  if not found or v_me.role <> 'student' then raise exception 'ให้ดาวได้เฉพาะนักเรียน'; end if;
  if p_receiver = v_me.id then raise exception 'ให้ดาวตัวเองไม่ได้'; end if;
  if not exists (select 1 from public.profiles where id = p_receiver and role = 'student' and pet_stage >= 1) then
    raise exception 'สัตว์ตัวนี้ยังไม่เข้าประกวด (ต้องฟักแล้ว)';
  end if;

  select count(*) into v_used from public.pet_show_stars where giver_id = v_me.id and given_on = v_today;
  if v_used >= 3 then raise exception 'วันนี้ให้ดาวครบ 3 ดวงแล้ว พรุ่งนี้มาใหม่นะ'; end if;

  insert into public.pet_show_stars (giver_id, receiver_id, given_on) values (v_me.id, p_receiver, v_today)
  on conflict (giver_id, receiver_id, given_on) do nothing;
  if not found then raise exception 'วันนี้ให้ดาวสัตว์ตัวนี้ไปแล้ว'; end if;

  return jsonb_build_object('stars_left_today', 3 - v_used - 1);
end;
$$;
revoke all on function public.give_star(uuid) from public, anon;
grant execute on function public.give_star(uuid) to authenticated;

-- ---------- กระดานประกวด (ไม่เปิดเผยอีเมล / ไม่บอกว่าใครให้ดาวใคร) ----------
create or replace function public.pet_show_board(p_month date default null)
returns table (student_id uuid, display_name text, egg_species int, pet_stage int,
               stars bigint, rank bigint, starred_today boolean)
language sql stable security definer set search_path = ''
as $$
  with m as (
    select date_trunc('month', coalesce(p_month, public.bkk_today()))::date as d0
  ), s as (
    select receiver_id, count(*) as stars
    from public.pet_show_stars, m
    where given_on >= m.d0 and given_on < (m.d0 + interval '1 month')
    group by receiver_id
  )
  select p.id, coalesce(p.full_name, split_part(p.email, '@', 1)), p.egg_species, p.pet_stage,
         coalesce(s.stars, 0),
         rank() over (order by coalesce(s.stars, 0) desc),
         exists (select 1 from public.pet_show_stars x
                 where x.giver_id = auth.uid() and x.receiver_id = p.id and x.given_on = public.bkk_today())
  from public.profiles p left join s on s.receiver_id = p.id
  where p.role = 'student' and p.pet_stage >= 1 and auth.uid() is not null
  order by 5 desc, 2;
$$;
revoke all on function public.pet_show_board(date) from public, anon;
grant execute on function public.pet_show_board(date) to authenticated;

create or replace function public.my_stars_left_today()
returns int
language sql stable security definer set search_path = ''
as $$
  select 3 - count(*)::int from public.pet_show_stars
  where giver_id = auth.uid() and given_on = public.bkk_today();
$$;
revoke all on function public.my_stars_left_today() from public, anon;
grant execute on function public.my_stars_left_today() to authenticated;
