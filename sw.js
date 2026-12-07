const C='appvet-v3';
const FILES=['./','./index.html','./manifest.json','./icon-192.png','./icon-512.png','https://cdnjs.cloudflare.com/ajax/libs/jspdf/2.5.1/jspdf.umd.min.js'];
self.addEventListener('install',e=>{e.waitUntil(caches.open(C).then(c=>c.addAll(FILES.map(u=>new Request(u,{cache:'reload'})))).then(()=>self.skipWaiting()))});
self.addEventListener('activate',e=>{e.waitUntil(caches.keys().then(ks=>Promise.all(ks.filter(k=>k!==C).map(k=>caches.delete(k)))).then(()=>self.clients.claim()))});
/* Primero la red y sin caché HTTP para la página, así cada versión nueva se ve al abrir la app; sin internet se usa la copia guardada. */
self.addEventListener('fetch',e=>{const r=e.request;if(r.method!=='GET'||!r.url.startsWith('http'))return;
 if(/supabase\.co/.test(r.url))return;
 const same=new URL(r.url).origin===location.origin;
 e.respondWith(fetch(same?new Request(r,{cache:'no-cache'}):r).then(res=>{const cp=res.clone();if(res.ok)caches.open(C).then(c=>c.put(r,cp));return res}).catch(()=>caches.match(r,{ignoreSearch:r.mode==='navigate'}).then(x=>x||caches.match('./index.html'))))});
