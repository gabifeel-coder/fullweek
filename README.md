# FullWeek

Седмично меню за семейството по бюджет и списък за пазаруване с реалните цени в избрания магазин (данни на КЗП „Колко струва“). Вход с имейл и парола; профилът се пази и се отваря от всяко устройство.

## Как е устроен

- `index.html`: цялото приложение (статичен сайт, без собствен сървър).
- `config.js`: адресът и публичният ключ на базата данни (Supabase).
- `supabase/schema.sql`: таблицата за профилите и правилата, че всеки вижда само своя профил.
- `places.json`: всички населени места с координати, за да могат хората от села да виждат най-близките градове с магазини. Източник и лиценз: `places-LICENSE.txt`.
- `supabase/shops.sql`: магазините, техните цени и сигналите от клиентите за различна цена. Пуска се след `schema.sql`.
- `supabase/family.sql`: общо семейство. Всеки член има свой профил и се присъединява с линк. Главният прави менюто, останалите го виждат, предлагат смени и отбелязват сготвеното. Пуска се след `schema.sql`.
- `supabase/hardening.sql`: граници срещу пълнене на базата (размер на профила, брой цени на магазин). Пуска се след `shops.sql`.
- `app.js`: кодът на приложението. Сайтът пуска само скриптове от собствения си адрес (правило Content-Security-Policy в `index.html`).
- `kzp-prices.js`, `kzp-stores.json`: цени по вериги и по обекти. Обновяват се автоматично всеки ден от `.github/workflows/update-prices.yml` чрез `tools/update_prices.py`.
- `recipes-extra.js`: допълнителни рецепти и продукти.
- `vendor/supabase-2.119.2.js`: библиотеката за вход и база данни (MIT лиценз).

## Пускане (веднъж)

1. **Supabase** (безплатно): supabase.com → New project. После:
   - SQL Editor → New query → постави съдържанието на `supabase/schema.sql` → Run.
   - После по същия начин `supabase/shops.sql`. За да одобряваш магазини, пусни и реда за администратор от началото на този файл, със своя имейл.
   - Накрая `supabase/hardening.sql`.
   - И `supabase/family.sql` за общото семейство.
   - Project Settings → API: копирай *Project URL* и *anon / publishable key* в `config.js`.
   - Authentication → URL Configuration: в *Site URL* и *Redirect URLs* сложи адреса на сайта (например `https://ИМЕ.github.io/fullweek/`). Нужно е за писмата за потвърждение и за нова парола.
2. **GitHub Pages**: в хранилището Settings → Pages → Source: *GitHub Actions*. Всяко качване в `main` публикува сайта.
3. **Цени**: Actions → „Обновяване на цените (КЗП)“ → Run workflow, за да провериш веднага. После върви сам всеки ден.

## Свой домейн

Settings → Pages → Custom domain (например `fullweek.bg`), после добави новия адрес и в Supabase → URL Configuration.
