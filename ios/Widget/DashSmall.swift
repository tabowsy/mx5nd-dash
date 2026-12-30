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

// File-private copy of unified GT3 × iOS 18 tokens so DashSmall compiles cleanly with or without DashWidget.swift.
private enum SmallRace {
    static let cell = Color(red: 0.047, green: 0.055, blue: 0.071)      // #0c0e12
    static let header = Color(red: 0.075, green: 0.090, blue: 0.114)    // #13171d
    static let sep = Color(red: 0.133, green: 0.153, blue: 0.188)       // #222730
    static let border = Color(red: 0.153, green: 0.176, blue: 0.220)    // #272d38
    static let topSheen = Color.white.opacity(0.05)
    static let sub = Color(red: 0.557, green: 0.596, blue: 0.659)       // #8e98a8
    static let green = Color(red: 0.0, green: 0.910, blue: 0.353)       // #00e85a
    static let hot = Color(red: 1.0, green: 0.176, blue: 0.125)         // #ff2d20
    static let hotHeader = Color(red: 0.722, green: 0.071, blue: 0.047) // #b8120c
    static let hotBorder = Color(red: 1.0, green: 0.412, blue: 0.380)   // #ff6961
    static let cold = Color(red: 0.196, green: 0.824, blue: 1.0)        // #32d2ff
    static let coldBorder = Color(red: 0.196, green: 0.824, blue: 1.0).opacity(0.55)
    static let offline = Color(red: 0.424, green: 0.447, blue: 0.486)
    static let radius: CGFloat = 10

    static func font(_ size: CGFloat, _ weight: Font.Weight = .heavy) -> Font {
        .system(size: size, weight: weight).width(.condensed).monospacedDigit()
    }
}

struct SnapView: View {
    let snap: DashStore.Snap?

    var body: some View {
        VStack(spacing: 5) {
            if let s = snap {
                let isHot = (s.coolant ?? 0) >= 105
                let isCold = s.coolant.map { $0 < 60 } ?? false

                HStack {
                    Text("MX5ND")
                        .font(SmallRace.font(9.5, .heavy))
                        .tracking(1.1)
                        .foregroundStyle(Color.white.opacity(0.92))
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
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(SmallRace.header)
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(SmallRace.sep, lineWidth: 0.9))
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))

                HStack(spacing: 5) {
                    tile(
                        "COOLANT",
                        s.coolant.map { "\($0)°" } ?? "–",
                        valueSize: 36,
                        alignment: .center,
                        hot: isHot,
                        cold: isCold
                    )
                    .frame(maxWidth: .infinity)

                    VStack(spacing: 5) {
                        tile("OUT", s.ambient.map { "\($0)°" } ?? "–", valueSize: 19, alignment: .trailing)
                        tile("INTAKE", s.intake.map { "\($0)°" } ?? "–", valueSize: 19, alignment: .trailing)
                    }
                    .frame(maxWidth: .infinity)
                }
                .frame(maxHeight: .infinity)

                tile(
                    "BEST",
                    best(s.best),
                    valueSize: 23,
                    alignment: .center,
                    accentLeft: isHot ? SmallRace.hot : SmallRace.green
                )
                .frame(height: 46)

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
                .padding(.horizontal, 3)
            } else {
                HStack {
                    Text("MX5ND")
                        .font(SmallRace.font(9.5, .heavy))
                        .tracking(1.1)
                        .foregroundStyle(Color.white.opacity(0.92))
                    Spacer()
                    HStack(spacing: 4) {
                        Circle().fill(SmallRace.offline).frame(width: 5, height: 5)
                        Text("OFF")
                            .font(SmallRace.font(8, .bold))
                            .tracking(0.8)
                            .foregroundStyle(SmallRace.sub)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(SmallRace.header)
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(SmallRace.sep, lineWidth: 0.9))
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))

                VStack(alignment: .leading, spacing: 5) {
                    Spacer(minLength: 0)
                    Text("NO CAN DATA")
                        .font(SmallRace.font(17, .heavy))
                        .foregroundStyle(.white)
                    Text("Open the app and connect CAN")
                        .font(SmallRace.font(12, .medium))
                        .foregroundStyle(SmallRace.sub)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .padding(.horizontal, 10)
                .background(SmallRace.cell)
                .overlay(RoundedRectangle(cornerRadius: SmallRace.radius, style: .continuous).strokeBorder(SmallRace.border, lineWidth: 0.9))
                .clipShape(RoundedRectangle(cornerRadius: SmallRace.radius, style: .continuous))
            }
        }
        .foregroundStyle(.white)
        .padding(9)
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
                    .tracking(0.85)
                    .foregroundStyle(hot ? .white : SmallRace.sub)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(hot ? SmallRace.hotHeader : SmallRace.header)
            .overlay(alignment: .bottom) {
                Rectangle().fill(hot ? Color.white.opacity(0.28) : SmallRace.sep).frame(height: 0.75)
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
        .overlay(alignment: .top) {
            if !hot { Rectangle().fill(SmallRace.topSheen).frame(height: 1) }
        }
        .overlay(alignment: .leading) {
            if let accent = accentLeft, !hot {
                Rectangle().fill(accent).frame(width: 3)
            }
        }
        .overlay(RoundedRectangle(cornerRadius: SmallRace.radius, style: .continuous).strokeBorder(hot ? SmallRace.hotBorder : (cold ? SmallRace.coldBorder : SmallRace.border), lineWidth: hot ? 1.25 : 0.9))
        .clipShape(RoundedRectangle(cornerRadius: SmallRace.radius, style: .continuous))
    }

    private func best(_ ms: Int?) -> String {
        guard let ms else { return "–" }
        let c = (ms + 5) / 10
        return String(format: "%d:%02d.%02d", c / 6000, c / 100 % 60, c % 100)
    }
}
