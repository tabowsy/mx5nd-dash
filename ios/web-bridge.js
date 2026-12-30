// Gives the page the browser features it expects (Web Bluetooth, share, clipboard, wake lock) through the native app.
(() => {
  const send = (op, a = {}) => webkit.messageHandlers.native.postMessage({op, ...a}).catch(e => {
    const s = String(e?.message ?? e), m = /^(\w+Error): ([^]*)$/.exec(s);
    throw new DOMException(m ? m[2] : s, m ? m[1] : 'UnknownError');
  });
  const b64 = v => { const u = ArrayBuffer.isView(v) ? new Uint8Array(v.buffer, v.byteOffset, v.byteLength) : new Uint8Array(v); let s = ''; for (const x of u) s += String.fromCharCode(x); return btoa(s) };
  const view = s => { const t = atob(s), u = new Uint8Array(t.length); for (let i = 0; i < t.length; i++) u[i] = t.charCodeAt(i); return new DataView(u.buffer) };
  const uuid = u => typeof u === 'number' ? `0000${u.toString(16).padStart(4, '0')}-0000-1000-8000-00805f9b34fb` : String(u).toLowerCase();
  const devices = new Map();

  class Characteristic extends EventTarget {
    constructor(service, u) { super(); this.service = service; this.uuid = u; this.value = null }
    #a(x) { return {id: this.service.device.id, service: this.service.uuid, char: this.uuid, ...x} }
    async readValue() { return this.value = view(await send('read', this.#a())) }
    async writeValue(v) { await send('write', this.#a({data: b64(v)})) }
    writeValueWithResponse(v) { return this.writeValue(v) }
    writeValueWithoutResponse(v) { return this.writeValue(v) }
    async startNotifications() { this.service.device._chars.set(this.uuid, this); await send('notify', this.#a({on: true})); return this }
    async stopNotifications() { await send('notify', this.#a({on: false})); return this }
  }
  class Service {
    constructor(device, u) { this.device = device; this.uuid = u }
    async getCharacteristic(c) { const u = uuid(c); await send('char', {id: this.device.id, service: this.uuid, char: u}); return new Characteristic(this, u) }
  }
  class Device extends EventTarget {
    constructor(id, name) {
      super(); this.id = id; this.name = name || undefined; this._chars = new Map();
      const d = this;
      this.gatt = {
        device: d, connected: false,
        async connect() { await send('connect', {id}); this.connected = true; return this },
        disconnect() { send('disconnect', {id}).catch(() => {}) },
        async getPrimaryService(s) { const u = uuid(s); await send('service', {id, service: u}); return new Service(d, u) },
      };
    }
  }
  const bluetooth = {
    async getAvailability() { return true },
    async requestDevice(o = {}) {
      const filters = (o.filters || []).map(f => ({...f, ...(f.services ? {services: f.services.map(uuid)} : {})}));
      const services = [...new Set([...filters.flatMap(f => f.services || []), ...(o.optionalServices || []).map(uuid)])];
      const r = await send('request', {all: !!o.acceptAllDevices, filters, services}), d = new Device(r.id, r.name);
      devices.set(r.id, d);
      return d;
    },
  };
  // Events from the app: ['data', device, characteristic, base64] and ['gone', device]
  window.__native = list => {
    for (const [kind, id, c, v] of list) {
      const d = devices.get(id);
      if (!d) continue;
      try {
        if (kind === 'data') { const h = d._chars.get(c); if (h) { h.value = view(v); h.dispatchEvent(new Event('characteristicvaluechanged')) } }
        else if (d.gatt.connected) { d.gatt.connected = false; d.dispatchEvent(new Event('gattserverdisconnected')) }
      } catch (e) { console.error(e) }
    }
  };
  // A device used before is nearby: press its Connect button.
  window.__auto = service => {
    const [id, label] = service.startsWith('0000fd00') ? ['dgy', 'Connect Dragy'] : ['ble', 'Connect CAN'], b = document.getElementById(id);
    if (b && !b.hidden && b.textContent === label) b.click();
  };
  const def = (k, value) => Object.defineProperty(navigator, k, {value, configurable: true});
  // A finished recording is also written to the app's Recordings folder in the Files app.
  window.__saveFile = (name, text) => send('save', {name, text});
  // The Live Activity (Lock Screen, Dynamic Island, CarPlay) is drawn by the app, which needs the signal
  // positions from the imported profile and the best run on the chosen track. Both stay on this phone.
  const json = k => { try { return JSON.parse(localStorage.getItem(k)) } catch { return null } };
  const live = () => {
    const m = json('mx5map'), t = json('mx5trk'), cur = t?.list?.find?.(x => x.id === t.cur);
    const b = (cur?.runs || []).reduce((a, r) => !a || r.ms < a.ms ? r : a, null);
    send('live', {map: m?.ch || {}, best: b?.ms ?? null, track: cur?.name ?? null}).catch(() => {});
  };
  for (const f of ['setItem', 'removeItem']) {
    const o = Storage.prototype[f];
    Storage.prototype[f] = function (k, ...a) { const r = o.call(this, k, ...a); if (this === localStorage && (k === 'mx5map' || k === 'mx5trk')) queueMicrotask(live); return r };
  }
  addEventListener('DOMContentLoaded', live);
  window.__live = o => send('live', o);
  def('bluetooth', bluetooth);
  def('clipboard', {writeText: text => send('copy', {text: String(text)})});
  def('canShare', o => o?.files?.length === 1);
  def('share', async o => { const f = o.files[0]; await send('share', {name: f.name, text: await f.text()}) });
  def('wakeLock', {request: async () => { await send('awake'); return {release: async () => {}} }});
  addEventListener('DOMContentLoaded', () => {
    // Show the app build next to the page version, for example "Version 12-30 d · app 57".
    for (const id of ['ver', 'ver2', 'vb']) { const e = document.getElementById(id); if (e && window.__app?.build) e.textContent += ` · app ${window.__app.build}` }
    const s = document.createElement('style');
    s.textContent = '*{touch-action:pan-x pan-y;-webkit-touch-callout:none;-webkit-tap-highlight-color:transparent}body{-webkit-user-select:none;user-select:none}pre,input{-webkit-user-select:text;user-select:text}';
    document.head.append(s);
  });
})();
