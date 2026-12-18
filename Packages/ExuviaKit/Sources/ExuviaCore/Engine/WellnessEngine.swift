import Foundation

/// One observation that may suggest a lighter day. Each carries its provider,
/// so the UI can say where it came from.
public enum WellnessSignal: Hashable, Sendable {
    /// The person said they feel low on energy today.
    case declaredLowEnergy
    /// Last night's sleep was clearly shorter than the person's own usual.
    case shortSleep(hours: Double, usualHours: Double, provider: WearableProviderKind)
    /// HRV below the person's own baseline, same provider and method.
    case lowHRV(provider: WearableProviderKind)
    /// Resting heart rate above the person's own baseline.
    case elevatedRestingHeartRate(provider: WearableProviderKind)
    /// The provider's own recovery score is in its low band (provider's scale, not ours).
    case lowProviderRecovery(value: Double, provider: WearableProviderKind)
}

/// A gentle nudge, never a verdict. It cannot authorize or forbid exercise (§37).
public struct WellnessHint: Equatable, Sendable {
    public enum Level: Equatable, Sendable {
        /// Prefer gentler options today.
        case lighter
        /// Nothing suggests changing course.
        case neutral
        /// No declaration and no device data: recommendations use preferences only.
        case noData
    }
    public var level: Level
    public var signals: [WellnessSignal]
    public init(level: Level, signals: [WellnessSignal]) { self.level = level; self.signals = signals }
    public static let noData = WellnessHint(level: .noData, signals: [])
}

/// Transparent, testable rules over authorized data (§20, §22).
///
/// - Device values are only compared with the same person's own history from
///   the same provider (and, for HRV, the same method). No cross-provider index.
/// - One device metric alone never changes the plan: at least two must agree.
/// - The person's own declaration counts on its own and always wins.
public enum WellnessEngine {
    public static let retentionDays = 30
    public static let baselineDays = 14
    public static let minimumBaselineSamples = 5

    /// Merges a fetch into stored metrics: same id replaces (newest read wins),
    /// anything older than the retention window is dropped.
    public static func merge(_ existing: [HealthMetric], with incoming: [HealthMetric], now: Date) -> [HealthMetric] {
        var byId: [String: HealthMetric] = [:]
        for m in existing + incoming {
            if let current = byId[m.id], current.fetchedAt > m.fetchedAt { continue }
            byId[m.id] = m
        }
        let cutoff = now.addingTimeInterval(-Double(retentionDays) * 86_400)
        return byId.values.filter { $0.end >= cutoff }.sorted { $0.start != $1.start ? $0.start < $1.start : $0.id < $1.id }
    }

    /// The most recent night of sleep that ended within the last 18 hours.
    public static func lastNightSleep(_ metrics: [HealthMetric], now: Date) -> HealthMetric? {
        metrics
            .filter { $0.kind == .sleepDuration && $0.end <= now && now.timeIntervalSince($0.end) < 18 * 3600 }
            .max { $0.end < $1.end }
    }

    /// Median of the same kind/provider/method over the baseline window before `date`.
    public static func baseline(_ kind: HealthMetricKind, provider: WearableProviderKind, method: String?, in metrics: [HealthMetric], before date: Date) -> Double? {
        let from = date.addingTimeInterval(-Double(baselineDays) * 86_400)
        let values = metrics
            .filter { $0.kind == kind && $0.provider == provider && $0.method == method && $0.end < date && $0.end >= from }
            .map(\.value)
            .sorted()
        guard values.count >= minimumBaselineSamples else { return nil }
        let mid = values.count / 2
        return values.count % 2 == 0 ? (values[mid - 1] + values[mid]) / 2 : values[mid]
    }

    public static func todaysCheckIn(_ checkIns: [EnergyCheckIn], now: Date, calendar: Calendar) -> EnergyCheckIn? {
        checkIns.filter { calendar.isDate($0.at, inSameDayAs: now) && $0.at <= now }.max { $0.at < $1.at }
    }

