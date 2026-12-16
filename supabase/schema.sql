-- FullWeek: таблица за профилите и правила за достъп.
-- Пусни този файл веднъж в Supabase: SQL Editor → New query → постави → Run.

create table if not exists public.profiles (
  user_id    uuid primary key references auth.users (id) on delete cascade,
  state      jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

alter table public.profiles enable row level security;

-- Достъп до таблицата само за влезли потребители (новите проекти в Supabase не го дават сами).
revoke all on public.profiles from anon;
grant select, insert, update, delete on public.profiles to authenticated;

-- Всеки вижда и променя само своя профил.
drop policy if exists "own profile: read"   on public.profiles;
drop policy if exists "own profile: insert" on public.profiles;
drop policy if exists "own profile: update" on public.profiles;
drop policy if exists "own profile: delete" on public.profiles;
create policy "own profile: read"   on public.profiles for select using (auth.uid() = user_id);
create policy "own profile: insert" on public.profiles for insert with check (auth.uid() = user_id);
create policy "own profile: update" on public.profiles for update using (auth.uid() = user_id) with check (auth.uid() = user_id);
create policy "own profile: delete" on public.profiles for delete using (auth.uid() = user_id);

-- Изтриване на собствения акаунт от бутона „Изтрий акаунта“ в Настройки.
create or replace function public.delete_own_account()
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'not signed in';
  end if;
  delete from auth.users where id = auth.uid();
end;
$$;

revoke all on function public.delete_own_account() from public, anon;
grant execute on function public.delete_own_account() to authenticated;
