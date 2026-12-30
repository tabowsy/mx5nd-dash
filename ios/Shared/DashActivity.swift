import ActivityKit
import Foundation

/// What the Live Activity shows on the Lock Screen, in the Dynamic Island and on CarPlay.
struct DashAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var gear: Int?          // 0 = N, -1 = R
        var rpm: Int?
        var speed: Int?         // km/h
        var coolant: Int?       // °C
        var oil: Int?           // °C, only when the profile has it
        var intake: Int?        // °C
        var best: Int?          // best run on the chosen track, ms
        var track: String?      // chosen timing track
        var live = true         // false once the CAN box is gone
        var at: Date?           // when the app sent this update
        var rate: Double?       // updates the app sent per second, last 10 s
        var can: Int?           // CAN packets per second the app received
    }
}

extension DashAttributes.ContentState {
    var gearText: String { gear.map { $0 == 0 ? "N" : $0 < 0 ? "R" : String($0) } ?? "–" }
    var bestText: String {
        guard let ms = best else { return "–" }
        let c = (ms + 5) / 10
        return String(format: "%d:%02d.%02d", c / 6000, c / 100 % 60, c % 100)
    }
    /// Oil when the car sends it, otherwise intake air.
    var second: (label: String, value: Int?) { oil != nil ? ("OIL", oil) : ("IAT", intake) }
    var rateText: String { "\(rate.map { String(format: "%.1f", $0) } ?? "–")/s · CAN \(can.map(String.init) ?? "–") Hz" }
    static func temp(_ v: Int?) -> String { v.map { "\($0)°" } ?? "–" }
}
