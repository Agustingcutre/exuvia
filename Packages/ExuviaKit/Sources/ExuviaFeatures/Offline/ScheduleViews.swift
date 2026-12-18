import SwiftUI
import ExuviaCore
import ExuviaDesign

// MARK: - Recurring schedules (§12)

/// Weekday helpers. Schedules store Calendar weekdays (1 = Sunday), the same
/// numbering DeviceActivity uses; the UI lists days Monday first.
enum ScheduleDays {
    static let displayOrder = [2, 3, 4, 5, 6, 7, 1]
    static let weekdays: Set<Int> = [2, 3, 4, 5, 6]
    static let weekend: Set<Int> = [1, 7]
    static let all: Set<Int> = Set(1...7)

    static func name(_ weekday: Int) -> String {
        let f = DateFormatter(); f.locale = L10n.locale
        return (f.standaloneWeekdaySymbols ?? [])[safe: weekday - 1] ?? "\(weekday)"
    }

    static func initial(_ weekday: Int) -> String {
        let f = DateFormatter(); f.locale = L10n.locale
        return (f.veryShortStandaloneWeekdaySymbols ?? [])[safe: weekday - 1] ?? "\(weekday)"
    }

    static func short(_ weekday: Int) -> String {
        let f = DateFormatter(); f.locale = L10n.locale
        return (f.shortStandaloneWeekdaySymbols ?? [])[safe: weekday - 1] ?? "\(weekday)"
    }

    /// "Every day", "Weekdays", "Weekends" or "Mon, Wed, Fri".
    static func summary(_ days: Set<Int>) -> String {
        if days == all { return L("schedule.days.everyDay") }
        if days == weekdays { return L("schedule.days.weekdays") }
        if days == weekend { return L("schedule.days.weekend") }
        return displayOrder.filter(days.contains).map(short).joined(separator: ", ")
    }
}

extension ClockTime {
    /// Localized wall-clock time ("22:30", "10:30 PM").
    var formatted: String {
        let date = Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: Date(timeIntervalSinceReferenceDate: 0)) ?? Date()
        return Format.time(date)
    }
}

struct OfflineSchedulesSection: View {
    @Environment(AppModel.self) private var model
    @State private var editing: RestrictionSchedule?

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Eyebrow(L("schedule.title"))
            if model.state.restrictionSchedules.isEmpty {
                Text(L("schedule.empty")).textStyle(.callout).foregroundStyle(Palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(model.state.restrictionSchedules) { schedule in
                Button { editing = schedule } label: { ScheduleRow(schedule: schedule) }
                    .buttonStyle(.plain)
                Rule()
            }
            Button {
                editing = RestrictionSchedule(name: "", mode: .sleep, weekdays: ScheduleDays.all, start: ClockTime(hour: 22, minute: 30), end: ClockTime(hour: 7, minute: 0), createdAt: model.now)
            } label: {
                Label(L("schedule.add"), systemImage: "plus")
            }
            .buttonStyle(ExButtonStyle(.secondary, fullWidth: false))
        }
        .sheet(item: $editing) { schedule in
            NavigationStack { ScheduleEditor(schedule: schedule, isNew: !model.state.restrictionSchedules.contains { $0.id == schedule.id }) }
        }
    }
}

