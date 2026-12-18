import Foundation

/// The complete local-first state of one EXUVIA user. Single source of truth:
/// every screen derives from it, and every mutation goes through `ProgressLedger`
/// so related views (Today, Time Bank, Rituals, Programs, Evolution) update
/// together without duplicate records.
public struct AppState: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 2

    public var schemaVersion: Int
    public var profile: UserProfile?
    public var onboarding: OnboardingState
    public var preferences: UserPreferences
    public var screenTime: ScreenTimeReference?
    public var screenTimeCheckIns: [ScreenTimeCheckIn]
    public var screenTimePermission: ScreenTimePermissionState

    public var offlineSessions: [OfflineSession]
    /// Recurring restriction windows (OFFLINE schedules). Added in schema 2.
    public var restrictionSchedules: [RestrictionSchedule]
    /// Daily usage limits (schema 2). App choices live in the platform layer as opaque tokens.
    public var usageLimits: [AppUsageLimit]
    /// Wearable connections, authorized health metrics and energy check-ins. Schema 2.
    public var wellness: WellnessState
    /// Optional daily plans (§22), last two weeks. Schema 2.
    public var dailyPlans: [DailyPlan]
    public var activitySessions: [ActivitySession]
    /// A guided session in progress, persisted for recovery after termination.
    public var inProgressGuidedSession: GuidedSessionState?

    public var intervals: [TimeIntervalRecord]
    public var rituals: [Ritual]
    public var ritualCompletions: [RitualCompletion]
    public var evolutionEvents: [EvolutionEvent]
    public var lastSeenStage: EvolutionStage
    public var enrollments: [ProgramEnrollment]
    public var achievements: [Achievement]
    public var entitlement: SubscriptionEntitlement

    public init() {
        schemaVersion = Self.currentSchemaVersion
        profile = nil
        onboarding = OnboardingState()
        preferences = UserPreferences()
        screenTime = nil
        screenTimeCheckIns = []
        screenTimePermission = .notDetermined
        offlineSessions = []
        restrictionSchedules = []
        usageLimits = []
        wellness = WellnessState()
        dailyPlans = []
        activitySessions = []
        inProgressGuidedSession = nil
        intervals = []
        rituals = []
        ritualCompletions = []
        evolutionEvents = []
        lastSeenStage = .seed
        enrollments = []
        achievements = []
        entitlement = .free
    }

    public var activeOfflineSession: OfflineSession? {
        offlineSessions.last { $0.status == .active }
    }

    public var activeEnrollment: ProgramEnrollment? {
        enrollments.last { $0.status == .active || $0.status == .paused }
    }

    public func isPlus(at now: Date) -> Bool { entitlement.isActive(at: now) }
}
