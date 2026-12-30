import SwiftUI
import WidgetKit

/// A plain widget for the CarPlay Widgets page (and the Home Screen). iOS decides how often it refreshes,
/// usually every few minutes at best, so it shows how old its values are and omits gear/RPM.
struct DashSmall: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DashSmall", provider: SnapProvider()) { e in SnapView(snap: e.snap) }
            .configurationDisplayName("MX5ND Dash")
            .description("Water, outside and intake temperature and best run. Updates every few minutes.")
            .supportedFamilies([.systemSmall])
            .contentMarginsDisabled()
    }
}

struct SnapEntry: TimelineEntry { let date: Date; let snap: DashStore.Snap? }

struct SnapProvider: TimelineProvider {
    func placeholder(in c: Context) -> SnapEntry {
        SnapEntry(date: Date(), snap: .init(coolant: 88, oil: 95, intake: 31, ambient: 22, gear: 3, best: 61230, track: nil, at: Date(), live: true))
    }
    func getSnapshot(in c: Context, completion: @escaping (SnapEntry) -> Void) {
        completion(c.isPreview ? placeholder(in: c) : SnapEntry(date: Date(), snap: DashStore.load()))
    }
    func getTimeline(in c: Context, completion: @escaping (Timeline<SnapEntry>) -> Void) {
        completion(Timeline(entries: [SnapEntry(date: Date(), snap: DashStore.load())], policy: .after(Date().addingTimeInterval(300))))
    }
}

// File-private copy of Race tokens so DashSmall compiles cleanly with or without DashWidget.swift.
private enum SmallRace {
    static let cell = Color(red: 0.035, green: 0.039, blue: 0.047)      // #090a0c
    static let header = Color(red: 0.078, green: 0.090, blue: 0.110)    // #14171c
    static let sep = Color(red: 0.149, green: 0.169, blue: 0.204)       // #262b34
    static let border = Color(red: 0.184, green: 0.208, blue: 0.251)    // #2f3540
    static let sub = Color(red: 0.561, green: 0.596, blue: 0.651)       // #8f98a6
    static let green = Color(red: 0.0, green: 0.910, blue: 0.353)       // #00e85a
    static let hot = Color(red: 1.0, green: 0.141, blue: 0.110)         // #ff241c
    static let hotHeader = Color(red: 0.722, green: 0.071, blue: 0.047) // #b8120c
    static let hotBorder = Color(red: 1.0, green: 0.416, blue: 0.384)   // #ff6a62
    static let cold = Color(red: 0.196, green: 0.824, blue: 1.0)        // #32d2ff
    static let coldBorder = Color(red: 0.196, green: 0.824, blue: 1.0).opacity(0.55)
    static let offline = Color(red: 0.424, green: 0.447, blue: 0.486)
    static let radius: CGFloat = 3

    static func font(_ size: CGFloat, _ weight: Font.Weight = .heavy) -> Font {
        .system(size: size, weight: weight).width(.condensed).monospacedDigit()
    }
}

struct SnapView: View {
    let snap: DashStore.Snap?

