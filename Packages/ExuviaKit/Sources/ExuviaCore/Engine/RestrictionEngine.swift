import Foundation

// MARK: - Reasons

/// Why the user's chosen apps are shielded right now.
///
/// Apps can be restricted for several reasons at once (an OFFLINE session, a
/// guided activity, a recurring schedule). On iOS each reason owns its own
/// named `ManagedSettingsStore`; the system shields the union of all stores, so
/// ending one reason clears only its store and never lifts another.
public struct RestrictionReason: Hashable, Sendable, Codable, CustomStringConvertible {
    public enum Kind: String, Codable, Sendable {
        /// A manual OFFLINE session or one started automatically for an activity.
        case session
        /// A recurring schedule (for example SLEEP every night at 22:30).
        case schedule
        /// A daily usage limit that was reached today. Applied by the
        /// DeviceActivity monitor extension when iOS reports the threshold;
        /// lifted at the start of the next day.
        case limit
    }

    public var kind: Kind
    public var ownerId: UUID

    public init(kind: Kind, ownerId: UUID) {
        self.kind = kind
        self.ownerId = ownerId
    }

    public static func session(_ id: UUID) -> RestrictionReason { .init(kind: .session, ownerId: id) }
    public static func schedule(_ id: UUID) -> RestrictionReason { .init(kind: .schedule, ownerId: id) }
    public static func limit(_ id: UUID) -> RestrictionReason { .init(kind: .limit, ownerId: id) }

    static let prefix = "exuvia"

    /// Name of the ManagedSettingsStore (and DeviceActivity prefix) for this reason.
    public var storeName: String { "\(Self.prefix).\(kind.rawValue).\(ownerId.uuidString.lowercased())" }

    /// Parses a store name or a DeviceActivity name. Activity names may carry a
    /// suffix (`exuvia.schedule.<id>.<weekday>`), which is ignored.
    public init?(name: String) {
        let parts = name.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count >= 3, parts[0] == Self.prefix,
              let kind = Kind(rawValue: String(parts[1])),
              let id = UUID(uuidString: String(parts[2])) else { return nil }
        self.init(kind: kind, ownerId: id)
    }

    public var description: String { storeName }
}

// MARK: - Recurring schedules

/// A wall-clock time of day. Stored as hour and minute, never as a Date, so a
/// schedule means the same local time after travel or a DST change.
public struct ClockTime: Codable, Hashable, Comparable, Sendable {
    public var hour: Int
    public var minute: Int

    public init(hour: Int, minute: Int) {
        let total = ((hour * 60 + minute) % 1440 + 1440) % 1440
        self.hour = total / 60
        self.minute = total % 60
    }

    public init(minutesOfDay: Int) { self.init(hour: 0, minute: minutesOfDay) }

    public var minutesOfDay: Int { hour * 60 + minute }
    public func adding(minutes: Int) -> ClockTime { ClockTime(minutesOfDay: minutesOfDay + minutes) }
    public static func < (a: ClockTime, b: ClockTime) -> Bool { a.minutesOfDay < b.minutesOfDay }
}

/// A recurring restriction window: "every weekday 09:00–12:00", "every night
/// 22:30–07:00". Windows that end at or before their start cross midnight.
public struct RestrictionSchedule: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var mode: OfflineModeKind
    /// Calendar weekdays on which the window *starts* (1 = Sunday … 7 = Saturday).
    public var weekdays: Set<Int>
    public var start: ClockTime
    public var end: ClockTime
    public var isEnabled: Bool
    public var createdAt: Date

    public init(id: UUID = UUID(), name: String, mode: OfflineModeKind, weekdays: Set<Int>, start: ClockTime, end: ClockTime, isEnabled: Bool = true, createdAt: Date) {
        self.id = id
        self.name = String(name.prefix(60))
        self.mode = mode
        self.weekdays = weekdays.filter { (1...7).contains($0) }
        self.start = start
        self.end = end
        self.isEnabled = isEnabled
        self.createdAt = createdAt
    }

    public var crossesMidnight: Bool { end <= start }

    /// Planned length of one window in minutes (wall clock, before DST effects).
    public var durationMinutes: Int {
        let d = end.minutesOfDay - start.minutesOfDay
        return d > 0 ? d : d + 1440
    }

    public var everyDay: Bool { weekdays.count == 7 }
    public var reason: RestrictionReason { .schedule(id) }
}

public enum RestrictionScheduleError: Error, Equatable {
    case noWeekdays
    case tooShort
    case tooMany
}

/// Pure rules for recurring schedules. Shared by the app (to show state and to
/// reconcile) and documented for the DeviceActivity monitor extension.
public enum RestrictionScheduleEngine {
    /// DeviceActivity intervals shorter than 15 minutes are rejected by the system.
    public static let minimumMinutes = 15
    /// The system limits how many activities one app can monitor. A daily
    /// schedule uses one; a weekday schedule uses one per selected day. One slot
    /// is always kept for the OFFLINE session that may be running.
    public static let maximumMonitors = 19

