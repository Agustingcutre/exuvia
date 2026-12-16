import Foundation

// MARK: - Time intervals (single source of truth for Time Bank)

/// One span of consciously used time. Every completed OFFLINE session, guided
/// activity or declared ritual produces exactly one record keyed by its source
/// id, which makes recording idempotent. Overlapping records (yoga inside an
/// OFFLINE session) are merged with `IntervalMath.union` before summing.
public struct TimeIntervalRecord: Codable, Hashable, Sendable, Identifiable {
    public enum Origin: String, Codable, Sendable { case offline, activity, ritual }

    /// Stable id derived from the origin entity (e.g. "activity:<uuid>").
    public var id: String
    public var origin: Origin
    public var start: Date
    public var end: Date
    public var source: MetricSource
    public var dimension: DimensionKind
    public var category: ActivityCategory?
    public var offlineMode: OfflineModeKind?
    public var withOffline: Bool

    public init(id: String, origin: Origin, start: Date, end: Date, source: MetricSource, dimension: DimensionKind, category: ActivityCategory? = nil, offlineMode: OfflineModeKind? = nil, withOffline: Bool = false) {
        self.id = id
        self.origin = origin
        self.start = start
        self.end = max(start, end)
        self.source = source
        self.dimension = dimension
        self.category = category
        self.offlineMode = offlineMode
        self.withOffline = withOffline
    }

    public var interval: DateInterval { DateInterval(start: start, end: end) }
    public var duration: TimeInterval { end.timeIntervalSince(start) }
}

// MARK: - Rituals

public enum RitualFrequency: Codable, Hashable, Sendable {
    case daily
    /// ISO weekdays, 1 = Monday ... 7 = Sunday.
    case weekdays(Set<Int>)
    /// Flexible: any N days per ISO week.
    case timesPerWeek(Int)

    private enum CodingKeys: String, CodingKey { case type, days, count }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        switch try c.decode(String.self, forKey: .type) {
        case "weekdays": self = .weekdays(try c.decode(Set<Int>.self, forKey: .days))
        case "timesPerWeek": self = .timesPerWeek(try c.decode(Int.self, forKey: .count))
        default: self = .daily
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .daily: try c.encode("daily", forKey: .type)
        case .weekdays(let d): try c.encode("weekdays", forKey: .type); try c.encode(d, forKey: .days)
        case .timesPerWeek(let n): try c.encode("timesPerWeek", forKey: .type); try c.encode(n, forKey: .count)
        }
    }
}

public struct RitualSchedule: Codable, Hashable, Sendable {
    public var frequency: RitualFrequency
    /// Optional reminder time, minutes after local midnight.
    public var reminderMinute: Int?
    public init(frequency: RitualFrequency, reminderMinute: Int? = nil) {
        self.frequency = frequency
        self.reminderMinute = reminderMinute
    }
}

public struct Ritual: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var title: String
    public var dimension: DimensionKind
    public var schedule: RitualSchedule
    public var targetMinutes: Int
    /// Completing a guided activity in any of these categories auto-completes the ritual.
    public var linkedCategories: Set<ActivityCategory>
    /// Completing an OFFLINE session in any of these modes auto-completes the ritual.
    public var linkedOfflineModes: Set<OfflineModeKind>
    public var isPaused: Bool
    public var createdAt: Date
    public var archivedAt: Date?

    public init(id: UUID = UUID(), title: String, dimension: DimensionKind, schedule: RitualSchedule, targetMinutes: Int, linkedCategories: Set<ActivityCategory> = [], linkedOfflineModes: Set<OfflineModeKind> = [], isPaused: Bool = false, createdAt: Date) {
        self.id = id
        self.title = String(title.prefix(80))
        self.dimension = dimension
        self.schedule = schedule
        self.targetMinutes = max(1, min(600, targetMinutes))
        self.linkedCategories = linkedCategories
        self.linkedOfflineModes = linkedOfflineModes
        self.isPaused = isPaused
        self.createdAt = createdAt
        self.archivedAt = nil
    }

    public var isActive: Bool { !isPaused && archivedAt == nil }
}

public struct RitualCompletion: Codable, Hashable, Sendable, Identifiable {
    public enum Source: Codable, Hashable, Sendable {
        case manual
        case activity(UUID)
        case offline(UUID)
    }

    /// "ritualId|day|sourceKey" — one completion per ritual, day and source.
    public var id: String
    public var ritualId: UUID
    public var day: DayKey
    public var minutes: Int
    public var isPartial: Bool
    public var source: Source
    public var at: Date

