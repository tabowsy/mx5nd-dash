import ActivityKit
import SwiftUI
import UIKit
import WidgetKit

// 2.1 Live Activity, drawn like the app's dashboard: rounded frameless tiles, colour only when it means
// something (blue warm-up, orange warm / behind / low tyre, red hot, green ahead, purple new best), black text on colour.
// It follows the app's mode:
// Track: gear, the lap clock (drawn by the system, so it runs without updates), the last split against the best,
//        last/best lap and coolant; for 30 s after the line the lap time.
// Street: gear and coolant/outside/intake (a low tyre takes the outside/intake place), one row on every card.
// No rpm or speed: iOS slows the updates down.

private enum Race {
    static let green = Color(red: 0.239, green: 0.863, blue: 0.518)      // #3ddc84
    static let amber = Color(red: 1.0, green: 0.604, blue: 0.102)        // #ff9a1a
    static let hot = Color(red: 1.0, green: 0.239, blue: 0.122)          // #ff3d1f
    static let cold = Color(red: 0.384, green: 0.722, blue: 0.965)       // #62b8f6
    static let purple = Color(red: 0.557, green: 0.361, blue: 1.0)       // #8e5cff
    static let tile = Color.white.opacity(0.11)
    static let offline = Color(red: 0.424, green: 0.447, blue: 0.486)

    static func font(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight).monospacedDigit()
    }
    static func hotC(_ c: Int?) -> Bool { (c ?? 0) >= 110 }
    static func warmC(_ c: Int?) -> Bool { (c ?? 0) >= 105 }
    static func coldC(_ c: Int?) -> Bool { c.map { $0 < 60 } ?? false }
    /// Tile colour for a coolant value: nil = plain tile.
    static func coolantFill(_ c: Int?) -> Color? { hotC(c) ? hot : warmC(c) ? amber : coldC(c) ? cold : nil }
    static func intakeFill(_ c: Int?) -> Color? { (c ?? 0) >= 60 ? hot : (c ?? 0) >= 50 ? amber : nil }
    static func gearColor(_ s: DashAttributes.ContentState) -> Color {
        guard s.live else { return offline }
        if let r = s.rpm, r >= 6700 { return hot }
        return green
    }
    static func deltaFill(_ d: Int) -> Color { d < 0 ? green : amber }
}

typealias CS = DashAttributes.ContentState