    public static func monitorCount(_ schedule: RestrictionSchedule) -> Int {
        schedule.isEnabled ? (schedule.everyDay ? 1 : schedule.weekdays.count) : 0
    }

    /// Monitors used by everything except `excluding` (schedules and daily limits share the budget).
    public static func monitorsInUse(schedules: [RestrictionSchedule], limits: [AppUsageLimit], excluding id: UUID? = nil) -> Int {
        schedules.filter { $0.id != id }.map(monitorCount).reduce(0, +)
            + limits.filter { $0.id != id }.map(UsageLimitEngine.monitorCount).reduce(0, +)
    }

    public static func validate(_ schedule: RestrictionSchedule, among others: [RestrictionSchedule], limits: [AppUsageLimit] = []) throws {
        guard !schedule.weekdays.isEmpty else { throw RestrictionScheduleError.noWeekdays }
        guard schedule.durationMinutes >= minimumMinutes else { throw RestrictionScheduleError.tooShort }
        let rest = monitorsInUse(schedules: others, limits: limits, excluding: schedule.id)
        guard rest + monitorCount(schedule) <= maximumMonitors else { throw RestrictionScheduleError.tooMany }
    }

    /// The window that starts on the calendar day containing `day`, if the
    /// schedule runs that weekday. DST: a start time that does not exist that
    /// day moves to the next valid time; the end keeps its wall-clock time.
    public static func window(of schedule: RestrictionSchedule, startingOn day: Date, calendar: Calendar) -> DateInterval? {
        let startOfDay = calendar.startOfDay(for: day)
        guard schedule.weekdays.contains(calendar.component(.weekday, from: startOfDay)) else { return nil }
        guard let start = calendar.date(bySettingHour: schedule.start.hour, minute: schedule.start.minute, second: 0, of: startOfDay) else { return nil }
        let endDay = schedule.crossesMidnight ? (calendar.date(byAdding: .day, value: 1, to: startOfDay) ?? startOfDay) : startOfDay
        guard let end = calendar.date(bySettingHour: schedule.end.hour, minute: schedule.end.minute, second: 0, of: endDay), end > start else { return nil }
        return DateInterval(start: start, end: end)
    }

    /// The window containing `date`, if any (checks today's and yesterday's start).
    public static func activeWindow(of schedule: RestrictionSchedule, at date: Date, calendar: Calendar) -> DateInterval? {
        guard schedule.isEnabled else { return nil }
        for offset in [0, -1] {
            guard let day = calendar.date(byAdding: .day, value: offset, to: date),
                  let w = window(of: schedule, startingOn: day, calendar: calendar) else { continue }
            if w.start <= date && date < w.end { return w }
        }
        return nil
    }

    /// The next window that starts after `date` (within two weeks).
    public static func nextWindow(of schedule: RestrictionSchedule, after date: Date, calendar: Calendar) -> DateInterval? {
        guard schedule.isEnabled else { return nil }
        for offset in 0...14 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: date),
                  let w = window(of: schedule, startingOn: day, calendar: calendar) else { continue }
            if w.start > date { return w }
        }
        return nil
    }
}

// MARK: - Reconciliation

/// Decides which restriction reasons must be in force, from the single source
/// of truth (`AppState`). The platform layer compares this with what it last
/// applied and clears anything else, so no shield can outlive its reason
/// (abandoned sessions, crashes, restarts, deleted schedules).
public enum RestrictionEngine {
    /// Reasons that should be shielding apps at `now`, each with the time it ends.
    ///
    /// - A session counts only while active, enforced and before its planned end.
    /// - A schedule counts while one of its windows contains `now`.
    /// - Nothing counts without Screen Time authorization: the app never claims
    ///   a block it cannot apply.
    /// - A daily limit counts from the moment iOS reported it reached (`limitReachedAt`,
    ///   written by the monitor extension) until the next midnight, while enabled.
    public static func expected(sessions: [OfflineSession], schedules: [RestrictionSchedule], limits: [AppUsageLimit] = [], limitReachedAt: [UUID: Date] = [:], authorization: ScreenTimePermissionState, now: Date, calendar: Calendar) -> [RestrictionReason: Date] {
        guard authorization == .approved else { return [:] }
        var reasons: [RestrictionReason: Date] = [:]
        for s in sessions where s.status == .active && s.restriction == .enforced && now < s.plannedEnd {
            reasons[.session(s.id)] = s.plannedEnd
        }
        for schedule in schedules {
            if let w = RestrictionScheduleEngine.activeWindow(of: schedule, at: now, calendar: calendar) {
                reasons[schedule.reason] = w.end
            }
        }
        for limit in limits {
            if let until = UsageLimitEngine.pausedUntil(limit, reachedAt: limitReachedAt[limit.id], now: now, calendar: calendar) {
                reasons[limit.reason] = until
            }
        }
        return reasons
    }

