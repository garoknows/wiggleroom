import WiggleroomCore
import SwiftUI

/// How bold the squiggle is and how deep its two bends are. Three were drawn to pick
/// from (Dec 11, 2026); `chosen` is the one the app is built with.
public struct SquiggleStyle: Equatable, Sendable {
    /// "A", "B" or "C": the name on the variant renders.
    public var name: String
    /// The stroke's width, as a part of the squiggle's full height.
    public var weight: CGFloat
    /// How far each bend swings from the center line, as a part of the full height.
    public var bend: CGFloat

    public init(name: String, weight: CGFloat, bend: CGFloat) {
        self.name = name
        self.weight = weight
        self.bend = bend
    }

    public static let a = SquiggleStyle(name: "A", weight: 0.16, bend: 0.15)
    public static let b = SquiggleStyle(name: "B", weight: 0.20, bend: 0.19)
    public static let c = SquiggleStyle(name: "C", weight: 0.13, bend: 0.11)
    public static let variants = [a, b, c]
    public static let chosen = a

    /// Width divided by height of the drawn squiggle, stroke included.
    public var aspect: CGFloat { 2 * bend + weight }
}

/// The Wiggleroom squiggle: one bold line with round ends and two gentle bends, like a soft S
/// standing up. One set of numbers for the app icon, the menu bar picture, the mark inside the
/// app and the site icon (`site/icon.svg` is written from `svg`, and a test compares them).
public enum Squiggle {
    /// The seven points of the center line, top to bottom, in a space where y grows downward:
    /// the top end, two control points, the middle, two control points, the bottom end.
    /// The upper bend swings left and the lower one right. Each half is one curve that follows
    /// half a sine wave, so the bends are even and there are exactly two of them.
    public static func points(in rect: CGRect, style: SquiggleStyle) -> [CGPoint] {
        // The largest squiggle of this style that fits the rectangle, centered in it.
        let h = min(rect.height, rect.width / style.aspect)
        let w = style.weight * h
        let top = rect.midY - h / 2 + w / 2      // the round ends reach half a stroke further
        let run = h - w
        let x = rect.midX
        let swing = style.bend * h * 4 / 3        // control points at 4/3 of the bend put the curve's peak at the bend
        let near = 4 / (3 * CGFloat.pi) * (run / 2)
        let far = run / 2 - near
        return [
            CGPoint(x: x, y: top),
            CGPoint(x: x - swing, y: top + near), CGPoint(x: x - swing, y: top + far),
            CGPoint(x: x, y: top + run / 2),
            CGPoint(x: x + swing, y: top + run / 2 + near), CGPoint(x: x + swing, y: top + run / 2 + far),
            CGPoint(x: x, y: top + run),
        ]
    }

    /// The stroke's width for a squiggle drawn in `rect`.
    public static func lineWidth(in rect: CGRect, style: SquiggleStyle) -> CGFloat {
        style.weight * min(rect.height, rect.width / style.aspect)
    }

    /// The center line as a path (y grows downward). Stroke it with round ends.
    public static func centerLine(in rect: CGRect, style: SquiggleStyle) -> CGPath {
        let p = points(in: rect, style: style)
        let path = CGMutablePath()
        path.move(to: p[0])
        path.addCurve(to: p[3], control1: p[1], control2: p[2])
        path.addCurve(to: p[6], control1: p[4], control2: p[5])
        return path
    }

    /// The same line as an SVG path element, with one decimal place.
    public static func svg(in rect: CGRect, style: SquiggleStyle, color: String) -> String {
        func n(_ v: CGFloat) -> String { String(format: "%.1f", Double(v)) }
        let p = points(in: rect, style: style).map { "\(n($0.x)) \(n($0.y))" }
        return "<path d=\"M\(p[0]) C\(p[1]) \(p[2]) \(p[3]) C\(p[4]) \(p[5]) \(p[6])\" fill=\"none\" stroke=\"\(color)\" stroke-width=\"\(n(lineWidth(in: rect, style: style)))\" stroke-linecap=\"round\"/>"
    }
}

/// The squiggle as a SwiftUI shape, already stroked: fill it with a color.
public struct SquiggleShape: Shape {
    let style: SquiggleStyle

    public init(style: SquiggleStyle = .chosen) { self.style = style }

    public func path(in rect: CGRect) -> Path {
        Path(Squiggle.centerLine(in: rect, style: style))
            .strokedPath(StrokeStyle(lineWidth: Squiggle.lineWidth(in: rect, style: style), lineCap: .round, lineJoin: .round))
    }
}

/// The Wiggleroom mark (0.3.0): the squiggle, in black and white only.
/// - `icon`: the app icon. A white squiggle on a black rounded square, on Apple's macOS icon
///   grid (the tile is 824 of 1024, centered).
/// - `tile`: the same tile filling its frame, where a picture stands for the app's icon.
/// - `plain`: just the squiggle, in the text color: black in light mode, white in dark mode.
public struct WiggleroomMark: View {
    public enum Form: Sendable { case icon, tile, plain }

    /// The squiggle's height as a part of the tile's side.
    public static let heightInTile: CGFloat = 0.62

    let form: Form
    let style: SquiggleStyle

    public init(_ form: Form = .plain, style: SquiggleStyle = .chosen) {
        self.form = form
        self.style = style
    }

    public var body: some View {
        Group {
            if form == .plain {
                SquiggleShape(style: style).fill(.primary)
                    .aspectRatio(style.aspect, contentMode: .fit)
            } else {
                GeometryReader { geo in
                    let s = min(geo.size.width, geo.size.height)
                    let tile = form == .icon ? s * 824 / 1024 : s
                    ZStack {
                        RoundedRectangle(cornerRadius: tile * 185.4 / 824, style: .continuous)
                            .fill(Color.black)
                            .frame(width: tile, height: tile)
                            .shadow(color: .black.opacity(form == .icon ? 0.3 : 0), radius: s * 10 / 1024, y: s * 6 / 1024)
                        SquiggleShape(style: style).fill(Color.white)
                            .frame(width: tile, height: tile * Self.heightInTile)
                    }
                    .frame(width: s, height: s)
                }
                .aspectRatio(1, contentMode: .fit)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Invented numbers for previews, pictures and the widget gallery. Never real data.
public enum SampleData {
    /// "Current session 23%, resets in 3 hr 12 min; this week 41%, resets Monday 1:00 AM",
    /// relative to `now` in `timeZone`.
    public static func snapshot(now: Date, timeZone: TimeZone = .autoupdatingCurrent,
                                session: Double = 23, week: Double = 41, age: TimeInterval = 0) -> UsageSnapshot {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        // Next Monday 1:00 AM (local), at least a day away.
        var monday = cal.nextDate(after: now.addingTimeInterval(86400), matching: DateComponents(hour: 1, minute: 0, weekday: 2),
                                  matchingPolicy: .nextTime) ?? now.addingTimeInterval(4 * 86400)
        if monday.timeIntervalSince(now) > 7 * 86400 { monday.addTimeInterval(-7 * 86400) }
        return UsageSnapshot(updatedAt: now.addingTimeInterval(-age), limits: [
            LimitWindow(id: LimitKind.session, usedPercent: session, resetsAt: now.addingTimeInterval(3 * 3600 + 12 * 60)),
            LimitWindow(id: LimitKind.weekly, usedPercent: week, resetsAt: monday),
        ])
    }
}
