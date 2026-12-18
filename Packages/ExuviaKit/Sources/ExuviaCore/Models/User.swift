import Foundation

public struct UserProfile: Codable, Hashable, Sendable {
    public var id: UUID
    public var displayName: String?
    public var createdAt: Date
    /// IANA identifier captured at creation; days are always evaluated in the
    /// device's current time zone, this is only kept for support/sync.
    public var timeZoneIdentifier: String
    /// Seed that makes the Evolution entity unique to this person.
    public var evolutionSeed: UInt64

    public init(id: UUID = UUID(), displayName: String? = nil, createdAt: Date, timeZoneIdentifier: String = TimeZone.current.identifier, evolutionSeed: UInt64? = nil) {
        self.id = id
        self.displayName = displayName
        self.createdAt = createdAt
        self.timeZoneIdentifier = timeZoneIdentifier
        self.evolutionSeed = evolutionSeed ?? UInt64(truncatingIfNeeded: id.hashValue) | 1
    }
}

public struct PersonalGoal: Codable, Hashable, Sendable, Identifiable {
    public var id: PersonalGoalKind { kind }
    public var kind: PersonalGoalKind
    public var weight: Double
    public init(kind: PersonalGoalKind, weight: Double = 1) {
        self.kind = kind
        self.weight = weight
    }
}

public struct ActivityPreference: Codable, Hashable, Sendable {
    public var level: Level
    public var typicalMinutes: Int
    public var equipment: Set<Equipment>
    public var preferredCategories: Set<ActivityCategory>
    public var intensity: Intensity
    public var limitations: Set<MovementLimitation>

    public init(level: Level = .beginner, typicalMinutes: Int = 20, equipment: Set<Equipment> = [.none], preferredCategories: Set<ActivityCategory> = [], intensity: Intensity = .moderate, limitations: Set<MovementLimitation> = []) {
        self.level = level
        self.typicalMinutes = typicalMinutes
        self.equipment = equipment
        self.preferredCategories = preferredCategories
        self.intensity = intensity
        self.limitations = limitations
    }
}

public struct NotificationPreference: Codable, Hashable, Sendable {
    public var enabled: Bool
    /// Minutes after local midnight.
    public var dailyReminderMinute: Int
    public var sessionEndAlerts: Bool

    public init(enabled: Bool = false, dailyReminderMinute: Int = 19 * 60, sessionEndAlerts: Bool = true) {
        self.enabled = enabled
        self.dailyReminderMinute = dailyReminderMinute
        self.sessionEndAlerts = sessionEndAlerts
    }
}

/// The user's own reference for screen time.
///
/// EXUVIA cannot read raw Screen Time numbers: Apple only exposes them inside
/// sandboxed DeviceActivityReport extensions that cannot send data back to the
/// app. So the number used for math is always the user's *declared* estimate,
/// and it is labelled as such everywhere.
public struct ScreenTimeReference: Codable, Hashable, Sendable {
    public var declaredDailyMinutes: Int
    public var targetDailyMinutes: Int
    public var source: MetricSource
    public var updatedAt: Date

    public init(declaredDailyMinutes: Int, targetDailyMinutes: Int, source: MetricSource = .declared, updatedAt: Date) {
        self.declaredDailyMinutes = declaredDailyMinutes
        self.targetDailyMinutes = targetDailyMinutes
        self.source = source
        self.updatedAt = updatedAt
    }

    public var minutesToReclaim: Int { max(0, declaredDailyMinutes - targetDailyMinutes) }
}

public enum ScreenTimePermissionState: String, Codable, Sendable {
    case notDetermined, approved, denied, unavailable
}

public struct UserPreferences: Codable, Hashable, Sendable {
    public var goals: [PersonalGoal]
    public var activity: ActivityPreference
    /// Minutes per day the user wants to dedicate to themselves.
    public var dailySelfMinutes: Int
    public var notifications: NotificationPreference
    public var voiceGuidance: Bool
    public var haptics: Bool
    public var analyticsConsent: Bool
    public var dismissedRecommendationIds: [String: Date]
    public var favoriteActivityIds: Set<String>
    /// Automatic immersive mode (§13): guided activities pause the chosen apps by
    /// themselves when Screen Time is authorized and apps are selected.
    public var automaticOfflineDuringActivities: Bool
    /// The optional daily plan on Today (§22). Off hides it entirely.
    public var showsDailyPlan: Bool

    public init(goals: [PersonalGoal] = [], activity: ActivityPreference = .init(), dailySelfMinutes: Int = 30, notifications: NotificationPreference = .init(), voiceGuidance: Bool = true, haptics: Bool = true, analyticsConsent: Bool = false, dismissedRecommendationIds: [String: Date] = [:], favoriteActivityIds: Set<String> = [], automaticOfflineDuringActivities: Bool = true, showsDailyPlan: Bool = true) {
        self.goals = goals
        self.activity = activity
        self.dailySelfMinutes = dailySelfMinutes
        self.notifications = notifications
        self.voiceGuidance = voiceGuidance
        self.haptics = haptics
        self.analyticsConsent = analyticsConsent
        self.dismissedRecommendationIds = dismissedRecommendationIds
        self.favoriteActivityIds = favoriteActivityIds
        self.automaticOfflineDuringActivities = automaticOfflineDuringActivities
        self.showsDailyPlan = showsDailyPlan
    }

    public var goalKinds: Set<PersonalGoalKind> { Set(goals.map(\.kind)) }
}

public enum OnboardingStage: Int, Codable, CaseIterable, Sendable {
    case manifesto, yourTime, theReality, yourIntention, yourBody, yourCommitment, permissions, yourEvolution, firstAction
}

public struct OnboardingState: Codable, Hashable, Sendable {
    public var completedAt: Date?
    public var lastStage: OnboardingStage
    public init(completedAt: Date? = nil, lastStage: OnboardingStage = .manifesto) {
        self.completedAt = completedAt
        self.lastStage = lastStage
    }
    public var isComplete: Bool { completedAt != nil }
}
