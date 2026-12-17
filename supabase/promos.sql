-- FullWeekBG: платени места за местни магазини (обозначени с „Реклама“).
-- Пусни този файл веднъж в Supabase след shops.sql: SQL Editor → + → Create a new snippet → постави → Run.
-- Може да се пуска и повторно: нищо не се изтрива.
--
-- Как работи:
--   * Рекламите ги пише само администраторът (admins от shops.sql) от сайта: Настройки → Реклами.
--   * Всеки влязъл вижда само активните реклами в срока им. Кой град да види, решава браузърът му,
--     така че сървърът не научава града на човека от рекламите.
--   * Броим колко пъти рекламата е показана и натисната по дни, без да пазим кой.
--   * Регистриран магазин може да остави телефон, че иска реклама. Вижда го само администраторът.

-- ===== Реклами =====
create table if not exists public.promos (
  id         uuid primary key default gen_random_uuid(),
  title      text not null check (char_length(btrim(title)) between 2 and 40),
  body       text not null default '' check (char_length(body) <= 140),
  town       text not null default '' check (char_length(town) <= 80),          -- празно = цяла България
  url        text not null default '' check (url = '' or url ~ '^https://[^[:space:]"''<>\\]{3,200}$'),
  phone      text not null default '' check (phone ~ '^\+?[0-9 ]{0,18}$'),
  shop_id    uuid references public.shops (id) on delete set null,
  places     text[] not null default '{plan,list}'
             check (cardinality(places) between 1 and 4 and places <@ array['plan', 'list', 'week', 'shop']::text[]),
  starts     date not null default current_date,
  ends       date not null default (current_date + 30),
  active     boolean not null default true,
  created_at timestamptz not null default now(),
  constraint promos_dates check (ends >= starts)
);
alter table public.promos enable row level security;
revoke all on public.promos from public, anon, authenticated;
grant select, insert, update, delete on public.promos to authenticated;

drop policy if exists "promos: read"         on public.promos;
drop policy if exists "promos: admin insert" on public.promos;
drop policy if exists "promos: admin update" on public.promos;
drop policy if exists "promos: admin delete" on public.promos;
create policy "promos: read"         on public.promos for select using ((active and current_date between starts and ends) or public.is_admin());
create policy "promos: admin insert" on public.promos for insert with check (public.is_admin());
create policy "promos: admin update" on public.promos for update using (public.is_admin()) with check (public.is_admin());
create policy "promos: admin delete" on public.promos for delete using (public.is_admin());

-- ===== Статистика: само бройки по дни, без кой =====
create table if not exists public.promo_stats (
  promo_id uuid not null references public.promos (id) on delete cascade,
  day      date not null default current_date,
  views    int  not null default 0,
  clicks   int  not null default 0,
  primary key (promo_id, day)
);
alter table public.promo_stats enable row level security;
revoke all on public.promo_stats from public, anon, authenticated;
grant select on public.promo_stats to authenticated;
drop policy if exists "promo stats: admin read" on public.promo_stats;
create policy "promo stats: admin read" on public.promo_stats for select using (public.is_admin());

create or replace function public.promo_hit(p_id uuid, p_click boolean)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  if not exists (select 1 from public.promos where id = p_id and active and current_date between starts and ends) then return; end if;
  insert into public.promo_stats (promo_id, day, views, clicks)
  values (p_id, current_date, case when p_click then 0 else 1 end, case when p_click then 1 else 0 end)
  on conflict (promo_id, day) do update
    set views  = public.promo_stats.views  + excluded.views,
        clicks = public.promo_stats.clicks + excluded.clicks;
end;
$$;
revoke all on function public.promo_hit(uuid, boolean) from public, anon;
grant execute on function public.promo_hit(uuid, boolean) to authenticated;

-- Магазинът вижда своите реклами и бройките им.
create or replace function public.my_promo_stats()
returns table (id uuid, title text, starts date, ends date, active boolean, views bigint, clicks bigint)
language sql stable security definer set search_path = '' as $$
  select p.id, p.title, p.starts, p.ends, p.active, coalesce(sum(s.views), 0), coalesce(sum(s.clicks), 0)
  from public.promos p
  join public.shops sh on sh.id = p.shop_id and sh.owner = auth.uid()
  left join public.promo_stats s on s.promo_id = p.id
  group by p.id
  order by p.ends desc;
$$;
revoke all on function public.my_promo_stats() from public, anon;
grant execute on function public.my_promo_stats() to authenticated;

-- ===== Заявки от магазини „Искам реклама“ =====
create table if not exists public.promo_requests (
  id         uuid primary key default gen_random_uuid(),
  shop_id    uuid not null references public.shops (id) on delete cascade,
  phone      text not null check (phone ~ '^\+?[0-9 ]{6,18}$'),
  note       text not null default '' check (char_length(note) <= 300),
  status     text not null default 'new' check (status in ('new', 'done')),
  created_at timestamptz not null default now()
);
create index if not exists promo_requests_shop on public.promo_requests (shop_id, status);
alter table public.promo_requests enable row level security;
revoke all on public.promo_requests from public, anon, authenticated;
grant select, delete on public.promo_requests to authenticated;
grant insert (shop_id, phone, note) on public.promo_requests to authenticated;
grant update (status) on public.promo_requests to authenticated;

drop policy if exists "promo req: read"   on public.promo_requests;
drop policy if exists "promo req: insert" on public.promo_requests;
drop policy if exists "promo req: admin"  on public.promo_requests;
drop policy if exists "promo req: delete" on public.promo_requests;
create policy "promo req: read" on public.promo_requests for select
  using (public.is_admin() or exists (select 1 from public.shops s where s.id = shop_id and s.owner = auth.uid()));
create policy "promo req: insert" on public.promo_requests for insert
  with check (exists (select 1 from public.shops s where s.id = shop_id and s.owner = auth.uid()));
create policy "promo req: admin" on public.promo_requests for update using (public.is_admin()) with check (public.is_admin());
create policy "promo req: delete" on public.promo_requests for delete
  using (public.is_admin() or exists (select 1 from public.shops s where s.id = shop_id and s.owner = auth.uid()));

-- Най-много една чакаща заявка на магазин. Обработените се трият след 180 дни.
create or replace function public.promo_requests_guard()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.shops where id = new.shop_id and owner = auth.uid()) then raise exception 'not allowed'; end if;
  delete from public.promo_requests where status = 'done' and created_at < now() - interval '180 days';
  if exists (select 1 from public.promo_requests where shop_id = new.shop_id and status = 'new') then
    raise exception 'already requested';
  end if;
  return new;
end;
$$;
revoke all on function public.promo_requests_guard() from public, anon, authenticated;
drop trigger if exists promo_requests_guard on public.promo_requests;
create trigger promo_requests_guard before insert on public.promo_requests for each row execute function public.promo_requests_guard();