    public static func hint(_ state: WellnessState, now: Date, calendar: Calendar) -> WellnessHint {
        let declared = todaysCheckIn(state.checkIns, now: now, calendar: calendar)
        let devices = deviceSignals(state.metrics, now: now)

        if declared?.energy == .low {
            return WellnessHint(level: .lighter, signals: [.declaredLowEnergy] + devices)
        }
        if declared == nil && devices.isEmpty && state.metrics.allSatisfy({ now.timeIntervalSince($0.end) > 36 * 3600 }) {
            return .noData
        }
        // Feeling fine or energetic overrides device data: the person knows best.
        if declared != nil { return WellnessHint(level: .neutral, signals: devices) }
        return WellnessHint(level: devices.count >= 2 ? .lighter : .neutral, signals: devices)
    }

    /// Turns raw "asleep" intervals into one metric per night.
    ///
    /// - A night is keyed by the morning it ends in: intervals starting from 18:00
    ///   belong to the next day, those starting before 12:00 to the same day.
    ///   Daytime naps (12:00–18:00) are left out.
    /// - Overlapping intervals (watch and phone both recording) are merged, so a
    ///   night is never counted twice.
    public static func sleepNights(_ samples: [(interval: DateInterval, source: String)], provider: WearableProviderKind, fetchedAt: Date, calendar: Calendar) -> [HealthMetric] {
        var nights: [DayKey: [(interval: DateInterval, source: String)]] = [:]
        for sample in samples where sample.interval.duration > 0 {
            let hour = calendar.component(.hour, from: sample.interval.start)
            guard hour >= 18 || hour < 12 else { continue }
            let anchor = hour >= 18 ? (calendar.date(byAdding: .day, value: 1, to: sample.interval.start) ?? sample.interval.start) : sample.interval.start
            nights[DayKey(anchor, calendar: calendar), default: []].append(sample)
        }
        return nights.keys.sorted().compactMap { key in
            let items = nights[key] ?? []
            let merged = IntervalMath.union(items.map(\.interval))
            guard let first = merged.first, let last = merged.last else { return nil }
            let seconds = merged.reduce(0) { $0 + $1.duration }
            let sources = Array(Set(items.map(\.source))).sorted().joined(separator: ", ")
            return HealthMetric(kind: .sleepDuration, value: seconds, start: first.start, end: last.end, provider: provider, sourceName: sources, fetchedAt: fetchedAt)
        }
    }

    /// Device observations for the latest day, each against the person's own baseline.
    static func deviceSignals(_ metrics: [HealthMetric], now: Date) -> [WellnessSignal] {
        var signals: [WellnessSignal] = []
        let recentCutoff = now.addingTimeInterval(-36 * 3600)

        if let sleep = lastNightSleep(metrics, now: now),
           let usual = baseline(.sleepDuration, provider: sleep.provider, method: sleep.method, in: metrics, before: sleep.start) {
            let hours = sleep.value / 3600, usualHours = usual / 3600
            if hours < usualHours * 0.8 && usualHours - hours >= 1 {
                signals.append(.shortSleep(hours: hours, usualHours: usualHours, provider: sleep.provider))
            }
        }
        for kind in [HealthMetricKind.heartRateVariability, .restingHeartRate] {
            guard let latest = metrics.filter({ $0.kind == kind && $0.end >= recentCutoff && $0.end <= now }).max(by: { $0.end < $1.end }),
                  let usual = baseline(kind, provider: latest.provider, method: latest.method, in: metrics, before: latest.start) else { continue }
            if kind == .heartRateVariability && latest.value < usual * 0.8 { signals.append(.lowHRV(provider: latest.provider)) }
            if kind == .restingHeartRate && latest.value >= usual + 5 { signals.append(.elevatedRestingHeartRate(provider: latest.provider)) }
        }
        // Provider scores are read on the provider's own scale (WHOOP: 0–33 % is its low band).
        if let recovery = metrics.filter({ $0.kind == .providerRecovery && $0.end >= recentCutoff && $0.end <= now }).max(by: { $0.end < $1.end }),
           recovery.provider == .whoop, recovery.value < 34 {
            signals.append(.lowProviderRecovery(value: recovery.value, provider: recovery.provider))
        }
        return signals
    }
}
