import SwiftUI
import ExuviaCore
import ExuviaDesign

// MARK: - OFFLINE tab

struct OfflineHomeView: View {
    var body: some View {
        ExScrollView {
            OfflineHomeContent().padding(.bottom, Space.xxl)
        }
        .exScreenBackground()
        .exHideNavigationBar()
    }
}

struct OfflineHomeContent: View {
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @State private var showsPicker = false

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xl) {
            VStack(alignment: .leading, spacing: Space.s) {
                Eyebrow(L("offline.eyebrow"), color: Palette.accent)
                Text(L("offline.title")).textStyle(.hero).foregroundStyle(Palette.ink).fixedSize(horizontal: false, vertical: true)
                Text(L("offline.subtitle")).textStyle(.body).foregroundStyle(Palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, Space.xl)

            if let active = model.activeOffline {
                ActiveOfflineBanner(session: active) { router.route = .offlineActive }
            } else {
                Button { router.route = .offlineSetup(.focus, activity: nil) } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L("offline.quick.title")).textStyle(.headline)
                            Text(L("offline.quick.subtitle")).textStyle(.caption).opacity(0.8)
                        }
                        Spacer()
                        Image(systemName: "arrow.right")
                    }
                    .foregroundStyle(Palette.onAccent)
                    .padding(Space.l)
                    .background(RoundedRectangle(cornerRadius: Radius.l, style: .continuous).fill(Palette.accentFill))
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: Space.s) {
                    Eyebrow(L("offline.modes"))
                    VStack(spacing: 0) {
                        ForEach(OfflineModeKind.allCases) { mode in
                            Button { router.route = .offlineSetup(mode, activity: nil) } label: {
                                HStack(spacing: Space.m) {
                                    OfflineModeGlyph(mode).foregroundStyle(Palette.accent).frame(width: 24, height: 24)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(mode.title).textStyle(.headline).foregroundStyle(Palette.ink)
                                        Text(mode.subtitle).textStyle(.caption).foregroundStyle(Palette.inkSecondary)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(Palette.inkTertiary)
                                }
                                .frame(minHeight: 60)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            if mode != OfflineModeKind.allCases.last { Rule() }
                        }
                    }
                }
            }

            OfflineSchedulesSection()
            OfflineLimitsSection()

            RestrictionSettingsSection(showsPicker: $showsPicker)

            OfflineHistorySection()
        }
        .padding(.horizontal, Space.margin)
        .sheet(isPresented: $showsPicker) { pickerSheet }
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
}

extension AppModel {
    /// Forces dependents to re-read non-observed restriction selection.
    func objectWillChangeHack() { mutate { _ in [] } }
}

struct RestrictionSettingsSection: View {
    @Binding var showsPicker: Bool
    @Environment(AppModel.self) private var model

    var body: some View {
        let permission = model.state.screenTimePermission
        VStack(alignment: .leading, spacing: Space.s) {
            Eyebrow(L("offline.restrictions"))
            switch permission {
            case .approved:
                Text(model.restrictions.hasSelection ? (selectionSummary.isEmpty ? L("offline.restrictions.someSelected") : L("offline.restrictions.selected", selectionSummary)) : L("offline.restrictions.none"))
                    .textStyle(.callout).foregroundStyle(Palette.ink)
                Button(model.restrictions.hasSelection ? L("offline.restrictions.edit") : L("offline.restrictions.choose")) { showsPicker = true }
                    .buttonStyle(ExButtonStyle(.secondary, fullWidth: false))
            case .notDetermined, .denied:
                PermissionStatusView(state: permission)
                Text(L("offline.restrictions.explain")).textStyle(.caption).foregroundStyle(Palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                Button(L("onboarding.permissions.allow")) { Task { _ = await model.requestScreenTimeAuthorization() } }
                    .buttonStyle(ExButtonStyle(.secondary, fullWidth: false))
            case .unavailable:
                PermissionStatusView(state: .unavailable)
            }
        }
    }

    private var selectionSummary: String {
        #if os(iOS) && canImport(FamilyControls)
        if let controller = model.restrictions as? FamilyControlsRestrictionController {
            let s = controller.selectionSummary
            return L("offline.restrictions.summary", s.apps, s.categories)
        }
        #endif
        return ""
    }
}

struct OfflineHistorySection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let history = model.state.offlineSessions.filter { $0.status != .active }.sorted { $0.startedAt > $1.startedAt }.prefix(8)
        VStack(alignment: .leading, spacing: Space.s) {
            HStack(alignment: .firstTextBaseline) {
                Eyebrow(L("offline.history"))
                Spacer()
                Text(L("offline.thisWeek", Format.duration(seconds: model.weekBank.offlineSeconds))).textStyle(.caption).foregroundStyle(Palette.inkSecondary)
            }
            if history.isEmpty {
                Text(L("offline.history.empty")).textStyle(.callout).foregroundStyle(Palette.inkTertiary)
            }
            ForEach(Array(history)) { session in
                HStack(spacing: Space.m) {
                    OfflineModeGlyph(session.mode).foregroundStyle(Palette.inkSecondary).frame(width: 18, height: 18)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(session.intention.isEmpty ? session.mode.title : session.intention).textStyle(.body).foregroundStyle(Palette.ink).lineLimit(1)
                        Text("\(Format.shortDate(session.startedAt)) · \(session.restriction == .enforced ? L("offline.history.enforced") : L("offline.history.voluntary"))")
                            .textStyle(.caption).foregroundStyle(Palette.inkTertiary)
                    }
                    Spacer()
                    Text(Format.duration(seconds: session.elapsed(at: model.now))).textStyle(.callout).monospacedDigit().foregroundStyle(Palette.ink)
                }
                .padding(.vertical, Space.xxs)
                .accessibilityElement(children: .combine)
                Rule()
            }
        }
    }
}

