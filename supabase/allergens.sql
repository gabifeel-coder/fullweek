-- FullWeekBG: позволява и 6-те нови алергена от ЕС (целина, синап, ракообразни, мекотели, лупина, сулфити)
-- в алергиите на присъединените членове на семейството. Пусни веднъж в SQL Editor → Run. Може и повторно.
alter table public.family_members drop constraint if exists family_members_av_check;
alter table public.family_members add constraint family_members_av_check
  check (av <@ array['gluten','lactose','nuts','egg','soy','sesame','celery','mustard','crustaceans','molluscs','lupin','sulphites','pork','beef','chicken','fish']::text[]);
