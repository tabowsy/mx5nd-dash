import CoreBluetooth
import UIKit

/// CoreBluetooth behind the small call set used by bridge.js. Everything runs on the main queue.
final class Bluetooth: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    typealias Reply = (Any?, String?) -> Void
    private weak var host: UIViewController?
    private let js: (String) -> Void
    private var central: CBCentralManager?
    private var found: [String: CBPeripheral] = [:]          // every device seen, by id
    private var waiting: [(Bool) -> Void] = []               // calls waiting for the radio to be on
    private var pending: [String: (n: Int, reply: Reply)] = [:]
    private var serial = 0
    private var writeQueue: [String: [(Data, CBCharacteristic, Reply)]] = [:]
    private var outbox: [[String]] = []
    private var flushing = false
    private var chooser: Chooser?
    private var choose: (([String: Any], CBPeripheral, String, NSNumber) -> Void)?
    // Devices that worked before connect by themselves: service -> device id, kept on this phone.
    private var known: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: "known") as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "known") }
    }
    private var wanted: Set<String> = []                     // services to reconnect as soon as the device shows up
    private var byUser: Set<String> = []                     // devices the page disconnected on purpose
    private var ready = false
    private var waitingFor: Set<String> = []                 // remembered devices with a connection request waiting for them
    let live = Live()
    private var canBox: String?                              // device whose data feeds the Live Activity
    private var front = true                                 // the page is paused while the app is in the background

    init(host: UIViewController, js: @escaping (String) -> Void) {
        self.host = host
        self.js = js
        super.init()
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in self?.front = true; self?.rescan() }
        NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in self?.front = false; self?.outbox.removeAll { $0.first == "data" } }
    }

    // MARK: page life cycle
    func pageReady() {
        ready = true
        wanted = Set(known.keys)
        // Devices still connected from before the page was reloaded (iOS may close the page while the app is
        // in the background): press Connect again, which picks up the same connection without asking.
        for (s, k) in known where found[k]?.state == .connected {
            wanted.remove(s)
            fresh.insert(s)
            js("window.__auto?.('\(s)')")
        }
        if !wanted.isEmpty { withRadio(quiet: true) { [weak self] ok in if ok { self?.reach(); self?.rescan() } } }
    }
    func reset() {
        ready = false
        chooser?.dismiss(animated: false); chooser = nil; choose = nil
        pending = [:]; writeQueue = [:]; outbox = []
        // Connections are kept, so the Live Activity keeps going and the reloaded page takes them over.
        writeQueue = [:]
    }

    // MARK: calls from the page
    func call(_ op: String, _ b: [String: Any], _ reply: @escaping Reply) {
        if op == "request" { return request(b, reply) }
        guard let pid = b["id"] as? String, let p = found[pid] else { return reply(nil, "NotFoundError: unknown device") }
        if op == "connect" {
            if p.state == .connected { return reply(true, nil) }
            byUser.remove(pid)
            waitingFor.remove(pid)
            p.delegate = self
            wait("connect:" + pid, 15, reply) { [weak self] in self?.byUser.insert(pid); self?.central?.cancelPeripheralConnection(p) }
            central?.connect(p)
            return
        }
        if op == "disconnect" {
            byUser.insert(pid)
            central?.cancelPeripheralConnection(p)
            return reply(true, nil)
        }
        guard p.state == .connected else { return reply(nil, "NetworkError: not connected") }
        guard let su = b["service"] as? String else { return reply(nil, "TypeError: no service") }
        if op == "service" {
            wait("service:\(pid):\(su)", 15, reply)
            return p.discoverServices([CBUUID(string: su)])
        }
        guard let cu = b["char"] as? String,
              let c = p.services?.first(where: { full($0.uuid) == su })?.characteristics?.first(where: { full($0.uuid) == cu })
        else { return reply(nil, "NotFoundError: channel not found") }
        let key = "\(pid):\(su):\(cu)"
        switch op {
        case "char": reply(true, nil)
        case "read":
            wait("read:" + key, 10, reply)
            p.readValue(for: c)
        case "notify":
            if c.isNotifying == (b["on"] as? Bool ?? true) { return reply(true, nil) }
            wait("notify:" + key, 10, reply)
            p.setNotifyValue(b["on"] as? Bool ?? true, for: c)
        case "write":
            guard let s = b["data"] as? String, let d = Data(base64Encoded: s) else { return reply(nil, "TypeError: bad data") }
            if c.properties.contains(.write) {
                wait("write:" + key, 10, reply)
                p.writeValue(d, for: c, type: .withResponse)
            } else {
                writeQueue[pid, default: []].append((d, c, reply))
                drain(p)
            }
        default: reply(nil, "NotSupportedError: " + op)
        }
    }

    private func drain(_ p: CBPeripheral) {
        while p.canSendWriteWithoutResponse, let (d, c, r) = writeQueue[id(p)]?.first {
            writeQueue[id(p)]?.removeFirst()
            p.writeValue(d, for: c, type: .withoutResponse)
            r(true, nil)
        }
    }

    private func request(_ b: [String: Any], _ reply: @escaping Reply) {
        let all = b["all"] as? Bool ?? false
        let filters = b["filters"] as? [[String: Any]] ?? []
        let services = b["services"] as? [String] ?? []
        let knownId = all ? nil : services.compactMap { known[$0] }.first
        withRadio(quiet: false) { [weak self] ok in
            guard let self else { return }
            guard ok else { return reply(nil, "NotFoundError: Bluetooth is off or not allowed") }
            // A remembered device that was just seen needs no question.
            if let k = knownId, let p = self.found[k], services.contains(where: { self.fresh.contains($0) }) {
                services.forEach { self.fresh.remove($0) }
                return reply(["id": k, "name": p.name ?? ""], nil)
            }
            guard self.chooser == nil, let host = self.host, host.presentedViewController == nil else { return reply(nil, "InvalidStateError: another window is open") }
            let ch = Chooser(style: .insetGrouped)
            self.chooser = ch
            let end: (CBPeripheral?) -> Void = { [weak self] p in
                guard let self, self.chooser === ch else { return }
                self.chooser = nil; self.choose = nil
                ch.presentingViewController?.dismiss(animated: true)
                self.rescan()
                if let p { reply(["id": self.id(p), "name": p.name ?? ""], nil) } else { reply(nil, "NotFoundError: cancelled") }
            }
            ch.done = end
            self.choose = { [weak self] adv, p, name, rssi in
                guard let self else { return }
                if self.id(p) == knownId { return end(p) }
                let ads = ((adv[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID]) ?? []).map(self.full)
                let hit = all || filters.contains { f in
                    ((f["services"] as? [String]).map { $0.allSatisfy(ads.contains) } ?? true) && ((f["namePrefix"] as? String).map(name.hasPrefix) ?? true)
                }
                if hit { ch.add(p, name, rssi.intValue) }
            }
            let nav = UINavigationController(rootViewController: ch)
            nav.sheetPresentationController?.detents = [.medium(), .large()]
            nav.presentationController?.delegate = ch
            host.present(nav, animated: true)
            self.rescan()
        }
    }

    // MARK: helpers
    private var fresh: Set<String> = []                      // services whose remembered device was seen by the auto-connect scan
    private func id(_ p: CBPeripheral) -> String { p.identifier.uuidString }
    private func full(_ u: CBUUID) -> String {
        let s = u.uuidString.lowercased()
        return s.count == 4 ? "0000\(s)-0000-1000-8000-00805f9b34fb" : s.count == 8 ? "\(s)-0000-1000-8000-00805f9b34fb" : s
    }
    private func wait(_ key: String, _ seconds: Double, _ reply: @escaping Reply, onTimeout: (() -> Void)? = nil) {
        if let old = pending.removeValue(forKey: key) { old.reply(nil, "InvalidStateError: replaced by a newer call") }
        serial += 1
        let n = serial
        pending[key] = (n, reply)
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self, self.pending[key]?.n == n else { return }
            onTimeout?()
            self.finish(key, "NetworkError: no answer from the device")
        }
    }
    private func finish(_ key: String, _ error: String? = nil, _ value: Any = true) {
        guard let r = pending.removeValue(forKey: key)?.reply else { return }
        if let error { r(nil, error) } else { r(value, nil) }
    }
    private func msg(_ e: Error?) -> String? { e.map { "NetworkError: " + $0.localizedDescription } }

    private func withRadio(quiet: Bool, _ then: @escaping (Bool) -> Void) {
        if central == nil { central = CBCentralManager(delegate: self, queue: .main) }
        let go: (Bool) -> Void = { [weak self] ok in
            if !ok && !quiet { self?.explain() }
            then(ok)
        }
        switch central!.state {
        case .poweredOn: go(true)
        case .unknown, .resetting: waiting.append(go)
        default: go(false)
        }
    }
    private func explain() {
        let denied = CBCentralManager.authorization == .denied || CBCentralManager.authorization == .restricted
        let a = UIAlertController(title: denied ? "Bluetooth is not allowed" : "Bluetooth is off",
                                  message: denied ? "Allow Bluetooth for this app in Settings." : "Turn on Bluetooth, then try again.", preferredStyle: .alert)
        if denied { a.addAction(UIAlertAction(title: "Settings", style: .default) { _ in UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!) }) }
        a.addAction(UIAlertAction(title: "OK", style: .cancel))
        host?.present(a, animated: true)
    }
    /// Asks iOS to connect remembered devices as soon as they are in range. Such a request does not time out,
    /// so the box connects when the ignition comes on, even if the app was opened first.
    private func reach() {
        guard let c = central, c.state == .poweredOn else { return }
        for (s, k) in known where wanted.contains(s) && !waitingFor.contains(k) {
            guard let u = UUID(uuidString: k), let p = c.retrievePeripherals(withIdentifiers: [u]).first, p.state == .disconnected else { continue }
            found[k] = p
            p.delegate = self
            waitingFor.insert(k)
            c.connect(p)
        }
    }

    /// Scans only while the chooser is open or a remembered device is still missing.
    private func rescan() {
        guard let c = central, c.state == .poweredOn else { return }
        c.stopScan()
        if choose != nil || !wanted.isEmpty { c.scanForPeripherals(withServices: nil) }
    }

    // Packets are sent to the page in batches, about 50 times per second.
    private func post(_ e: [String]) {
        // In the background the page cannot take the stream; the Live Activity keeps reading it here.
        if !front && e.first == "data" { return }
        outbox.append(e)
        if flushing { return }
        flushing = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) { [weak self] in self?.flush() }
    }
    private func flush() {
        flushing = false
        guard !outbox.isEmpty, let d = try? JSONSerialization.data(withJSONObject: outbox), let s = String(data: d, encoding: .utf8) else { return }
        outbox = []
        js("window.__native?.(\(s))")
    }

    // MARK: central
    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        if c.state == .unknown || c.state == .resetting { return }
        let w = waiting
        waiting = []
        w.forEach { $0(c.state == .poweredOn) }
        if c.state == .poweredOn { reach(); rescan() } else {
            waitingFor = []
            for p in found.values { gone(p) }
        }
    }
    func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral, advertisementData adv: [String: Any], rssi: NSNumber) {
        found[id(p)] = p
        let name = (adv[CBAdvertisementDataLocalNameKey] as? String) ?? p.name ?? ""
        if let choose { return choose(adv, p, name, rssi) }
        for (s, k) in known where k == id(p) && wanted.contains(s) {
            wanted.remove(s)
            fresh.insert(s)
            js("window.__auto?.('\(s)')")
            if wanted.isEmpty { c.stopScan() }
        }
    }
    func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) {
        let k = id(p)
        finish("connect:" + k)
        // While the page reloads, pageReady() picks up devices that connected meanwhile.
        guard waitingFor.remove(k) != nil, ready else { return }
        // Connected by itself: press the page's Connect button, which then finds the device without asking.
        for (s, d) in known where d == k && wanted.contains(s) {
            wanted.remove(s)
            fresh.insert(s)
            js("window.__auto?.('\(s)')")
        }
        if wanted.isEmpty { c.stopScan() }
    }
    func centralManager(_ c: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        waitingFor.remove(id(p))
        finish("connect:" + id(p), msg(error) ?? "NetworkError: could not connect")
    }
    func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) { gone(p) }

    private func gone(_ p: CBPeripheral) {
        let k = id(p)
        for key in pending.keys where key.contains(k) { finish(key, "NetworkError: device disconnected") }
        writeQueue.removeValue(forKey: k)?.forEach { $0.2(nil, "NetworkError: device disconnected") }
        post(["gone", k])
        if k == canBox { canBox = nil; live.gone() }
        if !found.values.contains(where: { $0.state == .connected }) { UIApplication.shared.isIdleTimerDisabled = false }
        // Lost without being asked, for example when the ignition goes off: reconnect when it is back.
        if byUser.remove(k) == nil && ready {
            for (s, d) in known where d == k { wanted.insert(s) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.reach(); self?.rescan() }
        }
    }

    // MARK: peripheral
    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        for key in pending.keys where key.hasPrefix("service:\(id(p)):") {
            let su = String(key.split(separator: ":")[2])
            if let s = p.services?.first(where: { full($0.uuid) == su }) { p.discoverCharacteristics(nil, for: s) }
            else { finish(key, msg(error) ?? "NotFoundError: the device has no such service") }
        }
    }
    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        let su = full(s.uuid)
        if error == nil { known[su] = id(p); wanted.remove(su) }
        finish("service:\(id(p)):\(su)", msg(error))
    }
    private func key(_ op: String, _ p: CBPeripheral, _ c: CBCharacteristic) -> String {
        "\(op):\(id(p)):\(c.service.map { full($0.uuid) } ?? ""):\(full(c.uuid))"
    }
    func peripheral(_ p: CBPeripheral, didUpdateValueFor c: CBCharacteristic, error: Error?) {
        let data = c.value?.base64EncodedString() ?? "", k = key("read", p, c)
        if pending[k] != nil { finish(k, msg(error), data) }
        if error == nil && c.isNotifying {
            if full(c.uuid) == Live.channel, let v = c.value { canBox = id(p); live.feed(v) }
            post(["data", id(p), full(c.uuid), data])
        }
    }
    func peripheral(_ p: CBPeripheral, didUpdateNotificationStateFor c: CBCharacteristic, error: Error?) { finish(key("notify", p, c), msg(error)) }
    func peripheral(_ p: CBPeripheral, didWriteValueFor c: CBCharacteristic, error: Error?) { finish(key("write", p, c), msg(error)) }
    func peripheralIsReady(toSendWriteWithoutResponse p: CBPeripheral) { drain(p) }
}

