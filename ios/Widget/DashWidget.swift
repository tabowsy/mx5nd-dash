import ActivityKit
import SwiftUI
import WidgetKit

// The widget bundle (@main) is in Bundle.swift, so the screenshot tool can reuse these views.

// MARK: - Race Palette & Defaults (matched 1:1 with index.html #dash.race)

private enum Race {
    // Shift / redline defaults (ContentState does not carry custom thresholds yet).
    static let shiftRPM = 6700
    static let redRPM = 7200
    static let startRPM = 3000
    static let ledCount = 15

    static let cell = Color(red: 0.035, green: 0.039, blue: 0.047)       // #090a0c
    static let gearCell = Color(red: 0.051, green: 0.059, blue: 0.075)   // #0d0f13
    static let trackBg = Color(red: 0.039, green: 0.043, blue: 0.051)    // #0a0b0d
    static let header = Color(red: 0.078, green: 0.090, blue: 0.110)     // #14171c
    static let sep = Color(red: 0.149, green: 0.169, blue: 0.204)        // #262b34
    static let border = Color(red: 0.184, green: 0.208, blue: 0.251)     // #2f3540
    static let sub = Color(red: 0.561, green: 0.596, blue: 0.651)        // #8f98a6
    static let ledOff = Color(red: 0.094, green: 0.106, blue: 0.129)     // #181b21
    static let ledRedOff = Color(red: 0.133, green: 0.043, blue: 0.039)  // #220b0a
    static let redTrack = Color(red: 0.122, green: 0.020, blue: 0.016)   // #1f0504

    static let green = Color(red: 0.0, green: 0.910, blue: 0.353)        // #00e85a
    static let amber = Color(red: 1.0, green: 0.839, blue: 0.0)          // #ffd600
    static let hot = Color(red: 1.0, green: 0.141, blue: 0.110)          // #ff241c
    static let hotHeader = Color(red: 0.722, green: 0.071, blue: 0.047)  // #b8120c
    static let hotBorder = Color(red: 1.0, green: 0.416, blue: 0.384)    // #ff6a62
    static let nearTint = Color(red: 1.0, green: 0.141, blue: 0.110).opacity(0.16)
    static let nearHeader = Color(red: 0.227, green: 0.051, blue: 0.043) // #3a0d0b
    static let nearText = Color(red: 1.0, green: 0.502, blue: 0.471)     // #ff8078
    static let cold = Color(red: 0.196, green: 0.824, blue: 1.0)         // #32d2ff
    static let coldBorder = Color(red: 0.196, green: 0.824, blue: 1.0).opacity(0.55)
    static let offline = Color(red: 0.424, green: 0.447, blue: 0.486)

    static let radius: CGFloat = 3

    static func font(_ size: CGFloat, _ weight: Font.Weight = .heavy) -> Font {
        .system(size: size, weight: weight).width(.condensed).monospacedDigit()
    }

    static func isNear(_ s: DashAttributes.ContentState) -> Bool {
        guard s.live, let r = s.rpm else { return false }
        return r >= shiftRPM && r < redRPM
    }

    static func isRed(_ s: DashAttributes.ContentState) -> Bool {
        guard s.live, let r = s.rpm else { return false }
        return r >= redRPM
    }

    static func isHot(_ c: Int?) -> Bool { (c ?? 0) >= 105 }
    static func isCold(_ c: Int?) -> Bool { guard let c else { return false }; return c < 60 }

    static func tempColor(_ c: Int?) -> Color {
        if isHot(c) { return .white }
        if isCold(c) { return cold }
        return .white
    }

    static func compactTempColor(_ c: Int?) -> Color {
        if isHot(c) { return hot }
        if isCold(c) { return cold }
        return .white
    }

    static func keyline(_ s: DashAttributes.ContentState) -> Color {
        if !s.live { return offline }
        if isHot(s.coolant) || isRed(s) || isNear(s) { return hot }
        if isCold(s.coolant) { return cold }
        return green
    }

    static func compactTrailingText(_ s: DashAttributes.ContentState) -> (String, Color) {
        if let c = s.coolant, isHot(c) || isCold(c) {
            return (DashAttributes.ContentState.temp(c), compactTempColor(c))
        }
        if let r = s.rpm {
            let color: Color = !s.live ? offline : (isRed(s) || isNear(s) ? hot : .white)
            return (String(format: "%.1fk", Double(r) / 1000.0), color)
        }
        return (DashAttributes.ContentState.temp(s.coolant), compactTempColor(s.coolant))
    }
}

