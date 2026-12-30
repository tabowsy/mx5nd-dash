import SwiftUI
import WidgetKit

/// A plain widget for the CarPlay Widgets page (and the Home Screen). iOS decides how often it refreshes,
/// usually every few minutes at best, so it shows how old its values are.
struct DashSmall: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DashSmall", provider: SnapProvider()) { e in SnapView(snap: e.snap) }
            .configurationDisplayName("MX5ND Dash")
            .description("Water, outside and intake temperature and best run. Updates every few minutes.")
            .supportedFamilies([.systemSmall])
    }
}

struct SnapEntry: TimelineEntry { let date: Date; let snap: DashStore.Snap? }

struct SnapProvider: TimelineProvider {
    func placeholder(in c: Context) -> SnapEntry { SnapEntry(date: Date(), snap: .init(coolant: 88, oil: 95, intake: 31, ambient: 22, gear: 3, best: 61230, track: nil, at: Date(), live: true)) }
    func getSnapshot(in c: Context, completion: @escaping (SnapEntry) -> Void) { completion(c.isPreview ? placeholder(in: c) : SnapEntry(date: Date(), snap: DashStore.load())) }
    func getTimeline(in c: Context, completion: @escaping (Timeline<SnapEntry>) -> Void) {
        completion(Timeline(entries: [SnapEntry(date: Date(), snap: DashStore.load())], policy: .after(Date().addingTimeInterval(300))))
    }
}

struct SnapView: View {
    let snap: DashStore.Snap?
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let s = snap {
                line("COOLANT", s.coolant.map { "\($0)°" } ?? "–", s.coolant.map { $0 >= 105 ? .red : $0 < 60 ? .cyan : .white } ?? .white)
                line("OUT", s.ambient.map { "\($0)°" } ?? "–", .white)
                line("INTAKE", s.intake.map { "\($0)°" } ?? "–", .white)
                line("BEST", best(s.best), .white)
                Spacer(minLength: 0)
                HStack(spacing: 3) {
                    Circle().fill(s.live ? Color.green : Color.gray).frame(width: 6, height: 6)
                    Text(s.at, style: .relative).monospacedDigit()
                    Text("ago")
                }
                .font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
            } else {
                Text("MX5ND Dash").font(.headline)
                Text("Open the app and connect CAN").font(.caption).foregroundStyle(.secondary)
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(.black, for: .widget)
    }
    private func line(_ k: String, _ v: String, _ c: Color) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(k).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
            Spacer()
            Text(v).font(.system(size: 19, weight: .bold).monospacedDigit()).foregroundStyle(c)
        }
    }
    private func best(_ ms: Int?) -> String {
        guard let ms else { return "–" }
        let c = (ms + 5) / 10
        return String(format: "%d:%02d.%02d", c / 6000, c / 100 % 60, c % 100)
    }
}
