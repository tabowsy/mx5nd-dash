import ActivityKit
import UIKit
import WidgetKit

/// Keeps a Live Activity up to date from the CAN box, also while the app is in the background
/// (the page is paused then). The signal positions come from the page, which reads them from the
/// user's own imported profile; they are kept in memory only.
final class Live {
    static let channel = "00000001-0000-1000-8000-00805f9b34fb"
    private struct Sig { let id: UInt32; let o: Int }
    private static let wanted = ["gear", "rpm", "spd", "clt", "oil", "iat", "amb", "tp0", "tp1", "tp2", "tp3"]
    private var map: [String: Sig] = [:]
    private var v: [String: Double] = [:]
    private var seen: [String: Date] = [:]
    private var best: Int?
    private var track: String?
    // 2.0: mode and timing events from the page (the page times laps from the Dragy, so only while it runs)
    private var mode: String?
    private var lap: Int?, lapStart: Date?, stage: Bool?, last: Int?
    private var split: Int?, splitNo: Int?, splitAt = Date.distantPast
    private var done: Int?, doneGain: Int?, doneAt = Date.distantPast
    // Trip: km and seconds of driving since the CAN box connected; a stop of up to 10 minutes keeps the trip.
    // Counted here so it goes on in the background.
    private var tripKm = UserDefaults.standard.double(forKey: "tripKm")
    private var tripSec = UserDefaults.standard.double(forKey: "tripSec")
    private var tripAt = UserDefaults.standard.object(forKey: "tripAt") as? Date ?? .distantPast
    private var spdAt: Date?, tripSaved = Date.distantPast
    private var activity: Activity<DashAttributes>?
    private var sent: DashAttributes.ContentState?
    private var lastSend = Date.distantPast, lastTry = Date.distantPast
    private var gearSeen: Int?, gearSince = Date()
    private var timer: Timer?
    private var sends: [Date] = []                // updates sent, last 10 s
    private var dismissed = false              // swiped away by the user: wait for the next connection
    var on: Bool {
        get { UserDefaults.standard.object(forKey: "liveActivity") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "liveActivity"); if !newValue { stop() } }
    }

    init() {
        // An activity left over from an earlier launch is ended; a new one starts with the next data.
        for a in Activity<DashAttributes>.activities { Task { await a.end(nil, dismissalPolicy: .immediate) } }
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.tick() }
        // The app is closed (swiped away): take the card off the Lock Screen and CarPlay before iOS ends us.
        NotificationCenter.default.addObserver(forName: UIApplication.willTerminateNotification, object: nil, queue: nil) { _ in
            Live.endAll()
        }
        NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            LiveLog.shared.write("app to background", self?.sent, activity: self?.activity)
        }
        NotificationCenter.default.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
            LiveLog.shared.write("app to front", self?.sent, activity: self?.activity)
        }
    }

    /// Ends every card and waits (at most 2 s) so it is done before the app exits.
    static func endAll() {
        let done = DispatchSemaphore(value: 0)
        Task.detached {
            for a in Activity<DashAttributes>.activities { await a.end(nil, dismissalPolicy: .immediate) }
            done.signal()
        }
        _ = done.wait(timeout: .now() + 2)
    }

    /// From the page: {map: {key: {id, o, i16}}, best: ms or null, track: name or null}, and in 2.0 also
    /// {mode}, {lap: {n, start, stage} or null}, {split: {d, n}}, {done: {ms, gain}}, {tripReset}, {peek} (only asks).
    func configure(_ b: [String: Any]) -> [String: Any] {
        var info: [String: Any] { ["on": on, "enabled": ActivityAuthorizationInfo().areActivitiesEnabled, "signals": map.count, "running": activity != nil, "trip": [tripKm, tripSec]] }
        if b["peek"] != nil { return info }
        if let m = b["mode"] as? String { mode = m }
        if b.keys.contains("lap") {
            if let l = b["lap"] as? [String: Any] {
                lap = (l["n"] as? NSNumber)?.intValue
                lapStart = (l["start"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue / 1000) }
                stage = l["stage"] as? Bool
                split = nil; splitNo = nil
            } else { lap = nil; lapStart = nil }
        }
        if let x = b["split"] as? [String: Any] { split = (x["d"] as? NSNumber)?.intValue; splitNo = (x["n"] as? NSNumber)?.intValue; splitAt = Date() }
        if let x = b["done"] as? [String: Any] { done = (x["ms"] as? NSNumber)?.intValue; doneGain = (x["gain"] as? NSNumber)?.intValue; last = done; doneAt = Date() }
        if b["tripReset"] != nil { tripKm = 0; tripSec = 0; tripAt = Date(); saveTrip() }
        if let m = b["map"] as? [String: Any] {
            map = [:]
            for k in Self.wanted {
                guard let c = m[k] as? [String: Any], (c["i16"] as? Int ?? 0) == 0,
                      let id = (c["id"] as? NSNumber)?.uint32Value, let o = (c["o"] as? NSNumber)?.intValue, o >= 0 else { continue }
                map[k] = Sig(id: id, o: o)
            }
        }
        if b.keys.contains("best") { best = (b["best"] as? NSNumber)?.intValue }
        if b.keys.contains("track") { track = b["track"] as? String }
        if let o = b["on"] as? Bool { on = o }
        push(force: true)
        return info
    }

    private func saveTrip() {
        tripSaved = Date()
        let d = UserDefaults.standard
        d.set(tripKm, forKey: "tripKm"); d.set(tripSec, forKey: "tripSec"); d.set(tripAt, forKey: "tripAt")
    }
    private func countTrip(_ kmh: Double) {
        let now = Date()
        if now.timeIntervalSince(tripAt) > 600 { tripKm = 0; tripSec = 0 }
        let dt = min(spdAt.map { now.timeIntervalSince($0) } ?? 0, 2)
        spdAt = now; tripAt = now
        tripKm += max(kmh, 0) * dt / 3600; tripSec += dt
        if now.timeIntervalSince(tripSaved) > 10 { saveTrip() }
    }

    /// One notification from the CAN box's data channel: 4-byte id (little endian), then the frame.
    func feed(_ d: Data) {
        guard d.count >= 5, !map.isEmpty else { return }
        let id = d.prefix(4).withUnsafeBytes { UInt32(littleEndian: $0.loadUnaligned(as: UInt32.self)) }
        let body = d.dropFirst(4)
        var hit = false
        for (k, s) in map where s.id == id && s.o + 4 <= body.count {
            let start = body.startIndex + s.o
            let bits = body[start..<start + 4].reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
            var x = Double(Float(bitPattern: bits))
            guard x.isFinite else { continue }
            if k == "spd" { x *= 3.6; countTrip(x) }
            if k.hasPrefix("tp") { x *= 0.145037738 }   // kPa to psi
            v[k] = x; seen[k] = Date(); hit = true
        }
        if hit { push(force: false) }
    }

    /// The CAN box went away (or the page disconnected it).
    func gone() { if let t = seen.values.max() { lastData = t }; v = [:]; seen = [:]; spdAt = nil; saveTrip(); push(force: true); dismissed = false }
    private var lastData = Date()

    func stop() {
        guard let a = activity else { return }
        activity = nil; sent = nil
        Task { await a.end(nil, dismissalPolicy: .immediate) }
    }

    private func value(_ k: String, _ age: TimeInterval = 15) -> Int? {
        guard let x = v[k], let t = seen[k], Date().timeIntervalSince(t) < age else { return nil }
        return Int(x.rounded())
    }
    private var state: DashAttributes.ContentState {
        let fresh = seen.values.contains { Date().timeIntervalSince($0) < 5 }
        var s = DashAttributes.ContentState(gear: value("gear", 5), rpm: value("rpm", 5), speed: value("spd", 5), coolant: value("clt", 60), oil: value("oil"),
                     intake: value("iat", 60), ambient: value("amb", 60), best: best, track: track, live: fresh)
        let now = Date()
        s.mode = mode ?? "street"
        s.lap = lap; s.lapStart = lapStart; s.stage = stage; s.last = last
        s.split = split; s.splitNo = splitNo; s.splitNew = split != nil && now.timeIntervalSince(splitAt) < 5
        if now.timeIntervalSince(doneAt) < 30 { s.done = done; s.doneGain = doneGain }
        let tp = (0..<4).map { i -> Double in
            guard let x = v["tp\(i)"], let t = seen["tp\(i)"], now.timeIntervalSince(t) < 15 else { return 0 }
            return (x * 10).rounded() / 10
        }
        // Tyre pressures and the trip are no longer on any card (2.7, Oscar): every 1 psi or 1 km used to cost an
        // update on CarPlay too. Pressures still raise the tyre-low warning below.
        // the worst warning: coolant or intake too hot (red), a tyre low on the street (amber, red below 22 psi)
        var al: [(Bool, String)] = []
        if let c = s.coolant, c >= 110 { al.append((true, "COOLANT \(c)")) }
        if let i = s.intake, i >= 60 { al.append((true, "INTAKE \(i)")) }
        if s.mode != "track" {
            for (i, p) in tp.enumerated() where p > 0 && p < 26 {
                al.append((p < 22, "TYRE LOW \(["FL", "FR", "RL", "RR"][i]) \(String(format: "%.1f", p))"))
            }
        }
        if let a = al.first(where: { $0.0 }) ?? al.first { s.alert = a.1; s.alertRed = a.0 }
        return s
    }
    /// Adds the timing fields; they change every time, so they are left out when comparing.
    private func stamped(_ s: DashAttributes.ContentState) -> DashAttributes.ContentState {
        let now = Date()
        sends.append(now); sends.removeAll { now.timeIntervalSince($0) > 10 }
        var s = s
        s.at = now
        s.rate = sends.count > 1 ? Double(sends.count - 1) / max(now.timeIntervalSince(sends[0]), 1) : nil
        return s
    }

    private func tick() {
        guard activity != nil else { return }
        // No CAN data for 2 minutes (box disconnected or car off): the card goes away.
        // iOS only lets a card start while the app is open, so a short drop out (a tunnel) does not end it.
        let last = seen.values.max() ?? lastData
        if Date().timeIntervalSince(last) > 120 { LiveLog.shared.write("no CAN data 2 min, end", nil, activity: activity); stop() } else { push(force: false) }
    }

    /// The CarPlay widget: values saved every time, a refresh asked for now and then (iOS limits these).
    private var lastReload = Date.distantPast, lastShare = Date.distantPast
    private func share(_ s: DashAttributes.ContentState) {
        guard !s.live || Date().timeIntervalSince(lastShare) >= 1 else { return }
        lastShare = Date()
        DashStore.save(.init(coolant: s.coolant, oil: s.oil, intake: s.intake, ambient: s.ambient, gear: s.gear, best: s.best, track: s.track, at: Date(), live: s.live))
        let gap: TimeInterval = UIApplication.shared.applicationState == .active ? 15 : 120
        if !s.live || Date().timeIntervalSince(lastReload) > gap { lastReload = Date(); WidgetCenter.shared.reloadAllTimelines() }
    }

    static func same(_ a: DashAttributes.ContentState, _ b: DashAttributes.ContentState) -> Bool {
        a.gear == b.gear && a.coolant == b.coolant && a.ambient == b.ambient && a.intake == b.intake && a.live == b.live
            && a.mode == b.mode && a.lap == b.lap && a.lapStart == b.lapStart && a.split == b.split && a.splitNew == b.splitNew
            && a.done == b.done && a.last == b.last && a.best == b.best && a.track == b.track && a.alert == b.alert
    }

    /// Which shown values differ, for the log ("coolant intake" ...).
    static func diff(_ a: DashAttributes.ContentState, _ b: DashAttributes.ContentState) -> String {
        var d: [String] = []
        if a.coolant != b.coolant { d.append("coolant") }
        if a.intake != b.intake { d.append("intake") }
        if a.ambient != b.ambient { d.append("outside") }
        if a.live != b.live { d.append("live") }
        if a.alert != b.alert { d.append("alert") }
        if a.mode != b.mode || a.lap != b.lap || a.lapStart != b.lapStart || a.split != b.split || a.splitNew != b.splitNew
            || a.done != b.done || a.last != b.last || a.best != b.best || a.track != b.track { d.append("lap") }
        return d.joined(separator: " ")
    }

    /// `s` with what must not trigger an update on its own taken from `ref`: intake and outside always, coolant
    /// within 1 degree, and the gear (gear changes have their own rule).
    static func quiet(_ s: DashAttributes.ContentState, like ref: DashAttributes.ContentState) -> DashAttributes.ContentState {
        var s = s
        func near(_ a: Int?, _ b: Int?) -> Bool { if let a, let b { return abs(a - b) <= 1 }; return a == b }
        if near(s.coolant, ref.coolant) { s.coolant = ref.coolant }
        s.intake = ref.intake; s.ambient = ref.ambient; s.gear = ref.gear
        return s
    }

    /// Sends a card update when something worth showing changed (see the rules below).
    private func push(force: Bool) {
        let s = state
        guard on, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        if let a = activity, a.activityState == .ended || a.activityState == .dismissed { LiveLog.shared.write("gone", s, activity: a); activity = nil; sent = nil; dismissed = a.activityState == .dismissed }
        if activity == nil {
            guard s.live, !dismissed, Date().timeIntervalSince(lastTry) > 5 else { return }
            lastTry = Date()
            do {
                activity = try Activity.request(attributes: DashAttributes(), content: .init(state: stamped(s), staleDate: Date().addingTimeInterval(150)))
                sent = s; lastSend = Date()
                LiveLog.shared.write("start", s, activity: activity)
            } catch { NSLog("Live Activity could not start: \(error)"); LiveLog.shared.write("start failed", s) }
            return
        }
        // While data comes in, send once a second even if nothing changed, so the card's clock shows real delivery.
        // A gear change goes out at once (at most 4 a second, so a slipping clutch does not flood iOS).
        // Only what the cards show counts as a change (gear and three temperatures). iOS slows down an app that
        // sends many updates (it uses up a budget, then holds updates back), so other changes go out at most every 5 s
        // and an unchanged card every 30 s; a gear change and the page's lap events go out at once.
        let gap = Date().timeIntervalSince(lastSend)
        // A new gear must hold for 0.5 s: a shift passes through N (clutch in) and other gears for a moment,
        // and each of those used to cost an update. A temperature counts as changed only when it moved 2 or more
        // (89/90 flicker used to send every 5 s); smaller drifts go out with the 60 s keepalive.
        // N must hold for 2.5 s (2.7, Oscar): while shifting the car reports N for 0.5-2.4 s, and that is not worth
        // an update; at a stop or while coasting N lasts longer and still shows, 2.5 s late.
        // 2.8 (Oscar's 2.7 log): the gear changes the card only through this rule; a gear that has not held long
        // enough is never sent along with some other change. Intake and outside temperatures change nothing by
        // themselves (intake swung 30-38 and was 41% of all updates); they go out with the next update or the 60 s
        // keepalive. A hot intake still goes out at once, as an alert. Temperatures stay on the card for 60 s when
        // their frame is missing for a moment (they used to blink to – and cost two updates).
        if s.gear != gearSeen { gearSeen = s.gear; gearSince = Date() }
        let held = Date().timeIntervalSince(gearSince) >= (s.gear == 0 ? 2.5 : 0.5)
        let shift = s.gear != sent?.gear && held
        var out = s
        if !held, let g = sent { out.gear = g.gear }
        let changed = sent.map { !Live.same($0, Live.quiet(out, like: $0)) } ?? true
        guard force || shift || (changed && gap >= 5) || gap >= 60 else { return }
        let why = force ? "event" : shift ? "gear" : changed ? sent.map { Live.diff($0, Live.quiet(out, like: $0)) } ?? "first" : "keepalive"
        sent = out; lastSend = Date()
        send(.init(state: stamped(out), staleDate: Date().addingTimeInterval(150)), why: why)
    }

    /// Updates go out one after the other, always the newest. Sent side by side (one Task each) they could
    /// arrive out of order, so an older gear could land last and stay on the card.
    /// If iOS holds one update for more than 3 s, the next goes out anyway (a new round), so the card
    /// can never stay frozen behind a stuck update.
    private var next: ActivityContent<DashAttributes.ContentState>?
    private var sending = false, round = 0, sendStart = Date.distantPast
    private var nextWhy = ""
    private func send(_ c: ActivityContent<DashAttributes.ContentState>, why: String) {
        next = c; nextWhy = why
        if sending && Date().timeIntervalSince(sendStart) < 3 { return }
        if sending { LiveLog.shared.write("stuck", c.state, ms: Int(Date().timeIntervalSince(sendStart) * 1000), activity: activity) }
        round += 1
        let r = round
        sending = true
        Task { @MainActor [weak self] in
            while let self, self.round == r, let c = self.next, let a = self.activity {
                self.next = nil
                let why = self.nextWhy
                let t0 = Date(); self.sendStart = t0
                await a.update(c)
                LiveLog.shared.write("sent", c.state, ms: Int(Date().timeIntervalSince(t0) * 1000), activity: a, why: why)
            }
            if let self, self.round == r { self.sending = false }
        }
    }
}

