-- FullWeek: общо семейство. Всеки член има свой профил и се присъединява с линка на семейството.
-- Пусни този файл веднъж в Supabase след schema.sql: SQL Editor → New query → постави → Run.
-- Може да се пуска повече от веднъж.

-- Кодът на семейството: 6 знака без объркващите (няма O/0, I/1, L). Чете се само през функцията family_code.
create table if not exists public.family_codes (
  owner      uuid primary key references auth.users (id) on delete cascade,
  code       text not null unique,
  created_at timestamptz not null default now()
);
alter table public.family_codes drop constraint if exists family_codes_code_check;
alter table public.family_codes drop constraint if exists family_codes_code_fmt;
delete from public.family_codes where code !~ '^[A-HJKMNP-Z2-9]{6}$';
alter table public.family_codes add constraint family_codes_code_fmt check (code ~ '^[A-HJKMNP-Z2-9]{6}$');
alter table public.family_codes enable row level security;
revoke all on public.family_codes from public, anon, authenticated;

-- Грешните опити за код: до 10 на час на човек, за да не може кодът да се налучка.
create table if not exists public.family_join_tries (
  user_id uuid not null references auth.users (id) on delete cascade,
  at      timestamptz not null default now()
);
create index if not exists family_join_tries_user on public.family_join_tries (user_id, at);
alter table public.family_join_tries enable row level security;
revoke all on public.family_join_tries from public, anon, authenticated;

-- Присъединените членове: кой е, в чие семейство и какво не яде (въвежда го самият човек).
create table if not exists public.family_members (
  user_id   uuid primary key references auth.users (id) on delete cascade,
  owner     uuid not null references auth.users (id) on delete cascade,
  rel       text not null default 'ot' check (rel in ('sp', 'ch', 'mo', 'fa', 'gp', 'ot')),
  name      text not null default '' check (char_length(name) <= 24),
  av        text[] not null default '{}'
            check (av <@ array['gluten','lactose','nuts','egg','soy','sesame','celery','mustard','crustaceans','molluscs','lupin','sulphites','pork','beef','chicken','fish']::text[]),
  joined_at timestamptz not null default now(),
  check (user_id <> owner)
);
create index if not exists family_members_owner on public.family_members (owner);
-- Новият член чака главния да го приеме. Дотогава не вижда нищо от семейството.
alter table public.family_members add column if not exists status text not null default 'ok';
alter table public.family_members alter column status set default 'pending';
alter table public.family_members drop constraint if exists family_members_status_check;
alter table public.family_members add constraint family_members_status_check check (status in ('pending', 'ok'));
alter table public.family_members enable row level security;
revoke all on public.family_members from public, anon, authenticated;
grant select, delete on public.family_members to authenticated;
grant update (rel, name, av) on public.family_members to authenticated;

drop policy if exists "family: read"   on public.family_members;
drop policy if exists "family: update" on public.family_members;
drop policy if exists "family: delete" on public.family_members;
-- Членът вижда своя ред, собственикът вижда всички в семейството си.
create policy "family: read"   on public.family_members for select using (user_id = auth.uid() or owner = auth.uid());
-- Само самият човек си сменя името и алергиите.
create policy "family: update" on public.family_members for update using (user_id = auth.uid()) with check (user_id = auth.uid());
-- Членът може да излезе, собственикът може да го махне.
create policy "family: delete" on public.family_members for delete using (user_id = auth.uid() or owner = auth.uid());

-- Членовете само виждат общото меню (профила на собственика). Промени предлагат с family_requests.
drop policy if exists "family: read owner profile"   on public.profiles;
drop policy if exists "family: update owner profile" on public.profiles;
create policy "family: read owner profile" on public.profiles for select
  using (exists (select 1 from public.family_members m where m.user_id = auth.uid() and m.owner = profiles.user_id and m.status = 'ok'));

-- Предложения от членовете: смяна на ястие или „аз го сготвих“. Главният в семейството одобрява или отказва.
create table if not exists public.family_requests (
  id         uuid primary key default gen_random_uuid(),
  owner      uuid not null references auth.users (id) on delete cascade,
  user_id    uuid not null default auth.uid() references auth.users (id) on delete cascade,
  kind       text not null check (kind in ('swap', 'cook')),
  day        int  not null check (day between 0 and 6),
  slot       text not null check (slot in ('b', 'l', 'd', 's')),
  rid        text not null check (rid ~ '^[a-z0-9]{1,8}$'),
  want       text check (want ~ '^[a-z0-9]{1,8}$'),
  note       text not null default '' check (char_length(note) <= 80),
  status     text not null default 'pending' check (status in ('pending', 'ok', 'no')),
  created_at timestamptz not null default now(),
  decided_at timestamptz
);
create index if not exists family_requests_owner on public.family_requests (owner);
create index if not exists family_requests_user  on public.family_requests (user_id);
alter table public.family_requests enable row level security;
revoke all on public.family_requests from public, anon, authenticated;
grant select, delete on public.family_requests to authenticated;
grant insert (owner, kind, day, slot, rid, want, note) on public.family_requests to authenticated;
grant update (status) on public.family_requests to authenticated;

drop policy if exists "requests: read"   on public.family_requests;
drop policy if exists "requests: insert" on public.family_requests;
drop policy if exists "requests: decide" on public.family_requests;
drop policy if exists "requests: delete" on public.family_requests;
create policy "requests: read"   on public.family_requests for select using (user_id = auth.uid() or owner = auth.uid());
-- Предлага само член на същото семейство и само от свое име.
create policy "requests: insert" on public.family_requests for insert with check (
  user_id = auth.uid() and status = 'pending'
  and exists (select 1 from public.family_members m where m.user_id = auth.uid() and m.owner = family_requests.owner and m.status = 'ok'));