    var body: some View {
        VStack(spacing: 4) {
            if let s = snap {
                let isHot = (s.coolant ?? 0) >= 105
                let isCold = s.coolant.map { $0 < 60 } ?? false

                // Top motorsport bar
                HStack {
                    Text("MX5ND")
                        .font(SmallRace.font(9.5, .heavy))
                        .tracking(1.1)
                        .foregroundStyle(Color.white.opacity(0.9))
                    Spacer()
                    HStack(spacing: 4) {
                        Circle()
                            .fill(isHot ? SmallRace.hot : (s.live ? SmallRace.green : SmallRace.offline))
                            .frame(width: 5, height: 5)
                        Text(isHot ? "ALERT" : (s.live ? "LIVE" : "STALE"))
                            .font(SmallRace.font(8, .bold))
                            .tracking(0.8)
                            .foregroundStyle(isHot ? SmallRace.hot : (s.live ? SmallRace.green : SmallRace.sub))
                    }
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 2.5)
                .background(SmallRace.header)
                .overlay(RoundedRectangle(cornerRadius: SmallRace.radius).strokeBorder(SmallRace.sep, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: SmallRace.radius))

                // Main temp grid: hero COOLANT + stacked OUT / INTAKE
                HStack(spacing: 4) {
                    tile(
                        "COOLANT",
                        s.coolant.map { "\($0)°" } ?? "–",
                        valueSize: 36,
                        alignment: .center,
                        hot: isHot,
                        cold: isCold
                    )
                    .frame(maxWidth: .infinity)

                    VStack(spacing: 4) {
                        tile("OUT", s.ambient.map { "\($0)°" } ?? "–", valueSize: 19, alignment: .trailing)
                        tile("INTAKE", s.intake.map { "\($0)°" } ?? "–", valueSize: 19, alignment: .trailing)
                    }
                    .frame(maxWidth: .infinity)
                }
                .frame(maxHeight: .infinity)

                // Best lap cell with Race green left bar
                tile(
                    "BEST",
                    best(s.best),
                    valueSize: 23,
                    alignment: .center,
                    accentLeft: isHot ? SmallRace.hot : SmallRace.green
                )
                .frame(height: 46)

                // Relative update age footer
                HStack(spacing: 4) {
                    Circle()
                        .fill(s.live ? SmallRace.green : SmallRace.offline)
                        .frame(width: 5, height: 5)
                    Text(s.at, style: .relative).monospacedDigit()
                    Text("ago")
                    Spacer(minLength: 0)
                }
                .font(SmallRace.font(9.5, .bold))
                .foregroundStyle(SmallRace.sub)
                .lineLimit(1)
                .padding(.horizontal, 2)
            } else {
                HStack {
                    Text("MX5ND")
                        .font(SmallRace.font(9.5, .heavy))
                        .tracking(1.1)
                        .foregroundStyle(Color.white.opacity(0.9))
                    Spacer()
                    HStack(spacing: 4) {
                        Circle().fill(SmallRace.offline).frame(width: 5, height: 5)
                        Text("OFF")
                            .font(SmallRace.font(8, .bold))
                            .tracking(0.8)
                            .foregroundStyle(SmallRace.sub)
                    }
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 2.5)
                .background(SmallRace.header)
                .overlay(RoundedRectangle(cornerRadius: SmallRace.radius).strokeBorder(SmallRace.sep, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: SmallRace.radius))

                VStack(alignment: .leading, spacing: 5) {
                    Spacer(minLength: 0)
                    Text("NO CAN DATA")
                        .font(SmallRace.font(17, .heavy))
                        .foregroundStyle(.white)
                    Text("Open the app and connect CAN")
                        .font(SmallRace.font(12, .medium))
                        .foregroundStyle(SmallRace.sub)
                        .fixedSize(horizontal: false, vertical: true)
                    // Tells us whether the widget can see the app's shared folder at all.
                    Text(DashStore.status)
                        .font(SmallRace.font(7, .medium))
                        .foregroundStyle(SmallRace.sub.opacity(0.7))
                        .lineLimit(2)
                        .minimumScaleFactor(0.6)
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .padding(.horizontal, 8)
                .background(SmallRace.cell)
                .overlay(RoundedRectangle(cornerRadius: SmallRace.radius).strokeBorder(SmallRace.border, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: SmallRace.radius))
            }
        }
        .foregroundStyle(.white)
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .containerBackground(.black, for: .widget)
    }

    private func tile(
        _ label: String,
        _ value: String,
        valueSize: CGFloat,
        alignment: Alignment,
        hot: Bool = false,
        cold: Bool = false,
        accentLeft: Color? = nil
    ) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text(label)
                    .font(SmallRace.font(8, .bold))
                    .tracking(0.8)
                    .foregroundStyle(hot ? .white : SmallRace.sub)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(hot ? SmallRace.hotHeader : SmallRace.header)
            .overlay(alignment: .bottom) {
                Rectangle().fill(hot ? Color.white.opacity(0.32) : SmallRace.sep).frame(height: 0.75)
            }

            Text(value)
                .font(SmallRace.font(valueSize, .heavy))
                .foregroundStyle(hot ? .white : (cold ? SmallRace.cold : .white))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
        }
        .background(hot ? SmallRace.hot : SmallRace.cell)
        .overlay(alignment: .leading) {
            if let accent = accentLeft, !hot {
                Rectangle().fill(accent).frame(width: 2.5)
            }
        }
        .overlay(RoundedRectangle(cornerRadius: SmallRace.radius).strokeBorder(hot ? SmallRace.hotBorder : (cold ? SmallRace.coldBorder : SmallRace.border), lineWidth: hot ? 1.25 : 1))
        .clipShape(RoundedRectangle(cornerRadius: SmallRace.radius))
    }

    private func best(_ ms: Int?) -> String {
        guard let ms else { return "–" }
        let c = (ms + 5) / 10
        return String(format: "%d:%02d.%02d", c / 6000, c / 100 % 60, c % 100)
    }
}
