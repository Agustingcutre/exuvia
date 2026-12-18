import Foundation

// MARK: - Providers

/// Wearable and health data sources. EXUVIA works fully without any of them.
public enum WearableProviderKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case appleHealth, whoop, garmin, oura, fitbit, polar, samsungHealth, xiaomi
    public var id: String { rawValue }

    /// What this build can honestly do with the provider. Never claim more.
    public var integration: WearableIntegrationStatus {
        switch self {
        case .appleHealth: return .available
        case .whoop: return .needsBackend
        case .garmin, .oura, .fitbit, .polar, .samsungHealth, .xiaomi: return .planned
        }
    }
}

public enum WearableIntegrationStatus: String, Codable, Sendable {
    /// Implemented in the app (still subject to the user's permission and device).
    case available
    /// Client side designed, but OAuth needs EXUVIA's server and the provider's
    /// developer credentials, which do not exist yet. Not connectable.
    case needsBackend
    /// Architecture ready (adapter protocol); no implementation.
    case planned
}

// MARK: - Metrics

public enum HealthMetricKind: String, Codable, CaseIterable, Sendable {
    case steps, distance, activeEnergy, exerciseMinutes
    case restingHeartRate, heartRateVariability, respiratoryRate
    case sleepDuration
    case workout
    /// Proprietary scores (WHOOP Recovery, Oura Readiness, Garmin Body Battery…).
    /// Kept per provider and never combined with other providers' scores.
    case providerRecovery, providerStrain

    /// Canonical unit stored in `HealthMetric.unit`.
    public var unit: String {
        switch self {
        case .steps: return "count"
        case .distance: return "m"
        case .activeEnergy: return "kcal"
        case .exerciseMinutes: return "min"
        case .restingHeartRate: return "bpm"
        case .heartRateVariability: return "ms"
        case .respiratoryRate: return "breaths/min"
        case .sleepDuration, .workout: return "s"
        case .providerRecovery: return "%"
        case .providerStrain: return "provider-scale"
        }
    }

    public var isProprietary: Bool { self == .providerRecovery || self == .providerStrain }
}

/// One value from one provider for one period. Every metric says where it came
/// from, what it measures, in which unit, for which time and when it was read.
public struct HealthMetric: Codable, Hashable, Sendable, Identifiable {
    public var kind: HealthMetricKind
    public var value: Double
    public var unit: String
    /// Period the value describes (a night of sleep, a day of steps…).
    public var start: Date
    public var end: Date
    public var provider: WearableProviderKind
    /// Human-readable origin as reported by the provider ("Apple Watch", "iPhone").
    public var sourceName: String
    /// HRV methods differ (SDNN vs RMSSD); stored so values are never mixed.
    public var method: String?
    public var fetchedAt: Date

    public init(kind: HealthMetricKind, value: Double, start: Date, end: Date, provider: WearableProviderKind, sourceName: String, method: String? = nil, fetchedAt: Date) {
        self.kind = kind
        self.value = value
        self.unit = kind.unit
        self.start = start
        self.end = end
        self.provider = provider
        self.sourceName = String(sourceName.prefix(60))
        self.method = method
        self.fetchedAt = fetchedAt
    }

    /// Stable identity: the same provider/kind/period is one record, refreshed in
    /// place. A night is keyed by the day it ends (later syncs may widen it); a
    /// daily value by its day start; anything else by its exact start.
    public var id: String {
        let period: String
        switch kind {
        case .sleepDuration: period = "night-\(Int((end.timeIntervalSince1970 / 86_400).rounded(.down)))"
        default: period = "\(Int(start.timeIntervalSince1970))"
        }
        return "\(provider.rawValue):\(kind.rawValue):\(period)"
    }
}

public enum WearableConnectionStatus: String, Codable, Sendable {
    case connected, disconnected
}

public struct WearableConnection: Codable, Hashable, Sendable, Identifiable {
    public var provider: WearableProviderKind
    public var status: WearableConnectionStatus
    public var connectedAt: Date
    public var lastSyncAt: Date?
    /// Short, non-sensitive description of the last failure (never raw payloads).
    public var lastError: String?
    /// Whether finished EXUVIA activities are written back (Apple Health workouts).
    public var writesWorkouts: Bool
    public var id: String { provider.rawValue }

    public init(provider: WearableProviderKind, status: WearableConnectionStatus = .connected, connectedAt: Date, lastSyncAt: Date? = nil, lastError: String? = nil, writesWorkouts: Bool = true) {
        self.provider = provider
        self.status = status
        self.connectedAt = connectedAt
        self.lastSyncAt = lastSyncAt
        self.lastError = lastError
        self.writesWorkouts = writesWorkouts
    }
}

public enum DeclaredEnergy: String, Codable, Sendable, CaseIterable {
    case low, okay, high
}

/// How the person says they feel today. Their word outranks any sensor.
public struct EnergyCheckIn: Codable, Hashable, Sendable {
    public var energy: DeclaredEnergy
    public var at: Date
    public init(energy: DeclaredEnergy, at: Date) { self.energy = energy; self.at = at }
}

/// Everything wellness-related, stored locally (schema 2). Health values stay
/// on the device; they are never sent to analytics or shared by default.
public struct WellnessState: Codable, Hashable, Sendable {
    public var connections: [WearableConnection]
    public var metrics: [HealthMetric]
    public var checkIns: [EnergyCheckIn]

    public init(connections: [WearableConnection] = [], metrics: [HealthMetric] = [], checkIns: [EnergyCheckIn] = []) {
        self.connections = connections
        self.metrics = metrics
        self.checkIns = checkIns
    }

    public func connection(_ provider: WearableProviderKind) -> WearableConnection? {
        connections.first { $0.provider == provider && $0.status == .connected }
    }
}

// MARK: - Provider adapter

/// One adapter per provider. Adding Garmin or Oura means adding an adapter,
/// not changing the engines (§20 "Otros wearables").
public protocol WellnessProvider: AnyObject, Sendable {
    var kind: WearableProviderKind { get }
    /// False when the device or this build cannot use the provider at all.
    var isAvailable: Bool { get }
    /// Shows the provider's own permission flow. Returns false if it could not be shown.
    /// (HealthKit never reveals which read permissions were granted.)
    func requestAccess() async -> Bool
    /// Reads metrics for days since `since`. Empty is a valid answer.
    func fetch(since: Date, now: Date) async throws -> [HealthMetric]
    /// Writes a finished EXUVIA activity, once (deduplicated by session id).
    func record(_ session: ActivitySession, title: String) async -> Bool
}
