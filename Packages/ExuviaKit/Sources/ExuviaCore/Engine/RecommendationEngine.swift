import Foundation

/// Why something is recommended. Rendered as a short localized sentence.
public enum RecommendationReason: String, Codable, Sendable {
    case programDay, recovery, matchesGoal, fitsYourTime, goodForThisMoment, somethingNew, favorite
    /// Today's check-in or several of the person's own signals suggest a gentler option.
    case gentlerToday
}

public struct Recommendation: Hashable, Sendable, Identifiable {
    public var id: String { activity.id }
    public var activity: GuidedActivity
    public var reason: RecommendationReason
    public var score: Double
}

public struct RecommendationContext: Sendable {
    public var availableMinutes: Int
    public var preferences: UserPreferences
    public var recentSessions: [ActivitySession]
    public var now: Date
    public var programActivityIds: [String]
    public var isPlus: Bool
    public var calendar: Calendar
    /// Optional. Without it, recommendations use declared preferences only (§43 case 5).
    public var wellness: WellnessHint

    public init(availableMinutes: Int, preferences: UserPreferences, recentSessions: [ActivitySession], now: Date, programActivityIds: [String] = [], isPlus: Bool = false, calendar: Calendar = .current, wellness: WellnessHint = .noData) {
        self.wellness = wellness
        self.availableMinutes = availableMinutes
        self.preferences = preferences
        self.recentSessions = recentSessions
        self.now = now
        self.programActivityIds = programActivityIds
        self.isPlus = isPlus
        self.calendar = calendar
    }
}

/// Deterministic, explainable recommendations. No AI in the core loop.
public enum RecommendationEngine {
    public static let dismissalCooldown: TimeInterval = 3 * 86_400

    public static func recommend(from library: ContentLibrary, context: RecommendationContext, limit: Int = 5) -> [Recommendation] {
        let prefs = context.preferences
        let goals = prefs.goalKinds
        let dayPart = DayPart(date: context.now, calendar: context.calendar)
        let recent = context.recentSessions.filter { context.now.timeIntervalSince($0.endedAt ?? $0.startedAt) < 3 * 86_400 }
        let recentVigorous = recent.contains { session in
            guard let activity = library.activity(session.activityId) else { return false }
            return activity.intensity == .vigorous && context.now.timeIntervalSince(session.endedAt ?? session.startedAt) < 20 * 3600 && session.activeSeconds >= 600
        }
        let recentCategories = Set(recent.filter { context.now.timeIntervalSince($0.endedAt ?? $0.startedAt) < 86_400 }.map(\.category))
        let recentActivityIds = Set(recent.map(\.activityId))

        var results: [Recommendation] = []
        for activity in library.activities {
            // Hard constraints.
            guard activity.minutes <= max(3, context.availableMinutes) else { continue }
            if activity.isPremium && !context.isPlus { continue }
            if let dismissedAt = prefs.dismissedRecommendationIds[activity.id], context.now.timeIntervalSince(dismissedAt) < dismissalCooldown { continue }
            let needed = Set(activity.equipment).subtracting([.none, .mat])
            if !needed.isSubset(of: prefs.activity.equipment) { continue }
            if !library.loads(of: activity).isDisjoint(with: prefs.activity.limitations) { continue }
            if activity.level > prefs.activity.level && activity.level == .advanced { continue }
            if recentVigorous && activity.intensity == .vigorous { continue }
            let lighter = context.wellness.level == .lighter
            if lighter && activity.intensity == .vigorous { continue }

            // Soft scoring.
            var score = 0.0
            var reasons: [(RecommendationReason, Double)] = []
            if context.programActivityIds.contains(activity.id) { reasons.append((.programDay, 6)) }
            if recentVigorous && activity.intensity == .gentle && activity.dimension == .body { reasons.append((.recovery, 3)) }
            if lighter && activity.intensity == .gentle && [.mobility, .yoga, .mind].contains(activity.category) { reasons.append((.gentlerToday, 3.2)) }
            if lighter && activity.intensity == .moderate { score -= 1 }
            let goalMatches = activity.goals.filter { goals.contains($0) }.count
            if goalMatches > 0 { reasons.append((.matchesGoal, 2.2 * Double(min(goalMatches, 2)))) }
            if prefs.activity.preferredCategories.contains(activity.category) { score += 1.5 }
            if activity.bestDayParts.contains(dayPart) { reasons.append((.goodForThisMoment, 1.5)) }
            if prefs.favoriteActivityIds.contains(activity.id) { reasons.append((.favorite, 1.2)) }
            let fit = Double(activity.minutes) / Double(max(1, context.availableMinutes))
            reasons.append((.fitsYourTime, 1.6 * fit))
            if !recentActivityIds.contains(activity.id) && !recentCategories.contains(activity.category) && !recent.isEmpty {
                reasons.append((.somethingNew, 0.8))
            }
            if recentActivityIds.contains(activity.id) { score -= 2 }
            if recentCategories.contains(activity.category) { score -= 1 }
            if activity.level > prefs.activity.level { score -= 1.5 }
            if activity.intensity > prefs.activity.intensity { score -= 1 }
            score += reasons.reduce(0) { $0 + $1.1 }
            let reason = reasons.max { $0.1 < $1.1 }?.0 ?? .fitsYourTime
            results.append(Recommendation(activity: activity, reason: reason, score: score))
        }
        return results
            .sorted { $0.score != $1.score ? $0.score > $1.score : $0.activity.id < $1.activity.id }
            .prefix(limit)
            .map { $0 }
    }
}

