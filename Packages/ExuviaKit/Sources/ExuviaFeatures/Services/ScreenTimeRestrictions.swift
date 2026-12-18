import Foundation
import ExuviaCore

#if os(iOS) && canImport(FamilyControls)
import FamilyControls
import ManagedSettings
import DeviceActivity
import SwiftUI

/// Real OFFLINE restrictions using Apple's Screen Time API.
///
/// - Authorization: `AuthorizationCenter.shared.requestAuthorization(for: .individual)`
///   (iOS 16+). Requires the Family Controls entitlement
///   (`com.apple.developer.family-controls`), which Apple must approve for
///   App Store distribution. Development builds can use it on device.
/// - Selection: `FamilyActivityPicker` returns opaque tokens. EXUVIA never sees
///   app names or usage numbers — by design of the API.
/// - Shields: one named `ManagedSettingsStore` per `RestrictionReason`. iOS
///   shields the union of all stores, so ending an activity clears only its
///   store while a schedule or a manual session keeps its own (§13, case 3).
/// - Automatic end: every reason has a DeviceActivity monitor with the same
///   name. The DeviceActivityMonitor extension applies schedule stores in
///   `intervalDidStart` and clears the matching store in `intervalDidEnd`, even
///   if the app was terminated or the phone restarted.
/// - Recovery: every store name ever written is remembered in the App Group;
///   `reconcile` clears any that no longer has a reason.
public final class FamilyControlsRestrictionController: RestrictionController, @unchecked Sendable {
    /// Store and activity used before schema 2; cleared during reconciliation.
    static let legacyStoreName = ManagedSettingsStore.Name("exuvia.offline")
    static let legacyActivityName = DeviceActivityName("exuvia.offline.session")
    static let selectionKey = "exuvia.familyActivitySelection"
    static let appliedStoresKey = "exuvia.restrictions.appliedStores"
    static let monitoredKey = "exuvia.restrictions.monitoredActivities"
    /// Daily limits: `[monitor name: configuration signature]` currently registered.
    static let monitoredLimitsKey = "exuvia.restrictions.monitoredLimits"
    /// Per-limit app choice and "reached at" (written by the extension); `<prefix><uuid-lowercase>`.
    static let limitSelectionPrefix = "exuvia.limit.selection."
    static let limitReachedPrefix = "exuvia.limit.reachedAt."

    private let defaults = UserDefaults(suiteName: SharedContainer.appGroupIdentifier) ?? .standard
    private let lock = NSLock()

    public init() {}

    public var selection: FamilyActivitySelection {
        get {
            guard let data = defaults.data(forKey: Self.selectionKey),
                  let value = try? PropertyListDecoder().decode(FamilyActivitySelection.self, from: data) else { return FamilyActivitySelection() }
            return value
        }
        set {
            if let data = try? PropertyListEncoder().encode(newValue) { defaults.set(data, forKey: Self.selectionKey) }
        }
    }

    public var hasSelection: Bool {
        let s = selection
        return !s.applicationTokens.isEmpty || !s.categoryTokens.isEmpty || !s.webDomainTokens.isEmpty
    }

    // MARK: Per-limit app choice

    private static func key(_ prefix: String, _ id: UUID) -> String { prefix + id.uuidString.lowercased() }

    public func limitSelection(_ id: UUID) -> FamilyActivitySelection {
        guard let data = defaults.data(forKey: Self.key(Self.limitSelectionPrefix, id)),
              let value = try? PropertyListDecoder().decode(FamilyActivitySelection.self, from: data) else { return FamilyActivitySelection() }
        return value
    }

    public func setLimitSelection(_ selection: FamilyActivitySelection, for id: UUID) {
        if let data = try? PropertyListEncoder().encode(selection) { defaults.set(data, forKey: Self.key(Self.limitSelectionPrefix, id)) }
    }

    public var canPickApps: Bool { true }

    public func limitSelectionCount(_ id: UUID) -> Int {
        let s = limitSelection(id)
        return s.applicationTokens.count + s.categoryTokens.count + s.webDomainTokens.count
    }

    public func limitReachedAt(_ id: UUID) -> Date? {
        let t = defaults.double(forKey: Self.key(Self.limitReachedPrefix, id))
        return t > 0 ? Date(timeIntervalSince1970: t) : nil
    }