    public init(ritualId: UUID, day: DayKey, minutes: Int, isPartial: Bool, source: Source, at: Date) {
        self.ritualId = ritualId
        self.day = day
        self.minutes = max(0, minutes)
        self.isPartial = isPartial
        self.source = source
        self.at = at
        let sourceKey: String
        switch source {
        case .manual: sourceKey = "manual"
        case .activity(let id): sourceKey = "activity:\(id.uuidString)"
        case .offline(let id): sourceKey = "offline:\(id.uuidString)"
        }
        self.id = "\(ritualId.uuidString)|\(day)|\(sourceKey)"
    }
}

// MARK: - Evolution

public enum EvolutionStage: Int, Codable, CaseIterable, Sendable, Comparable {
    case seed, awakening, growth, metamorphosis, bloom
    public static func < (a: EvolutionStage, b: EvolutionStage) -> Bool { a.rawValue < b.rawValue }

    /// Cumulative growth needed to reach each stage.
    public var threshold: Double {
        switch self {
        case .seed: return 0
        case .awakening: return 60
        case .growth: return 220
        case .metamorphosis: return 520
        case .bloom: return 1000
        }
    }

    public var next: EvolutionStage? { EvolutionStage(rawValue: rawValue + 1) }
}

public struct EvolutionEvent: Codable, Hashable, Sendable, Identifiable {
    public enum Kind: String, Codable, Sendable { case activity, offline, ritual, programDay, milestone }
    /// Same id as the originating record: recording twice never grows twice.
    public var id: String
    public var kind: Kind
    public var dimension: DimensionKind
    public var day: DayKey
    public var minutes: Double
    public var at: Date
}

/// Derived, never edited directly; recomputed from events by `EvolutionEngine`.
public struct EvolutionState: Codable, Hashable, Sendable {
    public var stage: EvolutionStage
    public var growth: Double
    /// 0...1 progress within the current stage.
    public var stageProgress: Double
    /// Normalised 0...1 share of growth per dimension (drives the form's shape).
    public var balance: [DimensionKind: Double]
    /// 0...1 recent regularity over the last 14 days (drives luminosity/motion).
    public var vitality: Double
    public var activeDaysLast14: Int
    public var totalActiveDays: Int
    public var seed: UInt64

    public static func initial(seed: UInt64) -> EvolutionState {
        EvolutionState(stage: .seed, growth: 0, stageProgress: 0, balance: [:], vitality: 0, activeDaysLast14: 0, totalActiveDays: 0, seed: seed)
    }
}

public struct Achievement: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var unlockedAt: Date
}

// MARK: - Programs

public enum ProgramEnrollmentStatus: String, Codable, Sendable {
    case active, paused, completed, left
}

public struct ProgramEnrollment: Codable, Hashable, Sendable, Identifiable {
    public var id: String { programId }
    public var programId: String
    public var programVersion: Int
    public var startedAt: Date
    public var status: ProgramEnrollmentStatus
    /// Day indices completed (1-based). Progress follows completed days, not the
    /// calendar, so adapting the schedule is never penalised.
    public var completedDays: Set<Int>
    public var reflections: [Int: Reflection]
    public var pausedAt: Date?
    public var lastActivityAt: Date?

    public init(programId: String, programVersion: Int, startedAt: Date) {
        self.programId = programId
        self.programVersion = programVersion
        self.startedAt = startedAt
        self.status = .active
        self.completedDays = []
        self.reflections = [:]
        self.pausedAt = nil
        self.lastActivityAt = nil
    }
}

// MARK: - Monetization

public enum SubscriptionTier: String, Codable, Sendable { case free, plus }

public struct SubscriptionEntitlement: Codable, Hashable, Sendable {
    public var tier: SubscriptionTier
    public var productId: String?
    public var expiresAt: Date?
    public var isInTrial: Bool
    public var willRenew: Bool
    public var verifiedAt: Date?

    public init(tier: SubscriptionTier, productId: String?, expiresAt: Date?, isInTrial: Bool, willRenew: Bool, verifiedAt: Date?) {
        self.tier = tier
        self.productId = productId
        self.expiresAt = expiresAt
        self.isInTrial = isInTrial
        self.willRenew = willRenew
        self.verifiedAt = verifiedAt
    }

    public static let free = SubscriptionEntitlement(tier: .free, productId: nil, expiresAt: nil, isInTrial: false, willRenew: false, verifiedAt: nil)

    public func isActive(at now: Date) -> Bool {
        guard tier == .plus else { return false }
        guard let expiresAt else { return true }
        return expiresAt > now
    }
}

public enum PurchaseState: Equatable, Sendable {
    case idle, loading, purchasing, purchased, pending, cancelled, failed(String), restored
}