extension GuidedActivity {
    public var dimension: DimensionKind { category.dimension }
}

// MARK: - Session generator

public struct SessionGeneratorConfig: Equatable, Sendable {
    public var category: ActivityCategory
    public var minutes: Int
    public var level: Level
    public var equipment: Set<Equipment>
    public var intensity: Intensity
    public var limitations: Set<MovementLimitation>
    public var seed: UInt64

    public init(category: ActivityCategory, minutes: Int, level: Level, equipment: Set<Equipment>, intensity: Intensity, limitations: Set<MovementLimitation> = [], seed: UInt64 = 1) {
        self.category = category
        self.minutes = minutes
        self.level = level
        self.equipment = equipment
        self.intensity = intensity
        self.limitations = limitations
        self.seed = seed
    }
}

public enum SessionGeneratorError: Error, Equatable {
    case notEnoughExercises
    case unsupportedCategory
}

/// Builds personalised sessions ONLY from existing library exercises.
/// Rules: warm-up → main → cool-down, rest scales with intensity, never exceed
/// the user's level, never include exercises that load declared limitations.
public enum SessionGenerator {
    public static func generate(_ config: SessionGeneratorConfig, library: ContentLibrary) throws -> GuidedActivity {
        guard [.mobility, .training, .yoga, .mind].contains(config.category) else { throw SessionGeneratorError.unsupportedCategory }
        var rng = SplitMix64(seed: config.seed)

        func eligible(_ exercise: Exercise) -> Bool {
            exercise.publication == .published
                && exercise.level <= config.level
                && exercise.loads.allSatisfy { !config.limitations.contains($0) }
                && Set(exercise.equipment).subtracting([.none, .mat]).isSubset(of: config.equipment)
        }

        let all = library.exercises.values.filter(eligible).sorted { $0.id < $1.id }
        let main = all.filter { $0.category == config.category && $0.intensity <= max(config.intensity, .moderate) }.shuffled(using: &rng)
        let gentle = all.filter { ($0.category == .mobility || $0.category == .yoga) && $0.intensity == .gentle }.shuffled(using: &rng)
        guard main.count >= 3 else { throw SessionGeneratorError.notEnoughExercises }

        let budget = config.minutes * 60
        let rest: Int
        switch config.intensity {
        case .gentle: rest = config.category == .training ? 30 : 0
        case .moderate: rest = config.category == .training ? 25 : 0
        case .vigorous: rest = config.category == .training ? 20 : 0
        }
        let isMind = config.category == .mind
        let warmupBudget = isMind ? 0 : Int(Double(budget) * 0.15)
        let cooldownBudget = isMind ? 0 : Int(Double(budget) * 0.12)
        let mainBudget = budget - warmupBudget - cooldownBudget

        func steps(from pool: [Exercise], budget: Int, kind: StepKind, restSeconds: Int, prefix: String) -> [ActivityStep] {
            var result: [ActivityStep] = []
            var used = 0
            var index = 0
            while used < budget && !pool.isEmpty && index < pool.count * 3 {
                let exercise = pool[index % pool.count]
                index += 1
                let cost = exercise.defaultMeasure.estimatedSeconds * (exercise.bilateral ? 2 : 1) + SessionPlanBuilder.transitionSeconds + (exercise.bilateral ? SessionPlanBuilder.sideSwitchSeconds : 0) + restSeconds
                if used + cost > budget + 30 && !result.isEmpty { break }
                result.append(ActivityStep(id: "\(prefix)-\(index)", kind: kind, exerciseId: exercise.id, measure: nil, sets: 1, restBetweenSetsSeconds: 0, cue: nil, seconds: nil))
                used += cost
                if restSeconds > 0 {
                    result.append(ActivityStep(id: "\(prefix)-rest-\(index)", kind: .rest, exerciseId: nil, measure: nil, sets: 1, restBetweenSetsSeconds: 0, cue: nil, seconds: restSeconds))
                }
            }
            return result
        }

        var blocks: [ActivityBlock] = []
        if warmupBudget > 0 {
            blocks.append(ActivityBlock(id: "warmup", title: LocalizedText(en: "Warm-up", es: "Entrada en calor"), rounds: 1, restBetweenRoundsSeconds: 0, steps: steps(from: gentle, budget: warmupBudget, kind: .warmup, restSeconds: 0, prefix: "w")))
        }
        blocks.append(ActivityBlock(id: "main", title: LocalizedText(en: "Main", es: "Bloque principal"), rounds: 1, restBetweenRoundsSeconds: 0, steps: steps(from: main, budget: mainBudget, kind: isMind ? .breathing : .exercise, restSeconds: rest, prefix: "m")))
        if cooldownBudget > 0 {
            blocks.append(ActivityBlock(id: "cooldown", title: LocalizedText(en: "Cool-down", es: "Vuelta a la calma"), rounds: 1, restBetweenRoundsSeconds: 0, steps: steps(from: Array(gentle.reversed()), budget: cooldownBudget, kind: .cooldown, restSeconds: 0, prefix: "c")))
        }

        return GuidedActivity(
            id: "generated-\(config.category.rawValue)-\(config.minutes)-\(config.seed)",
            version: 1,
            title: LocalizedText(en: "Your \(config.minutes)-Minute Session", es: "Tu sesión de \(config.minutes) minutos"),
            subtitle: LocalizedText(en: "Built from library exercises", es: "Creada con ejercicios de la biblioteca"),
            category: config.category,
            minutes: config.minutes,
            level: config.level,
            intensity: config.intensity,
            equipment: Array(config.equipment),
            goals: [],
            description: LocalizedText(en: "A session assembled for your time, level and equipment.", es: "Una sesión armada para tu tiempo, nivel y equipamiento."),
            objective: LocalizedText(en: "Move with intention.", es: "Moverte con intención."),
            warnings: [LocalizedText(en: "Stop if you feel pain, dizziness or discomfort.", es: "Detente si sientes dolor, mareo o malestar.")],
            alternativeIds: [],
            blocks: blocks,
            isPremium: true,
            suggestedOfflineMode: config.category == .mind ? .focus : .body,
            isFreeform: false,
            bestDayParts: DayPart.allCases,
            artSeed: Int(truncatingIfNeeded: config.seed),
            review: ContentReview(status: .pendingProfessionalReview),
            publication: .published,
            tags: ["generated"]
        )
    }
}

/// Small deterministic PRNG so generated sessions and artwork are reproducible.
public struct SplitMix64: RandomNumberGenerator, Sendable {
    private var state: UInt64
    public init(seed: UInt64) { state = seed &+ 0x9E3779B97F4A7C15 }
    public mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
    /// Uniform in [0, 1): the top 53 bits scaled by 2⁻⁵³ (exact, same values as dividing by 2⁵³).
    public mutating func unit() -> Double { Double(next() >> 11) * 0x1.0p-53 }
}
