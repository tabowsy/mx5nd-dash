#if DEBUG
import ActivityKit
import WebKit

/// Simulator check used by the build: MX5_TEST=check writes a report, MX5_TEST=<look> plays the demo in that look.
enum SelfTest {
    static var ran = false
    static func run(_ web: WKWebView, live: Live) {
        guard !ran, let mode = ProcessInfo.processInfo.environment["MX5_TEST"] else { return }
        ran = true
        if mode == "live" { return liveTest(live) }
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
        document.querySelector(`#look [value=${look}]`).click();
        if (document.body.classList.contains('table')) document.getElementById('view').click();
        document.getElementById('play').click(); return look;
        """
        let report = mode == "check"
        web.callAsyncJavaScript(report ? check : demo, arguments: report ? [:] : ["look": mode], in: nil, in: .page) { r in
            let out: String
            switch r { case .success(let v): out = String(describing: v); case .failure(let e): out = "FAILED \(e)" }
            let u = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("selftest.json")
            try? out.write(to: u, atomically: true, encoding: .utf8)
        }
    }

    /// Starts the Live Activity from made-up packets (not the car's ids) and reports whether it runs.
    static func liveTest(_ live: Live) {
        let cfg = live.configure(["map": ["rpm": ["id": 7, "o": 0], "gear": ["id": 7, "o": 4], "spd": ["id": 7, "o": 8], "clt": ["id": 8, "o": 0], "iat": ["id": 8, "o": 4]],
                                  "best": 61234, "track": "Test"])
        func pack(_ id: UInt32, _ f: [Float]) -> Data {
            var d = withUnsafeBytes(of: id.littleEndian) { Data($0) }
            for x in f { d.append(contentsOf: withUnsafeBytes(of: x.bitPattern.bigEndian) { Array($0) }) }
            return d
        }
        // Packets keep coming, as they do in the car.
        var n: Float = 0
        Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { _ in n += 1; live.feed(pack(7, [5230 + n, 3, 27.5])); live.feed(pack(8, [88, 31])) }.fire()
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            let a = Activity<DashAttributes>.activities.first
            let out = "{\"config\": \"\(cfg)\", \"count\": \(Activity<DashAttributes>.activities.count), \"state\": \"\(a.map { String(describing: $0.content.state) } ?? "none")\"}"
            let u = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("selftest.json")
            try? out.write(to: u, atomically: true, encoding: .utf8)
        }
    }
}
#endif
