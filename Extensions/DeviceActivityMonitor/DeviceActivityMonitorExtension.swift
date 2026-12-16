import DeviceActivity
import ManagedSettings
import Foundation

/// Ends OFFLINE restrictions when the scheduled interval finishes — even if the
/// app was terminated or the phone restarted. Runs in its own process with a
/// small memory budget: no UI, no networking, no data beyond the App Group.
final class DeviceActivityMonitorExtension: DeviceActivityMonitor {
    private let activityName = DeviceActivityName("exuvia.offline.session")
    private let store = ManagedSettingsStore(named: ManagedSettingsStore.Name("exuvia.offline"))
    private let defaults = UserDefaults(suiteName: "group.app.exuvia.shared")

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        guard activity == activityName else { return }
        store.clearAllSettings()
        // Lets the app know restrictions were lifted by the system schedule.
        defaults?.set(Date().timeIntervalSince1970, forKey: "exuvia.offline.clearedByExtensionAt")
    }
}
