import SwiftUI
import ExuviaCore
import ExuviaDesign

// MARK: - Rituals

struct RitualsSection: View {
    @Binding var editingRitual: Ritual?
    @Binding var newRitual: Bool
    @Environment(AppModel.self) private var model

    var body: some View {
        let rituals = model.activeRituals
        VStack(alignment: .leading, spacing: Space.m) {
            SectionHeader(eyebrow: L("rituals.eyebrow"), title: L("rituals.title"), trailing: L("rituals.new")) { newRitual = true }
            Text(L("rituals.philosophy")).textStyle(.caption).foregroundStyle(Palette.inkTertiary).fixedSize(horizontal: false, vertical: true)
            if rituals.isEmpty {
                EmptyStateView(title: L("rituals.empty.title"), message: L("rituals.empty.body"), actionTitle: L("rituals.new")) { newRitual = true }
            }
            ForEach(rituals) { ritual in
                RitualWeekRow(ritual: ritual)
                    .contentShape(Rectangle())
                    .onTapGesture { editingRitual = ritual }
                    .accessibilityAddTraits(.isButton)
                    .accessibilityHint(L("rituals.edit.hint"))
                Rule()
            }
        }
    }
}

/// A ritual with its week drawn as seven marks — completed, partial, open, rest.
struct RitualWeekRow: View {
    let ritual: Ritual
    @Environment(AppModel.self) private var model

    var body: some View {
        let week = model.ritualWeek(ritual)
        let start = model.today.startOfWeek()
        HStack(spacing: Space.m) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: Space.xs) {
                    Text(ritual.title).textStyle(.headline).foregroundStyle(ritual.isPaused ? Palette.inkTertiary : Palette.ink)
                    if ritual.isPaused { Text(L("rituals.paused")).textStyle(.eyebrow).foregroundStyle(Palette.inkTertiary) }
                }
                Text("\(ritual.dimension.title) · \(frequencyText) · \(L("ritual.week", week.completedDays, week.targetDays))")
                    .textStyle(.caption).foregroundStyle(Palette.inkSecondary)
            }
            Spacer()
            HStack(spacing: 5) {
                ForEach(0..<7, id: \.self) { i in
                    let day = start.adding(days: i)
                    mark(model.ritualStatus(ritual, on: day), isFuture: day > model.today)
                }
            }
            .accessibilityHidden(true)
        }
        .padding(.vertical, Space.xs)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func mark(_ status: RitualDayStatus, isFuture: Bool) -> some View {
        switch status {
        case .done: Circle().fill(ritual.dimension.hue).frame(width: 9, height: 9)
        case .partial: Circle().fill(ritual.dimension.hue.opacity(0.45)).frame(width: 9, height: 9)
        case .open: Circle().strokeBorder(Palette.hairlineStrong, lineWidth: 1).frame(width: 9, height: 9).opacity(isFuture ? 0.5 : 1)
        case .notScheduled: Capsule().fill(Palette.hairline).frame(width: 9, height: 2).frame(height: 9)
        }
    }

    private var frequencyText: String {
        switch ritual.schedule.frequency {
        case .daily: return L("ritual.freq.daily")
        case .weekdays(let d): return L("ritual.freq.weekdays", d.count)
        case .timesPerWeek(let n): return L("ritual.freq.timesPerWeek", n)
        }
    }
}

