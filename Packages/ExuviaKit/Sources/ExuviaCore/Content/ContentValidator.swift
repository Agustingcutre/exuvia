import Foundation

/// Structural validation of the content bundle. Runs in unit tests and at
/// load time (debug builds fail loudly; release builds refuse invalid content).
public enum ContentValidator {
    public static let supportedSchemaVersion = 1
    /// Planned session duration must be within this ratio of the declared minutes.
    public static let durationTolerance = 0.35

    public static func validate(_ bundle: ContentBundle) -> [String] {
        var issues: [String] = []
        if bundle.schemaVersion != supportedSchemaVersion {
            issues.append("Unsupported schema version \(bundle.schemaVersion)")
        }

        var exerciseIds = Set<String>()
        for exercise in bundle.exercises {
            if !exerciseIds.insert(exercise.id).inserted { issues.append("Duplicate exercise id \(exercise.id)") }
            for missing in exercise.name.missingLanguages { issues.append("Exercise \(exercise.id) name missing \(missing)") }
            for missing in exercise.description.missingLanguages { issues.append("Exercise \(exercise.id) description missing \(missing)") }
            if exercise.instructions.isEmpty { issues.append("Exercise \(exercise.id) has no instructions") }
            for (i, instruction) in exercise.instructions.enumerated() {
                for missing in instruction.missingLanguages { issues.append("Exercise \(exercise.id) instruction \(i) missing \(missing)") }
            }
            if exercise.defaultMeasure.estimatedSeconds <= 0 { issues.append("Exercise \(exercise.id) has non-positive duration") }
        }
        let exercisesById = Dictionary(bundle.exercises.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for exercise in bundle.exercises {
            for alt in exercise.easierAlternatives where exercisesById[alt] == nil {
                issues.append("Exercise \(exercise.id) references unknown alternative \(alt)")
            }
        }

        var activityIds = Set<String>()
        for activity in bundle.activities {
            if !activityIds.insert(activity.id).inserted { issues.append("Duplicate activity id \(activity.id)") }
            for missing in activity.title.missingLanguages { issues.append("Activity \(activity.id) title missing \(missing)") }
            for missing in activity.description.missingLanguages { issues.append("Activity \(activity.id) description missing \(missing)") }
            if !activity.category.durationRange.contains(activity.minutes) {
                issues.append("Activity \(activity.id) duration \(activity.minutes) outside \(activity.category) range")
            }
            for block in activity.blocks {
                for step in block.steps {
                    if let id = step.exerciseId, exercisesById[id] == nil {
                        issues.append("Activity \(activity.id) references unknown exercise \(id)")
                    }
                }
            }
            if let plan = try? SessionPlanBuilder.build(activity, exercises: exercisesById) {
                let planned = Double(plan.totalSeconds) / 60
                let declared = Double(activity.minutes)
                if abs(planned - declared) / declared > durationTolerance {
                    issues.append("Activity \(activity.id) plans \(Int(planned.rounded())) min but declares \(activity.minutes)")
                }
            } else {
                issues.append("Activity \(activity.id) cannot build a session plan")
            }
            if activity.category != .life && activity.category != .outdoor && activity.category != .mind && activity.warnings.isEmpty {
                issues.append("Physical activity \(activity.id) has no safety warnings")
            }
        }
        for activity in bundle.activities {
            for alt in activity.alternativeIds where !activityIds.contains(alt) {
                issues.append("Activity \(activity.id) references unknown alternative \(alt)")
            }
        }

        for collection in bundle.collections {
            for id in collection.activityIds where !activityIds.contains(id) {
                issues.append("Collection \(collection.id) references unknown activity \(id)")
            }
        }

        for program in bundle.programs {
            let indices = program.days.map(\.index)
            if indices != Array(1...max(1, program.days.count)) { issues.append("Program \(program.id) day indices are not 1...n") }
            for day in program.days {
                for id in day.activityIds where !activityIds.contains(id) {
                    issues.append("Program \(program.id) day \(day.index) references unknown activity \(id)")
                }
                if !day.isRestDay && day.activityIds.isEmpty && day.offlineMinutes == nil {
                    issues.append("Program \(program.id) day \(day.index) has nothing to do")
                }
            }
            let restDays = program.days.filter(\.isRestDay).count
            if program.dimension == .body && program.days.count >= 7 && restDays == 0 {
                issues.append("Program \(program.id) has no rest days")
            }
        }
        return issues
    }
}
