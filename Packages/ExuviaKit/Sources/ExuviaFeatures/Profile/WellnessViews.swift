import SwiftUI
import ExuviaCore
import ExuviaDesign

extension WearableProviderKind {
    var title: String { L("provider.\(rawValue)") }
}

// MARK: - Today: how do I feel, how did I sleep

/// "How are you today?" (§11). The person's answer is *declared*; device data is
/// shown with its source and time, labelled as measured. Neither is required.
struct TodayCheckIn: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text(L("today.energy.question")).textStyle(.callout).foregroundStyle(Palette.inkSecondary)
            FlowLayout(spacing: Space.xs) {
                ForEach(DeclaredEnergy.allCases, id: \.self) { energy in
                    Chip(L("energy.\(energy.rawValue)"), isSelected: model.todaysEnergy == energy) {
                        model.checkInEnergy(model.todaysEnergy == energy ? nil : energy)
                    }
                }
            }
            if let sleep = model.latestMetric(.sleepDuration) {
                Label {
                    Text(L("today.sleep.measured", Format.duration(seconds: sleep.value), sleep.sourceName, Format.time(sleep.fetchedAt)))
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "moon").scaledFont(size: 11, relativeTo: .caption)
                }
                .textStyle(.caption).foregroundStyle(Palette.inkTertiary)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

// MARK: - Profile: connected devices (§20)

struct DevicesSection: View {
    @Environment(AppModel.self) private var model
    @State private var connecting = false

    var body: some View {
        Section {
            appleHealth
            ForEach(WearableProviderKind.allCases.filter { $0.integration == .needsBackend }) { provider in
                VStack(alignment: .leading, spacing: 2) {
                    Text(provider.title)
                    Text(L("devices.status.needsBackend")).textStyle(.caption).foregroundStyle(Palette.inkSecondary)
                }
                .accessibilityElement(children: .combine)
            }
        } header: {
            Text(L("devices.title"))
        } footer: {
            Text(L("devices.footer", WearableProviderKind.allCases.filter { $0.integration == .planned }.map(\.title).joined(separator: ", ")))
        }
    }

    @ViewBuilder private var appleHealth: some View {
        if let connection = model.state.wellness.connection(.appleHealth) {
            VStack(alignment: .leading, spacing: 2) {
                Text(WearableProviderKind.appleHealth.title)
                Text(statusLine(connection)).textStyle(.caption).foregroundStyle(connection.lastError == nil ? Palette.inkSecondary : Palette.warning)
            }
            .accessibilityElement(children: .combine)
            Toggle(L("devices.writeWorkouts"), isOn: Binding(get: { connection.writesWorkouts }, set: { model.setWritesWorkouts(.appleHealth, $0) }))
            Button(L("devices.syncNow")) { Task { await model.syncWellness(force: true) } }
                .disabled(model.isSyncingWellness)
            Button(L("devices.disconnect"), role: .destructive) { model.disconnectWearable(.appleHealth) }
            Text(L("devices.appleHealth.revoke")).textStyle(.caption).foregroundStyle(Palette.inkTertiary)
        } else if model.canConnect(.appleHealth) {
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(WearableProviderKind.appleHealth.title)
                Text(L("devices.appleHealth.explain")).textStyle(.caption).foregroundStyle(Palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            }
            Button(L("devices.connect", WearableProviderKind.appleHealth.title)) {
                connecting = true
                Task { await model.connectWearable(.appleHealth); connecting = false }
            }
            .disabled(connecting)
        } else {
            VStack(alignment: .leading, spacing: 2) {
                Text(WearableProviderKind.appleHealth.title)
                Text(L("devices.status.unavailable")).textStyle(.caption).foregroundStyle(Palette.inkSecondary)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func statusLine(_ c: WearableConnection) -> String {
        if let error = c.lastError { return error }
        guard let last = c.lastSyncAt else { return L("devices.status.connected") }
        let count = model.state.wellness.metrics.filter { $0.provider == c.provider }.count
        return count == 0 ? L("devices.status.noData", Format.time(last)) : L("devices.status.synced", Format.time(last))
    }
}