struct RitualEditor: View {
    let ritual: Ritual?
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var dimension: DimensionKind = .body
    @State private var frequencyKind = 0 // 0 daily, 1 weekdays, 2 times per week
    @State private var weekdays: Set<Int> = [1, 3, 5]
    @State private var timesPerWeek = 3
    @State private var minutes: Double = 20
    @State private var linked: Set<ActivityCategory> = []
    @State private var linkedModes: Set<OfflineModeKind> = []
    @State private var remind = false
    @State private var reminderTime = Calendar.current.date(bySettingHour: 8, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var confirmDelete = false

    var body: some View {
        Form {
            Section {
                TextField(L("ritual.editor.name"), text: $title)
                Picker(L("ritual.editor.dimension"), selection: $dimension) {
                    ForEach(DimensionKind.allCases) { Text($0.title).tag($0) }
                }
            }
            Section(L("ritual.editor.frequency")) {
                Picker("", selection: $frequencyKind) {
                    Text(L("ritual.freq.daily")).tag(0)
                    Text(L("ritual.editor.days")).tag(1)
                    Text(L("ritual.editor.flexible")).tag(2)
                }
                .pickerStyle(.segmented)
                if frequencyKind == 1 {
                    HStack {
                        ForEach(1...7, id: \.self) { d in
                            Button { if weekdays.contains(d) { weekdays.remove(d) } else { weekdays.insert(d) } } label: {
                                Text(weekdayInitial(d)).scaledFont(size: 13, weight: .semibold, relativeTo: .footnote, maxScale: 1.4)
                                    .frame(width: 36, height: 36)
                                    .foregroundStyle(weekdays.contains(d) ? Palette.onAccent : Palette.ink)
                                    .background(Circle().fill(weekdays.contains(d) ? AnyShapeStyle(Palette.accentFill) : AnyShapeStyle(Palette.surface)))
                                    .frame(maxWidth: .infinity, minHeight: minimumTapTarget)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            // Initials repeat (T/T, S/S): VoiceOver gets the full day name and its state.
                            .accessibilityLabel(weekdayName(d))
                            .accessibilityAddTraits(weekdays.contains(d) ? [.isButton, .isSelected] : .isButton)
                        }
                    }
                }
                if frequencyKind == 2 {
                    Stepper(L("ritual.freq.timesPerWeek", timesPerWeek), value: $timesPerWeek, in: 1...7)
                }
                VStack(alignment: .leading) {
                    Text(L("ritual.editor.duration", Format.duration(minutes: Int(minutes))))
                    Slider(value: $minutes, in: 5...120, step: 5)
                }
            }
            Section {
                ForEach(ActivityCategory.allCases) { category in
                    Toggle(category.title, isOn: Binding(get: { linked.contains(category) }, set: { if $0 { linked.insert(category) } else { linked.remove(category) } }))
                }
                ForEach([OfflineModeKind.social, .nature, .create, .focus]) { mode in
                    Toggle(L("ritual.editor.offlineMode", mode.title), isOn: Binding(get: { linkedModes.contains(mode) }, set: { if $0 { linkedModes.insert(mode) } else { linkedModes.remove(mode) } }))
                }
            } header: {
                Text(L("ritual.editor.link"))
            } footer: {
                Text(L("ritual.editor.linkFooter"))
            }
            Section {
                Toggle(L("ritual.editor.remind"), isOn: $remind)
                if remind { DatePicker(L("ritual.editor.time"), selection: $reminderTime, displayedComponents: .hourAndMinute) }
            }
            if let ritual {
                Section {
                    Button(ritual.isPaused ? L("ritual.editor.resume") : L("ritual.editor.pause")) {
                        model.setRitualPaused(ritual.id, paused: !ritual.isPaused); dismiss()
                    }
                    Button(L("ritual.editor.delete"), role: .destructive) { confirmDelete = true }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .exScreenBackground()
        .navigationTitle(ritual == nil ? L("rituals.new") : L("ritual.editor.title"))
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button(L("common.cancel")) { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button(L("common.save")) { save() }.disabled(title.trimmingCharacters(in: .whitespaces).isEmpty || (frequencyKind == 1 && weekdays.isEmpty))
            }
        }
        .confirmationDialog(L("ritual.editor.deleteConfirm"), isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(L("ritual.editor.delete"), role: .destructive) { if let ritual { model.deleteRitual(ritual.id) }; dismiss() }
        } message: { Text(L("ritual.editor.deleteMessage")) }
        .onAppear(perform: load)
    }

    private func weekdayName(_ iso: Int) -> String {
        let f = DateFormatter(); f.locale = L10n.locale
        let symbols = f.standaloneWeekdaySymbols ?? []
        return symbols.indices.contains(iso % 7) ? symbols[iso % 7] : weekdayInitial(iso)
    }

    private func weekdayInitial(_ iso: Int) -> String {
        let f = DateFormatter(); f.locale = L10n.locale
        let symbols = f.veryShortStandaloneWeekdaySymbols ?? ["S", "M", "T", "W", "T", "F", "S"]
        return symbols[iso % 7]
    }

    private func load() {
        guard let ritual else { return }
        title = ritual.title
        dimension = ritual.dimension
        minutes = Double(ritual.targetMinutes)
        linked = ritual.linkedCategories
        linkedModes = ritual.linkedOfflineModes
        switch ritual.schedule.frequency {
        case .daily: frequencyKind = 0
        case .weekdays(let d): frequencyKind = 1; weekdays = d
        case .timesPerWeek(let n): frequencyKind = 2; timesPerWeek = n
        }
        if let m = ritual.schedule.reminderMinute {
            remind = true
            reminderTime = Calendar.current.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: Date()) ?? reminderTime
        }
    }

    private func save() {
        let frequency: RitualFrequency = frequencyKind == 0 ? .daily : (frequencyKind == 1 ? .weekdays(weekdays) : .timesPerWeek(timesPerWeek))
        let c = Calendar.current.dateComponents([.hour, .minute], from: reminderTime)
        let reminder = remind ? (c.hour ?? 8) * 60 + (c.minute ?? 0) : nil
        var updated = ritual ?? Ritual(title: title, dimension: dimension, schedule: .init(frequency: frequency), targetMinutes: Int(minutes), createdAt: model.now)
        updated.title = String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))
        updated.dimension = dimension
        updated.schedule = RitualSchedule(frequency: frequency, reminderMinute: reminder)
        updated.targetMinutes = Int(minutes)
        updated.linkedCategories = linked
        updated.linkedOfflineModes = linkedModes
        model.saveRitual(updated)
        if remind { Task { _ = await model.requestNotificationAuthorization() } }
        dismiss()
    }
}

// MARK: - Programs

struct ProgramsSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            SectionHeader(eyebrow: L("programs.eyebrow"), title: L("programs.title"))
            if let current = model.currentProgramDay {
                ProgramTodayRow(program: current.program, enrollment: current.enrollment, day: current.day)
            } else if let paused = model.state.activeEnrollment, paused.status == .paused, let program = model.library.program(paused.programId) {
                HStack {
                    Text(L("programs.paused", program.title.text)).textStyle(.callout).foregroundStyle(Palette.inkSecondary)
                    Spacer()
                    Button(L("programs.resume")) { model.setProgramPaused(false) }.buttonStyle(.exQuiet)
                }
            }
            ForEach(model.library.programs) { program in
                NavigationLink(value: program) {
                    HStack(spacing: Space.m) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(program.title.text).textStyle(.headline).foregroundStyle(Palette.ink)
                            Text("\(L("programs.days", program.durationDays)) · \(program.subtitle.text)").textStyle(.caption).foregroundStyle(Palette.inkSecondary).lineLimit(1)
                        }
                        Spacer()
                        if program.isPremium && !model.isPlus { Image(systemName: "lock").font(.system(size: 12)).foregroundStyle(Palette.inkTertiary) }
                        Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(Palette.inkTertiary)
                    }
                    .frame(minHeight: 56)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Rule()
            }
        }
    }
}

