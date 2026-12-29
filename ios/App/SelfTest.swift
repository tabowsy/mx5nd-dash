#if DEBUG
import WebKit

/// Simulator check used by the build: MX5_TEST=check writes a report, MX5_TEST=<look> plays the demo in that look.
enum SelfTest {
    static var ran = false
    static func run(_ web: WKWebView) {
        guard !ran, let mode = ProcessInfo.processInfo.environment["MX5_TEST"] else { return }
        ran = true
        let check = """
        const before = localStorage.getItem('selftest');
        localStorage.setItem('selftest', 'kept');
        const idb = () => new Promise((ok, no) => { const q = indexedDB.open('selftest', 1); q.onupgradeneeded = () => q.result.createObjectStore('s'); q.onerror = () => no(q.error);
          q.onsuccess = () => { const t = q.result.transaction('s', 'readwrite'), g = t.objectStore('s').get(1); t.objectStore('s').put('kept', 1); t.oncomplete = () => ok(g.result ?? null) } });
        await document.fonts.ready;
        let copied = 'no'; try { await navigator.clipboard.writeText('x'); copied = 'yes' } catch (e) { copied = String(e) }
        let ble = ''; try { await Promise.race([navigator.bluetooth.requestDevice({acceptAllDevices: true}), new Promise((_, no) => setTimeout(() => no(new Error('no answer')), 5000))]) } catch (e) { ble = e.name + ': ' + e.message }
        return JSON.stringify({secure: isSecureContext, bluetooth: !!navigator.bluetooth, connectShown: !document.getElementById('ble').hidden, inflate: typeof DecompressionStream,
          localBefore: before, idbBefore: await idb(), fonts: [...document.fonts].filter(f => f.status === 'loaded').length, copied, ble, size: [innerWidth, innerHeight],
          overflow: document.documentElement.scrollHeight - innerHeight, src: document.getElementById('src').textContent});
        """
        let demo = """
        const l = document.getElementById('look'); l.value = look; l.dispatchEvent(new Event('change'));
        if (document.body.classList.contains('table')) document.getElementById('view').click();
        document.getElementById('play').click(); return look;
        """
        let report = mode == "check"
        web.callAsyncJavaScript(report ? check : demo, arguments: report ? [:] : ["look": mode], in: nil, in: .page) { r in
            let out: String
            switch r { case .success(let v): out = String(describing: v); case .failure(let e): out = "FAILED \(e)" }
            let u = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("selftest.json")
            try? out.write(to: u, atomically: true, encoding: .utf8)
        }
    }
}
#endif