// MARK: - Shared Race Components

/// 15-segment GT3 shift LED strip matching #dash.race #segs.
private struct ShiftStrip: View {
    let rpm: Int?
    let live: Bool
    var height: CGFloat = 10
    var padding: CGFloat = 2.5
    var gap: CGFloat = 2.5

    var body: some View {
        let isRed = live && (rpm ?? 0) >= Race.redRPM
        HStack(spacing: gap) {
            ForEach(0..<Race.ledCount, id: \.self) { i in
                let threshold = Double(Race.startRPM) + Double(Race.redRPM - Race.startRPM) * Double(i + 1) / Double(Race.ledCount)
                let lit = live && Double(rpm ?? 0) >= threshold
                let isRedZone = i >= 12
                let fill: Color = {
                    if isRed { return Race.hot }
                    guard lit else { return isRedZone ? Race.ledRedOff : Race.ledOff }
                    if threshold > Double(Race.shiftRPM) { return Race.hot }
                    if threshold > Double(Race.shiftRPM - 1500) { return Race.amber }
                    return Race.green
                }()
                let stroke: Color = {
                    if isRed { return Race.hotBorder }
                    guard lit else { return isRedZone ? Race.hot.opacity(0.35) : Color.white.opacity(0.05) }
                    return fill
                }()
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(fill)
                    .overlay(RoundedRectangle(cornerRadius: 1.5).strokeBorder(stroke, lineWidth: 0.75))
            }
        }
        .padding(padding)
        .frame(height: height)
        .background(isRed ? Race.redTrack : Race.trackBg)
        .overlay(
            RoundedRectangle(cornerRadius: Race.radius)
                .strokeBorder(isRed ? Race.hot : Race.border, lineWidth: isRed ? 1.5 : 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: Race.radius))
    }
}

/// Bordered motorsport cell with top header strip.
private struct RaceCell<Content: View>: View {
    let title: String
    var titleTrailing: String? = nil
    var showDot: Bool = false
    var dotColor: Color = Race.green
    var alertHot: Bool = false
    var alertCold: Bool = false
    var alertNear: Bool = false
    var accentLeft: Color? = nil
    var headerSize: CGFloat = 8.5
    var headerVPadding: CGFloat = 2
    var headerHPadding: CGFloat = 5
    var headerCentered: Bool = false
    var cellBg: Color = Race.cell
    @ViewBuilder let content: () -> Content

    var body: some View {
        let bg: Color = alertHot ? Race.hot : (alertNear ? Race.nearTint : cellBg)
        let hdrBg: Color = alertHot ? Race.hotHeader : (alertNear ? Race.nearHeader : Race.header)
        let hdrFg: Color = alertHot ? .white : (alertNear ? Race.nearText : Race.sub)
        let hdrSep: Color = alertHot ? Color.white.opacity(0.32) : (alertNear ? Race.hot : Race.sep)
        let bdr: Color = alertHot ? Race.hotBorder : (alertCold ? Race.coldBorder : (alertNear ? Race.hot : Race.border))

        VStack(spacing: 0) {
            HStack(spacing: 3) {
                if headerCentered { Spacer(minLength: 0) }
                Text(title)
                    .font(Race.font(headerSize, .bold))
                    .tracking(0.8)
                    .foregroundStyle(hdrFg)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                if !headerCentered { Spacer(minLength: 0) }
                if let trailing = titleTrailing {
                    Text(trailing)
                        .font(Race.font(headerSize, .bold))
                        .tracking(0.6)
                        .foregroundStyle(hdrFg.opacity(0.8))
                        .lineLimit(1)
                } else if showDot {
                    Circle().fill(dotColor).frame(width: 4.5, height: 4.5)
                }
                if headerCentered { Spacer(minLength: 0) }
            }
            .padding(.horizontal, headerHPadding)
            .padding(.vertical, headerVPadding)
            .background(hdrBg)
            .overlay(alignment: .bottom) { Rectangle().fill(hdrSep).frame(height: 0.75) }

            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(bg)
        .overlay(alignment: .leading) {
            if let accent = accentLeft, !alertHot {
                Rectangle().fill(accent).frame(width: 2.5)
            }
        }
        .overlay(RoundedRectangle(cornerRadius: Race.radius).strokeBorder(bdr, lineWidth: alertHot || alertNear ? 1.25 : 1))
        .clipShape(RoundedRectangle(cornerRadius: Race.radius))
    }
}

/// Seconds since the card last changed. The system draws this clock by itself, so if it climbs past 0:01
/// the card is not getting updates that often (for example CarPlay showing fewer of them).
struct Age: View {
    let s: DashAttributes.ContentState
    var fontSize: CGFloat = 9

