// The active pack is binary and may be larger than the localStorage quota.
// Resolve writes on transaction completion, including quota errors on commit.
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
        const op = action(tx.objectStore('packs'));
        tx.oncomplete = () => resolve(op.result ?? null);
        tx.onabort = () => reject(tx.error);
      } catch (err) {
        reject(err);
      } finally {
        db.close();
      }
    };
  });
  window.LSCardsStorage = {
    read: () => transact('readonly', store => store.get('active')),
    write: bytes => transact('readwrite', store =>
      bytes == null ? store.delete('active') : store.put(bytes, 'active')),
  };
})();
