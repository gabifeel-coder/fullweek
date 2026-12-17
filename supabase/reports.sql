-- FullWeekBG: „Цената е различна?“ с предпазни мерки. Пусни веднъж в SQL Editor → Run. Може и повторно.
-- Цена от клиентите важи само ако:
--   * поне 10 различни души за последните 14 дни са отчели цена в рамките на 10% от средната (медианата);
--   * профилът е направен поне 3 дни преди сигнала (нови профили не се броят);
-- А в сайта още: разликата спрямо „Колко струва“ е до 50%, „Колко струва“ не е сменила цената си след
-- сигналите и регистриран магазин не е въвел своя цена за продукта.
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