    /// Stable fingerprint of a limit's configuration (FNV-1a over minutes + selection bytes),
    /// so monitors are re-registered only when something changed: restarting a
    /// monitor would otherwise reset today's count on older iOS versions.
    private func signature(_ limit: AppUsageLimit) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        let bytes = Array("\(limit.minutesPerDay)|".utf8) + [UInt8](defaults.data(forKey: Self.key(Self.limitSelectionPrefix, limit.id)) ?? Data())
        for b in bytes { hash = (hash ^ UInt64(b)) &* 0x0000_0100_0000_01B3 }
        return String(hash, radix: 16)
    }

    private func thresholdEvent(_ s: FamilyActivitySelection, minutes: Int) -> DeviceActivityEvent {
        let threshold = DateComponents(minute: minutes)
        if #available(iOS 17.4, *) {
            // Counts what was already used today, so a limit created in the
            // afternoon still means "N minutes today".
            return DeviceActivityEvent(applications: s.applicationTokens, categories: s.categoryTokens, webDomains: s.webDomainTokens, threshold: threshold, includesPastActivity: true)
        }
        return DeviceActivityEvent(applications: s.applicationTokens, categories: s.categoryTokens, webDomains: s.webDomainTokens, threshold: threshold)
    }

    private func forgetReached(_ id: UUID) { defaults.removeObject(forKey: Self.key(Self.limitReachedPrefix, id)) }

    public func syncLimits(_ limits: [AppUsageLimit]) async -> RestrictionState {
        let center = DeviceActivityCenter()
        let approved = currentAuthorization() == .approved
        var registered = (defaults.dictionary(forKey: Self.monitoredLimitsKey) as? [String: String]) ?? [:]
        var wanted: [String: (AppUsageLimit, String)] = [:]
        if approved {
            for limit in limits where limit.isEnabled && limitSelectionCount(limit.id) > 0 {
                wanted[limit.reason.storeName] = (limit, signature(limit))
            }
        }
        // Deleted, paused or emptied limits: stop watching and lift their pause now.
        for name in registered.keys where wanted[name] == nil {
            center.stopMonitoring([DeviceActivityName(name)])
            clear(storeName: name)
            if let reason = RestrictionReason(name: name) { forgetReached(reason.ownerId) }
            registered[name] = nil
        }
        // New or changed limits: (re)register a daily 00:00–23:59 monitor with one threshold event.
        for (name, (limit, sig)) in wanted where registered[name] != sig {
            clear(storeName: name)
            forgetReached(limit.id)
            let activity = DeviceActivityName(name)
            let schedule = DeviceActivitySchedule(intervalStart: DateComponents(hour: 0, minute: 0), intervalEnd: DateComponents(hour: 23, minute: 59), repeats: true)
            center.stopMonitoring([activity])
            do {
                try center.startMonitoring(activity, during: schedule, events: [DeviceActivityEvent.Name(name): thresholdEvent(limitSelection(limit.id), minutes: limit.minutesPerDay)])
                registered[name] = sig
            } catch {
                registered[name] = nil
            }
        }
        defaults.set(registered, forKey: Self.monitoredLimitsKey)
        // App choices of limits that no longer exist (or were never saved).
        let kept = Set(limits.map { Self.key(Self.limitSelectionPrefix, $0.id) })
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix(Self.limitSelectionPrefix) && !kept.contains(key) {
            defaults.removeObject(forKey: key)
        }
        return approved ? .enforced : .voluntary
    }

    public var selectionSummary: (apps: Int, categories: Int, domains: Int) {
        let s = selection
        return (s.applicationTokens.count, s.categoryTokens.count, s.webDomainTokens.count)
    }

    public func currentAuthorization() -> ScreenTimePermissionState {
        switch AuthorizationCenter.shared.authorizationStatus {
        case .approved: return .approved
        case .denied: return .denied
        case .notDetermined: return .notDetermined
        @unknown default: return .notDetermined
        }
    }

    public func requestAuthorization() async -> ScreenTimePermissionState {
        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
        } catch {
            return currentAuthorization() == .approved ? .approved : .denied
        }
        return currentAuthorization()
    }

    // MARK: Stores

    private func store(_ reason: RestrictionReason) -> ManagedSettingsStore {
        ManagedSettingsStore(named: ManagedSettingsStore.Name(reason.storeName))
    }

    private var appliedStores: Set<String> {
        get { Set(defaults.stringArray(forKey: Self.appliedStoresKey) ?? []) }
        set { defaults.set(Array(newValue).sorted(), forKey: Self.appliedStoresKey) }
    }

    private func shield(_ reason: RestrictionReason) {
        let s = reason.kind == .limit ? limitSelection(reason.ownerId) : selection
        let store = store(reason)
        store.shield.applications = s.applicationTokens.isEmpty ? nil : s.applicationTokens
        store.shield.applicationCategories = s.categoryTokens.isEmpty ? nil : .specific(s.categoryTokens)
        store.shield.webDomains = s.webDomainTokens.isEmpty ? nil : s.webDomainTokens
        store.shield.webDomainCategories = s.categoryTokens.isEmpty ? nil : .specific(s.categoryTokens)
        lock.withLock { appliedStores.insert(reason.storeName) }
    }

    private func clear(storeName: String) {
        ManagedSettingsStore(named: ManagedSettingsStore.Name(storeName)).clearAllSettings()
        lock.withLock { appliedStores.remove(storeName) }
    }

    // MARK: Sessions

    public func applyRestrictions(_ reason: RestrictionReason, until end: Date) async -> RestrictionState {
        guard currentAuthorization() == .approved else { return .voluntary }
        guard hasSelection else { return .noSelection }
        shield(reason)

        // One-off monitor named like the store: its end clears the store in the
        // extension even if the app is gone. DeviceActivity rejects intervals
        // under 15 minutes, so short sessions keep a 15-minute monitor and are
        // ended by the app (or on next launch by reconciliation).
        if reason.kind == .session {
            let calendar = Calendar.current
            let now = Date()
            let fields: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
            let schedule = DeviceActivitySchedule(
                intervalStart: calendar.dateComponents(fields, from: now),
                intervalEnd: calendar.dateComponents(fields, from: max(end, now.addingTimeInterval(15 * 60))),
                repeats: false)
            let name = DeviceActivityName(reason.storeName)
            let center = DeviceActivityCenter()
            center.stopMonitoring([name])
            try? center.startMonitoring(name, during: schedule)
        }
        return .enforced
    }

    public func removeRestrictions(_ reason: RestrictionReason) async {
        clear(storeName: reason.storeName)
        if reason.kind == .session {
            DeviceActivityCenter().stopMonitoring([DeviceActivityName(reason.storeName)])
        }
    }

    // MARK: Schedules

    public func syncSchedules(_ schedules: [RestrictionSchedule]) async -> RestrictionState {
        let center = DeviceActivityCenter()
        let enabled = schedules.filter(\.isEnabled)
        var wanted: [DeviceActivityName: DeviceActivitySchedule] = [:]
        for s in enabled {
            if s.everyDay {
                wanted[DeviceActivityName(s.reason.storeName)] = DeviceActivitySchedule(
                    intervalStart: DateComponents(hour: s.start.hour, minute: s.start.minute),
                    intervalEnd: DateComponents(hour: s.end.hour, minute: s.end.minute),
                    repeats: true)
            } else {
                for day in s.weekdays.sorted() {
                    let endDay = s.crossesMidnight ? day % 7 + 1 : day
                    wanted[DeviceActivityName("\(s.reason.storeName).\(day)")] = DeviceActivitySchedule(
                        intervalStart: DateComponents(hour: s.start.hour, minute: s.start.minute, weekday: day),
                        intervalEnd: DateComponents(hour: s.end.hour, minute: s.end.minute, weekday: endDay),
                        repeats: true)
                }
            }
        }
        // Drop monitors of deleted or disabled schedules, then (re)register the rest.
        let previous = Set(defaults.stringArray(forKey: Self.monitoredKey) ?? [])
        let stale = previous.subtracting(wanted.keys.map(\.rawValue))
        center.stopMonitoring(stale.map { DeviceActivityName($0) })
        for name in stale { if let reason = RestrictionReason(name: name) { clear(storeName: reason.storeName) } }

        guard currentAuthorization() == .approved else {
            defaults.set([String](), forKey: Self.monitoredKey)
            return .voluntary
        }
        guard hasSelection else { return .noSelection }
        var registered: [String] = []
        for (name, schedule) in wanted {
            center.stopMonitoring([name])
            do {
                try center.startMonitoring(name, during: schedule)
                registered.append(name.rawValue)
            } catch {
                // Reported through `reconcile`, which still applies an open window directly.
            }
        }
        defaults.set(registered.sorted(), forKey: Self.monitoredKey)
        return .enforced
    }

    // MARK: Recovery

    public func reconcile(expected: [RestrictionReason: Date]) async {
        let approved = currentAuthorization() == .approved
        // A daily limit shields its own apps; everything else shields the OFFLINE selection.
        let keep: [RestrictionReason] = approved
            ? expected.keys.filter { $0.kind == .limit ? limitSelectionCount($0.ownerId) > 0 : hasSelection }
            : []
        for name in RestrictionEngine.storesToClear(applied: lock.withLock { appliedStores }, expected: keep) {
            clear(storeName: name)
        }
        // Shields from before schema 2 never belong to a current reason.
        ManagedSettingsStore(named: Self.legacyStoreName).clearAllSettings()
        DeviceActivityCenter().stopMonitoring([Self.legacyActivityName])
        // An open schedule window may predate its monitor; apply it directly.
        for reason in keep where !lock.withLock({ appliedStores }).contains(reason.storeName) {
            shield(reason)
        }
    }

    public func resetAll() async {
        let center = DeviceActivityCenter()
        center.stopMonitoring()
        for name in lock.withLock({ appliedStores }) { clear(storeName: name) }
        ManagedSettingsStore(named: Self.legacyStoreName).clearAllSettings()
        for key in [Self.selectionKey, Self.appliedStoresKey, Self.monitoredKey, Self.monitoredLimitsKey, "exuvia.offline.clearedByExtensionAt", "exuvia.offline.plannedEnd"] {
            defaults.removeObject(forKey: key)
        }
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix("exuvia.limit.") {
            defaults.removeObject(forKey: key)
        }
    }
}