-- Само главният в семейството одобрява или отказва.
create policy "requests: decide" on public.family_requests for update using (owner = auth.uid()) with check (owner = auth.uid());
-- Предложилият може да го оттегли, главният може да го изтрие.
create policy "requests: delete" on public.family_requests for delete using (user_id = auth.uid() or owner = auth.uid());

-- Граници: до 10 чакащи предложения на човек; старите (над 30 дни) се чистят.
create or replace function public.family_requests_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    delete from public.family_requests where owner = new.owner and created_at < now() - interval '30 days';
    if (select count(*) from public.family_requests where user_id = new.user_id and status = 'pending') >= 10 then
      raise exception 'too many requests';
    end if;
  elsif new.status is distinct from old.status then
    new.decided_at := now();
  end if;
  return new;
end;
$$;
revoke all on function public.family_requests_guard() from public, anon, authenticated;
drop trigger if exists family_requests_guard on public.family_requests;
create trigger family_requests_guard before insert or update on public.family_requests
  for each row execute function public.family_requests_guard();

-- Който напусне семейството, предложенията му изчезват.
create or replace function public.family_members_gone()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  delete from public.family_requests where user_id = old.user_id and owner = old.owner;
  return old;
end;
$$;
revoke all on function public.family_members_gone() from public, anon, authenticated;
drop trigger if exists family_members_gone on public.family_members;
create trigger family_members_gone after delete on public.family_members
  for each row execute function public.family_members_gone();

-- Връща кода на моето семейство (създава го при нужда). p_new = true прави нов код, а старият линк спира да работи.
create or replace function public.family_code(p_new boolean default false)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare c text;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  if exists (select 1 from public.family_members where user_id = auth.uid()) then raise exception 'is member'; end if;
  if not p_new then
    select code into c from public.family_codes where owner = auth.uid();
    if c is not null then return c; end if;
  end if;
  loop
    c := '';
    for i in 1..6 loop
      c := c || substr('ABCDEFGHJKMNPQRSTUVWXYZ23456789', 1 + get_byte(decode(md5(gen_random_uuid()::text), 'hex'), 0) % 31, 1);
    end loop;
    exit when not exists (select 1 from public.family_codes where code = c);
  end loop;
  insert into public.family_codes (owner, code) values (auth.uid(), c)
    on conflict (owner) do update set code = excluded.code, created_at = now();
  return c;
end;
$$;

-- Проверка на кода преди присъединяване: връща името на семейството и на главния (или null при грешен код).
create or replace function public.family_peek(p_code text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare o uuid; st jsonb; me jsonb;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  delete from public.family_join_tries where at < now() - interval '1 hour';
  if (select count(*) from public.family_join_tries where user_id = auth.uid()) >= 10 then raise exception 'too many tries'; end if;
  select owner into o from public.family_codes
    where code = upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g'));
  if o is null then
    insert into public.family_join_tries (user_id) values (auth.uid());
    return null;
  end if;
  select state into st from public.profiles where user_id = o;
  select e into me from jsonb_array_elements(coalesce(st #> '{profile,members}', '[]'::jsonb)) e where e ->> 'r' = 'me' limit 1;
  return jsonb_build_object('family', left(coalesce(st #>> '{profile,family}', ''), 40), 'by', left(coalesce(me ->> 'n', ''), 24));
end;
$$;

-- Главният приема чакащ член.
create or replace function public.family_accept(p_user uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  update public.family_members set status = 'ok' where user_id = p_user and owner = auth.uid() and status = 'pending';
  if not found then raise exception 'not found'; end if;
end;
$$;

-- Присъединяване с код. Човекът сам казва кой е и какво не яде. Грешен код връща null (и се брои като опит).
create or replace function public.family_join(p_code text, p_rel text, p_name text, p_av text[])
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare o uuid;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  delete from public.family_join_tries where at < now() - interval '1 hour';
  if (select count(*) from public.family_join_tries where user_id = auth.uid()) >= 10 then raise exception 'too many tries'; end if;
  select owner into o from public.family_codes
    where code = upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g'));
  if o is null then
    insert into public.family_join_tries (user_id) values (auth.uid());
    return null;
  end if;
  if o = auth.uid() then raise exception 'own family'; end if;
  if exists (select 1 from public.family_members where user_id = auth.uid()) then raise exception 'already member'; end if;
  if exists (select 1 from public.family_members where owner = auth.uid()) then raise exception 'has family'; end if;
  if (select count(*) from public.family_members where owner = o) >= 11 then raise exception 'family full'; end if;
  insert into public.family_members (user_id, owner, rel, name, av)
    values (auth.uid(), o, coalesce(p_rel, 'ot'), btrim(coalesce(p_name, '')), coalesce(p_av, '{}'));
  return o;
end;
$$;

revoke all on function public.family_peek(text) from public, anon;
revoke all on function public.family_accept(uuid) from public, anon;
grant execute on function public.family_peek(text) to authenticated;
grant execute on function public.family_accept(uuid) to authenticated;
revoke all on function public.family_code(boolean) from public, anon;
revoke all on function public.family_join(text, text, text, text[]) from public, anon;
grant execute on function public.family_code(boolean) to authenticated;
grant execute on function public.family_join(text, text, text, text[]) to authenticated;
