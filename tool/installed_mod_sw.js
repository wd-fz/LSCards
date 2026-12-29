// The build prepends the SHA-256 map and release ID. Cache only the renderer
// already used on this device. No catalog, credential, room or mod enters it.
const base = new URL(self.registration.scope);
const engine = new URL(self.location.href).searchParams.get('engine');
const wasm = ['skwasm', 'skwasm_heavy', 'wimp'].includes(engine);
const prefix = 'lscards-offline:';
const cacheName = prefix + release + ':' + engine;
const eligible = name => {
  if (name.startsWith('canvaskit/')) {
    return name.startsWith('canvaskit/' + engine + '.');
  }
  if (name.startsWith('main.dart.')) return wasm !== name.endsWith('.js');
  return true;
};
const names = Object.keys(files).filter(eligible);
const address = name => new URL(name === 'index.html' ? './' : name, base).href;

async function checked(name) {
  const url = address(name);
  for (const cache of ['force-cache', 'reload']) {
    const response = await fetch(url, {cache, credentials: 'omit', redirect: 'error'});
    if (!response.ok) continue;
    const digest = await crypto.subtle.digest('SHA-256', await response.clone().arrayBuffer());
    const hex = Array.from(new Uint8Array(digest), b => b.toString(16).padStart(2, '0')).join('');
    if (hex === files[name]) return response;
  }
  throw new Error('Offline shell failed validation');
}

self.addEventListener('install', event => event.waitUntil((async () => {
  if (!names.some(f => f.startsWith('canvaskit/') && f.endsWith('.wasm'))) {
    throw new Error('Unknown renderer');
  }
  const cache = await caches.open(cacheName);
  // Bounded work and a distinct cache per build protect the working copy
  // from quota errors, incomplete publishes and interrupted connections.
  const queue = names.slice();
  try {
    await Promise.all([1, 2, 3].map(async () => {
      while (queue.length) {
        const name = queue.shift();
        await cache.put(address(name), await checked(name));
      }
    }));
  } catch (error) {
    queue.length = 0;
    await caches.delete(cacheName);
    throw error;
  }
  await self.skipWaiting();
})()));

self.addEventListener('activate', event => event.waitUntil((async () => {
  for (const name of await caches.keys()) {
    if (name.startsWith(prefix) && name !== cacheName) await caches.delete(name);
  }
  await self.clients.claim();
})()));

// A registration can outlive its cache when a browser evicts storage.
// Confirm the complete shell before reporting offline readiness in the UI.
self.addEventListener('message', event => {
  if (event.data !== 'lscards.offline.check.v1' || !event.ports[0]) return;
  event.waitUntil((async () => {
    const cache = await caches.open(cacheName);
    const cached = new Set((await cache.keys()).map(request => request.url));
    event.ports[0].postMessage(names.every(name => cached.has(address(name))));
  })().catch(() => event.ports[0].postMessage(false)));
});

self.addEventListener('fetch', event => {
  const request = event.request;
  const url = new URL(request.url);
  if (request.method !== 'GET' || url.origin !== base.origin ||
      !url.pathname.startsWith(base.pathname)) return;
  const path = url.pathname.slice(base.pathname.length) || 'index.html';
  if (!Object.hasOwn(files, path) || !eligible(path)) return;
  // Never pin online players to a stale client. Only use the complete,
  // verified shell if the network request actually fails.
  event.respondWith(fetch(request).catch(async () => {
    const cache = await caches.open(cacheName);
    return (await cache.match(address(path))) || Response.error();
  }));
});
