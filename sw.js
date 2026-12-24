// The Daily Edit - always fetch fresh; fall back to the last copy only when offline or very slow
const CACHE = 'daily-edit-v4', PREFS = 'de-prefs';
self.addEventListener('install', e => { self.skipWaiting(); });
self.addEventListener('activate', e => {
  e.waitUntil(caches.keys().then(ks => Promise.all(ks.filter(k => k !== CACHE && k !== PREFS).map(k => caches.delete(k)))).then(() => self.clients.claim()));
});
self.addEventListener('fetch', e => {
  const req = e.request;
  const url = new URL(req.url);
  if (req.method !== 'GET' || url.origin !== location.origin) return;
  url.search = '';                       // one saved copy per file, whatever ?t= it was asked with
  const key = url.href;
  // skip the phone's own short-term cache so opening the app always gets the newest page
  const net = (req.mode === 'navigate' ? fetch(req.url, { cache: 'no-cache', credentials: 'same-origin' }) : fetch(req, { cache: 'no-cache' }))
    .then(res => { if (res.ok) { const copy = res.clone(); caches.open(CACHE).then(c => c.put(key, copy)); } return res; });
  // opening the app on a weak signal: after 4 seconds show the last saved page at once
  // (the page then fetches the newest stories by itself as soon as they arrive)
  const slow = req.mode === 'navigate'
    ? new Promise(r => setTimeout(r, 4000)).then(() => caches.match(key)).then(c => c || net)
    : null;
  e.respondWith((slow ? Promise.race([net, slow]) : net).catch(() => caches.match(key)));
});
// installed Android app: the phone now and then lets the closed app look for alerts
const RANK = ['REGULAR', 'IMPORTANT', 'HIGH PRIORITY', 'URGENT'];
self.addEventListener('periodicsync', e => {
  if (e.tag !== 'news') return;
  e.waitUntil((async () => {
    const store = await caches.open(PREFS), saved = await store.match('prefs'); if (!saved) return;
    const p = await saved.json(); if (!p.on || p.mode === 'digest') return;
    const t = new Date().toLocaleTimeString('en-GB', { timeZone: 'Asia/Kolkata', hour: '2-digit', minute: '2-digit' });
    if (p.quiet && (p.from < p.to ? t >= p.from && t < p.to : t >= p.from || t < p.to)) return;
    const d = await (await fetch('alerts.json?t=' + Date.now(), { cache: 'no-store' })).json();
    const l = d.alerts.filter(a => Date.parse(a.at) > (p.seen || 0) && RANK.indexOf(a.p) >= p.rank && (!p.cats || p.cats.includes(a.cat)));
    if (l.length) await self.registration.showNotification(l.length > 1 ? l.length + ' new alerts' : l[0].cat, { body: l[0].t, tag: 'digest', icon: 'icon-192.png', badge: 'icon-192.png', data: { url: l.length > 1 ? '#alerts' : '#event/' + l[0].id } });
    await store.put('prefs', new Response(JSON.stringify({ ...p, seen: Date.now() })));
  })().catch(() => {}));
});
self.addEventListener('notificationclick', e => {
  e.notification.close(); const hash = (e.notification.data && e.notification.data.url) || '#alerts', url = new URL('./' + hash, self.registration.scope).href;
  e.waitUntil(self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then(ws => { for (const w of ws) if ('focus' in w) return w.navigate(url).then(x => (x || w).focus()).catch(() => w.focus()); return self.clients.openWindow(url); }));
});