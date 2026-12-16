import Foundation

/// Interval arithmetic used by Time Bank so that overlapping records are never
/// counted twice. A 20-minute yoga session performed while OFFLINE is active is
/// ONE interval with two attributes, not 40 minutes.
public enum IntervalMath {
    /// Merges overlapping or touching intervals into a sorted, disjoint set.
    public static func union(_ intervals: [DateInterval]) -> [DateInterval] {
        let sorted = intervals.filter { $0.duration > 0 }.sorted { $0.start < $1.start }
        var result: [DateInterval] = []
        for interval in sorted {
            if let last = result.last, interval.start <= last.end {
                let merged = DateInterval(start: last.start, end: max(last.end, interval.end))
                result[result.count - 1] = merged
            } else {
                result.append(interval)
            }
        }
        return result
    }

    /// Total covered seconds without double counting.
    public static func coveredDuration(_ intervals: [DateInterval]) -> TimeInterval {
        union(intervals).reduce(0) { $0 + $1.duration }
    }

    /// The part of `interval` inside `window`, if any.
    public static func clip(_ interval: DateInterval, to window: DateInterval) -> DateInterval? {
        let start = max(interval.start, window.start)
        let end = min(interval.end, window.end)
        guard end > start else { return nil }
        return DateInterval(start: start, end: end)
    }

    /// Splits an interval at local midnights so each piece belongs to exactly one day.
    public static func splitByDay(_ interval: DateInterval, calendar: Calendar = .current) -> [(DayKey, DateInterval)] {
        var pieces: [(DayKey, DateInterval)] = []
        var cursor = interval.start
        var guardCount = 0
        while cursor < interval.end && guardCount < 400 {
            let day = DayKey(cursor, calendar: calendar)
            let dayEnd = day.interval(calendar: calendar).end
            let end = min(dayEnd, interval.end)
            if end > cursor { pieces.append((day, DateInterval(start: cursor, end: end))) }
            cursor = end
            guardCount += 1
        }
        return pieces
    }
}
