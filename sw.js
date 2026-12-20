// The Daily Edit - always fetch fresh; fall back to the last copy only when offline or very slow
const CACHE = 'daily-edit-v3';
self.addEventListener('install', e => { self.skipWaiting(); });
self.addEventListener('activate', e => {
  e.waitUntil(caches.keys().then(ks => Promise.all(ks.filter(k => k !== CACHE).map(k => caches.delete(k)))).then(() => self.clients.claim()));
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
