// Keeps a copy of the app so that it opens without a connection. A new version is picked up as soon as there is one.
const NAME = 'shift-v4';
const FILES = ['./', 'manifest.webmanifest', 'icon-192-3.png', 'icon-512-3.png', 'apple-touch-icon-3.png'];
self.addEventListener('install', e => e.waitUntil(caches.open(NAME).then(c => c.addAll(FILES)).then(() => self.skipWaiting())));
self.addEventListener('activate', e => e.waitUntil(caches.keys().then(ks => Promise.all(ks.filter(k => k.startsWith('shift-') && k !== NAME).map(k => caches.delete(k)))).then(() => self.clients.claim())));
self.addEventListener('fetch', e => {
  const url = new URL(e.request.url);
  if (e.request.method !== 'GET') return;
  if (/^fonts\.(googleapis|gstatic)\.com$/.test(url.hostname)) { // fonts: the saved copy first
    e.respondWith(caches.match(e.request).then(hit => hit || fetch(e.request).then(r => { const copy = r.clone(); caches.open(NAME).then(c => c.put(e.request, copy)); return r; })));
  } else if (url.origin === location.origin) { // the app: the newest first, the saved copy when offline
    const key = e.request.mode === 'navigate' ? './' : e.request;
    e.respondWith(fetch(e.request, { cache: 'no-cache' }).then(r => { if (r.ok) { const copy = r.clone(); caches.open(NAME).then(c => c.put(key, copy)); } return r; }).catch(() => caches.match(key).then(hit => hit || Response.error())));
  }
});
