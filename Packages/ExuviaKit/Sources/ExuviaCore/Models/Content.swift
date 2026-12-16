import Foundation

// MARK: - Review & publication

public enum ReviewStatus: String, Codable, Sendable {
    /// Written during development; must be reviewed by a qualified professional
    /// before commercial launch. The UI labels this content as preliminary.
    case pendingProfessionalReview = "pending_professional_review"
    case inReview = "in_review"
    case approved
    case rejected
}

public enum PublicationStatus: String, Codable, Sendable {
    case draft, published, retired
}

public struct ContentReview: Codable, Hashable, Sendable {
    public var status: ReviewStatus
    public var reviewer: String?
    public var credential: String?
    public var reviewedAt: Date?
    public var notes: String?

    public init(status: ReviewStatus, reviewer: String? = nil, credential: String? = nil, reviewedAt: Date? = nil, notes: String? = nil) {
        self.status = status
        self.reviewer = reviewer
        self.credential = credential
        self.reviewedAt = reviewedAt
        self.notes = notes
    }
}

// MARK: - Media

public enum MediaKind: String, Codable, Sendable {
    case illustration, animation, video, audio, procedural
}

public enum MediaStatus: String, Codable, Sendable {
    /// No definitive asset exists. The player renders an explicit, labelled
    /// placeholder and never presents decoration as a technical demonstration.
    case placeholder
    case licensed
    case original
}

public struct ExerciseMedia: Codable, Hashable, Sendable {
    public var kind: MediaKind
    public var status: MediaStatus
    public var assetName: String?
    public var license: String?

    public static let pending = ExerciseMedia(kind: .procedural, status: .placeholder, assetName: nil, license: nil)
}

// MARK: - Exercise

public enum ExerciseMeasure: Codable, Hashable, Sendable {
    case time(seconds: Int)
    case reps(count: Int, secondsPerRep: Int)

    private enum CodingKeys: String, CodingKey { case type, seconds, count, secondsPerRep }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        switch try c.decode(String.self, forKey: .type) {
        case "reps":
            self = .reps(count: try c.decode(Int.self, forKey: .count), secondsPerRep: try c.decodeIfPresent(Int.self, forKey: .secondsPerRep) ?? 3)
        default:
            self = .time(seconds: try c.decode(Int.self, forKey: .seconds))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .time(let s):
            try c.encode("time", forKey: .type); try c.encode(s, forKey: .seconds)
        case .reps(let n, let spr):
            try c.encode("reps", forKey: .type); try c.encode(n, forKey: .count); try c.encode(spr, forKey: .secondsPerRep)
        }
    }

    /// Estimated duration used for planning (reps are estimated, the user confirms completion).
    public var estimatedSeconds: Int {
        switch self {
        case .time(let s): return s
        case .reps(let n, let spr): return n * spr
        }
    }
}

public struct Exercise: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var version: Int
    public var name: LocalizedText
    public var category: ActivityCategory
    public var muscleGroups: [String]
    public var level: Level
    public var intensity: Intensity
    public var equipment: [Equipment]
    public var description: LocalizedText
    /// Short technique cues spoken by the voice guide, one per array element.
    public var instructions: [LocalizedText]
    public var defaultMeasure: ExerciseMeasure
    /// True when the exercise is performed on each side (left/right).
    public var bilateral: Bool
    /// IDs of easier alternatives.
    public var easierAlternatives: [String]
    public var precautions: [LocalizedText]
    /// Areas this exercise loads; filtered out when the user declares a limitation.
    public var loads: [MovementLimitation]
    public var media: ExerciseMedia
    public var audio: ExerciseMedia?
    public var review: ContentReview
    public var publication: PublicationStatus
}

// MARK: - Guided activity

public enum StepKind: String, Codable, Sendable {
    case warmup, exercise, rest, transition, cooldown, breathing, reflection, freeform
}

public struct ActivityStep: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var kind: StepKind
    /// Exercise reference. Instructions/media are never duplicated in activities.
    public var exerciseId: String?
    /// Overrides the exercise default measure for this step.
    public var measure: ExerciseMeasure?
    public var sets: Int
    public var restBetweenSetsSeconds: Int
    /// Optional cue for steps without an exercise (rest, freeform, reflection).
    public var cue: LocalizedText?
    /// Free-form steps (reading, walking) can last long; seconds.
    public var seconds: Int?
}

public struct ActivityBlock: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var title: LocalizedText
    /// Number of rounds for circuits; 1 for linear blocks.
    public var rounds: Int
    public var restBetweenRoundsSeconds: Int
    public var steps: [ActivityStep]
}

public struct GuidedActivity: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var version: Int
    public var title: LocalizedText
    public var subtitle: LocalizedText
    public var category: ActivityCategory
    public var minutes: Int
    public var level: Level
    public var intensity: Intensity
    public var equipment: [Equipment]
    public var goals: [PersonalGoalKind]
    public var description: LocalizedText
    public var objective: LocalizedText
    public var warnings: [LocalizedText]
    public var alternativeIds: [String]
    public var blocks: [ActivityBlock]
    public var isPremium: Bool
    /// Suggest OFFLINE mode to pair with this activity.
    public var suggestedOfflineMode: OfflineModeKind
    /// True when the activity is performed away from the screen (walk, reading):
    /// the player becomes a calm timer instead of an exercise sequence.
    public var isFreeform: Bool
    public var bestDayParts: [DayPart]
    /// Art direction seed for generative cover artwork.
    public var artSeed: Int
    public var review: ContentReview
    public var publication: PublicationStatus
    public var tags: [String]
}

public struct ActivityCollection: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var title: LocalizedText
    public var subtitle: LocalizedText
    public var activityIds: [String]
}

// MARK: - Programs

public struct ProgramDay: Codable, Hashable, Sendable, Identifiable {
    public var id: String { "day-\(index)" }
    /// 1-based day index within the program (not a calendar date).
    public var index: Int
    public var title: LocalizedText
    public var activityIds: [String]
    /// Optional OFFLINE target for the day in minutes.
    public var offlineMinutes: Int?
    public var isRestDay: Bool
    public var reflectionPrompt: LocalizedText?
}

public struct TransformationProgram: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var version: Int
    public var title: LocalizedText
    public var subtitle: LocalizedText
    public var objective: LocalizedText
    public var dimension: DimensionKind
    public var days: [ProgramDay]
    public var milestones: [Int]
    public var isPremium: Bool
    public var review: ContentReview
    public var publication: PublicationStatus

    public var durationDays: Int { days.count }
}

/// The root of the versioned content bundle.
public struct ContentBundle: Codable, Sendable {
    public var schemaVersion: Int
    public var contentVersion: String
    public var exercises: [Exercise]
    public var activities: [GuidedActivity]
    public var collections: [ActivityCollection]
    public var programs: [TransformationProgram]
}