/// Device list, shown when no remembered device is around.
final class Chooser: UITableViewController, UIAdaptivePresentationControllerDelegate {
    var done: ((CBPeripheral?) -> Void)?
    private var rows: [(p: CBPeripheral, name: String, rssi: Int)] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Searching…"
        navigationItem.leftBarButtonItem = UIBarButtonItem(systemItem: .cancel, primaryAction: UIAction { [weak self] _ in self?.done?(nil) })
    }
    func add(_ p: CBPeripheral, _ name: String, _ rssi: Int) {
        if let i = rows.firstIndex(where: { $0.p === p }) {
            if !name.isEmpty { rows[i].name = name }
        } else {
            rows.append((p, name.isEmpty ? "No name" : name, rssi))
        }
        title = "Choose a device"
        tableView.reloadData()
    }
    override func tableView(_ t: UITableView, numberOfRowsInSection s: Int) -> Int { rows.count }
    override func tableView(_ t: UITableView, titleForFooterInSection s: Int) -> String? { "Keep the phone near the device and make sure no other app is connected to it." }
    override func tableView(_ t: UITableView, cellForRowAt i: IndexPath) -> UITableViewCell {
        let c = UITableViewCell(style: .value1, reuseIdentifier: nil)
        c.textLabel?.text = rows[i.row].name
        c.detailTextLabel?.text = "\(rows[i.row].rssi) dBm"
        return c
    }
    override func tableView(_ t: UITableView, didSelectRowAt i: IndexPath) { done?(rows[i.row].p) }
    func presentationControllerDidDismiss(_ c: UIPresentationController) { done?(nil) }
}
