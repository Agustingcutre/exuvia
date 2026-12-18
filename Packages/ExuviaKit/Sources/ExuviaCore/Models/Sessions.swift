import Foundation

// MARK: - OFFLINE

/// Whether app restrictions were actually enforced by the system during a session.
/// Never claim "blocked" unless this is `.enforced`.
public enum RestrictionState: String, Codable, Sendable {
    /// ManagedSettings shields were applied to the user's selection.
    case enforced
    /// Authorization missing or revoked; the session is a voluntary, unenforced commitment.
    case voluntary
    /// Authorized, but the user did not select any app or category.
    case noSelection
}

/// Who started an OFFLINE session. Activity sessions end with their activity (§13).
public enum OfflineSessionOrigin: String, Codable, Sendable {
    /// Started by the user from the OFFLINE tab or an activity's "with OFFLINE" button.
    case manual
    /// Started automatically because a guided activity began (automatic immersive mode).
    case activity
}

public enum OfflineSessionStatus: String, Codable, Sendable {
    case active, completed, endedEarly, interrupted
}

public struct OfflineSessionEvent: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case started, restrictionsApplied, restrictionsUnavailable, restrictionsRemoved, resumedAfterLaunch, authorizationRevoked, endedEarly, completed, interrupted, reflectionAdded, extended
    }
    public var kind: Kind
    public var at: Date
    public init(_ kind: Kind, at: Date) { self.kind = kind; self.at = at }
}

public struct OfflineSession: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var mode: OfflineModeKind
    public var intention: String
    public var plannedSeconds: Int
    public var startedAt: Date
    public var endedAt: Date?
    public var status: OfflineSessionStatus
    public var restriction: RestrictionState
    public var origin: OfflineSessionOrigin
    /// Activity performed during the session, if any (linked, not double-counted).
    public var linkedActivitySessionId: UUID?
    public var reflection: Reflection?
    public var events: [OfflineSessionEvent]

    public init(id: UUID = UUID(), mode: OfflineModeKind, intention: String, plannedSeconds: Int, startedAt: Date, restriction: RestrictionState, origin: OfflineSessionOrigin = .manual) {
        self.id = id
        self.mode = mode
        self.intention = intention
        self.plannedSeconds = plannedSeconds
        self.startedAt = startedAt
        self.endedAt = nil
        self.status = .active
        self.restriction = restriction
        self.origin = origin
        self.linkedActivitySessionId = nil
        self.reflection = nil
        self.events = [OfflineSessionEvent(.started, at: startedAt)]
    }

    public var plannedEnd: Date { startedAt.addingTimeInterval(TimeInterval(plannedSeconds)) }

    /// Real duration; for an active session, measured against `now`.
    public func elapsed(at now: Date) -> TimeInterval {
        max(0, (endedAt ?? min(now, plannedEnd)).timeIntervalSince(startedAt))
    }

    public func remaining(at now: Date) -> TimeInterval {
        max(0, plannedEnd.timeIntervalSince(now))
    }

    public func progress(at now: Date) -> Double {
        guard plannedSeconds > 0 else { return 1 }
        return min(1, elapsed(at: now) / Double(plannedSeconds))
    }
}

// MARK: - Guided activity sessions

public enum ActivitySessionStatus: String, Codable, Sendable {
    case inProgress, completed, endedEarly, cancelled, interrupted
}

public struct ExerciseCompletion: Codable, Hashable, Sendable {
    public var segmentIndex: Int
    public var exerciseId: String?
    public var skipped: Bool
    public var activeSeconds: Int
}

public struct ActivitySessionEvent: Codable, Hashable, Sendable {
    public var kind: String
    public var at: Date
    public var segmentIndex: Int
}

public struct ActivitySession: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var activityId: String
    public var activityVersion: Int
    public var category: ActivityCategory
    public var startedAt: Date
    public var endedAt: Date?
    public var status: ActivitySessionStatus
    /// Seconds actually spent in the session excluding pauses.
    public var activeSeconds: Int
    public var completedSegments: Int
    public var totalSegments: Int
    public var completions: [ExerciseCompletion]
    public var offlineSessionId: UUID?
    public var reflection: Reflection?
    public var perceivedEffort: Int?

    public var completionRatio: Double {
        guard totalSegments > 0 else { return 0 }
        return min(1, Double(completedSegments) / Double(totalSegments))
    }
}

public struct Reflection: Codable, Hashable, Sendable {
    public var text: String
    /// 1...5 self-reported feeling, optional.
    public var mood: Int?
    public var createdAt: Date

    public init(text: String, mood: Int? = nil, createdAt: Date) {
        self.text = String(text.prefix(2000))
        self.mood = mood.map { min(5, max(1, $0)) }
        self.createdAt = createdAt
    }
}
