import SwiftUI
import WidgetKit

/// Simulator-only tool: draws the Lock Screen card, the CarPlay card and the CarPlay widget in several
/// states into one picture (Documents/preview.png). The values are made up.
@main
struct RenderApp: App {
    init() { DispatchQueue.main.async { Sheet.render() } }
    var body: some Scene { WindowGroup { Text("rendering") } }
}

enum Sheet {
    typealias S = DashAttributes.ContentState
    static func st(_ g: Int?, _ r: Int?, _ v: Int?, _ c: Int?, live: Bool = true) -> S {
        S(gear: g, rpm: r, speed: v, coolant: c, oil: nil, intake: live ? 31 : nil, ambient: live ? 22 : nil, best: 61230,
          track: "Dapeng Bay", live: live, at: Date().addingTimeInterval(-1), rate: 1.0)
    }
    static func tr(_ f: (inout S) -> Void) -> S {
        var s = st(3, 5400, 98, 88); s.mode = "track"; s.track = "Penbay"; s.lap = 7; s.last = 62480
        s.lapStart = Date().addingTimeInterval(-34.2); s.split = -210; s.splitNo = 2; f(&s); return s
    }
    static func sr(_ f: (inout S) -> Void) -> S {
        var s = st(3, 2400, 62, 88); s.mode = "street"; s.tyres = [30.2, 30.4, 29.8, 30.0]; s.trip = 42.7; f(&s); return s
    }
    static let states: [(String, S)] = [
        ("Track: running, split ahead", tr { _ in }),
        ("Track: split behind", tr { $0.split = 340 }),
        ("Track: lap done, new best", tr { $0.done = 61020; $0.doneGain = -210; $0.lap = 8 }),
        ("Track: waiting", tr { $0.lapStart = nil; $0.lap = nil; $0.split = nil }),
        ("Track: hot", tr { $0.coolant = 111; $0.alert = "COOLANT 111"; $0.alertRed = true }),
        ("Street", sr { _ in }),
        ("Street: warm-up", sr { $0.coolant = 48 }),
        ("Street: tyre low", sr { $0.tyres = [30.2, 30.4, 24.2, 30.0]; $0.alert = "TYRE LOW RL 24.2"; $0.alertRed = false }),
        ("Street: hot", sr { $0.coolant = 111; $0.alert = "COOLANT 111"; $0.alertRed = true }),
        ("No data", st(nil, nil, nil, nil, live: false)),
    ]
    static func snap(_ c: Int?, _ best: Int?) -> DashStore.Snap {
        .init(coolant: c, oil: nil, intake: 31, ambient: 22, gear: 3, best: best, track: nil, at: Date().addingTimeInterval(-180), live: true)
    }

    static func label(_ t: String) -> some View { Text(t).font(.system(size: 11, weight: .semibold)).foregroundStyle(.gray) }
    static func box<V: View>(_ v: V, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> some View {
        v.frame(width: w, height: h).background(LinearGradient(colors: [Color(white: 0.42), Color(white: 0.22)], startPoint: .topLeading, endPoint: .bottomTrailing)).clipShape(RoundedRectangle(cornerRadius: r))
    }

    @MainActor static func render() {
        let sheet = HStack(alignment: .top, spacing: 24) {
            VStack(alignment: .leading, spacing: 8) {
                label("A. LOCK SCREEN (360×160, grey = what shows through)")
                ForEach(0..<states.count, id: \.self) { i in
                    label(states[i].0); box(DashCard(s: states[i].1, forced: .medium).background(Color.black.opacity(0.35)), 360, 160, 22)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                label("C. CARPLAY 240×78 and 170×78")
                ForEach(0..<states.count, id: \.self) { i in
                    label(states[i].0)
                    HStack(spacing: 10) { box(DashCard(s: states[i].1, forced: .small), 240, 78, 12); box(DashCard(s: states[i].1, forced: .small), 170, 78, 12) }
                }
            }
        }
        .padding(20).background(Color(white: 0.12)).environment(\.colorScheme, .dark)
        let r = ImageRenderer(content: sheet)
        r.scale = 2
        let u = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("preview.png")
        if let d = r.uiImage?.pngData() { try? d.write(to: u) }
    }
}
