import SwiftUI
import ExuviaCore
import ExuviaDesign

/// Profile & settings: secondary to the four tabs, reached from Today.
/// Every control here does something real; nothing is decorative.
struct ProfileView: View {
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var showsPicker = false
    @State private var confirmDelete = false
    @State private var exportURL: URL?
    @State private var screenDeclared: Double = 240
    @State private var screenTarget: Double = 180

    var body: some View {
        @Bindable var model = model
        Form {
            Section {
                HStack(spacing: Space.m) {
                    EvolutionOrganism(OrganismParameters(model.evolution), animated: false)
                        .frame(width: 64, height: 64)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(model.evolution.stage.title).textStyle(.headline).foregroundStyle(Palette.ink)
                        Text(memberSince).textStyle(.caption).foregroundStyle(Palette.inkSecondary)
                    }
                }
                .accessibilityElement(children: .combine)
            }

            Section(L("profile.subscription")) {
                if model.isPlus {
                    LabeledContent(L("profile.plan"), value: "EXUVIA PLUS")
                    if let exp = model.state.entitlement.expiresAt {
                        LabeledContent(L("profile.renews"), value: Format.shortDate(exp))
                    }
                    #if os(iOS)
                    Link(L("profile.manage"), destination: URL(string: "https://apps.apple.com/account/subscriptions")!)
                    #endif
                } else {
                    LabeledContent(L("profile.plan"), value: L("profile.free"))
                    Button(L("paywall.discover")) { dismiss(); router.route = .paywall(source: "profile") }
                }
                Button(L("paywall.restore")) { Task { await model.storeService?.restore() } }
                    .disabled(model.storeService == nil)
            }

            Section {
                Stepper(L("profile.dailyMinutes", Format.duration(minutes: model.state.preferences.dailySelfMinutes)), value: Binding(
                    get: { model.state.preferences.dailySelfMinutes },
                    set: { v in model.updatePreferences { $0.dailySelfMinutes = v } }), in: 5...180, step: 5)
                VStack(alignment: .leading) {
                    Text(L("profile.screen.declared", Format.duration(minutes: Int(screenDeclared))))
                    Slider(value: $screenDeclared, in: 30...720, step: 15) { editing in if !editing { saveScreen() } }
                    Text(L("profile.screen.target", Format.duration(minutes: Int(screenTarget))))
                    Slider(value: $screenTarget, in: 15...720, step: 15) { editing in if !editing { saveScreen() } }
                }
            } header: {
                Text(L("profile.intention"))
            } footer: {
                Text(L("profile.screen.footer"))
            }

            Section {
                RestrictionSettingsSection(showsPicker: $showsPicker)
                    .listRowBackground(Color.clear)
                Toggle(L("profile.autoOffline"), isOn: Binding(get: { model.state.preferences.automaticOfflineDuringActivities }, set: { v in model.updatePreferences { $0.automaticOfflineDuringActivities = v } }))
            } footer: {
                Text(L("profile.autoOffline.footer") + " " + L("profile.screenTime.footer"))
            }

            DevicesSection()

            Section {
                Toggle(L("profile.dailyPlan"), isOn: Binding(get: { model.state.preferences.showsDailyPlan }, set: { v in model.updatePreferences { $0.showsDailyPlan = v } }))
            } footer: {
                Text(L("profile.dailyPlan.footer"))
            }

            Section(L("profile.guidance")) {
                Toggle(L("profile.voice"), isOn: Binding(get: { model.state.preferences.voiceGuidance }, set: { v in model.updatePreferences { $0.voiceGuidance = v } }))
                Toggle(L("profile.haptics"), isOn: Binding(get: { model.state.preferences.haptics }, set: { v in model.updatePreferences { $0.haptics = v } }))
                Picker(L("profile.appearance"), selection: $model.appearance) {
                    Text(L("appearance.dark")).tag(AppearancePreference.dark)
                    Text(L("appearance.light")).tag(AppearancePreference.light)
                    Text(L("appearance.system")).tag(AppearancePreference.system)
                }
            }

            Section {
                Toggle(L("profile.reminder"), isOn: Binding(get: { model.state.preferences.notifications.enabled }, set: { v in
                    model.updatePreferences { $0.notifications.enabled = v }
                    Task {
                        if v { _ = await model.requestNotificationAuthorization() }
                        model.scheduleDailyReminder()
                    }
                }))
                if model.state.preferences.notifications.enabled {
                    DatePicker(L("ritual.editor.time"), selection: Binding(get: { reminderDate }, set: { d in
                        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                        model.updatePreferences { $0.notifications.dailyReminderMinute = (c.hour ?? 19) * 60 + (c.minute ?? 0) }
                        model.scheduleDailyReminder()
                    }), displayedComponents: .hourAndMinute)
                }
                Toggle(L("profile.sessionEndAlerts"), isOn: Binding(get: { model.state.preferences.notifications.sessionEndAlerts }, set: { v in model.updatePreferences { $0.notifications.sessionEndAlerts = v } }))
            } header: {
                Text(L("profile.notifications"))
            } footer: {
                Text(L("profile.notifications.footer"))
            }

            Section {
                Toggle(L("profile.analytics"), isOn: Binding(get: { model.state.preferences.analyticsConsent }, set: { v in model.updatePreferences { $0.analyticsConsent = v } }))
                if let exportURL {
                    ShareLink(item: exportURL) { Label(L("profile.export"), systemImage: "square.and.arrow.up") }
                }
                Button(L("profile.delete"), role: .destructive) { confirmDelete = true }
            } header: {
                Text(L("profile.privacy"))
            } footer: {
                Text(L("profile.privacy.footer"))
            }

            Section(L("profile.about")) {
                Text(L("profile.contentDisclaimer")).textStyle(.caption).foregroundStyle(Palette.inkSecondary)
                Text(L("profile.healthDisclaimer")).textStyle(.caption).foregroundStyle(Palette.inkSecondary)
                LabeledContent(L("profile.version"), value: appVersion)
            }
        }
        .scrollContentBackground(.hidden)
        .exScreenBackground()
        .navigationTitle(L("profile.title"))
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L("common.done")) { dismiss() } } }
        .sheet(isPresented: $showsPicker) { pickerSheet }
        .confirmationDialog(L("profile.delete.confirm"), isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(L("profile.delete"), role: .destructive) {
                Task { await model.deleteAllData(); dismiss() }
            }
        } message: { Text(L("profile.delete.message")) }
        .onAppear {
            screenDeclared = Double(model.state.screenTime?.declaredDailyMinutes ?? 240)
            screenTarget = Double(model.state.screenTime?.targetDailyMinutes ?? 180)
            exportURL = writeExport()
        }
    }

    @ViewBuilder private var pickerSheet: some View {
        #if os(iOS) && canImport(FamilyControls)
        if let controller = model.restrictions as? FamilyControlsRestrictionController {
            ExuviaActivityPicker(controller: controller) { showsPicker = false; model.objectWillChangeHack() }
        }
        #else
        EmptyView()
        #endif
    }

    private func saveScreen() {
        screenTarget = min(screenTarget, screenDeclared)
        model.updateScreenTime(declared: Int(screenDeclared), target: Int(screenTarget))
    }

    private var reminderDate: Date {
        let m = model.state.preferences.notifications.dailyReminderMinute
        return Calendar.current.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: Date()) ?? Date()
    }

    private var memberSince: String {
        guard let created = model.state.profile?.createdAt else { return "" }
        return L("profile.since", Format.shortDate(created))
    }

    private var appVersion: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
        return "\(v) (\(b))"
    }

    /// Writes the user's own data to a temporary file for the share sheet.
    private func writeExport() -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("exuvia-export.json")
        do {
            try model.exportData().write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }
}
