import Foundation

/// When the widget should redraw on its own (WidgetKit asks for a list of moments in advance).
public enum TimelinePlan {
    public static let step: TimeInterval = 15 * 60
    public static let horizon: TimeInterval = Freshness.veryStaleAfter + step

    /// Now; every 15 minutes up to just past the 6-hour "very stale" point; one second after each
    /// reset in that span (so the row switches to "No new numbers since…"); and each local midnight in that
    /// span (so "today" and "tomorrow" stay right). Sorted, no duplicates.
    public static func dates(for snapshot: UsageSnapshot?, now: Date, timeZone: TimeZone = .autoupdatingCurrent) -> [Date] {
        var out: [Date] = [now]
        var t = now.addingTimeInterval(step)
        let end = now.addingTimeInterval(horizon)
        while t <= end { out.append(t); t.addTimeInterval(step) }
        if let snapshot {
            for l in snapshot.limits {
                if let r = l.resetsAt, r > now { out.append(r.addingTimeInterval(1)) }
            }
            // At 30 minutes a tool gets its own "As of" time next to fresher ones; at 6 hours its bars dim.
            for age in [Freshness.staleAfter, Freshness.veryStaleAfter] {
                let d = snapshot.updatedAt.addingTimeInterval(age)
                if d > now { out.append(d) }
            }
        }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        var day = cal.startOfDay(for: now)
        for _ in 0..<2 {
            guard let next = cal.date(byAdding: .day, value: 1, to: day) else { break }
            day = cal.startOfDay(for: next)
            if day > now && day <= end { out.append(day) }
        }
        // Nothing past the horizon: at the last entry WidgetKit asks for a fresh timeline, so no
        // text ("today", "as of") can sit on screen for days waiting for a far-off reset.
        return Array(Set(out.filter { $0 <= end })).sorted()
    }

    /// The same, for several tools: every moment any of them needs.
    public static func dates(for snapshots: [UsageSnapshot], now: Date, timeZone: TimeZone = .autoupdatingCurrent) -> [Date] {
        if snapshots.isEmpty { return dates(for: nil, now: now, timeZone: timeZone) }
        return Array(Set(snapshots.flatMap { dates(for: $0, now: now, timeZone: timeZone) })).sorted()
    }
}
