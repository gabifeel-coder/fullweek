-- FullWeek: допълнителни граници срещу злоупотреби (пълнене на базата с боклук).
-- Пусни този файл веднъж в Supabase след schema.sql и shops.sql: SQL Editor → New query → постави → Run.
-- Може да се пуска повече от веднъж.

-- 1) Един профил не може да е по-голям от 200 KB (нормалният е около 2–10 KB).
alter table public.profiles drop constraint if exists profiles_state_size;
alter table public.profiles add constraint profiles_state_size
  check (pg_column_size(state) < 200000 and jsonb_typeof(state) = 'object');

-- 2) Един магазин може да има най-много 400 цени (продуктите в приложението са около 225).
create or replace function public.shop_prices_cap()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if (select count(*) from public.shop_prices where shop_id = new.shop_id) >= 400 then
    raise exception 'too many prices';
  end if;
  return new;
end;
$$;

revoke all on function public.shop_prices_cap() from public, anon, authenticated;

drop trigger if exists shop_prices_cap on public.shop_prices;
create trigger shop_prices_cap before insert on public.shop_prices
  for each row execute function public.shop_prices_cap();
