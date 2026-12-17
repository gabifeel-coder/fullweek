-- FullWeekBG: магазини, техните цени и сигнали от клиентите за различна цена.
-- Пусни този файл веднъж в Supabase след schema.sql: SQL Editor → New query → постави → Run.
-- Може да се пуска и повторно: нищо не се изтрива.
--
-- След това се направи администратор (само ти одобряваш магазините). Пусни отделно, със своя имейл:
--   insert into public.admins (user_id) select id from auth.users where email = 'ТВОЯТ_ИМЕЙЛ' on conflict do nothing;

-- ===== Администратори =====
create table if not exists public.admins (
  user_id uuid primary key references auth.users (id) on delete cascade
);
alter table public.admins enable row level security;
revoke all on public.admins from anon, authenticated;

create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.admins where user_id = auth.uid());
$$;
revoke all on function public.is_admin() from public, anon;
grant execute on function public.is_admin() to authenticated;

-- ===== Магазини =====
-- status: pending (чака одобрение), ok (одобрен, клиентите го виждат), no (отказан).
create table if not exists public.shops (
  id         uuid primary key default gen_random_uuid(),
  owner      uuid not null unique default auth.uid() references auth.users (id) on delete cascade,
  name       text not null check (char_length(btrim(name)) between 2 and 40),
  town       text not null check (char_length(btrim(town)) between 2 and 40),
  address    text not null default '' check (char_length(address) <= 80),
  status     text not null default 'pending' check (status in ('pending', 'ok', 'no')),
  created_at timestamptz not null default now()
);
alter table public.shops enable row level security;
revoke all on public.shops from anon, authenticated;
-- Собственикът пише само име, град и адрес. Статуса го сменя само администратор (admin_set_shop).
grant select, delete on public.shops to authenticated;
grant insert (name, town, address) on public.shops to authenticated;
grant update (name, town, address) on public.shops to authenticated;

drop policy if exists "shops: read"       on public.shops;
drop policy if exists "shops: insert own" on public.shops;
drop policy if exists "shops: update own" on public.shops;
drop policy if exists "shops: delete own" on public.shops;
create policy "shops: read"       on public.shops for select using (status = 'ok' or owner = auth.uid() or public.is_admin());
create policy "shops: insert own" on public.shops for insert with check (owner = auth.uid());
create policy "shops: update own" on public.shops for update using (owner = auth.uid()) with check (owner = auth.uid());
create policy "shops: delete own" on public.shops for delete using (owner = auth.uid());

-- Смяна на име, град или адрес праща магазина пак за одобрение.
create or replace function public.shops_reapprove()
returns trigger language plpgsql set search_path = '' as $$
begin
  -- Само когато собственикът пише (той не може да сменя статуса). Отказан магазин, запазен отново, пак чака одобрение.
  if new.status is not distinct from old.status
     and ((new.name, new.town, new.address) is distinct from (old.name, old.town, old.address) or old.status = 'no') then
    new.status := 'pending';
  end if;
  return new;
end;
$$;
drop trigger if exists shops_reapprove on public.shops;
create trigger shops_reapprove before update on public.shops for each row execute function public.shops_reapprove();

