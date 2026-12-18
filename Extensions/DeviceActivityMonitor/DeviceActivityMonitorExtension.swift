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
/// Each reason owns its store, so ending one never lifts another.
final class DeviceActivityMonitorExtension: DeviceActivityMonitor {
    private let defaults = UserDefaults(suiteName: "group.app.exuvia.shared")
    private let selectionKey = "exuvia.familyActivitySelection"
    private let appliedStoresKey = "exuvia.restrictions.appliedStores"

    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        // Only schedules shield at their start; sessions were shielded by the app.
        guard let (kind, storeName) = parse(activity.rawValue), kind == "schedule" else { return }
        guard let data = defaults?.data(forKey: selectionKey),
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

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        if activity.rawValue == "exuvia.offline.session" {
            // Monitor from before schema 2.
            ManagedSettingsStore(named: ManagedSettingsStore.Name("exuvia.offline")).clearAllSettings()
        } else if let (_, storeName) = parse(activity.rawValue) {
            ManagedSettingsStore(named: ManagedSettingsStore.Name(storeName)).clearAllSettings()
            var applied = Set(defaults?.stringArray(forKey: appliedStoresKey) ?? [])
            applied.remove(storeName)
            defaults?.set(applied.sorted(), forKey: appliedStoresKey)
        } else {
            return
        }
        // Lets the app know restrictions were lifted by the system schedule.
        defaults?.set(Date().timeIntervalSince1970, forKey: "exuvia.offline.clearedByExtensionAt")
    }

    /// `exuvia.<kind>.<uuid>[.<suffix>]` → (kind, store name without suffix).
    private func parse(_ name: String) -> (String, String)? {
        let parts = name.split(separator: ".")
        guard parts.count >= 3, parts[0] == "exuvia", parts[1] == "session" || parts[1] == "schedule",
              UUID(uuidString: String(parts[2])) != nil else { return nil }
        return (String(parts[1]), parts[0...2].joined(separator: "."))
    }
}
