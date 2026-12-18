import Foundation

/// Transparent, deterministic growth model for the EVOLUTION entity.
///
/// Principles (see PRODUCT_VISION.md):
/// - Growth is cumulative and never destroyed by a bad day or a pause.
/// - Daily contribution has diminishing returns, so overtraining never pays.
/// - Consistency (showing up on different days) matters more than volume.
/// - Balance across the dimensions the user chose is rewarded gently.
/// - It is an artistic representation, not a measurement of health or worth.
public enum EvolutionEngine {
    /// Max growth a single dimension can add in one day.
    public static let dailyDimensionCap: Double = 40
    /// Minutes at which a dimension reaches ~63% of its daily cap.
    public static let saturationMinutes: Double = 45
    public static let activeDayBonus: Double = 6
    public static let balanceBonus: Double = 4

    public static func contribution(minutes: Double) -> Double {
        guard minutes > 0 else { return 0 }
        return dailyDimensionCap * (1 - exp(-minutes / saturationMinutes))
    }

    public static func compute(events: [EvolutionEvent], goals: Set<PersonalGoalKind>, seed: UInt64, today: DayKey, calendar: Calendar = .current) -> EvolutionState {
        // Aggregate minutes per day per dimension (dedupe by event id first).
        var seen = Set<String>()
        var perDay: [DayKey: [DimensionKind: Double]] = [:]
        for event in events where seen.insert(event.id).inserted {
            perDay[event.day, default: [:]][event.dimension, default: 0] += event.minutes
        }

        let goalDimensions = Set(goals.flatMap(\.dimensions))
        var growth: Double = 0
        var byDimension: [DimensionKind: Double] = [:]

        for (_, dims) in perDay {
            var dayGrowth: Double = 0
            for (dimension, minutes) in dims {
                let value = contribution(minutes: minutes)
                byDimension[dimension, default: 0] += value
                dayGrowth += value
            }
            if dayGrowth > 0 { dayGrowth += activeDayBonus }
            // Touching two or more of the user's chosen dimensions in a day.
            let touched = Set(dims.filter { $0.value > 0 }.keys)
            if touched.intersection(goalDimensions).count >= 2 { dayGrowth += balanceBonus }
            growth += dayGrowth
        }

        let stage = EvolutionStage.allCases.last { growth >= $0.threshold } ?? .seed
        let stageProgress: Double
        if let next = stage.next {
            stageProgress = min(1, max(0, (growth - stage.threshold) / (next.threshold - stage.threshold)))
        } else {
            stageProgress = 1
        }

        let totalDimension = byDimension.values.reduce(0, +)
        let balance = totalDimension > 0 ? byDimension.mapValues { $0 / totalDimension } : [:]

        // Explicit types: the inline optional sums were slow to type-check on Swift 6.1.
        func minutes(on day: DayKey) -> Double {
            guard let values = perDay[day]?.values else { return 0 }
            return values.reduce(0.0, +)
        }
        let recentWindow: [DayKey] = (0..<14).map { today.adding(days: -$0, calendar: calendar) }
        let activeRecent: Int = recentWindow.filter { minutes(on: $0) >= 1 }.count
        let activeTotal: Int = perDay.keys.filter { minutes(on: $0) >= 1 }.count
        // Vitality dims gently with inactivity but has a floor: the entity rests, it never dies.
        let vitality = max(0.25, min(1, Double(activeRecent) / 10))

        return EvolutionState(
            stage: stage,
            growth: growth,
            stageProgress: stageProgress,
            balance: balance,
            vitality: activeTotal == 0 ? 0 : vitality,
            activeDaysLast14: activeRecent,
            totalActiveDays: activeTotal,
            seed: seed
        )
    }
}