    var body: some View {
        if let at = s.at {
            HStack(spacing: 3) {
                Text(at, style: .timer).monospacedDigit()
                Text("· \(s.rateText)")
            }
            .font(Race.font(fontSize, .bold))
            .foregroundStyle(Race.sub)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        } else {
            Text("– · \(s.rateText)")
                .font(Race.font(fontSize, .bold))
                .foregroundStyle(Race.sub)
                .lineLimit(1)
        }
    }
}

// MARK: - Live Activity Widget

struct DashLive: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: DashAttributes.self) { ctx in
            DashCard(s: ctx.state)
                .activityBackgroundTint(.black)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { ctx in
            let s = ctx.state
            let near = Race.isNear(s)
            let red = Race.isRed(s)
            let hot = Race.isHot(s.coolant)
            let gearFg: Color = !s.live ? Race.offline : (red ? .white : (near ? Race.hot : Race.green))
            let rpmFg: Color = !s.live ? Race.offline : (red || near ? Race.hot : .white)
            let trailing = Race.compactTrailingText(s)

            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text(s.gearText)
                        .font(Race.font(38, .heavy))
                        .foregroundStyle(gearFg)
                        .frame(width: 48, height: 42)
                        .background(red ? Race.hot : (near ? Race.nearTint : Race.gearCell))
                        .overlay(RoundedRectangle(cornerRadius: Race.radius).strokeBorder(red ? Race.hotBorder : (near ? Race.hot : Race.border), lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: Race.radius))
                }
                DynamicIslandExpandedRegion(.trailing) {
                    HStack(alignment: .center, spacing: 10) {
                        HStack(alignment: .lastTextBaseline, spacing: 4) {
                            Text(s.rpm.map(String.init) ?? "–")
                                .font(Race.font(34, .heavy))
                                .foregroundStyle(rpmFg)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            Text("RPM")
                                .font(Race.font(9.5, .bold))
                                .tracking(0.6)
                                .foregroundStyle(Race.sub)
                        }
                        Rectangle().fill(Race.sep).frame(width: 1, height: 28)
                        VStack(alignment: .trailing, spacing: 0) {
                            Text(s.speed.map(String.init) ?? "–")
                                .font(Race.font(20, .heavy))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Text("KM/H")
                                .font(Race.font(8, .bold))
                                .tracking(0.6)
                                .foregroundStyle(Race.sub)
                        }
                    }
                    .frame(height: 42)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 4) {
                        ShiftStrip(rpm: s.rpm, live: s.live, height: 9, padding: 2, gap: 2)
                        HStack(spacing: 4) {
                            diStat("COOLANT", DashAttributes.ContentState.temp(s.coolant), hot: hot, cold: Race.isCold(s.coolant))
                            diStat("OUT", DashAttributes.ContentState.temp(s.ambient))
                            diStat("INTAKE", DashAttributes.ContentState.temp(s.intake))
                            diStat("BEST", s.bestText, accent: Race.green, wide: true)
                        }
                        HStack {
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(hot || red ? Race.hot : (s.live ? Race.green : Race.offline))
                                    .frame(width: 5, height: 5)
                                Text(hot || red ? "ALERT" : (s.live ? "LIVE" : "NO DATA"))
                                    .font(Race.font(9, .bold))
                                    .tracking(0.6)
                                    .foregroundStyle(hot || red ? Race.nearText : (s.live ? Color.white.opacity(0.82) : Race.sub))
                            }
                            Spacer()
                            Age(s: s, fontSize: 9)
                        }
                    }
                }
            } compactLeading: {
                Text(s.gearText)
                    .font(Race.font(18, .heavy))
                    .foregroundStyle(!s.live ? Race.offline : (hot || red ? Race.hot : Race.green))
            } compactTrailing: {
                Text(trailing.0)
                    .font(Race.font(14, .heavy))
                    .foregroundStyle(trailing.1)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            } minimal: {
                Text(s.gearText)
                    .font(Race.font(16, .heavy))
                    .foregroundStyle(!s.live ? Race.offline : (hot || red ? Race.hot : Race.green))
            }
            .keylineTint(Race.keyline(s))
        }
        .supplementalActivityFamilies([.small, .medium])
    }

    private func diStat(_ k: String, _ v: String, hot: Bool = false, cold: Bool = false, accent: Color? = nil, wide: Bool = false) -> some View {
        RaceCell(title: k, alertHot: hot, alertCold: cold, accentLeft: accent, headerSize: 7.5, headerVPadding: 1.5, headerHPadding: 4) {
            Text(v)
                .font(Race.font(wide ? 14 : 15, .heavy))
                .foregroundStyle(hot ? .white : (cold ? Race.cold : .white))
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
        }
        .frame(maxWidth: .infinity)
        .layoutPriority(wide ? 1 : 0)
    }
}

