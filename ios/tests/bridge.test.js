// Runs the real page and web-bridge.js in Chromium against a fake native side.
// The profile, signal ids and values here are made up. Run: node ios/tests/bridge.test.js (after tools/prepare.py)
const {chromium} = require('playwright'), fs = require('fs'), path = require('path'), assert = require('assert');
const web = path.join(__dirname, '../build/web');
(async () => {
  const b = await chromium.launch(), p = await b.newPage({viewport: {width: 402, height: 780}}), errs = [];
  p.on('pageerror', e => errs.push(String(e)));
  await p.route('**/*', r => r.fulfill({contentType: 'text/html', body: fs.readFileSync(web + '/index.html', 'utf8')}));
  await p.addInitScript(() => {
    localStorage.setItem('mx5map', JSON.stringify({name: 'Fake', ch: {rpm: {id: 1, o: 0}, gear: {id: 2, o: 0}, spd: {id: 2, o: 4}}}));
    const calls = window.calls = [], full = s => `0000${s}-0000-1000-8000-00805f9b34fb`, enc = u8 => btoa(String.fromCharCode(...u8));
    const pack = (id, ...f) => { const d = new DataView(new ArrayBuffer(4 + f.length * 4)); d.setUint32(0, id, true); f.forEach((x, i) => d.setFloat32(4 + i * 4, x)); return enc(new Uint8Array(d.buffer)) };
    const pvt = () => { const u = new Uint8Array(100), d = new DataView(u.buffer); u.set([0xb5, 0x62, 1, 7, 92, 0]); d.setUint8(26, 3); d.setUint8(27, 1); d.setUint8(29, 14); d.setInt32(66, 20000, true); d.setInt32(30, 1215000000, true); d.setInt32(34, 250000000, true); let a = 0, c = 0; for (let i = 2; i < 98; i++) { a = a + u[i] & 255; c = c + a & 255 } u[98] = a; u[99] = c; return u };
    const timer = {};
    window.webkit = {messageHandlers: {native: {postMessage: async m => {
      calls.push(m);
      if (window.cancel && m.op === 'request') throw 'NotFoundError: cancelled';
      if (m.op === 'request') return m.services.includes(full('fd00')) ? {id: 'D', name: 'GPS'} : {id: 'C', name: 'BOX'};
      if (m.op === 'read') return enc(new Uint8Array(m.char === full('fd03') ? [5, 9] : [0, 77]));
      if (m.op === 'notify') timer[m.id] = setInterval(() => window.__native(m.id === 'C' ? [['data', 'C', m.char, pack(1, 3456)], ['data', 'C', m.char, pack(2, 3, 20)]]
        : (u => [['data', 'D', m.char, enc(u.slice(0, 40))], ['data', 'D', m.char, enc(u.slice(40))]])(pvt())), 50);
      if (m.op === 'disconnect') { clearInterval(timer[m.id]); setTimeout(() => window.__native([['gone', m.id]]), 10) }
      return true;
    }}}};
    window.lose = id => { clearInterval(timer[id]); window.__native([['gone', id]]) };
  });
  await p.addInitScript({path: web + '/bridge.js'});
  await p.goto('https://example.test/');
  const t = s => p.locator(s).textContent(), wait = f => p.waitForFunction(f, null, {timeout: 5000}), CAN = '00001ff8-0000-1000-8000-00805f9b34fb';
  await p.evaluate(s => window.__auto(s), CAN);
  await wait(() => document.getElementById('src').textContent === 'Live: BOX' && document.getElementById('rt').textContent === '3460');
  assert.equal(await t('#gt'), '3'); assert.equal(await t('#sv'), '72');
  await p.evaluate(() => window.__auto('0000fd00-0000-1000-8000-00805f9b34fb'));
  await wait(() => document.getElementById('gst').textContent === 'Dragy: GPS');
  await wait(() => window.calls.some(c => c.op === 'write' && c.id === 'D'));
  const calls = await p.evaluate(() => window.calls);
  assert.deepEqual([...Buffer.from(calls.find(c => c.op === 'write' && c.id === 'D').data, 'base64')], [5, 9, 12, 1]);
  assert(calls.filter(c => c.op === 'write' && c.id === 'C').length >= 3);
  assert(calls.some(c => c.op === 'awake'));
  // The app gets the profile's signal positions for the Live Activity.
  const lv = calls.find(c => c.op === 'live' && c.map);
  assert.deepEqual(lv.map.rpm, {id: 1, o: 0}); assert.equal(lv.best, null);
  await p.evaluate(() => localStorage.setItem('mx5trk', JSON.stringify({cur: 'x', list: [{id: 'x', name: 'Home', runs: [{ms: 65000}, {ms: 61230}]}]})));
  await wait(() => window.calls.some(c => c.op === 'live' && c.best === 61230 && c.track === 'Home'));
  // Both at once, then the box drops out, reconnects, and is disconnected by hand.
  await p.evaluate(() => lose('C'));
  await wait(() => document.getElementById('src').textContent === 'Bluetooth disconnected');
  assert.equal(await t('#gst'), 'Dragy: GPS');
  await p.evaluate(s => window.__auto(s), CAN);
  await wait(() => document.getElementById('src').textContent === 'Live: BOX');
  await p.evaluate(() => document.getElementById('ble').click());
  await wait(() => document.getElementById('ble').textContent === 'Connect CAN');
  await p.evaluate(() => { window.cancel = true; document.getElementById('ble').click() });
  await wait(() => document.getElementById('src').textContent.startsWith('Connection failed'));
  assert.match(await t('#log'), /choosing a device: cancelled/);
  assert.equal(await p.evaluate(() => window.calls.some(c => c.op === 'save')), false);
  // Recording starts only by hand, holds the GPS position, and is saved to Files when stopped.
  await p.evaluate(() => document.getElementById('rec').click());
  await p.waitForTimeout(600);
  await p.evaluate(() => document.getElementById('rec').click());
  await wait(() => window.calls.some(c => c.op === 'save'));
  const sv = await p.evaluate(() => window.calls.find(c => c.op === 'save'));
  assert.match(sv.name, /^mx5-\d{8}-\d{4}\.csv$/); assert.match(sv.text, /,lat,lon\n/); assert.match(sv.text, /,25\.0000000,121\.5000000\n/);
  await p.evaluate(() => document.getElementById('share').click());
  await wait(() => window.calls.some(c => c.op === 'share' && /^mx5-.*\.csv$/.test(c.name) && c.text.startsWith('t,rpm')));
  assert.deepEqual(errs, []);
  await b.close(); console.log('bridge test passed');
})().catch(e => { console.error(e); process.exit(1) });
