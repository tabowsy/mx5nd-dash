import ActivityKit
import UIKit
import WidgetKit

/// Keeps a Live Activity up to date from the CAN box, also while the app is in the background
/// (the page is paused then). The signal positions come from the page, which reads them from the
/// user's own imported profile; they are kept in memory only.
final class Live {
    static let channel = "00000001-0000-1000-8000-00805f9b34fb"
    private struct Sig { let id: UInt32; let o: Int }
    private static let wanted = ["gear", "rpm", "spd", "clt", "oil", "iat", "amb"]
    private var map: [String: Sig] = [:]
    private var v: [String: Double] = [:]
    private var seen: [String: Date] = [:]
    private var best: Int?
    private var track: String?
    private var activity: Activity<DashAttributes>?
    private var sent: DashAttributes.ContentState?
    private var lastSend = Date.distantPast, lastTry = Date.distantPast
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

    /// From the page: {map: {key: {id, o, i16}}, best: ms or null, track: name or null}
    func configure(_ b: [String: Any]) -> [String: Any] {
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
        return ["on": on, "enabled": ActivityAuthorizationInfo().areActivitiesEnabled, "signals": map.count, "running": activity != nil]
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
            if k == "spd" { x *= 3.6 }
            v[k] = x; seen[k] = Date(); hit = true
        }
        if hit { push(force: false) }
    }

    /// The CAN box went away (or the page disconnected it).
    func gone() { if let t = seen.values.max() { lastData = t }; v = [:]; seen = [:]; push(force: true); dismissed = false }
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
        return .init(gear: value("gear", 5), rpm: value("rpm", 5), speed: value("spd", 5), coolant: value("clt"), oil: value("oil"),
                     intake: value("iat"), ambient: value("amb"), best: best, track: track, live: fresh)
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
        if Date().timeIntervalSince(last) > 120 { stop() } else { push(force: false) }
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
    }

    /// At most one update a second.
    private func push(force: Bool) {
        let s = state
        guard on, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        if let a = activity, a.activityState == .ended || a.activityState == .dismissed { activity = nil; sent = nil; dismissed = a.activityState == .dismissed }
        if activity == nil {
            guard s.live, !dismissed, Date().timeIntervalSince(lastTry) > 5 else { return }
            lastTry = Date()
            do {
                activity = try Activity.request(attributes: DashAttributes(), content: .init(state: stamped(s), staleDate: Date().addingTimeInterval(30)))
                sent = s; lastSend = Date()
            } catch { NSLog("Live Activity could not start: \(error)") }
            return
        }
        // While data comes in, send once a second even if nothing changed, so the card's clock shows real delivery.
        // A gear change goes out at once (at most 4 a second, so a slipping clutch does not flood iOS).
        // Only what the cards show counts as a change (gear and three temperatures). iOS slows down an app that
        // sends many updates, so an unchanged card goes out only every 10 s; a gear change goes out at once.
        let gap = Date().timeIntervalSince(lastSend)
        let shift = s.gear != sent?.gear && gap >= 0.25
        let changed = sent.map { !Live.same($0, s) } ?? true
        guard force || shift || (changed && gap >= 1) || gap >= 10 else { return }
        sent = s; lastSend = Date()
        let a = activity, t = stamped(s)
        Task { await a?.update(.init(state: t, staleDate: Date().addingTimeInterval(30))) }
    }
}
