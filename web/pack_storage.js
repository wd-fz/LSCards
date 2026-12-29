// Resolve only on commit, including quota failures reported at transaction end.
(() => {
  const transact = (mode, action) => new Promise((resolve, reject) => {
    const open = indexedDB.open('LSCards', 1);
    open.onupgradeneeded = () => open.result.createObjectStore('packs');
    open.onerror = () => reject(open.error);
    open.onblocked = () => reject(new Error('LSCards storage busy'));
    open.onsuccess = () => {
      const db = open.result;
      try {
        const tx = db.transaction('packs', mode);
        const result = action(tx.objectStore('packs'));
        tx.oncomplete = () => resolve(result() ?? null);
        tx.onabort = () => reject(tx.error);
      } catch (err) {
        reject(err);
      } finally {
        db.close();
      }
    };
  });
  const matches = (current, expected) => expected == null
    ? current == null
    : current instanceof Uint8Array && current.length === expected.length &&
      current.every((b, i) => b === expected[i]);

  // A cold offline reload needs the Flutter shell as well as IndexedDB.
  // Registration is optional, lazy and never part of the storage transaction.
  let preparation;
  const prepare = async engine => {
    const script = new URL('lscards-offline.js', document.baseURI);
    script.searchParams.set('engine', engine);
    let registration;
    try {
      registration = await navigator.serviceWorker.register(script.href, {updateViaCache: 'none'});
    } catch (_) {
      // A reload may itself be offline. Check the working cache in that case.
      registration = await navigator.serviceWorker.getRegistration();
    }
    const worker = registration?.installing || registration?.waiting || registration?.active;
    if (!worker || worker.scriptURL !== script.href) return false;
    if (worker.state !== 'activated') {
      const active = await new Promise(resolve => {
        const check = () => {
          if (!['activated', 'redundant'].includes(worker.state)) return;
          worker.removeEventListener('statechange', check);
          resolve(worker.state === 'activated');
        };
        worker.addEventListener('statechange', check);
        check();
      });
      if (!active) return false;
    }
    return new Promise(resolve => {
      const channel = new MessageChannel();
      const timer = setTimeout(() => { channel.port1.close(); resolve(false); }, 15000);
      channel.port1.onmessage = e => {
        clearTimeout(timer);
        channel.port1.close();
        resolve(e.data === true);
      };
      worker.postMessage('lscards.offline.check.v1', [channel.port2]);
    });
  };
  const prepareOffline = data => {
    if (preparation || !data || !navigator.serviceWorker || !window.isSecureContext) return;
    try {
      const index = JSON.parse(new TextDecoder().decode(data));
      if (!index.official?.length) return;
      const engine = performance.getEntriesByType('resource')
        .map(e => new URL(e.name).pathname.match(/\/canvaskit\/([\w/]+)\.wasm$/)?.[1])
        .find(Boolean);
      if (!engine) return;
      preparation = prepare(engine).catch(() => false);
    } catch (_) {
      // Local storage and the currently loaded game remain usable.
    }
  };

  window.LSCardsStorage = {
    offlineReady: () => preparation || Promise.resolve(false),
    // Preserve the pre-workshop 'active' record for upgrades.
    read: (key = 'active') => transact('readonly', store => {
      const op = store.get(key);
      return () => op.result;
    }).then(value => {
      if (key === 'mods-v1') prepareOffline(value);
      return value;
    }),
    write: (bytes, key = 'active') => transact('readwrite', store => {
      const op = bytes == null ? store.delete(key) : store.put(bytes, key);
      return () => op.result;
    }),
    // IndexedDB serializes readwrite transactions, even across tabs. Check
    // the catalog here, never in a separate read before the transaction.
    commit: (catalog, expected, next, file, bytes, obsolete) =>
      transact('readwrite', store => {
        const read = store.get(catalog);
        let written = false;
        read.onsuccess = () => {
          if (!matches(read.result, expected)) return;
          if (file != null) store.put(bytes, file);
          store.put(next, catalog);
          if (obsolete != null) store.delete(obsolete);
          written = true;
        };
        return () => written;
      }).then(written => {
        if (written) prepareOffline(next);
        return written;
      }),
  };
})();
