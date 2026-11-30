// Puente propio de Sonisticker para WhatsApp Web (cliente no oficial).
// Usa los modulos internos del cliente web; pueden cambiar sin aviso en cualquier actualizacion de WhatsApp.
(() => {
  if (window.__sonisticker) return;
  const S = (window.__sonisticker = {});
  const FLAGS = ['sound_stickers_consumption_enabled', 'sound_stickers_creation_enabled', 'sound_stickers_audio_playing_enabled'];

  const mod = (n) => {
    if (typeof window.importNamespace === 'function') {
      try { const m = window.importNamespace(n); if (m) return m; } catch (e) {}
    }
    return window.require(n);
  };
  const dflt = (n) => { const m = mod(n); return m && m.default !== undefined ? m.default : m; };
  const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

  S.ready = () => {
    try {
      if (typeof window.require !== 'function') return false;
      const c = mod('WAWebChatCollection');
      return !!(c && c.ChatCollection);
    } catch (e) { return false; }
  };

  const patch = (o, k, v) => {
    try { o[k] = v; if (o[k] === v) return true; } catch (e) {}
    try { Object.defineProperty(o, k, { value: v, configurable: true, writable: true }); return o[k] === v; } catch (e) { return false; }
  };
  const refs = (n) => {
    const out = [];
    try { const m = window.require(n); if (m) out.push(m); } catch (e) {}
    try { if (typeof window.importNamespace === 'function') { const m = window.importNamespace(n); if (m && !out.includes(m)) out.push(m); } } catch (e) {}
    return out;
  };

  // Activa localmente las banderas de sonido en este cliente.
  S.enableFlags = () => {
    for (const ab of refs('WAWebABProps')) {
      const orig = ab.getABPropConfigValue;
      if (typeof orig === 'function' && !orig.__ss) {
        const w = function (name) { return FLAGS.includes(name) ? true : orig.apply(this, arguments); };
        w.__ss = true;
        patch(ab, 'getABPropConfigValue', w);
      }
    }
    for (const g of refs('WAWebSoundStickerGating')) {
      for (const k of Object.keys(g)) {
        if (/soundsticker.*enabled/i.test(k) && !/channel/i.test(k) && typeof g[k] === 'function') patch(g, k, () => true);
      }
    }
  };

  const b64ToBytes = (s) => Uint8Array.from(atob(s), (c) => c.charCodeAt(0));
  const toB64 = (v) => {
    if (v == null || typeof v === 'string') return v;
    const b = v instanceof ArrayBuffer ? new Uint8Array(v) : new Uint8Array(v.buffer || v);
    let s = ''; for (const x of b) s += String.fromCharCode(x);
    return btoa(s);
  };
  const sha256b64 = async (bytes) => toB64(await crypto.subtle.digest('SHA-256', bytes));

  S.activeChat = () => {
    const cc = mod('WAWebChatCollection').ChatCollection;
    return (typeof cc.getActive === 'function' && cc.getActive()) ||
      (cc.getModelsArray ? cc.getModelsArray().find((c) => c && c.active) : null) || null;
  };
  S.selfChat = async () => {
    const me = mod('WAWebUserPrefsMeUser');
    const cc = mod('WAWebChatCollection').ChatCollection;
    let first = null;
    for (const g of ['getMaybeMePnUser', 'getMeUserOrThrow', 'getMaybeMeLidUser']) {
      try {
        const wid = me[g] && me[g]();
        if (!wid) continue;
        first = first || wid;
        const c = cc.get(wid) || cc.get(String(wid._serialized || wid));
        if (c) return c;
      } catch (e) {}
    }
    if (!first) throw new Error('no se pudo identificar tu cuenta');
    const r = await mod('WAWebFindChatAction').findOrCreateLatestChat(first, 'forwardSelectedModals');
    return (r && (r.chat || r)) || (() => { throw new Error('no se pudo abrir el chat contigo'); })();
  };

  // Captura las lineas relevantes del logger interno de WhatsApp mientras dura un envio.
  let capture = null;
  S.hookLogger = () => {
    try {
      const L = mod('WALogger');
      const RELEVANT = /sticker|media|upload|sound|prep|send|mms|encrypt|error|fail|invalid|reject/i;
      for (const lvl of ['LOG', 'WARN', 'ERROR']) {
        const orig = L[lvl];
        if (typeof orig !== 'function' || orig.__ss) continue;
        const w = function (strings) {
          try {
            if (capture && strings && strings.raw) {
              const vals = Array.prototype.slice.call(arguments, 1);
              let msg = '';
              for (let i = 0; i < strings.length; i++) msg += strings[i] + (i < vals.length ? String(vals[i]) : '');
              if (lvl !== 'LOG' || RELEVANT.test(msg)) capture.push(lvl + ' ' + msg.slice(0, 260));
            }
          } catch (e) {}
          return orig.apply(this, arguments);
        };
        w.__ss = true;
        patch(L, lvl, w);
      }
    } catch (e) {}
  };

  const noop = new Proxy({}, { get: () => () => undefined });
  const upload = async (params) => {
    try {
      const metrics = dflt('WAWebCreateMediaUploadMetrics')(params);
      return await dflt('WAWebUploadManagerMainThread').encryptAndUpload(params, metrics);
    } catch (e) {
      return await dflt('WAWebUploadManager').encryptAndUpload(params);
    }
  };

  const uploadAudio = async (blob, seconds, chat) => {
    let origin = 1;
    try { origin = dflt('WAWebMediaGetUploadOriginForChat')(chat); } catch (e) {}
    const params = (n) => ({
      blob, type: mod('WAWebMmsMediaTypes').MEDIA_TYPES.AUDIO, signal: new AbortController().signal,
      uploadQpl: noop, uploadOrigin: origin, fileOrigin: undefined, userUploadAttemptCount: n,
      forwardedFromWeb: false, isViewOnce: false, isHdPhoto: false,
    });
    let res;
    try { res = await upload(params(0)); } catch (e) { await sleep(800); res = await upload(params(1)); }
    const bytes = new Uint8Array(await blob.arrayBuffer());
    // El protobuf de WhatsApp exige segundos enteros (uint32): con decimales rechaza el mensaje al cifrar.
    const secs = Math.max(1, Math.round(Number(seconds) || 1));
    const sa = {
      deprecatedMms3Url: res.url || undefined,
      directPath: res.directPath,
      mediaKey: toB64(res.mediaKey),
      mediaKeyTimestamp: res.mediaKeyTimestamp,
      filehash: await sha256b64(bytes),
      encFilehash: toB64(res.encFilehash),
      size: bytes.length,
      mimetype: 'audio/ogg; codecs=opus',
      duration: secs,
    };
    let ok = true;
    try { ok = mod('WAWebSoundStickerUtils').isCompleteStickerAudio(sa); } catch (e) {}
    if (ok !== true) throw new Error('WhatsApp rechazo los datos del audio subido');
    return sa;
  };

  // Envia un sticker con sonido. target: 'self' | 'active'
  S.send = async (webpB64, oggB64, seconds, target, withAudio) => {
    capture = [];
    try {
      S.hookLogger();
      if (!S.ready()) throw new Error('WhatsApp Web aun no esta listo: inicia sesion y espera a que carguen los chats');
      S.enableFlags();
      const chat = target === 'active' ? S.activeChat() : await S.selfChat();
      if (!chat) throw new Error(target === 'active' ? 'abre primero un chat' : 'no se encontro el chat contigo');

      const audio = withAudio === false ? null : await uploadAudio(new Blob([b64ToBytes(oggB64)], { type: 'audio/ogg; codecs=opus' }), seconds, chat);

      const webp = new Blob([b64ToBytes(webpB64)], { type: 'image/webp' });
      const opaque = await dflt('WAWebMediaOpaqueData').createFromData(webp, 'image/webp');
      const MediaPrep = dflt('WAWebMediaPrep');
      const data = {
        type: 'sticker', mediaBlob: opaque, mimetype: 'image/webp', size: webp.size,
        fullWidth: 512, fullHeight: 512, isAnimated: false, emojis: ['\u{1F50A}'],
      };
      const prep = new MediaPrep('sticker', Promise.resolve(data));
      const res = await prep.sendToChat({ chat, options: audio ? { stickerAudio: audio } : {} });
      const OK = mod('WAWebSendMsgResultAction').SendMsgResult.OK;
      const msg = res && res.msg;
      if (!res || res.messageSendResult !== OK) {
        const info = { result: res && res.messageSendResult, ack: msg && msg.ack, type: msg && msg.type, log: capture.slice(-8) };
        throw new Error('WhatsApp no pudo enviar el sticker ' + JSON.stringify(info));
      }
      return JSON.stringify({ ok: true, withAudio: withAudio !== false, hasAudio: !!(msg && (msg.stickerAudio || (msg.attributes && msg.attributes.stickerAudio))) });
    } catch (e) {
      return JSON.stringify({ ok: false, error: String((e && e.message) || e), log: (capture || []).slice(-8) });
    }
  };

  // Diagnostico: que modulos internos existen en esta version de WhatsApp Web.
  S.diagnose = () => {
    const names = ['WAWebChatCollection', 'WAWebMediaPrep', 'WAWebMediaOpaqueData', 'WAWebUploadManagerMainThread', 'WAWebUploadManager',
      'WAWebCreateMediaUploadMetrics', 'WAWebMmsMediaTypes', 'WAWebMediaGetUploadOriginForChat', 'WAWebSoundStickerGating',
      'WAWebSoundStickerUtils', 'WAWebABProps', 'WAWebUserPrefsMeUser', 'WAWebFindChatAction', 'WAWebSendMsgResultAction'];
    const out = {};
    for (const n of names) { try { out[n] = mod(n) ? 'ok' : 'vacio'; } catch (e) { out[n] = 'falta'; } }
    return JSON.stringify(out);
  };
})();
