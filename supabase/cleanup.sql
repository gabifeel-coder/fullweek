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
  exception when undefined_column or undefined_table then null;
  end;
end;
$$;
revoke all on function public.purge_old_data() from public, anon, authenticated;

-- Ежедневно пускане с вграденото в Supabase разширение pg_cron.
create extension if not exists pg_cron with schema pg_catalog;
select cron.schedule('fullweek-cleanup', '17 3 * * *', 'select public.purge_old_data()');