create or replace function public.admin_set_shop(p_id uuid, p_status text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'not admin'; end if;
  if p_status not in ('pending', 'ok', 'no') then raise exception 'bad status'; end if;
  update public.shops set status = p_status where id = p_id;
end;
$$;
revoke all on function public.admin_set_shop(uuid, text) from public, anon;
grant execute on function public.admin_set_shop(uuid, text) to authenticated;

-- ===== Цени на магазина =====
-- Цената е за една опаковка, както е в сайта (например сирене 400 г).
create table if not exists public.shop_prices (
  shop_id    uuid not null references public.shops (id) on delete cascade,
  ing        text not null check (ing ~ '^[a-z0-9]{1,8}$'),
  price      numeric(8,2) not null check (price > 0 and price < 1000),
  updated_at timestamptz not null default now(),
  primary key (shop_id, ing)
);
alter table public.shop_prices enable row level security;
revoke all on public.shop_prices from anon, authenticated;
grant select, insert, update, delete on public.shop_prices to authenticated;

drop policy if exists "shop prices: read"  on public.shop_prices;
drop policy if exists "shop prices: write" on public.shop_prices;
create policy "shop prices: read" on public.shop_prices for select
  using (exists (select 1 from public.shops s where s.id = shop_id and (s.status = 'ok' or s.owner = auth.uid())));
create policy "shop prices: write" on public.shop_prices for all
  using (exists (select 1 from public.shops s where s.id = shop_id and s.owner = auth.uid()))
  with check (exists (select 1 from public.shops s where s.id = shop_id and s.owner = auth.uid()));

-- Датата на промяната я слага сървърът, не браузърът.
create or replace function public.shop_prices_stamp()
returns trigger language plpgsql set search_path = '' as $$
begin new.updated_at := now(); return new; end;
$$;
drop trigger if exists shop_prices_stamp on public.shop_prices;
create trigger shop_prices_stamp before insert or update on public.shop_prices for each row execute function public.shop_prices_stamp();

-- ===== Сигнали от клиенти =====
-- shop_key: 's:<id>' за регистриран магазин, 'k:<верига>:<код на обекта>' за обект от данните на КЗП.
-- price: цената за една опаковка, както е в сайта. Един човек има по един сигнал за продукт в магазин.
create table if not exists public.price_reports (
  user_id    uuid not null references auth.users (id) on delete cascade,
  shop_key   text not null check (char_length(shop_key) between 3 and 60),
  ing        text not null check (ing ~ '^[a-z0-9]{1,8}$'),
  price      numeric(8,2) not null check (price > 0 and price < 1000),
  created_at timestamptz not null default now(),
  primary key (user_id, shop_key, ing)
);
create index if not exists price_reports_key on public.price_reports (shop_key, ing, created_at);
alter table public.price_reports enable row level security;
-- Никой не чете таблицата пряко. Сигналите се пращат и четат само през функциите отдолу.
revoke all on public.price_reports from anon, authenticated;

-- Сигналите и цените от клиентите: виж и supabase/reports.sql (същият код).
alter table public.price_reports add column if not exists was numeric(8,2) check (was is null or (was > 0 and was < 1000));

drop function if exists public.report_price(text, text, numeric);
create or replace function public.report_price(p_key text, p_ing text, p_price numeric, p_was numeric default null)
returns void language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  if p_key is null or p_key !~ '^(k:[^:]{1,30}:([0-9a-f]{8}|all)|s:[0-9a-f-]{36})$' then raise exception 'bad store'; end if;
  if p_ing is null or p_ing !~ '^[a-z0-9]{1,8}$' or p_price is null or p_price <= 0 or p_price >= 1000 then raise exception 'bad value'; end if;
  if p_was is not null and (p_was <= 0 or p_was >= 1000) then raise exception 'bad value'; end if;
  if p_key like 's:%' and not exists (select 1 from public.shops where id::text = substr(p_key, 3) and status = 'ok') then
    raise exception 'no such store';
  end if;
  delete from public.price_reports where created_at < now() - interval '60 days';
  select count(*) into n from public.price_reports where user_id = auth.uid() and created_at > now() - interval '1 day';
  if n >= 60 then raise exception 'too many reports'; end if;
  insert into public.price_reports (user_id, shop_key, ing, price, was) values (auth.uid(), p_key, p_ing, round(p_price, 2), round(p_was, 2))
  on conflict (user_id, shop_key, ing) do update set price = excluded.price, was = excluded.was, created_at = now();
end;
$$;
revoke all on function public.report_price(text, text, numeric, numeric) from public, anon;
grant execute on function public.report_price(text, text, numeric, numeric) to authenticated;

drop function if exists public.community_prices(text);
create or replace function public.community_prices(p_key text)
returns table (ing text, price numeric, n int, was numeric, last date) language sql stable security definer set search_path = '' as $$
  with r as (
    select pr.ing, pr.price, pr.was, pr.created_at from public.price_reports pr
    join auth.users u on u.id = pr.user_id and u.created_at < pr.created_at - interval '3 days'
    where pr.shop_key = p_key and pr.created_at > now() - interval '14 days'
      and pr.created_at > coalesce((select sp.updated_at from public.shop_prices sp
                                    where p_key like 's:%' and sp.shop_id::text = substr(p_key, 3) and sp.ing = pr.ing), '-infinity')
  ), m as (
    select r.ing, percentile_cont(0.5) within group (order by r.price) as med from r group by r.ing
  )
  select m.ing, round(m.med::numeric, 2), count(*)::int,
         round((percentile_cont(0.5) within group (order by r.was))::numeric, 2), max(r.created_at)::date
  from m join r on r.ing = m.ing and abs(r.price - m.med) <= m.med * 0.1
  group by m.ing, m.med having count(*) >= 10;
$$;
revoke all on function public.community_prices(text) from public, anon;
grant execute on function public.community_prices(text) to authenticated;

-- Сигналите за моя магазин (за собственика): по продукт средната отчетена цена, броят и последната дата.
create or replace function public.my_shop_reports()
returns table (ing text, price numeric, n int, last timestamptz) language sql stable security definer set search_path = '' as $$
  select pr.ing, round((percentile_cont(0.5) within group (order by pr.price))::numeric, 2), count(*)::int, max(pr.created_at)
  from public.shops s
  join public.price_reports pr on pr.shop_key = 's:' || s.id::text
  left join public.shop_prices sp on sp.shop_id = s.id and sp.ing = pr.ing
  where s.owner = auth.uid() and pr.created_at > now() - interval '30 days'
    and pr.created_at > coalesce(sp.updated_at, '-infinity')
  group by pr.ing;
$$;
revoke all on function public.my_shop_reports() from public, anon;
grant execute on function public.my_shop_reports() to authenticated;
