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
    static let states: [(String, S)] = [
        ("Normal", st(3, 5400, 98, 88)),
        ("Near shift", st(3, 6850, 121, 92)),
        ("Redline", st(4, 7350, 150, 95)),
        ("Hot coolant", st(2, 3200, 45, 108)),
        ("Cold", st(1, 1800, 12, 52)),
        ("No data", st(nil, nil, nil, nil, live: false)),
    ]
    static func snap(_ c: Int?, _ best: Int?) -> DashStore.Snap {
        .init(coolant: c, oil: nil, intake: 31, ambient: 22, gear: 3, best: best, track: nil, at: Date().addingTimeInterval(-180), live: true)
    }

    static func label(_ t: String) -> some View { Text(t).font(.system(size: 11, weight: .semibold)).foregroundStyle(.gray) }
    static func box<V: View>(_ v: V, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> some View {
        v.frame(width: w, height: h).background(Color.black).clipShape(RoundedRectangle(cornerRadius: r))
    }

    @MainActor static func render() {
        let sheet = HStack(alignment: .top, spacing: 24) {
            VStack(alignment: .leading, spacing: 8) {
                label("A. LOCK SCREEN (360×160)")
                ForEach(0..<states.count, id: \.self) { i in
                    label(states[i].0); box(DashCard(s: states[i].1, forced: .medium), 360, 160, 22)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                label("C. CARPLAY / WATCH (170×80)")
                ForEach(0..<states.count, id: \.self) { i in
                    label(states[i].0); box(DashCard(s: states[i].1, forced: .small), 170, 80, 12)
                }
                label("D. CARPLAY WIDGET (170×170)").padding(.top, 12)
                label("Normal"); box(SnapView(snap: snap(88, 61230)), 170, 170, 20)
                label("Hot, long best"); box(SnapView(snap: snap(108, 754560)), 170, 170, 20)
                label("No data"); box(SnapView(snap: nil), 170, 170, 20)
            }
        }
        .padding(20).background(Color(white: 0.12)).environment(\.colorScheme, .dark)
        let r = ImageRenderer(content: sheet)
        r.scale = 2
        let u = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("preview.png")
        if let d = r.uiImage?.pngData() { try? d.write(to: u) }
    }
}
