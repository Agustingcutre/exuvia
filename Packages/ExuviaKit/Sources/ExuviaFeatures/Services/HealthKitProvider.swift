import Foundation
import ExuviaCore

#if os(iOS) && canImport(HealthKit)
import HealthKit

/// Apple Health adapter (§20). Reads only what the person allows, writes
/// EXUVIA activities as workouts once each, and never leaves the device.
///
/// Requires the HealthKit entitlement and `NSHealthShareUsageDescription` /
/// `NSHealthUpdateUsageDescription` (project.yml). HealthKit never tells an app
/// which *read* types were granted: an empty result is reported as "no data",
/// never as "denied".
public final class HealthKitProvider: WellnessProvider, @unchecked Sendable {
    public let kind: WearableProviderKind = .appleHealth
    private let store = HKHealthStore()

    public init() {}

    public var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    private static let quantityReads: [(HKQuantityTypeIdentifier, HealthMetricKind, HKStatisticsOptions, HKUnit)] = [
        (.stepCount, .steps, .cumulativeSum, .count()),
        (.distanceWalkingRunning, .distance, .cumulativeSum, .meter()),
        (.activeEnergyBurned, .activeEnergy, .cumulativeSum, .kilocalorie()),
        (.appleExerciseTime, .exerciseMinutes, .cumulativeSum, .minute()),
        (.restingHeartRate, .restingHeartRate, .discreteAverage, HKUnit.count().unitDivided(by: .minute())),
        (.heartRateVariabilitySDNN, .heartRateVariability, .discreteAverage, .secondUnit(with: .milli)),
        (.respiratoryRate, .respiratoryRate, .discreteAverage, HKUnit.count().unitDivided(by: .minute())),
    ]

    private var readTypes: Set<HKObjectType> {
        var types: Set<HKObjectType> = [HKObjectType.workoutType()]
        for (id, _, _, _) in Self.quantityReads { types.insert(HKQuantityType(id)) }
        types.insert(HKCategoryType(.sleepAnalysis))
        return types
    }

    public func requestAccess() async -> Bool {
        guard isAvailable else { return false }
        do {
            try await store.requestAuthorization(toShare: [HKObjectType.workoutType()], read: readTypes)
            return true
        } catch {
            return false
        }
    }

    public func fetch(since: Date, now: Date) async throws -> [HealthMetric] {
        guard isAvailable else { return [] }
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: since)
        var metrics: [HealthMetric] = []

        // Daily values: sums for activity, averages for heart and breathing.
        for (id, kind, options, unit) in Self.quantityReads {
            let type = HKQuantityType(id)
            let predicate = HKQuery.predicateForSamples(withStart: start, end: now)
            let descriptor = HKStatisticsCollectionQueryDescriptor(
                predicate: HKSamplePredicate.quantitySample(type: type, predicate: predicate),
                options: options,
                anchorDate: start,
                intervalComponents: DateComponents(day: 1))
            guard let collection = try? await descriptor.result(for: store) else { continue }
            collection.enumerateStatistics(from: start, to: now) { stats, _ in
                let quantity = options == .cumulativeSum ? stats.sumQuantity() : stats.averageQuantity()
                guard let quantity else { return }
                let sources = (stats.sources ?? []).map(\.name).sorted().joined(separator: ", ")
                metrics.append(HealthMetric(
                    kind: kind, value: quantity.doubleValue(for: unit), start: stats.startDate, end: min(stats.endDate, now),
                    provider: .appleHealth, sourceName: sources.isEmpty ? "Apple Health" : sources,
                    method: kind == .heartRateVariability ? "SDNN" : nil, fetchedAt: now))
            }
        }

        // Sleep: asleep stages only (not "in bed"), merged per night in ExuviaCore.
        let asleep = Set(HKCategoryValueSleepAnalysis.allAsleepValues.map(\.rawValue))
        let sleepDescriptor = HKSampleQueryDescriptor(
            predicates: [.categorySample(type: HKCategoryType(.sleepAnalysis), predicate: HKQuery.predicateForSamples(withStart: start.addingTimeInterval(-12 * 3600), end: now))],
            sortDescriptors: [SortDescriptor(\.startDate)])
        if let samples = try? await sleepDescriptor.result(for: store) {
            let intervals = samples.filter { asleep.contains($0.value) }.map { (interval: DateInterval(start: $0.startDate, end: $0.endDate), source: $0.sourceRevision.source.name) }
            metrics += WellnessEngine.sleepNights(intervals, provider: .appleHealth, fetchedAt: now, calendar: calendar)
        }

        // Workouts from other apps and devices. EXUVIA's own are skipped: they are
        // already activity sessions and must not be counted twice.
        let workoutDescriptor = HKSampleQueryDescriptor(
            predicates: [.workout(HKQuery.predicateForSamples(withStart: start, end: now))],
            sortDescriptors: [SortDescriptor(\.startDate)])
        if let workouts = try? await workoutDescriptor.result(for: store) {
            let ownBundle = Bundle.main.bundleIdentifier ?? ""
            for w in workouts where w.sourceRevision.source.bundleIdentifier != ownBundle {
                metrics.append(HealthMetric(kind: .workout, value: w.duration, start: w.startDate, end: w.endDate, provider: .appleHealth, sourceName: w.sourceRevision.source.name, fetchedAt: now))
            }
        }
        return metrics
    }

    /// Saves a finished activity as a workout. Idempotent: the activity session
    /// id is stored as `HKMetadataKeyExternalUUID` and checked first.
    public func record(_ session: ActivitySession, title: String) async -> Bool {
        guard isAvailable, store.authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized,
              let end = session.endedAt, session.activeSeconds >= 60 else { return false }
        let existing = HKSampleQueryDescriptor(
            predicates: [.workout(HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeyExternalUUID, allowedValues: [session.id.uuidString]))],
            sortDescriptors: [], limit: 1)
        if let found = try? await existing.result(for: store), !found.isEmpty { return true }

        let configuration = HKWorkoutConfiguration()
        configuration.activityType = Self.activityType(session.category)
        let builder = HKWorkoutBuilder(healthStore: store, configuration: configuration, device: .local())
        do {
            try await builder.beginCollection(at: session.startedAt)
            try await builder.addMetadata([HKMetadataKeyExternalUUID: session.id.uuidString, HKMetadataKeyWorkoutBrandName: "EXUVIA"])
            try await builder.endCollection(at: end)
            _ = try await builder.finishWorkout()
            return true
        } catch {
            builder.discardWorkout()
            return false
        }
    }

    static func activityType(_ category: ActivityCategory) -> HKWorkoutActivityType {
        switch category {
        case .mobility: return .flexibility
        case .training: return .functionalStrengthTraining
        case .yoga: return .yoga
        case .mind: return .mindAndBody
        case .outdoor: return .walking
        case .life: return .other
        }
    }
}
#endif

/// Real adapter where HealthKit exists; elsewhere nothing is offered.
public enum WellnessProviderFactory {
    public static func make() -> [WellnessProvider] {
        #if os(iOS) && canImport(HealthKit)
        return [HealthKitProvider()]
        #else
        return []
        #endif
    }
}
