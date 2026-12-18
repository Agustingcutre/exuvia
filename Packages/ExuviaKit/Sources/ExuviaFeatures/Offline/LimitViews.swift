import SwiftUI
import ExuviaCore
import ExuviaDesign

// MARK: - Daily usage limits (§12)

struct OfflineLimitsSection: View {
    @Environment(AppModel.self) private var model
    @State private var editing: AppUsageLimit?

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Eyebrow(L("limit.title"))
            if model.state.usageLimits.isEmpty {
                Text(L("limit.empty")).textStyle(.callout).foregroundStyle(Palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(model.state.usageLimits) { limit in
                Button { editing = limit } label: { LimitRow(limit: limit) }
                    .buttonStyle(.plain)
                Rule()
            }
            Button {
                editing = AppUsageLimit(name: "", minutesPerDay: 30, createdAt: model.now)
            } label: {
                Label(L("limit.add"), systemImage: "plus")
            }
            .buttonStyle(ExButtonStyle(.secondary, fullWidth: false))
        }
        .sheet(item: $editing) { limit in
            NavigationStack { LimitEditor(limit: limit, isNew: !model.state.usageLimits.contains { $0.id == limit.id }) }
        }
    }
}

struct LimitRow: View {
    let limit: AppUsageLimit
    @Environment(AppModel.self) private var model

