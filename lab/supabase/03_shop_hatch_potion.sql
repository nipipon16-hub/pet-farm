-- =====================================================================
-- ขั้นที่ 3: ร้านค้า + ยาเร่งฟัก — รันหลังไฟล์ 02
-- กติกา (ตั้งต้น): ยาเร่งฟัก 10 แต้ม, ใช้ได้เฉพาะตอนยังเป็นไข่ (ขั้น 0) → ฟักเป็นขั้น 1 ทันที ไม่ต้องรออนุมัติ
-- ครูแก้ราคา/ปิดขายได้ผ่านฟังก์ชัน teacher_set_item()
-- =====================================================================

create table if not exists public.shop_items (
  code    text primary key,
  name    text not null,
  price   int  not null check (price between 1 and 1000),
  active  boolean not null default true
);
alter table public.shop_items enable row level security;
revoke all on public.shop_items from anon, authenticated;
grant select on public.shop_items to authenticated;

drop policy if exists shop_items_read on public.shop_items;
create policy shop_items_read on public.shop_items for select to authenticated using (true);

insert into public.shop_items (code, name, price)
values ('hatch_potion', 'ยาเร่งฟัก', 10)
on conflict (code) do nothing;

-- ---------- นักเรียนซื้อยาเร่งฟัก ----------
create or replace function public.buy_hatch_potion()
returns jsonb
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_me      public.profiles%rowtype;
  v_price   int;
  v_balance int;
begin
  -- ล็อกแถวของตัวเอง: กดซื้อรัวๆ หรือเปิดหลายแท็บพร้อมกัน จะถูกทำทีละครั้ง
  select * into v_me from public.profiles where id = auth.uid() for update;
  if not found then raise exception 'ไม่พบบัญชี'; end if;
  if v_me.role <> 'student' then raise exception 'ร้านค้าสำหรับนักเรียน'; end if;
  if v_me.pet_stage <> 0 then raise exception 'สัตว์ของคุณฟักแล้ว ใช้ยาเร่งฟักไม่ได้'; end if;

  select price into v_price from public.shop_items where code = 'hatch_potion' and active;
  if v_price is null then raise exception 'ตอนนี้ร้านปิดขายยาเร่งฟัก'; end if;

  v_balance := coalesce((select sum(amount) from public.point_ledger where student_id = v_me.id), 0);
  if v_balance < v_price then
    raise exception 'แต้มไม่พอ (มี % แต้ม ต้องใช้ % แต้ม)', v_balance, v_price;
  end if;

  insert into public.point_ledger (student_id, amount, kind, reason, created_by)
  values (v_me.id, -v_price, 'spend', 'ซื้อยาเร่งฟัก', v_me.id);

  update public.profiles set pet_stage = 1 where id = v_me.id;

  return jsonb_build_object('balance', v_balance - v_price, 'pet_stage', 1);
end;
$$;
revoke all on function public.buy_hatch_potion() from public, anon;
grant execute on function public.buy_hatch_potion() to authenticated;

-- ---------- ครูแก้ราคา / เปิด-ปิดขาย ----------
create or replace function public.teacher_set_item(p_code text, p_price int, p_active boolean default true)
returns void
language plpgsql volatile security definer set search_path = ''
as $$
begin
  if not public.is_teacher() then raise exception 'เฉพาะครูเท่านั้น'; end if;
  if p_price is null or p_price not between 1 and 1000 then raise exception 'ราคาต้องอยู่ระหว่าง 1–1000 แต้ม'; end if;
  update public.shop_items set price = p_price, active = coalesce(p_active, true) where code = p_code;
  if not found then raise exception 'ไม่พบสินค้า %', p_code; end if;
end;
$$;
revoke all on function public.teacher_set_item(text, int, boolean) from public, anon;
grant execute on function public.teacher_set_item(text, int, boolean) to authenticated;
