// Copia local de los datos para consultar la app sin internet.
// Cada vez que la app carga los datos con conexión, guarda una copia en el
// propio celular o PC (IndexedDB). Si después se abre sin señal, muestra esa
// copia en modo solo consulta. Al cerrar sesión la copia se borra.
const BASE = "truckshop-sin-conexion";
const ALMACEN = "copias";

function abrir(): Promise<IDBDatabase> {
  return new Promise((resolver, rechazar) => {
    if (typeof indexedDB === "undefined") return rechazar(new Error("Sin IndexedDB"));
    const pedido = indexedDB.open(BASE, 1);
    pedido.onupgradeneeded = () => pedido.result.createObjectStore(ALMACEN, { keyPath: "id" });
    pedido.onsuccess = () => resolver(pedido.result);
    pedido.onerror = () => rechazar(pedido.error);
  });
}

async function operar<T>(modo: IDBTransactionMode, accion: (a: IDBObjectStore) => IDBRequest<T>): Promise<T> {
  const db = await abrir();
  return new Promise((resolver, rechazar) => {
    const tx = db.transaction(ALMACEN, modo);
    const pedido = accion(tx.objectStore(ALMACEN));
    tx.oncomplete = () => {
      db.close();
      resolver(pedido.result);
    };
    tx.onerror = () => {
      db.close();
      rechazar(tx.error);
    };
  });
}

// Guarda los datos del usuario con la fecha y hora de la descarga.
export async function guardarCopiaLocal(usuarioId: string, datos: unknown): Promise<void> {
  try {
    await operar("readwrite", (a) => a.put({ id: usuarioId, datos, fecha: new Date().toISOString() }));
  } catch (e) {
    // Sin espacio o navegador privado: la app sigue funcionando con internet.
  }
}

// Devuelve { datos, fecha } o null si no hay copia.
export async function leerCopiaLocal(usuarioId: string): Promise<{ datos: any; fecha: string } | null> {
  try {
    return (await operar("readonly", (a) => a.get(usuarioId))) || null;
  } catch (e) {
    return null;
  }
}

// Borra todas las copias (al cerrar sesión).
export async function borrarCopiasLocales(): Promise<void> {
  try {
    await operar("readwrite", (a) => a.clear());
  } catch (e) {
    // nada que borrar
  }
}

// ¿El error fue por falta de conexión?
export function esErrorDeConexion(e: any): boolean {
  if (typeof navigator !== "undefined" && navigator.onLine === false) return true;
  return /Sin conexión|Failed to fetch|NetworkError|Load failed|network/i.test(String((e && e.message) || e || ""));
}
