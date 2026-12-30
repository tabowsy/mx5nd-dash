import ActivityKit
import SwiftUI
import UIKit
import WidgetKit

// 2.0 Live Activity. It follows the app's mode:
// Track: gear, the lap clock (drawn by the system, so it runs without updates), the last split against the best,
//        last/best lap and coolant; for 30 s after the line the lap time (purple for a new best).
// Street: gear and coolant/outside/intake; the Lock Screen adds the four tyre pressures and the trip.
// A red banner for hot coolant or intake, amber (Street) for a low tyre. No rpm or speed: iOS slows the updates.

private enum Race {
    static let green = Color(red: 0.0, green: 0.910, blue: 0.353)        // #00e85a
    static let amber = Color(red: 1.0, green: 0.769, blue: 0.0)          // #ffc400
    static let hot = Color(red: 1.0, green: 0.176, blue: 0.125)          // #ff2d20
    static let cold = Color(red: 0.239, green: 0.545, blue: 1.0)         // #3d8bff
    static let purple = Color(red: 0.482, green: 0.176, blue: 1.0)       // #7b2dff
    static let sub = Color.white.opacity(0.6)
    static let offline = Color(red: 0.424, green: 0.447, blue: 0.486)
    static let chip = Color.white.opacity(0.12)

    static func font(_ size: CGFloat, _ weight: Font.Weight = .heavy) -> Font {
        .system(size: size, weight: weight).width(.condensed).monospacedDigit()
    }
    static func hotC(_ c: Int?) -> Bool { (c ?? 0) >= 110 }
    static func warmC(_ c: Int?) -> Bool { (c ?? 0) >= 105 }
    static func coldC(_ c: Int?) -> Bool { c.map { $0 < 60 } ?? false }
    static func tempColor(_ c: Int?) -> Color { hotC(c) ? hot : warmC(c) ? amber : coldC(c) ? cold : .white }
    static func gearColor(_ s: DashAttributes.ContentState) -> Color {
        guard s.live else { return offline }
        if let r = s.rpm, r >= 6700 { return hot }
        return green
    }
    static func psiColor(_ p: Double?) -> Color {
        guard let p, p > 0 else { return .white }
        return p < 22 ? hot : p < 26 ? amber : .white
    }
    static func deltaColor(_ d: Int?) -> Color { (d ?? 0) < 0 ? green : amber }
}

typealias CS = DashAttributes.ContentState

/// The lap clock. The system counts it by itself, so it runs smoothly although the card updates rarely.
private struct LapClock: View {
    let start: Date
    var size: CGFloat
    var body: some View {
        Text(timerInterval: start...start.addingTimeInterval(4 * 3600), countsDown: false, showsHours: false)
            .font(Race.font(size))
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }
}