// MARK: - Lock Screen & CarPlay Live Activity Card

/// Lock Screen card; on CarPlay and Apple Watch the small version is used.
struct DashCard: View {
    @Environment(\.activityFamily) private var family
    let s: DashAttributes.ContentState
    var forced: ActivityFamily? = nil   // only for the screenshot tool

    var body: some View {
        if (forced ?? family) == .small { small } else { large }
    }

    private var small: some View {
        let near = Race.isNear(s)
        let red = Race.isRed(s)
        let hot = Race.isHot(s.coolant)
        let alert = hot || red
        let gearFg: Color = !s.live ? Race.offline : (red ? .white : (near ? Race.hot : Race.green))
        let gearTitle = !s.live ? "OFF" : (red ? "SHIFT" : "GEAR")

        return VStack(spacing: 3) {
            ShiftStrip(rpm: s.rpm, live: s.live, height: 6, padding: 1.5, gap: 1.5)
            HStack(spacing: 3) {
                RaceCell(
                    title: gearTitle,
                    alertHot: red,
                    alertNear: near,
                    headerSize: 6.5,
                    headerVPadding: 1,
                    headerHPadding: 2,
                    headerCentered: true,
                    cellBg: Race.gearCell
                ) {
                    VStack(spacing: 0) {
                        Text(s.gearText)
                            .font(Race.font(28, .heavy))
                            .foregroundStyle(gearFg)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        Text(s.rpm.map(String.init) ?? "–")
                            .font(Race.font(8, .heavy))
                            .foregroundStyle(red ? .white : (near ? Race.nearText : .white))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 1)
                            .background(red ? Race.hotHeader : (near ? Race.nearHeader : Race.header))
                            .overlay(alignment: .top) { Rectangle().fill(red ? Color.white.opacity(0.3) : Race.sep).frame(height: 0.75) }
                    }
                }
                .frame(width: 40)

                VStack(spacing: 2.5) {
                    HStack(spacing: 2.5) {
                        smallTemp("COOLANT", DashAttributes.ContentState.temp(s.coolant), hot: hot, cold: Race.isCold(s.coolant))
                        smallTemp("OUT", DashAttributes.ContentState.temp(s.ambient))
                        smallTemp("INTAKE", DashAttributes.ContentState.temp(s.intake))
                    }
                    HStack(spacing: 4) {
                        Text("BEST")
                            .font(Race.font(6.5, .bold))
                            .tracking(0.6)
                            .foregroundStyle(Race.sub)
                        Spacer(minLength: 2)
                        Text(s.bestText)
                            .font(Race.font(12, .heavy))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1.5)
                    .background(Race.cell)
                    .overlay(alignment: .leading) { Rectangle().fill(alert ? Race.hot : Race.green).frame(width: 2.5) }
                    .overlay(RoundedRectangle(cornerRadius: Race.radius).strokeBorder(Race.border, lineWidth: 0.75))
                    .clipShape(RoundedRectangle(cornerRadius: Race.radius))

                    HStack(spacing: 3) {
                        Circle()
                            .fill(alert ? Race.hot : (s.live ? Race.green : Race.offline))
                            .frame(width: 4, height: 4)
                        Text(alert ? "ALERT" : (s.live ? "LIVE" : "NO DATA"))
                            .font(Race.font(7, .bold))
                            .tracking(0.5)
                            .foregroundStyle(alert ? Race.nearText : (s.live ? Color.white.opacity(0.8) : Race.sub))
                            .lineLimit(1)
                        Spacer(minLength: 2)
                        Age(s: s, fontSize: 7)
                    }
                    .padding(.horizontal, 1)
                }
            }
        }
        .padding(4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
    }