/// One rounded tile. On a colour fill the text turns black.
private struct Tile<Content: View>: View {
    var fill: Color? = nil
    var radius: CGFloat = 14
    var pad: CGFloat = 8
    @ViewBuilder let content: () -> Content
    var body: some View {
        content()
            .foregroundStyle(fill == nil ? Color.white : Color.black)
            .padding(.horizontal, pad)
            .padding(.vertical, pad * 0.6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(fill ?? Race.tile, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

/// Label above a value, as in the app: small sentence-case label, big bold number.
private struct Stat: View {
    let label: String
    let value: String
    var size: CGFloat
    var labelSize: CGFloat = 11
    var body: some View {
        VStack(alignment: .center, spacing: 1) {
            Text(label).font(Race.font(labelSize, .semibold)).opacity(0.65).lineLimit(1).minimumScaleFactor(0.6)
            Text(value).font(Race.font(size)).lineLimit(1).minimumScaleFactor(0.5)
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }
}

/// The lap clock. The system counts it by itself, so it runs smoothly although the card updates rarely.
private struct LapClock: View {
    let start: Date
    var size: CGFloat
    var body: some View {
        Text(timerInterval: start...start.addingTimeInterval(4 * 3600), countsDown: false, showsHours: false)
            .font(Race.font(size))
            .lineLimit(1)
            .minimumScaleFactor(0.5)
    }
}

/// Track timing: what to show right now (lap done, running, or waiting).
private enum Timing {
    case done(ms: Int, gain: Int?, lap: Int?)
    case running(start: Date)
    case waiting

    init(_ s: CS) {
        if let d = s.done { self = .done(ms: d, gain: s.doneGain, lap: s.lap.map { $0 - (s.lapStart != nil ? 1 : 0) }) }
        else if let st = s.lapStart { self = .running(start: st) }
        else { self = .waiting }
    }
}

private func gearTile(_ s: CS, size: CGFloat, label: Bool = true, radius: CGFloat = 14) -> some View {
    Tile(radius: radius, pad: 4) {
        VStack(spacing: 0) {
            if label { Text("Gear").font(Race.font(10, .semibold)).opacity(0.65) }
            Text(s.gearText).font(Race.font(size, .heavy)).foregroundStyle(Race.gearColor(s)).lineLimit(1).minimumScaleFactor(0.5)
        }
    }
}

/// Split against the best (green ahead, orange behind), or the result of the lap just done (purple for a new best).
@ViewBuilder private func resultTile(_ s: CS, size: CGFloat, radius: CGFloat = 14) -> some View {
    switch Timing(s) {
    case .done(_, let gain, _):
        if let g = gain {
            Tile(fill: g < 0 ? Race.purple : Race.amber, radius: radius) {
                Stat(label: g < 0 ? "New best" : "Vs best", value: CS.deltaText(g), size: size)
            }
        } else {
            Tile(radius: radius) { Stat(label: "First lap", value: "–", size: size) }
        }
    default:
        if let d = s.split {
            Tile(fill: Race.deltaFill(d), radius: radius) { Stat(label: "Split \(s.splitNo ?? 1)", value: CS.deltaText(d), size: size) }
        } else {
            Tile(radius: radius) { Stat(label: "Best", value: s.bestText, size: size * 0.8) }
        }
    }
}

private func head(_ s: CS) -> String {
    let t = s.track ?? "Track"
    return s.lap.map { "\(t) · \(s.stage == true ? "Run" : "Lap") \($0)" } ?? t
}

/// Lap clock, lap time just done, or Waiting, with the track and lap above it.
private func lapTile(_ s: CS, size: CGFloat, radius: CGFloat = 14, label: Bool = true) -> some View {
    Tile(radius: radius, pad: label ? 8 : 5) {
        VStack(alignment: .center, spacing: 1) {
            switch Timing(s) {
            case .done(let ms, _, let lap):
                if label {
                    Text("\(s.track ?? "Track") · \(s.stage == true ? "Run" : "Lap") \(lap.map(String.init) ?? "") done")
                        .font(Race.font(11, .semibold)).opacity(0.65).lineLimit(1)
                }
                Text(CS.lapText(ms)).font(Race.font(size)).lineLimit(1).minimumScaleFactor(0.3)
            case .running(let st):
                if label { Text(head(s)).font(Race.font(11, .semibold)).opacity(0.65).lineLimit(1) }
                LapClock(start: st, size: size)
            case .waiting:
                if label { Text(s.track ?? "No track").font(Race.font(11, .semibold)).opacity(0.65).lineLimit(1) }
                Text("Waiting").font(Race.font(size * 0.8)).lineLimit(1).minimumScaleFactor(0.5)
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }
}

private func coolantTile(_ s: CS, size: CGFloat, radius: CGFloat = 14) -> some View {
    Tile(fill: Race.coolantFill(s.coolant), radius: radius) {
        Stat(label: Race.coldC(s.coolant) ? "Warm-up" : "Coolant", value: CS.temp(s.coolant), size: size)
    }
}

private func tempTiles(_ s: CS, size: CGFloat, out: Bool = true, radius: CGFloat = 14) -> some View {
    HStack(spacing: 6) {
        coolantTile(s, size: size, radius: radius)
        if out { Tile(radius: radius) { Stat(label: "Outside", value: CS.temp(s.ambient), size: size) } }
        Tile(fill: Race.intakeFill(s.intake), radius: radius) { Stat(label: "Intake", value: CS.temp(s.intake), size: size) }
    }
}

// MARK: - Live Activity

struct DashLive: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: DashAttributes.self) { ctx in
            DashCard(s: ctx.state)
                .activityBackgroundTint(Color.black.opacity(0.35))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { ctx in
            let s = ctx.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text(s.gearText).font(Race.font(40, .heavy)).foregroundStyle(Race.gearColor(s)).frame(width: 52)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    expandedTrailing(s)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Group {
                        if s.isTrack {
                            HStack(spacing: 6) { resultTile(s, size: 18, radius: 12); coolantTile(s, size: 18, radius: 12) }
                        } else {
                            tempTiles(s, size: 18, radius: 12)
                        }
                    }
                    .frame(height: 44)
                }
            } compactLeading: {
                Text(s.gearText).font(Race.font(18, .heavy)).foregroundStyle(Race.gearColor(s))
            } compactTrailing: {
                compactTrailing(s)
            } minimal: {
                Text(s.gearText).font(Race.font(16, .heavy)).foregroundStyle(Race.gearColor(s))
            }
            .keylineTint(s.alert != nil ? (s.alertRed == true ? Race.hot : Race.amber) : s.live ? Race.green : Race.offline)
        }
        .supplementalActivityFamilies([.small])
    }

    @ViewBuilder private func expandedTrailing(_ s: CS) -> some View {
        if s.isTrack {
            switch Timing(s) {
            case .done(let ms, _, _): Text(CS.lapText(ms)).font(Race.font(28))
            case .running(let st): LapClock(start: st, size: 30).frame(maxWidth: 120)
            case .waiting: Text("Waiting").font(Race.font(22)).opacity(0.6)
            }
        } else {
            Text(CS.temp(s.coolant)).font(Race.font(30)).foregroundStyle(Race.coolantFill(s.coolant) ?? .white)
        }
    }

    @ViewBuilder private func compactTrailing(_ s: CS) -> some View {
        if Race.hotC(s.coolant) {
            Text(CS.temp(s.coolant)).font(Race.font(15)).foregroundStyle(Race.hot)
        } else if s.isTrack {
            if s.splitNew == true, let d = s.split {
                Text(CS.deltaText(d)).font(Race.font(15)).foregroundStyle(Race.deltaFill(d))
            } else if let d = s.done {
                Text(CS.lapText(d)).font(Race.font(14)).foregroundStyle((s.doneGain ?? 0) < 0 && s.doneGain != nil ? Race.purple : .white)
                    .lineLimit(1).minimumScaleFactor(0.7)
            } else if let st = s.lapStart {
                LapClock(start: st, size: 15).frame(maxWidth: 52)
            } else {
                Text(CS.temp(s.coolant)).font(Race.font(15)).foregroundStyle(Race.coolantFill(s.coolant) ?? .white)
            }
        } else if s.tyreLow {
            Text("TYRE").font(Race.font(14)).foregroundStyle(Race.amber)
        } else {
            Text(CS.temp(s.coolant)).font(Race.font(15)).foregroundStyle(Race.coolantFill(s.coolant) ?? .white)
        }
    }
}

// MARK: - Lock Screen and CarPlay card

/// Lock Screen card; on CarPlay and Apple Watch the small version is used.
struct DashCard: View {
    @Environment(\.activityFamily) private var family
    let s: DashAttributes.ContentState
    var forced: ActivityFamily? = nil   // only for the screenshot tool

    var body: some View {
        if (forced ?? family) == .small { small } else { large }
    }

    /// The app icon's car drawing, very faint, behind the tiles.
    @ViewBuilder private var art: some View {
        if let u = Bundle.main.url(forResource: "car-art", withExtension: "jpg"), let i = UIImage(contentsOfFile: u.path) {
            Image(uiImage: i).resizable().scaledToFill().opacity(0.14)
        }
    }

    // MARK: CarPlay (240×78, 240×100 or 170×78 pt)

    private var small: some View {
        GeometryReader { g in
            let narrow = g.size.width < 200
            HStack(spacing: 5) {
                gearTile(s, size: 40, label: false, radius: 12).frame(width: narrow ? 40 : 46)
                smallBody(narrow)
            }
            .padding(5)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background { art }
    }

    @ViewBuilder private func smallBody(_ narrow: Bool) -> some View {
        if s.isTrack {
            lapTile(s, size: narrow ? 24 : 26, radius: 12, label: !narrow)
            resultTile(s, size: narrow ? 15 : 17, radius: 12).frame(width: narrow ? 58 : 74)
        } else if let a = s.alert, a.hasPrefix("TYRE") {
            // "TYRE LOW RL 24.2": corner in the label, pressure as the value
            let w = a.replacingOccurrences(of: "TYRE LOW ", with: "").split(separator: " ")
            coolantTile(s, size: 24, radius: 12)
            Tile(fill: s.alertRed == true ? Race.hot : Race.amber, radius: 12) {
                Stat(label: "\(w.first ?? "") low", value: w.count > 1 ? String(w[1]) : "–", size: 24)
            }
        } else {
            tempTiles(s, size: 24, out: !narrow, radius: 12)
        }
    }

    // MARK: Lock Screen (about 360 × 84–160 pt)

    private var large: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                gearTile(s, size: 50).frame(width: 64)
                if s.isTrack {
                    lapTile(s, size: 38)
                    resultTile(s, size: 24).frame(width: 96)
                } else if let a = s.alert, a.hasPrefix("TYRE") {
                    let w = a.replacingOccurrences(of: "TYRE LOW ", with: "").split(separator: " ")
                    coolantTile(s, size: 30)
                    Tile(fill: s.alertRed == true ? Race.hot : Race.amber) {
                        Stat(label: "\(w.first ?? "") low", value: w.count > 1 ? String(w[1]) : "–", size: 30)
                    }
                } else {
                    tempTiles(s, size: 30)
                }
            }
            .frame(height: 76)
            if s.isTrack {
                HStack(spacing: 6) {
                    Tile { Stat(label: s.stage == true ? "Last run" : "Last lap", value: CS.lapText(s.last), size: 20) }
                    Tile { Stat(label: "Best", value: s.bestText, size: 20) }
                    coolantTile(s, size: 20)
                }
                .frame(height: 50)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: s.isTrack ? .infinity : nil)  // Street is one row: let iOS make the card short
        .background { art }
    }

    private func psi(_ i: Int) -> some View {
        let v = s.tyres.flatMap { i < $0.count && $0[i] > 0 ? $0[i] : nil }
        return Text(CS.psi(v)).font(Race.font(13)).lineLimit(1).minimumScaleFactor(0.7)
    }

    /// Four tyre pressures around a small car; orange (red below 22 psi) when one is low.
    private var tyreTile: some View {
        let low = (s.tyres ?? []).filter { $0 > 0 }.min()
        let fill: Color? = {
            guard let l = low else { return nil }
            return l < 22 ? Race.hot : l < 26 ? Race.amber : nil
        }()
        // Label above, the four pressures around a small car below, all centred like the other tiles.
        return Tile(fill: fill, pad: 6) {
            VStack(spacing: 1) {
                Text(fill == nil ? "Tyres psi" : "Tyre low").font(Race.font(11, .semibold)).opacity(0.65).lineLimit(1)
                HStack(spacing: 8) {
                    VStack(alignment: .trailing, spacing: -1) { psi(0); psi(2) }
                    RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(lineWidth: 1.5).opacity(0.5).frame(width: 10, height: 24)
                    VStack(alignment: .leading, spacing: -1) { psi(1); psi(3) }
                }
            }
            .frame(maxWidth: .infinity)
        }
    }
}
