-- FullWeekBG: всеки ден в 03:17 (UTC) трие старите данни, за да се пазят само колкото пише
-- в Политиката за поверителност. Пусни този файл веднъж в Supabase след останалите:
-- SQL Editor → + → Create a new snippet → постави → Run. Може да се пуска и повторно.

create or replace function public.purge_old_data()
returns void language plpgsql security definer set search_path = '' as $$
begin
  delete from public.price_reports     where created_at < now() - interval '60 days';
  delete from public.family_requests   where created_at < now() - interval '30 days';
  delete from public.family_join_tries where at < now() - interval '1 hour';
  delete from public.promo_requests    where status = 'done' and created_at < now() - interval '180 days';
  -- Регистрации, които не са потвърдили имейла си за 7 дни: без потвърждение не може да се влезе.
  begin
    delete from auth.users where email_confirmed_at is null and created_at < now() - interval '7 days';
  exception when undefined_column or undefined_table or insufficient_privilege then null;
  end;
  -- Профили, в които никой не е влизал 2 години. Броим последното влизане, последното записване
  -- на плана и последното подновяване на сесията. Не трием главен, чийто член на семейството е активен,
  -- нито администратор.
  begin
    delete from auth.users u
     where greatest(u.created_at, u.last_sign_in_at,
             (select max(p.updated_at) from public.profiles p where p.user_id = u.id),
             (select max(s.updated_at) from auth.sessions s where s.user_id = u.id)) < now() - interval '2 years'
       and not exists (select 1 from public.admins a where a.user_id = u.id)
       and not exists (
         select 1 from public.family_members m join auth.users mu on mu.id = m.user_id
          where m.owner = u.id
            and greatest(mu.created_at, mu.last_sign_in_at,
                  (select max(s2.updated_at) from auth.sessions s2 where s2.user_id = mu.id)) >= now() - interval '2 years');
  exception when undefined_column or undefined_table or insufficient_privilege then null;
  end;
end;
$$;
revoke all on function public.purge_old_data() from public, anon, authenticated;

-- Ежедневно пускане с вграденото в Supabase разширение pg_cron.
create extension if not exists pg_cron with schema pg_catalog;
select cron.schedule('fullweek-cleanup', '17 3 * * *', 'select public.purge_old_data()');