struct ScheduleRow: View {
    let schedule: RestrictionSchedule
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(alignment: .top, spacing: Space.m) {
            OfflineModeGlyph(schedule.mode)
                .foregroundStyle(schedule.isEnabled ? Palette.accent : Palette.inkTertiary)
                .frame(width: 24, height: 24)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(schedule.name.isEmpty ? schedule.mode.title : schedule.name).textStyle(.headline).foregroundStyle(Palette.ink)
                Text("\(ScheduleDays.summary(schedule.weekdays)) · \(schedule.start.formatted)–\(schedule.end.formatted)")
                    .textStyle(.caption).foregroundStyle(Palette.inkSecondary).monospacedDigit()
                status
            }
            Spacer(minLength: Space.s)
            Image(systemName: "chevron.right").scaledFont(size: 12, relativeTo: .caption).foregroundStyle(Palette.inkTertiary).padding(.top, 4)
        }
        .frame(minHeight: 60)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint(L("schedule.edit"))
    }

    @ViewBuilder private var status: some View {
        switch model.scheduleStatus(schedule) {
        case .activeUntil(let end):
            HStack(spacing: Space.xxs) {
                Circle().fill(Palette.accent).frame(width: 6, height: 6)
                Text(L("schedule.status.active", Format.time(end))).textStyle(.caption).foregroundStyle(Palette.accent)
            }
        case .next(let start):
            Text(L("schedule.status.next", Format.weekdayAndTime(start))).textStyle(.caption).foregroundStyle(Palette.inkTertiary)
        case .paused:
            Text(L("schedule.status.paused")).textStyle(.caption).foregroundStyle(Palette.inkTertiary)
        case .needsSetup:
            Label(L("schedule.status.needsSetup"), systemImage: "exclamationmark.circle")
                .textStyle(.caption).foregroundStyle(Palette.warning)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct ScheduleEditor: View {
    let schedule: RestrictionSchedule
    let isNew: Bool
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var draft: RestrictionSchedule
    @State private var confirmDelete = false
    @State private var error: String?

    init(schedule: RestrictionSchedule, isNew: Bool) {
        self.schedule = schedule
        self.isNew = isNew
        _draft = State(initialValue: schedule)
    }

    var body: some View {
        ExScrollView {
            VStack(alignment: .leading, spacing: Space.xl) {
                VStack(alignment: .leading, spacing: Space.s) {
                    Eyebrow(isNew ? L("schedule.new") : L("schedule.editor.title"), color: Palette.accent)
                    Text(draft.mode.title).textStyle(.hero).foregroundStyle(Palette.ink)
                    Text(draft.mode.subtitle).textStyle(.body).foregroundStyle(Palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, Space.l)

                FlowLayout(spacing: Space.xs) {
                    ForEach(OfflineModeKind.allCases) { m in
                        Chip(m.title, isSelected: draft.mode == m) { draft.mode = m; model.haptics.play(.tap) }
                    }
                }

                VStack(alignment: .leading, spacing: Space.m) {
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .top, spacing: Space.xl) { dials }
                        VStack(alignment: .leading, spacing: Space.l) { dials }
                    }
                    Text(draft.crossesMidnight ? L("schedule.editor.overnight", Format.duration(minutes: draft.durationMinutes)) : L("schedule.editor.length", Format.duration(minutes: draft.durationMinutes)))
                        .textStyle(.caption).foregroundStyle(Palette.inkTertiary)
                }

                VStack(alignment: .leading, spacing: Space.s) {
                    Eyebrow(L("schedule.editor.days"))
                    HStack(spacing: Space.xxs) {
                        ForEach(ScheduleDays.displayOrder, id: \.self) { d in dayButton(d) }
                    }
                    FlowLayout(spacing: Space.xs) {
                        Chip(L("schedule.days.everyDay"), isSelected: draft.weekdays == ScheduleDays.all) { draft.weekdays = ScheduleDays.all }
                        Chip(L("schedule.days.weekdays"), isSelected: draft.weekdays == ScheduleDays.weekdays) { draft.weekdays = ScheduleDays.weekdays }
                        Chip(L("schedule.days.weekend"), isSelected: draft.weekdays == ScheduleDays.weekend) { draft.weekdays = ScheduleDays.weekend }
                    }
                }

                VStack(alignment: .leading, spacing: Space.s) {
                    Eyebrow(L("schedule.editor.name"))
                    ExTextField(draft.mode.title, text: $draft.name)
                        .textStyle(.title)
                        .foregroundStyle(Palette.ink)
                        .padding(.vertical, Space.s)
                        .overlay(alignment: .bottom) { Rule() }
                }

                if model.immersiveAvailability == .needsAuthorization || !model.restrictions.hasSelection {
                    NoticeBanner(systemImage: "hand.raised", text: L("schedule.editor.needsSetup"), tone: Palette.warning)
                } else {
                    NoticeBanner(systemImage: "lock.shield", text: L("schedule.editor.explain"), tone: Palette.accent)
                }

                if !isNew {
                    HStack(spacing: Space.l) {
                        Button(draft.isEnabled ? L("schedule.editor.pause") : L("schedule.editor.resume")) { draft.isEnabled.toggle() }
                            .buttonStyle(.exQuiet)
                        Button(L("schedule.editor.delete")) { confirmDelete = true }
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
                        if await model.saveSchedule(draft) { dismiss() } else { error = model.lastError; model.lastError = nil }
                    }
                }
                .buttonStyle(.exPrimary)
                .disabled(draft.weekdays.isEmpty)
            }
            .padding(.horizontal, Space.margin)
            .padding(.vertical, Space.s)
            .background(.ultraThinMaterial)
        }
        .exScreenBackground()
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button(L("common.cancel")) { dismiss() } }
        }
        .confirmationDialog(L("schedule.editor.deleteConfirm"), isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(L("schedule.editor.delete"), role: .destructive) {
                Task { await model.deleteSchedule(schedule.id); dismiss() }
            }
        }
    }

    @ViewBuilder private var dials: some View {
        TimeDial(title: L("schedule.editor.start"), time: $draft.start)
        TimeDial(title: L("schedule.editor.end"), time: $draft.end)
    }

    private func dayButton(_ d: Int) -> some View {
        let on = draft.weekdays.contains(d)
        return Button { if on { draft.weekdays.remove(d) } else { draft.weekdays.insert(d) } } label: {
            Text(ScheduleDays.initial(d)).scaledFont(size: 13, weight: .semibold, relativeTo: .footnote, maxScale: 1.4)
                .frame(width: 38, height: 38)
                .foregroundStyle(on ? Palette.onAccent : Palette.ink)
                .background(Circle().fill(on ? AnyShapeStyle(Palette.accentFill) : AnyShapeStyle(Palette.surface)))
                .frame(maxWidth: .infinity, minHeight: minimumTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(ScheduleDays.name(d))
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}

/// A wall-clock time set in 15-minute steps: large numerals, − / + and the
/// VoiceOver adjustable action. Custom (not DatePicker) so it carries the
/// brand's type and renders in snapshots.
struct TimeDial: View {
    let title: String
    @Binding var time: ClockTime
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Eyebrow(title)
            HStack(spacing: Space.s) {
                IconButton("minus", label: L("schedule.editor.earlier", title)) { step(-15) }
                Numeral(time.formatted, size: 44, weight: .light)
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .monospacedDigit()
                IconButton("plus", label: L("schedule.editor.later", title)) { step(15) }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(time.formatted)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: step(15)
            case .decrement: step(-15)
            @unknown default: break
            }
        }
    }

    /// Moves to the next or previous quarter hour (off-grid times snap onto it).
    private func step(_ minutes: Int) {
        let m = time.minutesOfDay
        let target = minutes > 0 ? (m / 15 + 1) * 15 : ((m + 14) / 15 - 1) * 15
        time = ClockTime(minutesOfDay: target)
        model.haptics.play(.step)
    }
}
