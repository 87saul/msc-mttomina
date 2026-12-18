// TRUCK SHOP — guarda la app en el equipo para que abra sin internet.
// Solo guarda los archivos de la app (página, código, letras e íconos);
// los datos los guarda la app aparte (src/lib/copiaLocal.ts).
const CACHE = "truckshop-app-v1";
const BASICOS = ["/", "/index.html", "/manifest.webmanifest", "/icono-192.png", "/icono-512.png"];

self.addEventListener("install", (e) => {
  e.waitUntil(caches.open(CACHE).then((c) => c.addAll(BASICOS)).then(() => self.skipWaiting()));
});

self.addEventListener("activate", (e) => {
  e.waitUntil(
    caches
      .keys()
      .then((claves) => Promise.all(claves.filter((k) => k !== CACHE).map((k) => caches.delete(k))))
      .then(() => self.clients.claim())
  );
});

self.addEventListener("fetch", (e) => {
  const pedido = e.request;
  if (pedido.method !== "GET") return;
  const url = new URL(pedido.url);
  // Supabase y otros sitios: siempre por internet, nunca desde la copia.
  if (url.origin !== self.location.origin) return;

  // Páginas: primero internet (así se ve la versión nueva); sin señal, la copia.
  if (pedido.mode === "navigate") {
    e.respondWith(
      fetch(pedido)
        .then((resp) => {
          const copia = resp.clone();
          caches.open(CACHE).then((c) => c.put("/index.html", copia));
          return resp;
        })
        .catch(() => caches.match("/index.html"))
    );
    return;
  }

  // Código, letras e íconos: la copia si existe, y se actualiza por detrás.
  e.respondWith(
    caches.match(pedido).then((guardado) => {
      const deInternet = fetch(pedido)
        .then((resp) => {
          if (resp.ok) {
            const copia = resp.clone();
            caches.open(CACHE).then((c) => c.put(pedido, copia));
          }
          return resp;
        })
        .catch(() => guardado);
      return guardado || deInternet;
    })
  );
});
