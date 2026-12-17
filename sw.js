// FullWeekBG: приложение на телефона. Отваря се по-бързо и показва сайта и при прекъсната връзка.
// Първо винаги пита мрежата. Копието на телефона се ползва само когато няма връзка.
// Пазят се само файловете на сайта, без лични данни. Заявките към базата (Supabase) не минават оттук.
const CACHE = 'fw-v1';
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', e => e.waitUntil((async () => {
  for (const k of await caches.keys()) if (k !== CACHE) await caches.delete(k);
  await self.clients.claim();
})()));
self.addEventListener('fetch', e => {
  const r = e.request, u = new URL(r.url);
  if (r.method !== 'GET' || u.origin !== self.location.origin) return;
  e.respondWith((async () => {
    try {
      const res = await fetch(r);
      if (res.ok && res.type === 'basic') { const c = await caches.open(CACHE); c.put(r, res.clone()); }
      return res;
    } catch (err) {
      const hit = await caches.match(r, { ignoreSearch: true });
      if (hit) return hit;
      if (r.mode === 'navigate') { const idx = (await caches.match('./', { ignoreSearch: true })) || (await caches.match('./index.html', { ignoreSearch: true })); if (idx) return idx; }
      throw err;
    }
  })());
});