/// A log of every card update, for finding out why the card stops changing. One file per app launch in
/// Files > On My iPhone > MX-5 > Live log (the page pauses in the background; this keeps running).
final class LiveLog {
    static let shared = LiveLog()
    private var h: FileHandle?
    private var lines = 0
    private let f: DateFormatter = { let f = DateFormatter(); f.dateFormat = "HH:mm:ss.SSS"; return f }()
    private init() {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Live log", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let n = DateFormatter(); n.dateFormat = "yyyyMMdd-HHmmss"
        let u = dir.appendingPathComponent("live-\(n.string(from: Date())).csv")
        FileManager.default.createFile(atPath: u.path, contents: Data("time,event,app,card,gear,coolant,intake,outside,mode,ms,rate_hz,why\n".utf8))
        h = try? FileHandle(forWritingTo: u); _ = try? h?.seekToEnd()
        // keep the last 10 logs
        if let all = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil).filter({ $0.pathExtension == "csv" }).sorted(by: { $0.lastPathComponent < $1.lastPathComponent }), all.count > 10 {
            for x in all.prefix(all.count - 10) { try? FileManager.default.removeItem(at: x) }
        }
    }
    func write(_ event: String, _ s: DashAttributes.ContentState?, ms: Int? = nil, activity: Activity<DashAttributes>? = nil, why: String = "") {
        guard lines < 50000, let h else { return }
        lines += 1
        let app: String = {
            switch UIApplication.shared.applicationState { case .active: return "front"; case .inactive: return "inactive"; default: return "back" }
        }()
        let card: String = {
            guard let a = activity else { return "none" }
            switch a.activityState { case .active: return "active"; case .stale: return "stale"; case .ended: return "ended"; case .dismissed: return "dismissed"; @unknown default: return "other" }
        }()
        func t(_ x: Int?) -> String { x.map { String($0) } ?? "" }
        let rate: String = s?.rate.map { String(format: "%.1f", $0) } ?? ""
        let cols: [String] = [f.string(from: Date()), event, app, card, t(s?.gear), t(s?.coolant), t(s?.intake), t(s?.ambient),
                              s?.mode ?? "", t(ms), rate, why]
        let row = cols.joined(separator: ",") + "\n"
        h.write(Data(row.utf8))
    }
}