/// Wraps the system picker so feature code stays platform-agnostic. Without a
/// `limitId` it edits the OFFLINE selection; with one, that limit's own apps.
public struct ExuviaActivityPicker: View {
    let controller: FamilyControlsRestrictionController
    let limitId: UUID?
    @State private var selection: FamilyActivitySelection
    let onDone: () -> Void

    public init(controller: FamilyControlsRestrictionController, limitId: UUID? = nil, onDone: @escaping () -> Void) {
        self.controller = controller
        self.limitId = limitId
        self.onDone = onDone
        _selection = State(initialValue: limitId.map(controller.limitSelection) ?? controller.selection)
    }

    public var body: some View {
        NavigationStack {
            FamilyActivityPicker(selection: $selection)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(L("common.done")) {
                            if let limitId { controller.setLimitSelection(selection, for: limitId) } else { controller.selection = selection }
                            onDone()
                        }
                    }
                }
        }
    }
}
#endif

/// Factory used by the app: real controller on iOS, explicit "unavailable" elsewhere.
public enum RestrictionControllerFactory {
    public static func make() -> RestrictionController {
        #if os(iOS) && canImport(FamilyControls) && !targetEnvironment(simulator)
        return FamilyControlsRestrictionController()
        #elseif os(iOS) && canImport(FamilyControls)
        // The Screen Time API does not function in the iOS Simulator. Sessions
        // there run as voluntary commitments and the UI says so explicitly.
        return SimulatorRestrictionController()
        #else
        return UnavailableRestrictionController()
        #endif
    }
}

/// Simulator stand-in: never claims enforcement.
public final class SimulatorRestrictionController: RestrictionController, @unchecked Sendable {
    public init() {}
    public func currentAuthorization() -> ScreenTimePermissionState { .unavailable }
    public func requestAuthorization() async -> ScreenTimePermissionState { .unavailable }
    public var hasSelection: Bool { false }
    public func applyRestrictions(_ reason: RestrictionReason, until end: Date) async -> RestrictionState { .voluntary }
    public func removeRestrictions(_ reason: RestrictionReason) async {}
    public func syncSchedules(_ schedules: [RestrictionSchedule]) async -> RestrictionState { .voluntary }
    public func reconcile(expected: [RestrictionReason: Date]) async {}
    public func resetAll() async {}
}
