/* JengaEdu offline shell. User data is stored separately in IndexedDB/localStorage. */
const CACHE_NAME = 'jengaedu-shell-v15-20270102-parent-timetable-duty-fix';
const APP_SHELL = [
  './', './index.html', './workspace.html', './app.js', './jengaedu-operations-upgrade.js', './style.css',
  './phase2-dashboard.css', './phase3-modules.css', './phase4-controls.css',
  './accessibility-theme.css', './jengaedu-v10-premium.css', './jengaedu-sidebar-refresh.css',
  './jengaedu-visual-refresh.css', './jengaedu-theme-engine.css',
  './jengaedu-v6.css', './jengaedu-v7.css', './sponsor-ticker.css', './sponsor-ticker.js',
  './manifest.webmanifest'
];
self.addEventListener('install', event => {
  event.waitUntil((async () => {
    const cache = await caches.open(CACHE_NAME);
    // Missing optional CSS must not abort the whole service-worker installation.
    await Promise.all(APP_SHELL.map(async path => {
      try { const response = await fetch(path, {cache:'reload'}); if (response.ok) await cache.put(path, response); }
      catch (_) { /* An optional asset can be fetched on a later online visit. */ }
    }));
    await self.skipWaiting();
  })());
});
self.addEventListener('activate', event => {
  event.waitUntil(caches.keys().then(keys => Promise.all(
    keys.filter(key => key.startsWith('jengaedu-shell-') && key !== CACHE_NAME).map(key => caches.delete(key))
  )).then(() => self.clients.claim()));
});
self.addEventListener('fetch', event => {
  const request = event.request;
  if (request.method !== 'GET') return;
  const url = new URL(request.url);
  if (url.origin !== self.location.origin) return;
  if (request.mode === 'navigate') {
    event.respondWith((async () => {
      try {
        const fresh = await fetch(request);
        if (fresh.ok) { const cache = await caches.open(CACHE_NAME); cache.put(request, fresh.clone()); }
        return fresh;
      } catch (_) {
        return (await caches.match(request)) || (await caches.match('./workspace.html')) || (await caches.match('./index.html'));
      }
    })());
    return;
  }
  // Network-first for same-origin application assets: deploys become visible
  // promptly while the last known-good asset remains available offline.
  event.respondWith((async () => {
    const cache = await caches.open(CACHE_NAME);
    try {
      const fresh = await fetch(request, {cache:'no-store'});
      if (fresh.ok) { await cache.put(request, fresh.clone()); return fresh; }
      const cached = await caches.match(request);
      return cached || fresh;
    } catch (_) {
      return (await caches.match(request)) || new Response('This resource is not available offline.', {status:503, headers:{'Content-Type':'text/plain'}});
    }
  })());
});