// MARK: - Setup

struct OfflineSetupView: View {
    let initialMode: OfflineModeKind?
    let pairedActivity: GuidedActivity?
    var initialMinutes: Int? = nil
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var mode: OfflineModeKind = .focus
    @State private var minutes: Double = 25
    @State private var intention = ""
    @State private var starting = false
    @State private var showsPicker = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                IconButton("xmark", label: L("common.close")) { dismiss() }
                Spacer()
                Eyebrow(L("tab.offline"), color: Palette.accent)
                Spacer()
                Color.clear.frame(width: 44, height: 44)
            }
            .padding(.horizontal, Space.margin)
            .padding(.top, Space.s)

            ExScrollView {
                OfflineSetupContent(mode: $mode, minutes: $minutes, intention: $intention, showsPicker: $showsPicker)
                    .padding(.horizontal, Space.margin)
                    .padding(.bottom, Space.xl)
            }
            .scrollDismissesKeyboard(.interactively)

            Button {
                starting = true
                Task {
                    let session = await model.startOffline(mode: mode, intention: intention, minutes: Int(minutes))
                    starting = false
                    if session != nil { router.route = .offlineActive }
                }
            } label: {
                Text(L("offline.start", Format.duration(minutes: Int(minutes))))
            }
            .buttonStyle(.exPrimary)
            .disabled(starting)
            .padding(.horizontal, Space.margin)
            .padding(.bottom, Space.m)
        }
        .exScreenBackground()
        .onAppear {
            mode = initialMode ?? .focus
            minutes = Double(initialMinutes ?? pairedActivity.map { $0.minutes + 5 } ?? (mode.suggestedMinutes.first ?? 25))
            intention = pairedActivity?.title.text ?? ""
        }
        .onChange(of: mode) { _, new in
            if pairedActivity == nil { minutes = Double(new.suggestedMinutes.first ?? 25) }
        }
        .sheet(isPresented: $showsPicker) {
            #if os(iOS) && canImport(FamilyControls)
            if let controller = model.restrictions as? FamilyControlsRestrictionController {
                ExuviaActivityPicker(controller: controller) { showsPicker = false; model.objectWillChangeHack() }
            }
            #endif
        }
    }
}

