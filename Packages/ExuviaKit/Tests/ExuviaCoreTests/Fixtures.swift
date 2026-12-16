import Foundation
@testable import ExuviaCore

enum Fixtures {
    static let utc: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    static func calendar(_ tz: String) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: tz)!
        return c
    }

    /// 2026-12-16 09:00 UTC
    static let base = Date(timeIntervalSince1970: 1_797_411_600)

    static func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 9, _ min: Int = 0, calendar: Calendar = utc) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    static func exercise(_ id: String, seconds: Int = 30, reps: Int? = nil, bilateral: Bool = false, category: ActivityCategory = .mobility, level: Level = .beginner, intensity: Intensity = .gentle, loads: [MovementLimitation] = [], equipment: [Equipment] = [.none]) -> Exercise {
        Exercise(
            id: id, version: 1, name: LocalizedText(en: id, es: id), category: category, muscleGroups: [], level: level, intensity: intensity, equipment: equipment,
            description: LocalizedText(en: "d", es: "d"), instructions: [LocalizedText(en: "cue", es: "señal")],
            defaultMeasure: reps.map { .reps(count: $0, secondsPerRep: 3) } ?? .time(seconds: seconds),
            bilateral: bilateral, easierAlternatives: [], precautions: [], loads: loads, media: .pending, audio: nil,
            review: ContentReview(status: .pendingProfessionalReview), publication: .published
        )
    }

    static func step(_ exerciseId: String, sets: Int = 1, rest: Int = 0) -> ActivityStep {
        ActivityStep(id: exerciseId, kind: .exercise, exerciseId: exerciseId, measure: nil, sets: sets, restBetweenSetsSeconds: rest, cue: nil, seconds: nil)
    }

    static func activity(_ id: String = "a1", category: ActivityCategory = .mobility, minutes: Int = 5, blocks: [ActivityBlock], intensity: Intensity = .gentle, level: Level = .beginner, premium: Bool = false, goals: [PersonalGoalKind] = [], equipment: [Equipment] = [.none]) -> GuidedActivity {
        GuidedActivity(
            id: id, version: 1, title: LocalizedText(en: id, es: id), subtitle: "s", category: category, minutes: minutes, level: level, intensity: intensity,
            equipment: equipment, goals: goals, description: LocalizedText(en: "d", es: "d"), objective: "o", warnings: ["w"], alternativeIds: [], blocks: blocks,
            isPremium: premium, suggestedOfflineMode: .body, isFreeform: false, bestDayParts: DayPart.allCases, artSeed: 1,
            review: ContentReview(status: .pendingProfessionalReview), publication: .published, tags: []
        )
    }

    static func block(_ steps: [ActivityStep], rounds: Int = 1, restBetweenRounds: Int = 0) -> ActivityBlock {
        ActivityBlock(id: "b", title: "Block", rounds: rounds, restBetweenRoundsSeconds: restBetweenRounds, steps: steps)
    }

    static var library: ContentLibrary {
        get throws { try ContentLibrary.bundled() }
    }

    static func activitySession(_ library: ContentLibrary, activityId: String, start: Date, activeSeconds: Int, status: ActivitySessionStatus = .completed, offline: UUID? = nil) -> ActivitySession {
        let activity = library.activity(activityId)!
        return ActivitySession(id: UUID(), activityId: activityId, activityVersion: 1, category: activity.category, startedAt: start, endedAt: start.addingTimeInterval(Double(activeSeconds)), status: status, activeSeconds: activeSeconds, completedSegments: 10, totalSegments: 10, completions: [], offlineSessionId: offline, reflection: nil, perceivedEffort: nil)
    }

    static func onboardedState(now: Date) -> AppState {
        var state = AppState()
        state.profile = UserProfile(createdAt: now, evolutionSeed: 42)
        state.onboarding = OnboardingState(completedAt: now, lastStage: .firstAction)
        state.preferences.goals = [PersonalGoal(kind: .flexibility), PersonalGoal(kind: .lessPhone)]
        return state
    }
}
