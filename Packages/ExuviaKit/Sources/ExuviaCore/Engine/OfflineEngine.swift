import Foundation

/// Abstraction over the system's restriction capabilities.
///
/// The iOS implementation uses FamilyControls (individual authorization),
/// ManagedSettings (one named store per `RestrictionReason`, so the system shows
/// the union and ending one reason never lifts another) and DeviceActivity
/// (schedules whose end lets the monitor extension clear a store even if the
/// app is not running). Implementations must never pretend to block when they cannot.
public protocol RestrictionController: AnyObject, Sendable {
    func currentAuthorization() -> ScreenTimePermissionState
    func requestAuthorization() async -> ScreenTimePermissionState
    /// True when the user selected at least one app, category or web domain.
    var hasSelection: Bool { get }
    /// Shields the selection for `reason` until `end`. Returns what was actually achieved.
    func applyRestrictions(_ reason: RestrictionReason, until end: Date) async -> RestrictionState
    /// Clears only the store owned by `reason`.
    func removeRestrictions(_ reason: RestrictionReason) async
    /// Registers the enabled schedules with the system (repeating DeviceActivity
    /// monitors) and drops monitors of schedules that no longer exist.
    func syncSchedules(_ schedules: [RestrictionSchedule]) async -> RestrictionState
    /// Recovery: clears every store this app ever wrote that is not in `expected`,
    /// and applies the stores in `expected` (for example a schedule whose window
    /// is already open). Called on launch and when returning to the foreground.
    func reconcile(expected: [RestrictionReason: Date]) async
    /// Removes every shield, monitor and the user's app selection ("Delete all data").
    func resetAll() async

    // Daily usage limits (§12)
    /// Whether this build can show Apple's app picker for a limit.
    var canPickApps: Bool { get }
    /// How many apps, categories and sites were chosen for a limit (never which).
    func limitSelectionCount(_ id: UUID) -> Int
    /// When iOS last reported the limit reached (written by the monitor extension).
    func limitReachedAt(_ id: UUID) -> Date?
    /// Registers one repeating daily monitor with a threshold event per enabled
    /// limit that has apps; drops monitors, shields and app choices of the rest.
    func syncLimits(_ limits: [AppUsageLimit]) async -> RestrictionState
}

public extension RestrictionController {
    var canPickApps: Bool { false }
    func limitSelectionCount(_ id: UUID) -> Int { 0 }
    func limitReachedAt(_ id: UUID) -> Date? { nil }
    func syncLimits(_ limits: [AppUsageLimit]) async -> RestrictionState { .voluntary }
}

/// Used on platforms or builds without the Family Controls entitlement.
/// It is explicit about the limitation: sessions are voluntary commitments.
public final class UnavailableRestrictionController: RestrictionController, @unchecked Sendable {
    public init() {}
    public func currentAuthorization() -> ScreenTimePermissionState { .unavailable }
    public func requestAuthorization() async -> ScreenTimePermissionState { .unavailable }
    public var hasSelection: Bool { false }
    public func applyRestrictions(_ reason: RestrictionReason, until end: Date) async -> RestrictionState { .voluntary }
    public func removeRestrictions(_ reason: RestrictionReason) async {}
    public func syncSchedules(_ schedules: [RestrictionSchedule]) async -> RestrictionState { .voluntary }
    public func reconcile(expected: [RestrictionReason: Date]) async {}
    public func resetAll() async {}
}

public enum OfflineEngineError: Error, Equatable {
    case sessionAlreadyActive
    case invalidDuration
}

/// Pure rules for OFFLINE sessions. All modes share this single engine.
public enum OfflineEngine {
    public static let minimumSeconds = 5 * 60
    public static let maximumSeconds = 12 * 3600
    /// Sessions shorter than this when ended early are kept in history but do
    /// not create Time Bank intervals.
    public static let minimumCountedSeconds = 60

    public static func validate(plannedSeconds: Int) throws {
        guard (minimumSeconds...maximumSeconds).contains(plannedSeconds) else { throw OfflineEngineError.invalidDuration }
    }

    public static func start(mode: OfflineModeKind, intention: String, plannedSeconds: Int, restriction: RestrictionState, at now: Date, id: UUID = UUID(), origin: OfflineSessionOrigin = .manual, linkedActivitySessionId: UUID? = nil) throws -> OfflineSession {
        try validate(plannedSeconds: plannedSeconds)
        var session = OfflineSession(id: id, mode: mode, intention: String(intention.prefix(140)), plannedSeconds: plannedSeconds, startedAt: now, restriction: restriction, origin: origin)
        session.linkedActivitySessionId = linkedActivitySessionId
        session.events.append(OfflineSessionEvent(restriction == .enforced ? .restrictionsApplied : .restrictionsUnavailable, at: now))
        return session
    }

    /// Ends a session voluntarily or on schedule. Real duration is measured, never assumed.
    public static func finish(_ session: OfflineSession, at now: Date) -> OfflineSession {
        guard session.status == .active else { return session }
        var session = session
        let end = min(now, session.plannedEnd)
        session.endedAt = end
        session.status = now >= session.plannedEnd ? .completed : .endedEarly
        session.events.append(OfflineSessionEvent(session.status == .completed ? .completed : .endedEarly, at: end))
        if session.restriction == .enforced {
            session.events.append(OfflineSessionEvent(.restrictionsRemoved, at: end))
        }
        return session
    }

    /// Lengthens an active session (used when an activity outlasts its automatic session).
    public static func extend(_ session: OfflineSession, toPlannedSeconds seconds: Int, at now: Date) -> OfflineSession {
        guard session.status == .active, seconds > session.plannedSeconds, seconds <= maximumSeconds else { return session }
        var session = session
        session.plannedSeconds = seconds
        session.events.append(OfflineSessionEvent(.extended, at: now))
        return session
    }

    public enum Reconciliation: Equatable {
        case stillRunning(OfflineSession)
        case finished(OfflineSession)
        case unchanged
    }

    /// Called on every launch / foreground. Handles app termination, device
    /// restarts and revoked authorization.
    public static func reconcile(_ session: OfflineSession, now: Date, authorization: ScreenTimePermissionState) -> Reconciliation {
        guard session.status == .active else { return .unchanged }
        if now >= session.plannedEnd {
            return .finished(finish(session, at: now))
        }
        var session = session
        if session.restriction == .enforced && authorization != .approved {
            session.restriction = .voluntary
            session.events.append(OfflineSessionEvent(.authorizationRevoked, at: now))
        }
        session.events.append(OfflineSessionEvent(.resumedAfterLaunch, at: now))
        return .stillRunning(session)
    }

    public static func countsTowardTimeBank(_ session: OfflineSession) -> Bool {
        guard let end = session.endedAt else { return false }
        return end.timeIntervalSince(session.startedAt) >= Double(minimumCountedSeconds)
    }
}
