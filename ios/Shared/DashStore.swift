import Foundation

/// The latest values, shared with the CarPlay / Home Screen widget through the app group.
/// Sideloading tools can rename the app group when they sign the app, so the group is read from this
/// bundle's own provisioning profile, with the name in the repo as a fallback.
enum DashStore {
    static let fallback = "group.com.tabowsy.mx5nd-dash"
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

    /// App groups granted to this app or extension, from embedded.mobileprovision.
    static let groups: [String] = {
        var found: [String] = []
        if let u = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
           let d = try? Data(contentsOf: u),
           let a = d.range(of: Data("<?xml".utf8)), let b = d.range(of: Data("</plist>".utf8), in: a.lowerBound..<d.endIndex),
           let p = try? PropertyListSerialization.propertyList(from: d[a.lowerBound..<b.upperBound], format: nil) as? [String: Any],
           let e = p["Entitlements"] as? [String: Any], let g = e["com.apple.security.application-groups"] as? [String] {
            found = g
        }
        return found + (found.contains(fallback) ? [] : [fallback])
    }()

    /// The shared folder, or nil when the app was installed without a working app group.
    static let folder: URL? = groups.lazy.compactMap { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) }.first
    static var status: String {
        if let f = folder, let g = groups.first(where: { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) == f }) { return "group \(g)" }
        return "no app group (\(groups.count) listed)"
    }

    private static var file: URL? { folder?.appendingPathComponent("snap.json") }
    static func save(_ s: Snap) {
        guard let f = file, let d = try? JSONEncoder().encode(s) else { return }
        try? d.write(to: f, options: .atomic)
    }
    static func load() -> Snap? {
        guard let f = file, let d = try? Data(contentsOf: f) else { return nil }
        return try? JSONDecoder().decode(Snap.self, from: d)
    }
}
