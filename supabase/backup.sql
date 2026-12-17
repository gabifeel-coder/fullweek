-- FullWeekBG: ръчно резервно копие веднъж месечно (безплатният план на Supabase няма свои копия).
-- SQL Editor → + → Create a new snippet → постави → Run → в резултата: Export → Download CSV.
-- Получаваш един файл с всички данни. Пази го само на своя компютър (не по имейл и не в GitHub):
-- в него има имейли, алергии и хешове на пароли. Пази последните 3 копия, по-старите изтривай.

select now() as made_at, json_build_object(
  'made_at',         now(),
  'users',           (select coalesce(json_agg(json_build_object(
                        'id', u.id, 'email', u.email, 'encrypted_password', u.encrypted_password,
                        'email_confirmed_at', u.email_confirmed_at, 'created_at', u.created_at,
                        'raw_user_meta_data', u.raw_user_meta_data)), '[]') from auth.users u),
  'profiles',        (select coalesce(json_agg(t), '[]') from public.profiles t),
  'admins',          (select coalesce(json_agg(t), '[]') from public.admins t),
  'shops',           (select coalesce(json_agg(t), '[]') from public.shops t),
  'shop_prices',     (select coalesce(json_agg(t), '[]') from public.shop_prices t),
  'price_reports',   (select coalesce(json_agg(t), '[]') from public.price_reports t),
  'family_codes',    (select coalesce(json_agg(t), '[]') from public.family_codes t),
  'family_members',  (select coalesce(json_agg(t), '[]') from public.family_members t),
  'family_requests', (select coalesce(json_agg(t), '[]') from public.family_requests t),
  'promos',          (select coalesce(json_agg(t), '[]') from public.promos t),
  'promo_stats',     (select coalesce(json_agg(t), '[]') from public.promo_stats t),
  'promo_requests',  (select coalesce(json_agg(t), '[]') from public.promo_requests t)
) as backup;
