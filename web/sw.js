// Only cache this app's static files. No messages, attachments or searches.
const prefix = "ChatNest-Web:" + self.registration.scope + ":";
const version = prefix + "15";
const files = [
  "./",
  "./index.html",
  "./manifest.webmanifest",
  "./icon.svg",
  "./icon-192.png",
  "./icon-512.png",
  "./src/base.css",
  "./src/panels.css",
  "./src/icons.js",
  "./src/examples.js",
  "./src/base.js",
  "./src/search.js",
  "./src/SiteIcons.json",
  "./src/harness.js",
  "./src/image-preview.css",
  "./src/image-preview.js",
  "./src/chat.js",
  "./src/history.js",
  "./src/tools.js",
  "./src/settings.js",
  "./src/projects.js",
  "./src/main.js",
].map((path) => new URL(path, self.registration.scope).href);
self.addEventListener("install", (e) => e.waitUntil(caches.open(version).then((c) => c.addAll(files))));
self.addEventListener("activate", (e) =>
  e.waitUntil(
    (async () => {
      for (const k of await caches.keys())
        if (k.startsWith(prefix) && k !== version) await caches.delete(k);
      await self.clients.claim();
    })(),
  ),
);
self.addEventListener("fetch", (e) => {
  if (e.request.method !== "GET" || !files.includes(e.request.url)) return;
  e.respondWith(
    (async () => {
      const cache = await caches.open(version);
      const cached = await cache.match(e.request);
      return cached || fetch(e.request);
    })(),
  );
});
