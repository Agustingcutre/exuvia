import Foundation

/// Product analytics events. Payloads are deliberately coarse: no free text,
/// no reflections, no screen-time numbers, no health data.
public enum AnalyticsEvent: Equatable, Sendable {
    case onboardingStarted
    case onboardingCompleted
    case permissionGranted(String)
    case firstOfflineSessionStarted
    case offlineSessionCompleted(mode: OfflineModeKind, minutesBucket: Int)
    case firstActivityStarted
    case activityCompleted(category: ActivityCategory, minutesBucket: Int)
    case ritualCompleted
    case programStarted(String)
    case programCompleted(String)
    case evolutionStageChanged(EvolutionStage)
    case reportShared
    case paywallViewed(source: String)
    case subscriptionStarted(productId: String)
    case subscriptionExpired
    /// Provider only: no health values ever go to analytics.
    case wearableConnected(WearableProviderKind)

    public var name: String {
        switch self {
        case .onboardingStarted: return "onboarding_started"
        case .onboardingCompleted: return "onboarding_completed"
        case .permissionGranted: return "permission_granted"
        case .firstOfflineSessionStarted: return "first_offline_session_started"
        case .offlineSessionCompleted: return "offline_session_completed"
        case .firstActivityStarted: return "first_activity_started"
        case .activityCompleted: return "activity_completed"
        case .ritualCompleted: return "ritual_completed"
        case .programStarted: return "program_started"
        case .programCompleted: return "program_completed"
        case .evolutionStageChanged: return "evolution_stage_changed"
        case .reportShared: return "report_shared"
        case .paywallViewed: return "paywall_viewed"
        case .subscriptionStarted: return "subscription_started"
        case .subscriptionExpired: return "subscription_expired"
        case .wearableConnected: return "wearable_connected"
        }
    }

    public var properties: [String: String] {
        switch self {
        case .permissionGranted(let p): return ["permission": p]
        case .offlineSessionCompleted(let mode, let bucket): return ["mode": mode.rawValue, "minutes_bucket": String(bucket)]
        case .activityCompleted(let category, let bucket): return ["category": category.rawValue, "minutes_bucket": String(bucket)]
        case .programStarted(let id), .programCompleted(let id): return ["program": id]
        case .evolutionStageChanged(let stage): return ["stage": String(stage.rawValue)]
        case .paywallViewed(let source): return ["source": source]
        case .subscriptionStarted(let id): return ["product": id]
        case .wearableConnected(let provider): return ["provider": provider.rawValue]
        default: return [:]
        }
    }

    /// Buckets minutes so exact durations are never transmitted.
    public static func bucket(_ minutes: Int) -> Int {
        switch minutes {
        case ..<5: return 0
        case ..<15: return 5
        case ..<30: return 15
        case ..<60: return 30
        default: return 60
        }
    }
}

/// Provider-agnostic sink. A third-party provider can be added behind this
/// protocol later; nothing is sent without the user's consent.
public protocol AnalyticsSink: Sendable {
    func track(_ event: AnalyticsEvent)
}

public struct NoopAnalytics: AnalyticsSink {
    public init() {}
    public func track(_ event: AnalyticsEvent) {}
}

/// Gate that drops every event unless the user opted in.
public final class ConsentingAnalytics: AnalyticsSink, @unchecked Sendable {
    private let sink: AnalyticsSink
    private let consent: @Sendable () -> Bool
    public init(sink: AnalyticsSink, consent: @escaping @Sendable () -> Bool) {
        self.sink = sink
        self.consent = consent
    }
    public func track(_ event: AnalyticsEvent) {
        guard consent() else { return }
        sink.track(event)
    }
}

/// Debug sink that prints events (never compiled into release behaviour by default).
public struct ConsoleAnalytics: AnalyticsSink {
    public init() {}
    public func track(_ event: AnalyticsEvent) {
        #if DEBUG
        print("[analytics]", event.name, event.properties)
        #endif
    }
}

extension DomainEvent {
    /// Maps domain events to analytics events.
    public var analytics: [AnalyticsEvent] {
        switch self {
        case .activityRecorded(_, let category, let minutes, let status) where status == .completed || status == .endedEarly:
            return [.activityCompleted(category: category, minutesBucket: AnalyticsEvent.bucket(minutes))]
        case .offlineStarted(_, _, _, let isFirst):
            return isFirst ? [.firstOfflineSessionStarted] : []
        case .offlineRecorded(_, let mode, let minutes, let status) where status == .completed:
            return [.offlineSessionCompleted(mode: mode, minutesBucket: AnalyticsEvent.bucket(minutes))]
        case .ritualCompleted(_, let partial):
            return partial ? [] : [.ritualCompleted]
        case .programCompleted(let id):
            return [.programCompleted(id)]
        case .evolutionStageChanged(_, let to):
            return [.evolutionStageChanged(to)]
        case .firstActivityStarted:
            return [.firstActivityStarted]
        default:
            return []
        }
    }
}