    var body: some View {
        let status = model.limitStatus(limit)
        HStack(alignment: .top, spacing: Space.m) {
            HourglassGlyph()
                .foregroundStyle(status == .paused ? Palette.inkTertiary : Palette.accent)
                .frame(width: 24, height: 24)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(limit.name.isEmpty ? L("limit.defaultName") : limit.name).textStyle(.headline).foregroundStyle(Palette.ink)
                Text(L("limit.row.summary", Format.duration(minutes: limit.minutesPerDay), model.restrictions.limitSelectionCount(limit.id)))
                    .textStyle(.caption).foregroundStyle(Palette.inkSecondary)
                statusLine(status)
            }
            Spacer(minLength: Space.s)
            Image(systemName: "chevron.right").scaledFont(size: 12, relativeTo: .caption).foregroundStyle(Palette.inkTertiary).padding(.top, 4)
        }
        .frame(minHeight: 60)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint(L("limit.edit"))
    }

    @ViewBuilder private func statusLine(_ status: AppModel.LimitStatus) -> some View {
        switch status {
        case .reachedUntil:
            // Always the next midnight (UsageLimitEngine.pausedUntil), so it is said in words.
            HStack(spacing: Space.xxs) {
                Circle().fill(Palette.accent).frame(width: 6, height: 6)
                Text(L("limit.status.reached")).textStyle(.caption).foregroundStyle(Palette.accent)
                    .fixedSize(horizontal: false, vertical: true)
            }
        case .watching:
            Text(L("limit.status.watching")).textStyle(.caption).foregroundStyle(Palette.inkTertiary)
        case .paused:
            Text(L("limit.status.paused")).textStyle(.caption).foregroundStyle(Palette.inkTertiary)
        case .needsApps:
            Label(L("limit.status.needsApps"), systemImage: "exclamationmark.circle")
                .textStyle(.caption).foregroundStyle(Palette.warning)
        case .needsSetup:
            Label(L("limit.status.needsSetup"), systemImage: "exclamationmark.circle")
                .textStyle(.caption).foregroundStyle(Palette.warning)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct LimitEditor: View {
    let limit: AppUsageLimit
    let isNew: Bool
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var draft: AppUsageLimit
    @State private var confirmDelete = false
    @State private var showsPicker = false
    @State private var error: String?
    @State private var saved = false

    init(limit: AppUsageLimit, isNew: Bool) {
        self.limit = limit
        self.isNew = isNew
        _draft = State(initialValue: limit)
    }

    var body: some View {
        let selected = model.restrictions.limitSelectionCount(draft.id)
        let permission = model.restrictions.currentAuthorization()
        ExScrollView {
            VStack(alignment: .leading, spacing: Space.xl) {
                VStack(alignment: .leading, spacing: Space.s) {
                    Eyebrow(isNew ? L("limit.new") : L("limit.editor.title"), color: Palette.accent)
                    Text(L("limit.editor.headline")).textStyle(.hero).foregroundStyle(Palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, Space.l)

                MinutesDial(minutes: $draft.minutesPerDay)

                VStack(alignment: .leading, spacing: Space.s) {
                    Eyebrow(L("limit.editor.apps"))
                    Text(selected == 0 ? L("limit.editor.noApps") : L("limit.editor.appsChosen", selected))
                        .textStyle(.body).foregroundStyle(selected == 0 ? Palette.inkSecondary : Palette.ink)
                    if permission == .approved && model.restrictions.canPickApps {
                        Button(selected == 0 ? L("limit.editor.chooseApps") : L("limit.editor.changeApps")) { showsPicker = true }
                            .buttonStyle(ExButtonStyle(.secondary, fullWidth: false))
                    }
                }

                VStack(alignment: .leading, spacing: Space.s) {
                    Eyebrow(L("limit.editor.name"))
                    ExTextField(L("limit.defaultName"), text: $draft.name)
                        .textStyle(.title)
                        .foregroundStyle(Palette.ink)
                        .padding(.vertical, Space.s)
                        .overlay(alignment: .bottom) { Rule() }
                }

                if permission == .approved && model.restrictions.canPickApps {
                    NoticeBanner(systemImage: "eye.slash", text: L("limit.editor.explain"), tone: Palette.accent)
                } else {
                    NoticeBanner(systemImage: "hand.raised", text: L("limit.editor.needsSetup"), tone: Palette.warning)
                }

                if !isNew {
                    HStack(spacing: Space.l) {
                        Button(draft.isEnabled ? L("limit.editor.pause") : L("limit.editor.resume")) { draft.isEnabled.toggle() }
                            .buttonStyle(.exQuiet)
                        Button(L("limit.editor.delete")) { confirmDelete = true }
                            .buttonStyle(ExButtonStyle(.destructive, fullWidth: false))
                    }
                }
            }
            .padding(.horizontal, Space.margin)
            .padding(.bottom, Space.xxl)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: Space.xs) {
                if let error {
                    Text(error).textStyle(.caption).foregroundStyle(Palette.warning).fixedSize(horizontal: false, vertical: true)
                }
                Button(L("common.save")) {
                    Task {
                        if await model.saveLimit(draft) { saved = true; dismiss() } else { error = model.lastError; model.lastError = nil }
                    }
                }
                .buttonStyle(.exPrimary)
                .disabled(selected == 0)
            }
            .padding(.horizontal, Space.margin)
            .padding(.vertical, Space.s)
            .background(.ultraThinMaterial)
        }
        .exScreenBackground()
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button(L("common.cancel")) { dismiss() } }
        }
        .onDisappear {
            if isNew && !saved { Task { await model.discardUnsavedLimit(draft.id) } }
        }
        .confirmationDialog(L("limit.editor.deleteConfirm"), isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(L("limit.editor.delete"), role: .destructive) {
                Task { await model.deleteLimit(limit.id); dismiss() }
            }
        }
        .sheet(isPresented: $showsPicker) { picker }
    }

    @ViewBuilder private var picker: some View {
        #if os(iOS) && canImport(FamilyControls)
        if let controller = model.restrictions as? FamilyControlsRestrictionController {
            ExuviaActivityPicker(controller: controller, limitId: draft.id) { showsPicker = false; model.objectWillChangeHack() }
        }
        #endif
    }
}

/// Minutes per day in 5-minute steps: large numeral, − / + and the VoiceOver
/// adjustable action (custom so it renders in snapshots and keeps the brand type).
struct MinutesDial: View {
    @Binding var minutes: Int
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Eyebrow(L("limit.editor.perDay"))
            HStack(alignment: .center, spacing: Space.m) {
                IconButton("minus", label: L("limit.editor.less")) { step(-1) }
                    .disabled(minutes <= UsageLimitEngine.minimumMinutes)
                HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
                    Numeral("\(minutes)", size: 72).foregroundStyle(Palette.accent).monospacedDigit()
                    Text(L("unit.min")).textStyle(.title).foregroundStyle(Palette.inkSecondary)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                IconButton("plus", label: L("limit.editor.more")) { step(1) }
                    .disabled(minutes >= UsageLimitEngine.maximumMinutes)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("limit.editor.perDay"))
        .accessibilityValue(Format.duration(minutes: minutes))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: step(1)
            case .decrement: step(-1)
            @unknown default: break
            }
        }
    }

    private func step(_ direction: Int) {
        let next = UsageLimitEngine.stepped(minutes, by: direction)
        guard next != minutes else { return }
        minutes = next
        model.haptics.play(.step)
    }
}
