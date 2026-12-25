/* JengaEdu offline application shell. Dynamic school data remains in the app's local database. */
const CACHE_NAME = 'jengaedu-shell-v1';
const APP_SHELL = ['./','./index.html','./workspace.html','./app.js','./style.css','./phase2-dashboard.css','./phase3-modules.css','./phase4-controls.css','./accessibility-theme.css','./jengaedu-sidebar-refresh.css','./jengaedu-visual-refresh.css','./jengaedu-theme-engine.css','./jengaedu-v6.css','./jengaedu-v7.css','./sponsor-ticker.css','./manifest.webmanifest'];
self.addEventListener('install', event => { event.waitUntil(caches.open(CACHE_NAME).then(cache => cache.addAll(APP_SHELL.filter(Boolean))).then(()=>self.skipWaiting())); });
self.addEventListener('activate', event => { event.waitUntil(caches.keys().then(keys=>Promise.all(keys.filter(k=>k!==CACHE_NAME).map(k=>caches.delete(k)))).then(()=>self.clients.claim())); });
self.addEventListener('fetch', event => {
  const req=event.request; if(req.method!=='GET') return;
  const url=new URL(req.url); if(url.origin!==self.location.origin) return;
  event.respondWith(caches.match(req).then(cached=>cached||fetch(req).then(res=>{if(res.ok){const copy=res.clone();caches.open(CACHE_NAME).then(c=>c.put(req,copy));}return res;}).catch(()=>caches.match('./workspace.html')||caches.match('./index.html'))));
});
