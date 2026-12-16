import Foundation

/// One timed (or rep-based) unit of a guided session. Building activities from
/// blocks/steps/sets/rounds into a flat list of segments lets a single engine
/// run mobility, training, yoga, meditation and freeform experiences alike.
public struct SessionSegment: Codable, Hashable, Sendable, Identifiable {
    public enum Kind: String, Codable, Sendable {
        case warmup, exercise, rest, transition, sideSwitch, cooldown, breathing, reflection, freeform
    }
    public enum Side: String, Codable, Sendable { case left, right }

    public var id: Int { index }
    public var index: Int
    public var kind: Kind
    public var exerciseId: String?
    public var title: LocalizedText
    public var cues: [LocalizedText]
    /// Planned seconds. For rep-based segments this is an estimate; the segment
    /// waits for the user to confirm instead of auto-advancing.
    public var seconds: Int
    public var reps: Int?
    public var side: Side?
    public var setNumber: Int
    public var setCount: Int
    public var round: Int
    public var roundCount: Int
    public var blockTitle: LocalizedText

    public var isRepBased: Bool { reps != nil }
    public var countsAsExercise: Bool { [.warmup, .exercise, .cooldown, .breathing, .freeform, .reflection].contains(kind) }
}

public struct SessionPlan: Codable, Hashable, Sendable {
    public var activityId: String
    public var activityVersion: Int
    public var title: LocalizedText
    public var category: ActivityCategory
    public var isFreeform: Bool
    public var segments: [SessionSegment]

    public var totalSeconds: Int { segments.reduce(0) { $0 + $1.seconds } }

    /// Maps segment index -> exercise ordinal (what the user perceives as
    /// "Exercise 4 of 10"). Sets and the second side share the same ordinal.
    public var exerciseOrdinals: [Int: Int] {
        var map: [Int: Int] = [:]
        var count = 0
        for segment in segments where segment.countsAsExercise {
            if segment.setNumber == 1 && segment.side != .right { count += 1 }
            map[segment.index] = max(1, count)
        }
        return map
    }

    public var exerciseCount: Int { exerciseOrdinals.values.max() ?? 0 }
}

public enum SessionPlanError: Error, Equatable {
    case missingExercise(String)
    case emptyPlan
}

public enum SessionPlanBuilder {
    public static let countdownSeconds = 3
    public static let transitionSeconds = 5
    public static let sideSwitchSeconds = 5

    public static func build(_ activity: GuidedActivity, exercises: [String: Exercise]) throws -> SessionPlan {
        var segments: [SessionSegment] = []
        func append(_ make: (Int) -> SessionSegment) { segments.append(make(segments.count)) }

        for block in activity.blocks {
            let rounds = max(1, block.rounds)
            for round in 1...rounds {
                for step in block.steps {
                    switch step.kind {
                    case .rest:
                        let seconds = step.seconds ?? 30
                        append { SessionSegment(index: $0, kind: .rest, exerciseId: nil, title: LocalizedText(en: "Rest", es: "Descanso"), cues: step.cue.map { [$0] } ?? [], seconds: seconds, reps: nil, side: nil, setNumber: 1, setCount: 1, round: round, roundCount: rounds, blockTitle: block.title) }
                    case .transition:
                        append { SessionSegment(index: $0, kind: .transition, exerciseId: nil, title: step.cue ?? LocalizedText(en: "Get ready", es: "Prepárate"), cues: [], seconds: step.seconds ?? transitionSeconds, reps: nil, side: nil, setNumber: 1, setCount: 1, round: round, roundCount: rounds, blockTitle: block.title) }
                    case .freeform where step.exerciseId == nil, .reflection where step.exerciseId == nil:
                        let kind: SessionSegment.Kind = step.kind == .reflection ? .reflection : .freeform
                        append { SessionSegment(index: $0, kind: kind, exerciseId: nil, title: step.cue ?? activity.title, cues: step.cue.map { [$0] } ?? [], seconds: step.seconds ?? activity.minutes * 60, reps: nil, side: nil, setNumber: 1, setCount: 1, round: round, roundCount: rounds, blockTitle: block.title) }
                    default:
                        guard let exerciseId = step.exerciseId else { continue }
                        guard let exercise = exercises[exerciseId] else { throw SessionPlanError.missingExercise(exerciseId) }
                        let measure = step.measure ?? exercise.defaultMeasure
                        let kind = segmentKind(for: step.kind)
                        let sets = max(1, step.sets)
                        // A short "get ready" transition precedes every exercise that
                        // is not directly preceded by a rest or another transition.
                        if let previous = segments.last, previous.kind != .rest, previous.kind != .transition {
                            append { SessionSegment(index: $0, kind: .transition, exerciseId: exerciseId, title: exercise.name, cues: [], seconds: transitionSeconds, reps: nil, side: nil, setNumber: 1, setCount: sets, round: round, roundCount: rounds, blockTitle: block.title) }
                        }
                        for set in 1...sets {
                            let sides: [SessionSegment.Side?] = exercise.bilateral ? [.left, .right] : [nil]
                            for (sideIndex, side) in sides.enumerated() {
                                if sideIndex > 0 {
                                    append { SessionSegment(index: $0, kind: .sideSwitch, exerciseId: exerciseId, title: LocalizedText(en: "Switch sides", es: "Cambia de lado"), cues: [], seconds: sideSwitchSeconds, reps: nil, side: side, setNumber: set, setCount: sets, round: round, roundCount: rounds, blockTitle: block.title) }
                                }
                                let reps: Int?
                                if case .reps(let count, _) = measure { reps = count } else { reps = nil }
                                append { SessionSegment(index: $0, kind: kind, exerciseId: exerciseId, title: exercise.name, cues: exercise.instructions, seconds: measure.estimatedSeconds, reps: reps, side: side, setNumber: set, setCount: sets, round: round, roundCount: rounds, blockTitle: block.title) }
                            }
                            if set < sets && step.restBetweenSetsSeconds > 0 {
                                append { SessionSegment(index: $0, kind: .rest, exerciseId: nil, title: LocalizedText(en: "Rest", es: "Descanso"), cues: [], seconds: step.restBetweenSetsSeconds, reps: nil, side: nil, setNumber: set, setCount: sets, round: round, roundCount: rounds, blockTitle: block.title) }
                            }
                        }
                    }
                }
                if round < rounds && block.restBetweenRoundsSeconds > 0 {
                    append { SessionSegment(index: $0, kind: .rest, exerciseId: nil, title: LocalizedText(en: "Rest between rounds", es: "Descanso entre rondas"), cues: [], seconds: block.restBetweenRoundsSeconds, reps: nil, side: nil, setNumber: 1, setCount: 1, round: round, roundCount: rounds, blockTitle: block.title) }
                }
            }
        }

        // A session never ends on a rest or transition.
        while let last = segments.last, last.kind == .rest || last.kind == .transition { segments.removeLast() }
        guard !segments.isEmpty else { throw SessionPlanError.emptyPlan }
        return SessionPlan(activityId: activity.id, activityVersion: activity.version, title: activity.title, category: activity.category, isFreeform: activity.isFreeform, segments: segments)
    }

    private static func segmentKind(for kind: StepKind) -> SessionSegment.Kind {
        switch kind {
        case .warmup: return .warmup
        case .cooldown: return .cooldown
        case .breathing: return .breathing
        case .reflection: return .reflection
        case .freeform: return .freeform
        default: return .exercise
        }
    }
}
