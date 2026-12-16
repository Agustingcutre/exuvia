import Foundation

/// How consciously used time is grouped for display.
public enum TimeBankBucket: String, Codable, CaseIterable, Sendable, Identifiable {
    case training, mobility, yoga, mind, outdoor, life, offline
    public var id: String { rawValue }

    public init(record: TimeIntervalRecord) {
        if let category = record.category {
            switch category {
            case .training: self = .training
            case .mobility: self = .mobility
            case .yoga: self = .yoga
            case .mind: self = .mind
            case .outdoor: self = .outdoor
            case .life: self = .life
            }
        } else {
            switch record.dimension {
            case .body: self = .mobility
            case .mind: self = .mind
            case .life: self = .life
            case .disconnect: self = .offline
            }
        }
    }

    /// Priority when intervals overlap: the more specific activity wins over the
    /// OFFLINE container, so overlapping time is attributed once.
    var priority: Int {
        switch self {
        case .offline: return 0
        default: return 1
        }
    }
}

public struct TimeBankSummary: Equatable, Sendable {
    public var window: DateInterval
    /// Union of all records — never double counted.
    public var totalSeconds: TimeInterval
    public var byBucket: [TimeBankBucket: TimeInterval]
    /// Union of OFFLINE session intervals only.
    public var offlineSeconds: TimeInterval
    /// Union of guided-activity and ritual intervals only.
    public var activitySeconds: TimeInterval
    /// Part of `activitySeconds` that happened while OFFLINE was active.
    public var activityWithOfflineSeconds: TimeInterval
    public var measuredSeconds: TimeInterval
    public var declaredSeconds: TimeInterval
    public var byDay: [DayKey: TimeInterval]
    public var activeDays: Int

    public var totalMinutes: Int { Int((totalSeconds / 60).rounded()) }
}

public enum TimeBank {
    public static func summarize(_ records: [TimeIntervalRecord], in window: DateInterval, calendar: Calendar = .current) -> TimeBankSummary {
        let clipped: [(TimeIntervalRecord, DateInterval)] = records.compactMap { record in
            IntervalMath.clip(record.interval, to: window).map { (record, $0) }
        }

        // Sweep elementary pieces between all boundaries, assigning each piece to
        // the highest-priority record covering it.
        var boundaries = Set<Date>()
        for (_, interval) in clipped { boundaries.insert(interval.start); boundaries.insert(interval.end) }
        let points = boundaries.sorted()

        var byBucket: [TimeBankBucket: TimeInterval] = [:]
        var measured: TimeInterval = 0
        var declared: TimeInterval = 0
        var total: TimeInterval = 0
        var byDay: [DayKey: TimeInterval] = [:]

        if points.count > 1 {
            for i in 0..<(points.count - 1) {
                let piece = DateInterval(start: points[i], end: points[i + 1])
                guard piece.duration > 0 else { continue }
                let covering = clipped.filter { $0.1.start <= piece.start && $0.1.end >= piece.end }
                guard let winner = covering.max(by: { lhs, rhs in
                    let l = TimeBankBucket(record: lhs.0), r = TimeBankBucket(record: rhs.0)
                    if l.priority != r.priority { return l.priority < r.priority }
                    // Prefer measured over declared, then earlier start for stability.
                    if lhs.0.source != rhs.0.source { return lhs.0.source != .measured }
                    return lhs.0.start > rhs.0.start
                }) else { continue }
                let bucket = TimeBankBucket(record: winner.0)
                byBucket[bucket, default: 0] += piece.duration
                total += piece.duration
                if winner.0.source == .measured { measured += piece.duration } else { declared += piece.duration }
                for (day, part) in IntervalMath.splitByDay(piece, calendar: calendar) {
                    byDay[day, default: 0] += part.duration
                }
            }
        }

        let offlineIntervals = clipped.filter { $0.0.origin == .offline }.map(\.1)
        let activityIntervals = clipped.filter { $0.0.origin != .offline }.map(\.1)
        let offlineUnion = IntervalMath.union(offlineIntervals)
        let activityUnion = IntervalMath.union(activityIntervals)
        var overlap: TimeInterval = 0
        for a in activityUnion {
            for o in offlineUnion {
                if let shared = IntervalMath.clip(a, to: o) { overlap += shared.duration }
            }
        }

        return TimeBankSummary(
            window: window,
            totalSeconds: total,
            byBucket: byBucket,
            offlineSeconds: offlineUnion.reduce(0) { $0 + $1.duration },
            activitySeconds: activityUnion.reduce(0) { $0 + $1.duration },
            activityWithOfflineSeconds: overlap,
            measuredSeconds: measured,
            declaredSeconds: declared,
            byDay: byDay,
            activeDays: byDay.values.filter { $0 >= 60 }.count
        )
    }

    public static func week(containing date: Date, calendar: Calendar = .current) -> DateInterval {
        let start = DayKey(date, calendar: calendar).startOfWeek(calendar: calendar)
        let end = start.adding(days: 7, calendar: calendar)
        return DateInterval(start: start.startDate(calendar: calendar), end: end.startDate(calendar: calendar))
    }

    public static func month(containing date: Date, calendar: Calendar = .current) -> DateInterval {
        calendar.dateInterval(of: .month, for: date) ?? DateInterval(start: date, duration: 30 * 86_400)
    }

    public static func day(containing date: Date, calendar: Calendar = .current) -> DateInterval {
        DayKey(date, calendar: calendar).interval(calendar: calendar)
    }
}

/// Screen-time arithmetic for onboarding's "The Reality" and for estimates.
public enum ScreenTimeMath {
    public static func weeklyHours(dailyMinutes: Int) -> Double { Double(dailyMinutes) * 7 / 60 }
    public static func yearlyHours(dailyMinutes: Int) -> Double { Double(dailyMinutes) * 365 / 60 }
    public static func yearlyDays(dailyMinutes: Int) -> Double { yearlyHours(dailyMinutes: dailyMinutes) / 24 }
    /// Years of waking life over a span, assuming 16 waking hours a day.
    public static func wakingYears(dailyMinutes: Int, overYears years: Int) -> Double {
        (Double(dailyMinutes) / 60 * 365 * Double(years)) / (16 * 365)
    }

    /// Estimated reduction derived from the user's own declared check-ins.
    /// Returns nil until there is a baseline and at least one later check-in.
    public static func estimatedDailyReduction(baseline: Int?, checkIns: [ScreenTimeCheckIn]) -> Int? {
        guard let baseline, let latest = checkIns.max(by: { $0.at < $1.at }) else { return nil }
        return baseline - latest.dailyMinutes
    }
}

/// A user-declared snapshot of their screen time (e.g. read from iOS Settings).
public struct ScreenTimeCheckIn: Codable, Hashable, Sendable {
    public var dailyMinutes: Int
    public var at: Date
    public init(dailyMinutes: Int, at: Date) {
        self.dailyMinutes = max(0, min(24 * 60, dailyMinutes))
        self.at = at
    }
}
