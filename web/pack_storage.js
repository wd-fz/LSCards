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

  window.LSCardsStorage = {
    // Preserve the pre-workshop 'active' record for upgrades.
    read: (key = 'active') => transact('readonly', store => {
      const op = store.get(key);
      return () => op.result;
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
      }),
  };
})();
