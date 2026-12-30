import Foundation

/// The latest values, shared with the CarPlay / Home Screen widget through the app group.
enum DashStore {
    static let group = "group.com.tabowsy.mx5nd-dash"
    struct Snap: Codable {
        var coolant: Int?
        var oil: Int?
        var intake: Int?
        var ambient: Int?
        var gear: Int?
        var best: Int?
        var track: String?
        var at: Date
        var live: Bool
    }
    static func save(_ s: Snap) {
        guard let d = try? JSONEncoder().encode(s) else { return }
        UserDefaults(suiteName: group)?.set(d, forKey: "snap")
    }
    static func load() -> Snap? {
        guard let d = UserDefaults(suiteName: group)?.data(forKey: "snap") else { return nil }
        return try? JSONDecoder().decode(Snap.self, from: d)
    }
}