    private func smallTemp(_ k: String, _ v: String, hot: Bool = false, cold: Bool = false) -> some View {
        RaceCell(title: k, alertHot: hot, alertCold: cold, headerSize: 5.8, headerVPadding: 1, headerHPadding: 2, headerCentered: true) {
            Text(v)
                .font(Race.font(12.5, .heavy))
                .foregroundStyle(hot ? .white : (cold ? Race.cold : .white))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, 1)
        }
        .frame(maxWidth: .infinity)
    }

    private var large: some View {
        let near = Race.isNear(s)
        let red = Race.isRed(s)
        let hot = Race.isHot(s.coolant)
        let alert = hot || red
        let gearFg: Color = !s.live ? Race.offline : (red ? .white : (near ? Race.hot : Race.green))
        let rpmFg: Color = !s.live ? Race.offline : (red || near ? Race.hot : .white)
        let bestLabel = s.track.map { "BEST · \($0.uppercased())" } ?? "BEST"

        return VStack(spacing: 4) {
            ShiftStrip(rpm: s.rpm, live: s.live, height: 14, padding: 2.5, gap: 2.5)

            HStack(spacing: 4) {
                RaceCell(
                    title: !s.live ? "OFF" : (red ? "SHIFT" : "GEAR"),
                    showDot: s.live && !red && !near,
                    dotColor: Race.green,
                    alertHot: red,
                    alertNear: near,
                    headerSize: 8,
                    headerVPadding: 2,
                    headerHPadding: 6,
                    cellBg: Race.gearCell
                ) {
                    Text(s.gearText)
                        .font(Race.font(54, .heavy))
                        .foregroundStyle(gearFg)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .frame(width: 78)

                RaceCell(
                    title: "RPM",
                    titleTrailing: "SHIFT \(String(format: "%.1f", Double(Race.shiftRPM) / 1000.0))K",
                    alertNear: near,
                    headerSize: 8,
                    headerVPadding: 2,
                    headerHPadding: 6
                ) {
                    HStack(spacing: 8) {
                        HStack(alignment: .lastTextBaseline, spacing: 4) {
                            Text(s.rpm.map(String.init) ?? "–")
                                .font(Race.font(46, .heavy))
                                .foregroundStyle(rpmFg)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                            Text("RPM")
                                .font(Race.font(9.5, .bold))
                                .tracking(0.8)
                                .foregroundStyle(Race.sub)
                        }
                        Spacer(minLength: 4)
                        Rectangle().fill(Race.sep).frame(width: 1).padding(.vertical, 6)
                        VStack(alignment: .trailing, spacing: 0) {
                            Text("SPEED")
                                .font(Race.font(7.5, .bold))
                                .tracking(0.8)
                                .foregroundStyle(Race.sub)
                            Text(s.speed.map(String.init) ?? "–")
                                .font(Race.font(24, .heavy))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            Text("KM/H")
                                .font(Race.font(7.5, .bold))
                                .tracking(0.6)
                                .foregroundStyle(Race.sub)
                        }
                    }
                    .padding(.horizontal, 8)
                }
            }

            HStack(spacing: 4) {
                stat("COOLANT", DashAttributes.ContentState.temp(s.coolant), hot: hot, cold: Race.isCold(s.coolant))
                stat("OUT", DashAttributes.ContentState.temp(s.ambient))
                stat("INTAKE", DashAttributes.ContentState.temp(s.intake))
                stat(bestLabel, s.bestText, accent: Race.green, best: true)
            }
            .frame(height: 46)

            HStack {
                HStack(spacing: 4) {
                    Circle()
                        .fill(alert ? Race.hot : (s.live ? Race.green : Race.offline))
                        .frame(width: 5, height: 5)
                    Text(alert ? "ALERT" : (s.live ? "LIVE" : "NO DATA"))
                        .font(Race.font(8.5, .bold))
                        .tracking(0.8)
                        .foregroundStyle(alert ? Race.nearText : (s.live ? Color.white.opacity(0.82) : Race.sub))
                }
                Spacer()
                Age(s: s, fontSize: 8.5)
            }
            .padding(.horizontal, 2)
        }
        .foregroundStyle(.white)
        .padding(7)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
    }

    private func stat(_ k: String, _ v: String, hot: Bool = false, cold: Bool = false, accent: Color? = nil, best: Bool = false) -> some View {
        RaceCell(title: k, alertHot: hot, alertCold: cold, accentLeft: accent, headerSize: 7.5, headerVPadding: 1.5, headerHPadding: 5) {
            Text(v)
                .font(Race.font(best ? 16 : 19, .heavy))
                .foregroundStyle(hot ? .white : (cold ? Race.cold : .white))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 6)
        }
        .frame(maxWidth: .infinity)
        .layoutPriority(best ? 1 : 0)
    }
}
