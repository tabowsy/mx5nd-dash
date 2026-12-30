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
        var intake: Int?        // °C, intake air
        var ambient: Int?       // °C, outside air
        var best: Int?          // best run on the chosen track, ms
        var track: String?      // chosen timing track
        var live = true         // false once the CAN box is gone
        var at: Date?           // when the app sent this update
        var rate: Double?       // updates the app sent per second, last 10 s
    }
}

extension DashAttributes.ContentState {
    var gearText: String { gear.map { $0 == 0 ? "N" : $0 < 0 ? "R" : String($0) } ?? "–" }
    var bestText: String {
        guard let ms = best else { return "–" }
        let c = (ms + 5) / 10
        return String(format: "%d:%02d.%02d", c / 6000, c / 100 % 60, c % 100)
    }
    var rateText: String { "\(rate.map { String(format: "%.1f", $0) } ?? "–") Hz" }
    static func temp(_ v: Int?) -> String { v.map { "\($0)°" } ?? "–" }
}