    /// Store names to clear: everything previously applied that is no longer expected.
    public static func storesToClear(applied: Set<String>, expected: some Collection<RestrictionReason>) -> Set<String> {
        applied.subtracting(expected.map(\.storeName))
    }
}

// MARK: - Daily usage limits (§12)

/// "30 minutes of these apps a day". The apps are chosen with Apple's picker
/// (opaque tokens kept by the platform layer); EXUVIA never learns which apps
/// they are or how long they were used. iOS counts the time and notifies the
/// DeviceActivity monitor extension when the threshold is reached; the
/// extension pauses those apps until the next day.
public struct AppUsageLimit: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var minutesPerDay: Int
    public var isEnabled: Bool
    public var createdAt: Date

    public init(id: UUID = UUID(), name: String, minutesPerDay: Int, isEnabled: Bool = true, createdAt: Date) {
        self.id = id
        self.name = String(name.prefix(60))
        self.minutesPerDay = minutesPerDay
        self.isEnabled = isEnabled
        self.createdAt = createdAt
    }

    public var reason: RestrictionReason { .limit(id) }
}

public enum UsageLimitError: Error, Equatable {
    case outOfRange
    case noApps
    case tooMany
}

public enum UsageLimitEngine {
    public static let minimumMinutes = 5
    public static let maximumMinutes = 240
    public static let step = 5

    /// One repeating daily monitor per enabled limit.
    public static func monitorCount(_ limit: AppUsageLimit) -> Int { limit.isEnabled ? 1 : 0 }

    public static func validate(_ limit: AppUsageLimit, selectedItems: Int, schedules: [RestrictionSchedule], limits: [AppUsageLimit]) throws {
        guard (minimumMinutes...maximumMinutes).contains(limit.minutesPerDay) else { throw UsageLimitError.outOfRange }
        guard selectedItems > 0 else { throw UsageLimitError.noApps }
        let rest = RestrictionScheduleEngine.monitorsInUse(schedules: schedules, limits: limits, excluding: limit.id)
        guard rest + monitorCount(limit) <= RestrictionScheduleEngine.maximumMonitors else { throw UsageLimitError.tooMany }
    }

    /// Moves to the next or previous 5-minute step, within range.
    public static func stepped(_ minutes: Int, by delta: Int) -> Int {
        let snapped = delta > 0 ? (minutes / step + 1) * step : ((minutes + step - 1) / step - 1) * step
        return min(maximumMinutes, max(minimumMinutes, snapped))
    }

    /// When a reached limit stops pausing apps: the next midnight after it was
    /// reached. Nil when the limit is off, was not reached, or was reached on an
    /// earlier day (a new day starts with a fresh allowance).
    public static func pausedUntil(_ limit: AppUsageLimit, reachedAt: Date?, now: Date, calendar: Calendar) -> Date? {
        guard limit.isEnabled, let reachedAt, reachedAt <= now,
              calendar.isDate(reachedAt, inSameDayAs: now),
              let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: reachedAt)) else { return nil }
        return midnight
    }
}

// MARK: - Automatic immersive mode

/// Rules for OFFLINE sessions that a guided activity starts on its own (§13).
public enum ImmersiveOfflinePolicy {
    /// Extra time beyond the activity's plan, so pauses and transitions stay covered.
    public static let graceSeconds = 15 * 60
    /// Hard cap. If an activity is abandoned, shields lift by themselves at the
    /// planned end (DeviceActivity), even if the app never runs again.
    public static let maximumSeconds = 3 * 3600
    /// When less than this remains beyond the activity, the session is extended.
    public static let extendThresholdSeconds = 2 * 60

    public static func plannedSeconds(forActivitySeconds seconds: Int) -> Int {
        min(maximumSeconds, max(OfflineEngine.minimumSeconds, seconds + graceSeconds))
    }

    /// New planned length when a paused or slow activity is about to outlast its
    /// OFFLINE session, or nil when no extension is needed or allowed.
    public static func extendedPlannedSeconds(session: OfflineSession, activityRemainingSeconds: Int, now: Date) -> Int? {
        guard session.status == .active, session.origin == .activity else { return nil }
        let remaining = Int(session.remaining(at: now))
        guard remaining < activityRemainingSeconds + extendThresholdSeconds else { return nil }
        let elapsed = Int(now.timeIntervalSince(session.startedAt))
        let wanted = min(maximumSeconds, elapsed + activityRemainingSeconds + graceSeconds)
        return wanted > session.plannedSeconds ? wanted : nil
    }
}
