import ActivityKit
import Foundation

/// What the Live Activity shows on the Lock Screen, in the Dynamic Island and on CarPlay.
/// 2.0: the card follows the app's mode. Track shows the lap clock and the last split, Street the car's health.
struct DashAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var gear: Int?          // 0 = N, -1 = R
        var rpm: Int?
        var speed: Int?         // km/h
        var coolant: Int?       // °C
        var oil: Int?           // °C, only when the profile has it
        var intake: Int?        // °C, intake air
        var ambient: Int?       // °C, outside air
        var best: Int?          // best run on the chosen track, ms
        var track: String?      // chosen timing track
        var live = true         // false once the CAN box is gone
        var at: Date?           // when the app sent this update
        var rate: Double?       // updates the app sent per second, last 10 s
        // 2.0
        var mode: String?       // "track" or "street"
        var lap: Int?           // lap (or run) number now running
        var lapStart: Date?     // when it started: the system draws the clock from this
        var stage: Bool?        // point-to-point stage: RUN instead of LAP
        var last: Int?          // last lap, ms
        var split: Int?         // last split against the best, ms (minus = ahead)
        var splitNo: Int?
        var splitNew: Bool?     // the split came in during the last 5 s
        var done: Int?          // lap just finished, ms (shown for 30 s)
        var doneGain: Int?      // against the best before it, ms; nil = first lap
        var tyres: [Double]?    // psi FL FR RL RR
        var trip: Double?       // km
        var alert: String?      // the worst warning, e.g. "COOLANT 111"
        var alertRed: Bool?     // red (else amber)
    }
}

extension DashAttributes.ContentState {
    var gearText: String { gear.map { $0 == 0 ? "N" : $0 < 0 ? "R" : String($0) } ?? "–" }
    static func lapText(_ ms: Int?) -> String {
        guard let ms else { return "–" }
        let c = (ms + 5) / 10
        return String(format: "%d:%02d.%02d", c / 6000, c / 100 % 60, c % 100)
    }
    static func deltaText(_ ms: Int?) -> String {
        guard let ms else { return "–" }
        return (ms < 0 ? "−" : "+") + String(format: "%.2f", Double(abs(ms)) / 1000)
    }
    var bestText: String { Self.lapText(best) }
    var rateText: String { "\(rate.map { String(format: "%.1f", $0) } ?? "–") Hz" }
    var isTrack: Bool { mode == "track" }
    var lapWord: String { stage == true ? "RUN" : "LAP" }
    var tyreLow: Bool { (tyres ?? []).contains { $0 > 0 && $0 < 26 } }
    static func temp(_ v: Int?) -> String { v.map { "\($0)" } ?? "–" }
    static func psi(_ v: Double?) -> String { v.map { String(format: "%.1f", $0) } ?? "–" }
}