struct ProgramDetailView: View {
    let program: TransformationProgram
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @State private var confirmLeave = false

    var body: some View {
        let enrollment = model.state.enrollments.last { $0.programId == program.id && $0.status != .left }
        ExScrollView {
            VStack(alignment: .leading, spacing: Space.xl) {
                VStack(alignment: .leading, spacing: Space.s) {
                    Eyebrow(L("programs.days", program.durationDays), color: Palette.accent)
                    Text(program.title.text).textStyle(.hero).foregroundStyle(Palette.ink)
                    Text(program.objective.text).textStyle(.body).foregroundStyle(Palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, Space.l)
                if let enrollment {
                    ProgressLine(progress: ProgramEngine.progress(program, enrollment: enrollment), height: 3)
                    Text(L("programs.progress", enrollment.completedDays.count, program.durationDays)).textStyle(.caption).foregroundStyle(Palette.inkSecondary)
                }
                Text(L("programs.flexible")).textStyle(.caption).foregroundStyle(Palette.inkTertiary).fixedSize(horizontal: false, vertical: true)

                VStack(spacing: 0) {
                    ForEach(program.days) { day in
                        let done = enrollment?.completedDays.contains(day.index) ?? false
                        HStack(alignment: .top, spacing: Space.m) {
                            Text(String(format: "%02d", day.index)).scaledFont(size: 13, weight: .medium, relativeTo: .footnote, maxScale: 1.8).monospacedDigit()
                                .foregroundStyle(done ? Palette.accent : Palette.inkTertiary).fixedSize().frame(minWidth: 24, alignment: .leading)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(day.title.text).textStyle(.body).foregroundStyle(done ? Palette.inkSecondary : Palette.ink)
                                Text(dayDetail(day)).textStyle(.caption).foregroundStyle(Palette.inkTertiary)
                                if program.milestones.contains(day.index) {
                                    Text(L("programs.milestone")).textStyle(.eyebrow).foregroundStyle(Palette.accent)
                                }
                            }
                            Spacer()
                            if done { Image(systemName: "checkmark").foregroundStyle(Palette.accent).font(.system(size: 12, weight: .bold)) }
                        }
                        .padding(.vertical, Space.s)
                        .accessibilityElement(children: .combine)
                        Rule()
                    }
                }
                if program.review.status != .approved {
                    NoticeBanner(systemImage: "checkmark.seal", text: L("content.pendingReview"))
                }
            }
            .padding(.horizontal, Space.margin)
            .padding(.bottom, 120)
        }
        .exScreenBackground()
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: Space.xs) {
                if let enrollment, enrollment.status == .active || enrollment.status == .paused {
                    if enrollment.status == .paused {
                        Button(L("programs.resume")) { model.setProgramPaused(false) }.buttonStyle(.exPrimary)
                    } else {
                        Button(L("programs.pause")) { model.setProgramPaused(true) }.buttonStyle(.exSecondary)
                    }
                    Button(L("programs.leave")) { confirmLeave = true }.buttonStyle(.exQuiet)
                } else if program.isPremium && !model.isPlus {
                    Button(L("paywall.unlock")) { router.route = .paywall(source: "program") }.buttonStyle(.exPrimary)
                } else {
                    Button(enrollment?.status == .completed ? L("programs.again") : L("programs.start")) { model.enroll(program) }.buttonStyle(.exPrimary)
                }
            }
            .padding(Space.margin)
            .background(.ultraThinMaterial)
        }
        .confirmationDialog(L("programs.leaveConfirm"), isPresented: $confirmLeave, titleVisibility: .visible) {
            Button(L("programs.leave"), role: .destructive) { model.leaveProgram() }
        } message: { Text(L("programs.leaveMessage")) }
    }

    private func dayDetail(_ day: ProgramDay) -> String {
        if day.isRestDay { return L("program.restDay.short") }
        var parts = day.activityIds.compactMap { model.library.activity($0)?.title.text }
        if let m = day.offlineMinutes { parts.append(L("program.offlineTarget", Format.duration(minutes: m))) }
        return parts.joined(separator: " · ")
    }
}