/// Small rounded tag, e.g. "S2 −0.21" or "NEW BEST".
private struct Chip: View {
    let text: String
    let fg: Color
    let bg: Color
    var size: CGFloat = 13
    var body: some View {
        Text(text)
            .font(Race.font(size))
            .foregroundStyle(fg)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(bg, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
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

private func doneChip(_ gain: Int?, size: CGFloat) -> Chip {
    guard let g = gain else { return Chip(text: "FIRST", fg: .white, bg: Race.chip, size: size) }
    return g < 0 ? Chip(text: "NEW BEST", fg: .white, bg: Race.purple, size: size) : Chip(text: CS.deltaText(g), fg: .black, bg: Race.amber, size: size)
}

private func splitChip(_ s: CS, size: CGFloat) -> Chip? {
    guard let d = s.split else { return nil }
    return Chip(text: "S\(s.splitNo ?? 1) \(CS.deltaText(d))", fg: .black, bg: Race.deltaColor(d), size: size)
}

private func gearView(_ s: CS, size: CGFloat, label: Bool) -> some View {
    VStack(spacing: 0) {
        if label { Text("GEAR").font(Race.font(10, .bold)).tracking(0.8).foregroundStyle(Race.sub) }
        Text(s.gearText)
            .font(Race.font(size))
            .foregroundStyle(Race.gearColor(s))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }
}

private func stat(_ k: String, _ v: String, color: Color = .white, size: CGFloat, labelSize: CGFloat = 10) -> some View {
    VStack(spacing: 1) {
        Text(k).font(Race.font(labelSize, .bold)).tracking(0.6).foregroundStyle(color == .white ? Race.sub : color)
            .lineLimit(1).minimumScaleFactor(0.6)
        Text(v).font(Race.font(size)).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.6)
    }
    .frame(maxWidth: .infinity)
}

private func banner(_ s: CS, size: CGFloat) -> some View {
    Text(s.alert ?? "")
        .font(Race.font(size))
        .tracking(0.6)
        .foregroundStyle(s.alertRed == true ? .white : .black)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 3)
        .background(s.alertRed == true ? Race.hot : Race.amber, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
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
                    gearView(s, size: 40, label: false).frame(width: 52)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    trailingBig(s).frame(height: 46)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 4) {
                        if s.alert != nil { banner(s, size: 13) }
                        if s.isTrack { DashCard.trackRow(s, size: 18) } else { DashCard.tempRow(s, size: 20) }
                    }
                }
            } compactLeading: {
                Text(s.gearText).font(Race.font(18)).foregroundStyle(Race.gearColor(s))
            } compactTrailing: {
                compactTrailing(s)
            } minimal: {
                Text(s.gearText).font(Race.font(16)).foregroundStyle(Race.gearColor(s))
            }
            .keylineTint(s.alert != nil ? (s.alertRed == true ? Race.hot : Race.amber) : s.live ? Race.green : Race.offline)
        }
        .supplementalActivityFamilies([.small])
    }

    @ViewBuilder private func trailingBig(_ s: CS) -> some View {
        if s.isTrack {
            switch Timing(s) {
            case .done(let ms, let gain, _):
                VStack(alignment: .trailing, spacing: 2) { Text(CS.lapText(ms)).font(Race.font(28)); doneChip(gain, size: 11) }
            case .running(let st):
                VStack(alignment: .trailing, spacing: 2) { LapClock(start: st, size: 30); if let c = splitChip(s, size: 11) { c } }
            case .waiting:
                Text("WAITING").font(Race.font(24)).foregroundStyle(Race.sub)
            }
        } else {
            stat("COOLANT", CS.temp(s.coolant), color: Race.tempColor(s.coolant), size: 30)
        }
    }

    @ViewBuilder private func compactTrailing(_ s: CS) -> some View {
        if Race.hotC(s.coolant) {
            Text(CS.temp(s.coolant)).font(Race.font(15)).foregroundStyle(Race.hot)
        } else if s.isTrack {
            if s.splitNew == true, let d = s.split {
                Text(CS.deltaText(d)).font(Race.font(15)).foregroundStyle(Race.deltaColor(d))
            } else if let d = s.done {
                Text(CS.lapText(d)).font(Race.font(14)).foregroundStyle((s.doneGain ?? 0) < 0 && s.doneGain != nil ? Race.purple : .white)
                    .lineLimit(1).minimumScaleFactor(0.7)
            } else if let st = s.lapStart {
                LapClock(start: st, size: 15).frame(maxWidth: 52)
            } else {
                Text(CS.temp(s.coolant)).font(Race.font(15)).foregroundStyle(Race.tempColor(s.coolant))
            }
        } else if s.tyreLow {
            Text("TYRE").font(Race.font(14)).foregroundStyle(Race.amber)
        } else {
            Text(CS.temp(s.coolant)).font(Race.font(15)).foregroundStyle(Race.tempColor(s.coolant))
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

    /// The app icon's car drawing, very faint, behind the numbers.
    @ViewBuilder private var art: some View {
        if let u = Bundle.main.url(forResource: "car-art", withExtension: "jpg"), let i = UIImage(contentsOfFile: u.path) {
            Image(uiImage: i).resizable().scaledToFill().opacity(0.18)
        }
    }

    // MARK: CarPlay (240×78, 240×100 or 170×78 pt), no background of its own

    private var small: some View {
        GeometryReader { g in
            let narrow = g.size.width < 200
            HStack(spacing: 8) {
                gearView(s, size: 52, label: false).frame(width: 38)
                if s.isTrack { smallTrack(narrow) } else { smallStreet(narrow) }
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background { art }
    }

    @ViewBuilder private func smallTrack(_ narrow: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            if Race.hotC(s.coolant) {
                Chip(text: "COOLANT \(CS.temp(s.coolant))", fg: .white, bg: Race.hot, size: 12)
            } else if !narrow {
                Text(head).font(Race.font(10, .bold)).tracking(0.6).foregroundStyle(Race.sub).lineLimit(1)
            }
            switch Timing(s) {
            case .done(let ms, let gain, _):
                Text(CS.lapText(ms)).font(Race.font(30)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
                doneChip(gain, size: 12)
            case .running(let st):
                LapClock(start: st, size: 32)
                HStack(spacing: 6) {
                    if let c = splitChip(s, size: 12) { c }
                    if !narrow { Text("BEST \(s.bestText)").font(Race.font(11, .bold)).foregroundStyle(Race.sub).lineLimit(1).minimumScaleFactor(0.6) }
                }
            case .waiting:
                Text("WAITING").font(Race.font(26)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
                Text("BEST \(s.bestText)").font(Race.font(11, .bold)).foregroundStyle(Race.sub).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func smallStreet(_ narrow: Bool) -> some View {
        if let a = s.alert, a.hasPrefix("TYRE") {
            // a low tyre takes the place of OUT and INTAKE
            VStack(spacing: 1) {
                Text("TYRE LOW").font(Race.font(10, .bold)).tracking(0.6).foregroundStyle(s.alertRed == true ? Race.hot : Race.amber)
                Text(a.replacingOccurrences(of: "TYRE LOW ", with: "")).font(Race.font(22)).foregroundStyle(s.alertRed == true ? Race.hot : Race.amber)
                    .lineLimit(1).minimumScaleFactor(0.6)
            }
            .frame(maxWidth: .infinity)
            stat("COOLANT", CS.temp(s.coolant), color: Race.tempColor(s.coolant), size: 30, labelSize: 8)
        } else {
            stat("COOLANT", CS.temp(s.coolant), color: Race.tempColor(s.coolant), size: 30, labelSize: 8)
            if !narrow { stat("OUT", CS.temp(s.ambient), size: 30, labelSize: 8) }
            stat("INTAKE", CS.temp(s.intake), color: (s.intake ?? 0) >= 60 ? Race.hot : .white, size: 30, labelSize: 8)
        }
    }

    private var head: String {
        let t = (s.track ?? "TRACK").uppercased()
        return s.lap.map { "\(t) · \(s.lapWord) \($0)" } ?? t
    }

    // MARK: Lock Screen (about 360 × 84–160 pt)

    private var large: some View {
        VStack(spacing: 6) {
            if s.alert != nil { banner(s, size: 14) }
            HStack(spacing: 14) {
                gearView(s, size: s.alert != nil ? 50 : 60, label: s.alert == nil).frame(width: 58)
                if s.isTrack { largeTrack } else { Self.tempRow(s, size: 40) }
            }
            if s.isTrack { Self.trackRow(s, size: 20) } else { streetRow }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { art }
    }

    private var largeTrack: some View {
        VStack(alignment: .leading, spacing: 2) {
            switch Timing(s) {
            case .done(let ms, let gain, let lap):
                Text("\(s.lapWord) \(lap.map(String.init) ?? "") DONE").font(Race.font(11, .bold)).tracking(0.6).foregroundStyle(Race.sub)
                HStack(spacing: 8) {
                    Text(CS.lapText(ms)).font(Race.font(44)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
                    Spacer(minLength: 0)
                    VStack(alignment: .trailing, spacing: 2) {
                        doneChip(gain, size: 14)
                        if let g = gain, g < 0 { Text("WAS \(CS.lapText(ms - g))").font(Race.font(11, .bold)).foregroundStyle(Race.sub) }
                    }
                }
            case .running(let st):
                Text(head).font(Race.font(11, .bold)).tracking(0.6).foregroundStyle(Race.sub).lineLimit(1)
                HStack(spacing: 8) {
                    LapClock(start: st, size: 46)
                    Spacer(minLength: 0)
                    if let c = splitChip(s, size: 16) { c }
                }
            case .waiting:
                Text((s.track ?? "NO TRACK").uppercased()).font(Race.font(11, .bold)).tracking(0.6).foregroundStyle(Race.sub).lineLimit(1)
                Text("WAITING").font(Race.font(40)).foregroundStyle(.white)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    static func trackRow(_ s: CS, size: CGFloat) -> some View {
        HStack(spacing: 6) {
            stat(s.stage == true ? "LAST RUN" : "LAST LAP", CS.lapText(s.last), size: size)
            stat("BEST", s.bestText, size: size)
            stat("COOLANT", CS.temp(s.coolant), color: Race.tempColor(s.coolant), size: size)
        }
    }

    static func tempRow(_ s: CS, size: CGFloat) -> some View {
        HStack(spacing: 6) {
            stat(Race.coldC(s.coolant) ? "WARM-UP" : "COOLANT", CS.temp(s.coolant), color: Race.tempColor(s.coolant), size: size)
            stat("OUT", CS.temp(s.ambient), size: size)
            stat("INTAKE", CS.temp(s.intake), color: (s.intake ?? 0) >= 60 ? Race.hot : (s.intake ?? 0) >= 50 ? Race.amber : .white, size: size)
        }
    }

    private func p(_ i: Int) -> some View {
        let v = s.tyres.flatMap { i < $0.count && $0[i] > 0 ? $0[i] : nil }
        return Text(CS.psi(v)).font(Race.font(17)).foregroundStyle(Race.psiColor(v)).lineLimit(1).frame(width: 40)
    }

    /// Four tyre pressures around a small car, then the trip.
    private var streetRow: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                VStack(spacing: 2) { p(0); p(2) }
                RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Color.white.opacity(0.45), lineWidth: 1.5).frame(width: 14, height: 34)
                VStack(spacing: 2) { p(1); p(3) }
            }
            Text("PSI").font(Race.font(10, .bold)).foregroundStyle(Race.sub)
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 0) {
                Text("TRIP KM").font(Race.font(10, .bold)).tracking(0.6).foregroundStyle(Race.sub)
                Text(s.trip.map { String(format: "%.1f", $0) } ?? "–").font(Race.font(24)).foregroundStyle(.white)
            }
        }
    }
}
