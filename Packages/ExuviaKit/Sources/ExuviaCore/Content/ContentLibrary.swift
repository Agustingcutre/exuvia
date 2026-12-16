import Foundation

public enum ContentError: Error, CustomStringConvertible {
    case resourceMissing(String)
    case decoding(String)
    case invalid([String])

    public var description: String {
        switch self {
        case .resourceMissing(let name): return "Content resource missing: \(name)"
        case .decoding(let message): return "Content decoding failed: \(message)"
        case .invalid(let issues): return "Content invalid:\n- " + issues.joined(separator: "\n- ")
        }
    }
}

/// Read-only, validated, indexed content catalog.
///
/// Content is shipped as versioned JSON inside the app bundle (local-first).
/// The same schema can later be served from Supabase without app changes.
public struct ContentLibrary: Sendable {
    public let version: String
    public let exercises: [String: Exercise]
    public let activities: [GuidedActivity]
    public let collections: [ActivityCollection]
    public let programs: [TransformationProgram]
    private let activityIndex: [String: GuidedActivity]

    public init(bundle content: ContentBundle) {
        version = content.contentVersion
        exercises = Dictionary(content.exercises.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        activities = content.activities.filter { $0.publication == .published }
        collections = content.collections
        programs = content.programs.filter { $0.publication == .published }
        activityIndex = Dictionary(activities.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    }

    public static func decode(_ data: Data) throws -> ContentBundle {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do {
            return try decoder.decode(ContentBundle.self, from: data)
        } catch {
            throw ContentError.decoding(String(describing: error))
        }
    }

    /// Loads the bundled catalog shipped with ExuviaCore.
    public static func bundledData() throws -> Data {
        guard let url = Bundle.module.url(forResource: "content", withExtension: "json") else {
            throw ContentError.resourceMissing("content.json")
        }
        return try Data(contentsOf: url)
    }

    public static func bundled() throws -> ContentLibrary {
        let bundle = try decode(try bundledData())
        let issues = ContentValidator.validate(bundle)
        guard issues.isEmpty else { throw ContentError.invalid(issues) }
        return ContentLibrary(bundle: bundle)
    }

    public func activity(_ id: String) -> GuidedActivity? { activityIndex[id] }
    public func program(_ id: String) -> TransformationProgram? { programs.first { $0.id == id } }

    public func activities(in category: ActivityCategory) -> [GuidedActivity] {
        activities.filter { $0.category == category }
    }

    public func plan(for activity: GuidedActivity) throws -> SessionPlan {
        try SessionPlanBuilder.build(activity, exercises: exercises)
    }

    /// Movement areas loaded by any exercise in the activity.
    public func loads(of activity: GuidedActivity) -> Set<MovementLimitation> {
        var result = Set<MovementLimitation>()
        for block in activity.blocks {
            for step in block.steps {
                if let id = step.exerciseId, let exercise = exercises[id] { result.formUnion(exercise.loads) }
            }
        }
        return result
    }

    /// Ordered, unique exercises included in an activity (for the detail screen).
    public func exercises(of activity: GuidedActivity) -> [Exercise] {
        var seen = Set<String>()
        var result: [Exercise] = []
        for block in activity.blocks {
            for step in block.steps {
                if let id = step.exerciseId, let exercise = exercises[id], seen.insert(id).inserted { result.append(exercise) }
            }
        }
        return result
    }

    public var isAnyContentPendingReview: Bool {
        activities.contains { $0.review.status != .approved } || exercises.values.contains { $0.review.status != .approved }
    }
}

// MARK: - Filtering

public struct ActivityFilter: Equatable, Sendable {
    public var categories: Set<ActivityCategory> = []
    public var maxMinutes: Int?
    public var levels: Set<Level> = []
    public var intensities: Set<Intensity> = []
    /// Only activities whose equipment is a subset of this set.
    public var availableEquipment: Set<Equipment>?
    public var goal: PersonalGoalKind?
    public var freeOnly = false
    public var query = ""

    public init() {}

    public var isEmpty: Bool { self == ActivityFilter() }

    public func matches(_ activity: GuidedActivity, language: String) -> Bool {
        if !categories.isEmpty && !categories.contains(activity.category) { return false }
        if let maxMinutes, activity.minutes > maxMinutes { return false }
        if !levels.isEmpty && !levels.contains(activity.level) { return false }
        if !intensities.isEmpty && !intensities.contains(activity.intensity) { return false }
        if let availableEquipment {
            let needed = Set(activity.equipment).subtracting([.none])
            if !needed.isSubset(of: availableEquipment) { return false }
        }
        if let goal, !activity.goals.contains(goal) { return false }
        if freeOnly && activity.isPremium { return false }
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !q.isEmpty {
            let haystack = [activity.title.resolve(language), activity.subtitle.resolve(language), activity.tags.joined(separator: " ")].joined(separator: " ").lowercased()
            if !haystack.contains(q) { return false }
        }
        return true
    }
}
