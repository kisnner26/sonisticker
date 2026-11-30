(() => {
  if (window.__ss_log) return;
  const L = (window.__ss_log = []);
  const add = (k, v) => { try { L.push(new Date().toISOString().slice(11, 19) + ' ' + k + ' ' + String(v).slice(0, 300)); if (L.length > 300) L.shift(); } catch (e) {} };
  window.__ss_add = add;
  add('ua', navigator.userAgent);
  window.addEventListener('error', (e) => add('error', e.message + ' @' + (e.filename || '').split('/').pop() + ':' + e.lineno));
  window.addEventListener('unhandledrejection', (e) => add('reject', (e.reason && (e.reason.message || e.reason)) || e));
  const WS = window.WebSocket;
  if (WS) {
    window.WebSocket = function (url, p) {
      const w = p ? new WS(url, p) : new WS(url);
      add('ws-open', url);
      w.addEventListener('open', () => add('ws-connected', url));
      w.addEventListener('error', () => add('ws-error', url));
      w.addEventListener('close', (e) => add('ws-close', url + ' code=' + e.code + ' reason=' + e.reason));
      return w;
    };
    window.WebSocket.prototype = WS.prototype;
    for (const k of ['CONNECTING', 'OPEN', 'CLOSING', 'CLOSED']) window.WebSocket[k] = WS[k];
  }
  const f = window.fetch;
  if (f) window.fetch = function (u) {
    const url = String((u && u.url) || u);
    return f.apply(this, arguments).then((r) => { if (!r.ok) add('fetch-' + r.status, url.split('?')[0]); return r; }, (e) => { add('fetch-fail', url.split('?')[0] + ' ' + e); throw e; });
  };
  setTimeout(() => {
    const feat = {
      indexedDB: !!window.indexedDB, serviceWorker: 'serviceWorker' in navigator, cryptoSubtle: !!(window.crypto && crypto.subtle),
      localStorage: (() => { try { localStorage.setItem('t', '1'); return true; } catch (e) { return false; } })(),
      secure: window.isSecureContext, webCodecs: typeof VideoEncoder !== 'undefined', notification: typeof Notification !== 'undefined',
    };
    add('features', JSON.stringify(feat));
    try {
      const keys = Object.keys(localStorage);
      add('localStorage', keys.length + ' claves: ' + keys.filter((k) => /^(WA|wa|WAWeb|last-wid|logout)/i.test(k)).slice(0, 8).join(','));
    } catch (e) { add('localStorage-err', e); }
    if (navigator.storage) {
      if (navigator.storage.persisted) navigator.storage.persisted().then((v) => add('storage.persisted', v), () => {});
      if (navigator.storage.persist) navigator.storage.persist().then((v) => add('storage.persist()', v), (e) => add('persist-err', e));
      if (navigator.storage.estimate) navigator.storage.estimate().then((e) => add('storage.estimate', 'usado=' + e.usage + ' cuota=' + e.quota), () => {});
    }
    if (indexedDB && indexedDB.databases) indexedDB.databases().then((d) => add('idb', d.map((x) => x.name).join(',')), (e) => add('idb-err', e));
  }, 3000);
})();
