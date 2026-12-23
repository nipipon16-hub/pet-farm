-- ขั้นที่ 9: ตลาดนัดผลงาน ด่าน 12 (ไม่มีคะแนน) — รันหลัง levels/level12.sql
-- นักเรียนวางการ์ดหน้าร้านจากภารกิจ 3 ของด่าน 12 (งานส่วน 'card') แล้วเดินตลาดซื้อของเพื่อนด้วยเหรียญตลาด 1000 เหรียญ
-- กติกา (เซิร์ฟเวอร์ตรวจทั้งหมด):
--   ซื้อของตัวเองไม่ได้ · ซื้อจากเพื่อนคนเดียวกันได้ครั้งเดียว · ต้องเลือกเหตุผล 1 ใน 3 และเขียนคำแนะนำ 15–300 ตัวอักษร
--   เหรียญไม่พอซื้อไม่ได้ · ครูเปิดดูตลาดได้แต่ซื้อไม่ได้ · ใช้การ์ดใบล่าสุดของแต่ละคน
--   ราคาบนการ์ดบังคับให้อยู่ 1–1000 · รูปต้องเป็นรูปฝังในข้อมูล (data:image) ที่ไม่มีอักขระแปลก กันการแทรกโค้ด

create table if not exists public.market_buys (
  id         bigint generated always as identity primary key,
  buyer_id   uuid not null references public.profiles(id) on delete cascade,
  seller_id  uuid not null references public.profiles(id) on delete cascade,
  price      int  not null check (price between 1 and 1000),
  reason     text not null check (reason in ('แก้ปัญหาได้จริง', 'เพิ่มมูลค่าน่าสนใจ', 'คุ้มราคา')),
  comment    text not null check (char_length(comment) between 15 and 300),
  created_at timestamptz not null default now(),
  unique (buyer_id, seller_id),
  check (buyer_id <> seller_id)
);
alter table public.market_buys enable row level security;
revoke all on public.market_buys from anon, authenticated;   -- อ่าน/เขียนผ่านฟังก์ชันเท่านั้น

-- การ์ดใบล่าสุดของนักเรียนแต่ละคน ทำความสะอาดข้อมูลก่อนส่งออก
create or replace function public.market_cards_()
returns table (seller_id uuid, owner text, name text, price int, tagline text, thumb text, points jsonb, mark text)
language sql stable security definer set search_path = ''
as $$
  select c.student_id,
         coalesce(p.full_name, split_part(p.email, '@', 1)),
         left(coalesce(c.content->>'name', 'สินค้า'), 60),
         case when jsonb_typeof(c.content->'price') = 'number'
              then greatest(1, least(1000, round((c.content->>'price')::numeric)))::int else 100 end,
         left(coalesce(c.content->>'tagline', ''), 140),
         case when c.content->>'thumb' ~ '^(thumb:)?data:image/(png|jpeg|webp|gif|svg\+xml)[;,][A-Za-z0-9+/=%;,._:-]*$'
              then c.content->>'thumb' else '' end,
         coalesce((select jsonb_agg(left(x, 100)) from (
                     select x from jsonb_array_elements_text(case when jsonb_typeof(c.content->'points') = 'array' then c.content->'points' else '[]' end) x
                     limit 5) q), '[]'),
         case when c.content->>'mark' in ('™', '®', '©') then c.content->>'mark' else '' end
  from (select distinct on (s.student_id) s.student_id, s.content, s.submitted_at
        from public.level_part_subs s
        where s.level_no = 12 and s.part_key = 'card'
        order by s.student_id, s.submitted_at desc) c
  join public.profiles p on p.id = c.student_id and p.role = 'student';
$$;
revoke all on function public.market_cards_() from public, anon, authenticated;

create or replace function public.game_market(p_room text default '')
returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
declare v_me public.profiles; v_spent int; v_bought int; v_mine jsonb; v_cards jsonb; v_cmts jsonb;
begin
  v_me := public.game_me_(12);
  select coalesce(sum(price), 0), count(*) into v_spent, v_bought from public.market_buys where buyer_id = v_me.id;

  select case when exists (select 1 from public.market_cards_() c where c.seller_id = v_me.id) then
           jsonb_build_object(
             'sales',  (select count(*) from public.market_buys b where b.seller_id = v_me.id),
             'earned', (select coalesce(sum(b.price), 0) from public.market_buys b where b.seller_id = v_me.id),
             'reviews', coalesce((select jsonb_agg(jsonb_build_object('reason', b.reason, 'comment', b.comment) order by b.created_at desc)
                                  from public.market_buys b where b.seller_id = v_me.id), '[]'))
         end into v_mine;

  select coalesce(jsonb_agg(jsonb_build_object(
           'seller', c.seller_id::text, 'owner', c.owner, 'name', c.name, 'price', c.price, 'tagline', c.tagline,
           'thumb', c.thumb, 'points', c.points, 'mark', c.mark,
           'bought', exists (select 1 from public.market_buys b where b.buyer_id = v_me.id and b.seller_id = c.seller_id))
         order by c.name), '[]')
    into v_cards
  from public.market_cards_() c where c.seller_id <> v_me.id;

  select coalesce(jsonb_agg(jsonb_build_object('seller', b.seller_id::text, 'reason', b.reason, 'comment', b.comment) order by b.created_at desc), '[]')
    into v_cmts from public.market_buys b where b.buyer_id = v_me.id;

  return jsonb_build_object(
    'coins', 1000,
    'left', case when v_me.role = 'student' then 1000 - v_spent else 0 end,   -- ครูดูได้อย่างเดียว
    'bought', v_bought, 'mine', v_mine, 'my_comments', v_cmts, 'cards', v_cards);
end;
$$;

create or replace function public.game_buy(p_seller text, p_reason text, p_comment text)
returns jsonb
language plpgsql volatile security definer set search_path = ''
as $$
declare v_me public.profiles; v_seller uuid; v_price int; v_spent int; v_cm text := trim(coalesce(p_comment, ''));
begin
  v_me := public.game_me_(12);
  if v_me.role <> 'student' then raise exception 'not_allowed'; end if;
  begin v_seller := p_seller::uuid; exception when others then raise exception 'market_no_card'; end;
  if v_seller = v_me.id then raise exception 'market_self'; end if;
  select c.price into v_price from public.market_cards_() c where c.seller_id = v_seller;
  if not found then raise exception 'market_no_card'; end if;
  if p_reason not in ('แก้ปัญหาได้จริง', 'เพิ่มมูลค่าน่าสนใจ', 'คุ้มราคา') then raise exception 'market_reason'; end if;
  if char_length(v_cm) < 15 then raise exception 'too_short'; end if;
  if char_length(v_cm) > 300 then raise exception 'too_long'; end if;

  perform 1 from public.profiles where id = v_me.id for update;   -- ทีละคำขอ กันกดซื้อพร้อมกันจนเหรียญติดลบ
  if exists (select 1 from public.market_buys where buyer_id = v_me.id and seller_id = v_seller) then raise exception 'market_bought'; end if;
  select coalesce(sum(price), 0) into v_spent from public.market_buys where buyer_id = v_me.id;
  if v_spent + v_price > 1000 then raise exception 'market_coins'; end if;

  insert into public.market_buys (buyer_id, seller_id, price, reason, comment)
  values (v_me.id, v_seller, v_price, p_reason, v_cm);
  return public.game_market('');
end;
$$;

revoke all on function public.game_market(text) from public, anon;
revoke all on function public.game_buy(text, text, text) from public, anon;
grant execute on function public.game_market(text) to authenticated;
grant execute on function public.game_buy(text, text, text) to authenticated;