struct OfflineSetupContent: View {
    @Binding var mode: OfflineModeKind
    @Binding var minutes: Double
    @Binding var intention: String
    @Binding var showsPicker: Bool
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xl) {
            VStack(alignment: .leading, spacing: Space.s) {
                Text(mode.title).textStyle(.hero).foregroundStyle(Palette.ink)
                Text(mode.subtitle).textStyle(.body).foregroundStyle(Palette.inkSecondary)
            }
            .padding(.top, Space.l)

            ExScrollView(.horizontal) {
                HStack(spacing: Space.xs) {
                    ForEach(OfflineModeKind.allCases) { m in
                        Chip(m.title, isSelected: mode == m) { mode = m; model.haptics.play(.tap) }
                    }
                }
            }

            VStack(alignment: .leading, spacing: Space.s) {
                HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
                    Numeral(minutes >= 60 ? Format.hours(Int(minutes)) : "\(Int(minutes))", size: 120)
                        .foregroundStyle(Palette.ink)
                    Text(minutes >= 60 ? L("unit.h") : L("unit.min")).textStyle(.title).foregroundStyle(Palette.inkSecondary)
                }
                .accessibilityElement(children: .combine)
                TickSlider(value: $minutes, range: 5...Double(mode == .sleep ? 720 : 240), step: mode == .sleep ? 30 : 5, majorEvery: mode == .sleep ? 4 : 6, accessibilityLabel: L("offline.duration"), accessibilityValue: { Format.duration(minutes: Int($0)) }, onStep: { model.haptics.play(.step) })
                HStack(spacing: Space.xs) {
                    ForEach(mode.suggestedMinutes, id: \.self) { m in
                        Chip(Format.duration(minutes: m), isSelected: Int(minutes) == m) { minutes = Double(m) }
                    }
                }
                Text(L("offline.endsAt", Format.time(model.now.addingTimeInterval(minutes * 60)))).textStyle(.caption).foregroundStyle(Palette.inkTertiary)
            }

            VStack(alignment: .leading, spacing: Space.s) {
                Eyebrow(L("offline.intention"))
                ExTextField(L("offline.intention.placeholder.\(mode.rawValue)"), text: $intention)
                    .textStyle(.title)
                    .foregroundStyle(Palette.ink)
                    .padding(.vertical, Space.s)
                    .overlay(alignment: .bottom) { Rule() }
                    .submitLabel(.done)
            }

            VStack(alignment: .leading, spacing: Space.s) {
                Eyebrow(L("offline.whatHappens"))
                switch model.state.screenTimePermission {
                case .approved where model.restrictions.hasSelection:
                    NoticeBanner(systemImage: "lock.shield", text: L("offline.willRestrict"), tone: Palette.accent)
                    Button(L("offline.restrictions.edit")) { showsPicker = true }.buttonStyle(.exQuiet)
                case .approved:
                    NoticeBanner(systemImage: "info.circle", text: L("offline.noSelection"), tone: Palette.warning)
                    Button(L("offline.restrictions.choose")) { showsPicker = true }.buttonStyle(.exQuiet)
                default:
                    NoticeBanner(systemImage: "hand.raised", text: L("offline.voluntary"), tone: Palette.inkSecondary)
                }
                Text(L("offline.essentials")).textStyle(.caption).foregroundStyle(Palette.inkTertiary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: - Active session

struct OfflineActiveView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var finished: OfflineSession?
    @State private var confirmEnd = false

    var body: some View {
        Group {
            if let finished {
                OfflineCompleteView(session: finished)
            } else if let session = model.activeOffline {
                OfflineRunning(session: session, confirmEnd: $confirmEnd)
            } else {
                // Ended elsewhere (e.g. schedule elapsed while away).
                if let last = model.state.offlineSessions.last(where: { $0.status != .active }) {
                    OfflineCompleteView(session: last)
                }
            }
        }
        .exScreenBackground()
        .confirmationDialog(L("offline.endConfirm.title"), isPresented: $confirmEnd, titleVisibility: .visible) {
            Button(L("offline.end"), role: .destructive) {
                Task { finished = await model.endOffline() }
            }
            Button(L("offline.keepGoing"), role: .cancel) {}
        } message: {
            Text(L("offline.endConfirm.message"))
        }
    }
}

struct OfflineRunning: View {
    let session: OfflineSession
    @Binding var confirmEnd: Bool
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            // The timeline only schedules redraws; time always comes from the app clock.
            let now = model.now
            VStack(spacing: Space.l) {
                HStack {
                    IconButton("chevron.down", label: L("offline.minimize")) { dismiss() }
                    Spacer()
                    Eyebrow(session.mode.title, color: Palette.accent)
                    Spacer()
                    Color.clear.frame(width: 44, height: 44)
                }
                if typeSize.isAccessibilitySize {
                    // Large text: smaller ring and a scrolling middle, so the intention is never cut.
                    ExScrollView { center(now: now, ring: 210).padding(.vertical, Space.m) }
                } else {
                    Spacer(minLength: 0)
                    center(now: now, ring: 300)
                    Spacer(minLength: 0)
                }
                Button(L("offline.end")) { confirmEnd = true }
                    .buttonStyle(.exSecondary)
                Text(L("offline.essentials")).textStyle(.caption).foregroundStyle(Palette.inkTertiary).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, Space.margin)
            .padding(.vertical, Space.m)
            .task(id: Int(now.timeIntervalSince1970)) {
                if now >= session.plannedEnd { await model.reconcile() }
            }
        }
    }

    private func center(now: Date, ring: CGFloat) -> some View {
        VStack(spacing: Space.l) {
                ZStack {
                    BreathingOrb(progress: session.progress(at: now), showsCore: false)
                        .frame(width: ring, height: ring)
                    VStack(spacing: Space.xxs) {
                        Numeral(Format.clock(session.remaining(at: now)), size: 56, weight: .ultraLight)
                            .foregroundStyle(Palette.ink)
                        Text(L("offline.remaining")).textStyle(.eyebrow).foregroundStyle(Palette.inkSecondary)
                    }
                    .padding(.horizontal, Space.l)
                    .padding(.vertical, Space.s)
                    .background(Capsule().fill(Palette.background.opacity(0.75)))
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(L("offline.active.a11y", Format.duration(seconds: session.remaining(at: now))))
                VStack(spacing: Space.s) {
                    Text(session.intention.isEmpty ? session.mode.subtitle : session.intention)
                        .textStyle(.title).foregroundStyle(Palette.ink).multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(L("offline.elapsed", Format.clock(session.elapsed(at: now)))).textStyle(.callout).monospacedDigit().foregroundStyle(Palette.inkSecondary)
                    restrictionLine
                }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var restrictionLine: some View {
        switch session.restriction {
        case .enforced:
            Label(L("offline.status.enforced"), systemImage: "lock.shield").textStyle(.caption).foregroundStyle(Palette.accent)
        case .noSelection:
            Label(L("offline.status.noSelection"), systemImage: "info.circle").textStyle(.caption).foregroundStyle(Palette.warning)
        case .voluntary:
            Label(L("offline.status.voluntary"), systemImage: "hand.raised").textStyle(.caption).foregroundStyle(Palette.inkSecondary)
        }
    }
}

struct OfflineCompleteView: View {
    let session: OfflineSession
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var note = ""
    @State private var mood: Int?

    var body: some View {
        ExScrollView {
            VStack(alignment: .leading, spacing: Space.xl) {
                EvolutionOrganism(OrganismParameters(model.evolution))
                    .frame(height: 220).frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: Space.s) {
                    Eyebrow(session.status == .completed ? L("offline.done.complete") : L("offline.done.early"), color: Palette.accent)
                    HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
                        Numeral("\(Int((session.elapsed(at: model.now) / 60).rounded()))", size: 96).foregroundStyle(Palette.ink)
                        Text(L("unit.min")).textStyle(.title).foregroundStyle(Palette.inkSecondary)
                    }
                    Text(L("offline.done.body", session.mode.title.lowercased())).textStyle(.body).foregroundStyle(Palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                    Text(L("offline.done.metricNote")).textStyle(.caption).foregroundStyle(Palette.inkTertiary).fixedSize(horizontal: false, vertical: true)
                }
                VStack(alignment: .leading, spacing: Space.s) {
                    Eyebrow(L("offline.done.mood"))
                    HStack(spacing: Space.s) {
                        ForEach(1...5, id: \.self) { value in
                            Button { mood = value } label: {
                                Circle()
                                    .fill(mood == value ? AnyShapeStyle(Palette.accentFill) : AnyShapeStyle(Palette.surface))
                                    .overlay(Circle().strokeBorder(Palette.hairlineStrong, lineWidth: 1))
                                    .frame(width: 18 + CGFloat(value) * 5, height: 18 + CGFloat(value) * 5)
                                    .frame(width: minimumTapTarget + 8, height: minimumTapTarget + 8)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(L("offline.done.mood.a11y", value))
                        }
                    }
                }
                VStack(alignment: .leading, spacing: Space.s) {
                    Eyebrow(L("offline.done.reflection"))
                    ExTextField(L("offline.done.reflection.placeholder"), text: $note, multiline: true)
                        .textStyle(.body)
                        .padding(Space.m)
                        .background(RoundedRectangle(cornerRadius: Radius.m, style: .continuous).fill(Palette.surface))
                }
            }
            .padding(Space.margin)
        }
        .safeAreaInset(edge: .bottom) {
            Button(L("common.done")) {
                model.addOfflineReflection(note, mood: mood, sessionId: session.id)
                dismiss()
            }
            .buttonStyle(.exPrimary)
            .padding(Space.margin)
        }
    }
}
