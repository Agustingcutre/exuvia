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
/// - Shields: `ManagedSettingsStore` (named store shared with the extensions).
/// - Automatic end: a one-off `DeviceActivitySchedule` from now to the planned
///   end; the DeviceActivityMonitor extension clears shields in
///   `intervalDidEnd`, even if the app was terminated or the phone restarted.
public final class FamilyControlsRestrictionController: RestrictionController, @unchecked Sendable {
    public static let storeName = ManagedSettingsStore.Name("exuvia.offline")
    public static let activityName = DeviceActivityName("exuvia.offline.session")
    private static let selectionKey = "exuvia.familyActivitySelection"

    private let store = ManagedSettingsStore(named: storeName)
    private let defaults = UserDefaults(suiteName: SharedContainer.appGroupIdentifier) ?? .standard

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

    public func applyRestrictions(sessionId: UUID, until end: Date) async -> RestrictionState {
        guard currentAuthorization() == .approved else { return .voluntary }
        guard hasSelection else { return .noSelection }
        let s = selection
        store.shield.applications = s.applicationTokens.isEmpty ? nil : s.applicationTokens
        store.shield.applicationCategories = s.categoryTokens.isEmpty ? nil : .specific(s.categoryTokens)
        store.shield.webDomains = s.webDomainTokens.isEmpty ? nil : s.webDomainTokens
        store.shield.webDomainCategories = s.categoryTokens.isEmpty ? nil : .specific(s.categoryTokens)

        // Schedule the automatic end. DeviceActivity requires intervals of at
        // least 15 minutes; shorter sessions are ended by the app/notification.
        let calendar = Calendar.current
        let now = Date()
        let start = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: now)
        let stop = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: max(end, now.addingTimeInterval(15 * 60)))
        let schedule = DeviceActivitySchedule(intervalStart: start, intervalEnd: stop, repeats: false)
        let center = DeviceActivityCenter()
        center.stopMonitoring([Self.activityName])
        do {
            try center.startMonitoring(Self.activityName, during: schedule)
        } catch {
            // Shields still apply; the app ends the session on next launch or via notification.
        }
        defaults.set(end.timeIntervalSince1970, forKey: "exuvia.offline.plannedEnd")
        return .enforced
    }

    public func removeRestrictions(sessionId: UUID?) async {
        store.clearAllSettings()
        DeviceActivityCenter().stopMonitoring([Self.activityName])
        defaults.removeObject(forKey: "exuvia.offline.plannedEnd")
    }

    public func resetAll() async {
        await removeRestrictions(sessionId: nil)
        defaults.removeObject(forKey: Self.selectionKey)
        defaults.removeObject(forKey: "exuvia.offline.clearedByExtensionAt")
    }
}

/// Wraps the system picker so feature code stays platform-agnostic.
public struct ExuviaActivityPicker: View {
    let controller: FamilyControlsRestrictionController
    @State private var selection: FamilyActivitySelection
    let onDone: () -> Void

    public init(controller: FamilyControlsRestrictionController, onDone: @escaping () -> Void) {
        self.controller = controller
        self.onDone = onDone
        _selection = State(initialValue: controller.selection)
    }

    public var body: some View {
        NavigationStack {
            FamilyActivityPicker(selection: $selection)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(L("common.done")) {
                            controller.selection = selection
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
    public func applyRestrictions(sessionId: UUID, until end: Date) async -> RestrictionState { .voluntary }
    public func removeRestrictions(sessionId: UUID?) async {}
}
