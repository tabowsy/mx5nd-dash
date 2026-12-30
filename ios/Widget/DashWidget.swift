import ActivityKit
import SwiftUI
import WidgetKit

@main
struct DashWidgets: WidgetBundle {
    var body: some Widget { DashLive(); DashSmall() }
}

private let green = Color(red: 0.25, green: 1, blue: 0.4)
private func heat(_ c: Int?) -> Color { guard let c else { return .white }; return c >= 105 ? .red : c < 60 ? .cyan : .white }

/// Seconds since the card last changed. The system draws this clock by itself, so if it climbs past 0:01
/// the card is not getting updates that often (for example CarPlay showing fewer of them).
struct Age: View {
    let s: DashAttributes.ContentState
    var body: some View {
        if let at = s.at {
            HStack(spacing: 3) {
                Text(at, style: .timer).monospacedDigit()
                Text("· \(s.rateText)")
            }
            .font(.system(size: 9, weight: .medium)).foregroundStyle(.secondary).lineLimit(1)
        }
    }
}

struct DashLive: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: DashAttributes.self) { ctx in
            DashCard(s: ctx.state)
                .activityBackgroundTint(.black)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { ctx in
            let s = ctx.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text(s.gearText).font(.system(size: 44, weight: .heavy, design: .rounded)).foregroundStyle(s.live ? green : .gray)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing) {
                        Text(s.speed.map { "\($0) km/h" } ?? "–").font(.headline)
                        Text(s.rpm.map { "\($0) rpm" } ?? "–").font(.caption).foregroundStyle(.secondary)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        Label(DashAttributes.ContentState.temp(s.coolant), systemImage: "thermometer.medium").foregroundStyle(heat(s.coolant))
                        Spacer()
                        Text("OUT \(DashAttributes.ContentState.temp(s.ambient))")
                        Spacer()
                        Text("INTAKE \(DashAttributes.ContentState.temp(s.intake))")
                        Spacer()
                        Label(s.bestText, systemImage: "flag.checkered")
                    }.font(.subheadline.monospacedDigit())
                    Age(s: s)
                }
            } compactLeading: {
                Text(s.gearText).font(.headline.weight(.heavy)).foregroundStyle(s.live ? green : .gray)
            } compactTrailing: {
                Text(DashAttributes.ContentState.temp(s.coolant)).font(.caption.monospacedDigit()).foregroundStyle(heat(s.coolant))
            } minimal: {
                Text(s.gearText).font(.headline.weight(.heavy)).foregroundStyle(s.live ? green : .gray)
            }
        }
        .supplementalActivityFamilies([.small, .medium])
    }
}

/// Lock Screen card; on CarPlay and Apple Watch the small version is used.
struct DashCard: View {
    @Environment(\.activityFamily) private var family
    let s: DashAttributes.ContentState

    var body: some View {
        if family == .small { small } else { large }
    }

    private var small: some View {
        HStack(spacing: 10) {
            Text(s.gearText).font(.system(size: 40, weight: .heavy, design: .rounded)).foregroundStyle(s.live ? green : .gray)
            VStack(alignment: .leading, spacing: 1) {
                row("COOLANT", DashAttributes.ContentState.temp(s.coolant), heat(s.coolant))
                row("OUT", DashAttributes.ContentState.temp(s.ambient), .white)
                row("INTAKE", DashAttributes.ContentState.temp(s.intake), .white)
                row("BEST", s.bestText, .white)
                Age(s: s)
            }
        }
        .padding(6)
    }

    private func row(_ k: String, _ v: String, _ c: Color) -> some View {
        HStack(spacing: 4) {
            Text(k).font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
            Text(v).font(.system(size: 14, weight: .bold).monospacedDigit()).foregroundStyle(c)
        }
    }

    private var large: some View {
        HStack(spacing: 16) {
            VStack(spacing: 0) {
                Text(s.gearText).font(.system(size: 56, weight: .heavy, design: .rounded)).foregroundStyle(s.live ? green : .gray)
                Text(s.live ? "GEAR" : "NO DATA").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(s.speed.map(String.init) ?? "–").font(.system(size: 30, weight: .bold).monospacedDigit())
                    Text("km/h").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Text(s.rpm.map { "\($0) rpm" } ?? "–").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                }
                HStack {
                    stat("COOLANT", DashAttributes.ContentState.temp(s.coolant), heat(s.coolant))
                    Spacer()
                    stat("OUT", DashAttributes.ContentState.temp(s.ambient), .white)
                    Spacer()
                    stat("INTAKE", DashAttributes.ContentState.temp(s.intake), .white)
                    Spacer()
                    stat(s.track.map { "BEST · \($0)" } ?? "BEST", s.bestText, .white)
                }
                Age(s: s)
            }
        }
        .foregroundStyle(.white)
        .padding(14)
    }

    private func stat(_ k: String, _ v: String, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(k).font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary).lineLimit(1)
            Text(v).font(.system(size: 20, weight: .bold).monospacedDigit()).foregroundStyle(c)
        }
    }
}
