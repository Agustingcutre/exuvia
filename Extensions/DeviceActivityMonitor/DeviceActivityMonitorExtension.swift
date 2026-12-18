import DeviceActivity
import FamilyControls
import ManagedSettings
import Foundation

/// Applies and lifts OFFLINE shields on the system's schedule, even if the app
/// was terminated or the phone restarted. Runs in its own process with a small
/// memory budget: no UI, no networking, no data beyond the App Group.
///
/// Naming contract with the app (`RestrictionReason` in ExuviaCore):
/// - store            `exuvia.<kind>.<uuid>`
/// - session monitor  `exuvia.session.<uuid>`           (one-off; end clears the store)
/// - schedule monitor `exuvia.schedule.<uuid>[.<weekday>]` (repeating; start shields, end clears)
/// - limit monitor    `exuvia.limit.<uuid>`              (daily 00:00–23:59; the threshold event
///   shields the limit's own apps, the next day's start lifts it)
/// Each reason owns its store, so ending one never lifts another.
final class DeviceActivityMonitorExtension: DeviceActivityMonitor {
    private let defaults = UserDefaults(suiteName: "group.app.exuvia.shared")
    private let selectionKey = "exuvia.familyActivitySelection"
    private let appliedStoresKey = "exuvia.restrictions.appliedStores"

    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        guard let (kind, storeName) = parse(activity.rawValue) else { return }
        switch kind {
        case "schedule":
            shield(storeName, selectionKey: selectionKey)
        case "limit":
            // A new day: a fresh allowance.
            ManagedSettingsStore(named: ManagedSettingsStore.Name(storeName)).clearAllSettings()
            forget(storeName)
            defaults?.removeObject(forKey: "exuvia.limit.reachedAt." + id(of: storeName))
        default:
            break // Sessions were shielded by the app.
        }
    }

    override func eventDidReachThreshold(_ event: DeviceActivityEvent.Name, activity: DeviceActivityName) {
        super.eventDidReachThreshold(event, activity: activity)
        guard let (kind, storeName) = parse(activity.rawValue), kind == "limit" else { return }
        shield(storeName, selectionKey: "exuvia.limit.selection." + id(of: storeName))
        defaults?.set(Date().timeIntervalSince1970, forKey: "exuvia.limit.reachedAt." + id(of: storeName))
    }

    private func shield(_ storeName: String, selectionKey key: String) {
        guard let data = defaults?.data(forKey: key),
              let selection = try? PropertyListDecoder().decode(FamilyActivitySelection.self, from: data) else { return }
        let store = ManagedSettingsStore(named: ManagedSettingsStore.Name(storeName))
        store.shield.applications = selection.applicationTokens.isEmpty ? nil : selection.applicationTokens
        store.shield.applicationCategories = selection.categoryTokens.isEmpty ? nil : .specific(selection.categoryTokens)
        store.shield.webDomains = selection.webDomainTokens.isEmpty ? nil : selection.webDomainTokens
        store.shield.webDomainCategories = selection.categoryTokens.isEmpty ? nil : .specific(selection.categoryTokens)
        var applied = Set(defaults?.stringArray(forKey: appliedStoresKey) ?? [])
        applied.insert(storeName)
        defaults?.set(applied.sorted(), forKey: appliedStoresKey)
    }

    private func forget(_ storeName: String) {
        var applied = Set(defaults?.stringArray(forKey: appliedStoresKey) ?? [])
        applied.remove(storeName)
        defaults?.set(applied.sorted(), forKey: appliedStoresKey)
    }

    private func id(of storeName: String) -> String { String(storeName.split(separator: ".")[2]) }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        if activity.rawValue == "exuvia.offline.session" {
            // Monitor from before schema 2.
            ManagedSettingsStore(named: ManagedSettingsStore.Name("exuvia.offline")).clearAllSettings()
        } else if let (kind, storeName) = parse(activity.rawValue) {
            // A reached limit stays until the next day's start (00:00), not 23:59.
            if kind == "limit" { return }
            ManagedSettingsStore(named: ManagedSettingsStore.Name(storeName)).clearAllSettings()
            forget(storeName)
        } else {
            return
        }
        // Lets the app know restrictions were lifted by the system schedule.
        defaults?.set(Date().timeIntervalSince1970, forKey: "exuvia.offline.clearedByExtensionAt")
    }

    /// `exuvia.<kind>.<uuid>[.<suffix>]` → (kind, store name without suffix).
    private func parse(_ name: String) -> (String, String)? {
        let parts = name.split(separator: ".")
        guard parts.count >= 3, parts[0] == "exuvia", ["session", "schedule", "limit"].contains(parts[1]),
              UUID(uuidString: String(parts[2])) != nil else { return nil }
        return (String(parts[1]), parts[0...2].joined(separator: "."))
    }
}
