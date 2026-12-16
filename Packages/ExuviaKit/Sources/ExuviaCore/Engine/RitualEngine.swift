import Foundation

public enum RitualDayStatus: Equatable, Sendable {
    /// Not scheduled today — flexible rituals and rest are respected.
    case notScheduled
    case open
    case partial(minutes: Int)
    case done
}

public struct RitualWeekProgress: Equatable, Sendable {
    public var completedDays: Int
    public var targetDays: Int
    public var fraction: Double { targetDays == 0 ? 0 : min(1, Double(completedDays) / Double(targetDays)) }
}

/// Rituals are conscious decisions, not obligations: there are no streaks that
/// reset to zero. Progress is expressed as "X of Y this week".
public enum RitualEngine {
    public static func isScheduled(_ ritual: Ritual, on day: DayKey, completions: [RitualCompletion], calendar: Calendar = .current) -> Bool {
        guard ritual.isActive else { return false }
        if day < DayKey(ritual.createdAt, calendar: calendar) { return false }
        switch ritual.schedule.frequency {
        case .daily: return true
        case .weekdays(let days): return days.contains(day.isoWeekday(calendar: calendar))
        case .timesPerWeek(let target):
            // Flexible: available every day until the weekly target is met
            // (a day already completed stays "scheduled" so it shows as done).
            let progress = weekProgress(ritual, weekOf: day, completions: completions, calendar: calendar)
            let doneToday = minutes(ritual, on: day, completions: completions) >= ritual.targetMinutes
            return progress.completedDays < target || doneToday
        }
    }

    public static func minutes(_ ritual: Ritual, on day: DayKey, completions: [RitualCompletion]) -> Int {
        completions.filter { $0.ritualId == ritual.id && $0.day == day }.reduce(0) { $0 + $1.minutes }
    }

    public static func status(_ ritual: Ritual, on day: DayKey, completions: [RitualCompletion], calendar: Calendar = .current) -> RitualDayStatus {
        let total = minutes(ritual, on: day, completions: completions)
        let hasFullCompletion = completions.contains { $0.ritualId == ritual.id && $0.day == day && !$0.isPartial }
        if total >= ritual.targetMinutes || hasFullCompletion { return .done }
        if total > 0 { return .partial(minutes: total) }
        return isScheduled(ritual, on: day, completions: completions, calendar: calendar) ? .open : .notScheduled
    }

    public static func weekProgress(_ ritual: Ritual, weekOf day: DayKey, completions: [RitualCompletion], calendar: Calendar = .current) -> RitualWeekProgress {
        let start = day.startOfWeek(calendar: calendar)
        let days = (0..<7).map { start.adding(days: $0, calendar: calendar) }
        let completed = days.filter { d in
            let total = minutes(ritual, on: d, completions: completions)
            return total >= ritual.targetMinutes || completions.contains { $0.ritualId == ritual.id && $0.day == d && !$0.isPartial }
        }.count
        let target: Int
        switch ritual.schedule.frequency {
        case .daily: target = 7
        case .weekdays(let set): target = set.count
        case .timesPerWeek(let n): target = n
        }
        return RitualWeekProgress(completedDays: completed, targetDays: target)
    }

    /// Completions produced automatically by a finished guided activity, so the
    /// user never has to log the same action twice.
    public static func autoCompletions(for session: ActivitySession, rituals: [Ritual], calendar: Calendar = .current) -> [RitualCompletion] {
        guard session.activeSeconds >= 60 else { return [] }
        let day = DayKey(session.startedAt, calendar: calendar)
        let minutes = Int((Double(session.activeSeconds) / 60).rounded())
        return rituals.filter { $0.isActive && $0.linkedCategories.contains(session.category) }.map { ritual in
            RitualCompletion(ritualId: ritual.id, day: day, minutes: minutes, isPartial: minutes < ritual.targetMinutes, source: .activity(session.id), at: session.endedAt ?? session.startedAt)
        }
    }

    public static func autoCompletions(for session: OfflineSession, rituals: [Ritual], calendar: Calendar = .current) -> [RitualCompletion] {
        guard let end = session.endedAt, OfflineEngine.countsTowardTimeBank(session) else { return [] }
        let day = DayKey(session.startedAt, calendar: calendar)
        let minutes = Int((end.timeIntervalSince(session.startedAt) / 60).rounded())
        return rituals.filter { $0.isActive && $0.linkedOfflineModes.contains(session.mode) }.map { ritual in
            RitualCompletion(ritualId: ritual.id, day: day, minutes: minutes, isPartial: minutes < ritual.targetMinutes, source: .offline(session.id), at: end)
        }
    }

    /// Suggested starter rituals derived from onboarding goals.
    public static func starterRituals(for goals: Set<PersonalGoalKind>, language: String, now: Date) -> [Ritual] {
        let es = language == "es"
        var rituals: [Ritual] = []
        if goals.contains(.lessPhone) || goals.contains(.discipline) {
            rituals.append(Ritual(title: es ? "Comidas sin teléfono" : "Phone-free meals", dimension: .disconnect, schedule: .init(frequency: .daily), targetMinutes: 30, linkedOfflineModes: [.social], createdAt: now))
        }
        if goals.contains(.flexibility) || goals.contains(.yoga) {
            rituals.append(Ritual(title: es ? "Elongar" : "Stretch", dimension: .body, schedule: .init(frequency: .daily), targetMinutes: 10, linkedCategories: [.mobility, .yoga], createdAt: now))
        }
        if goals.contains(.fitness) || goals.contains(.trainRegularly) {
            rituals.append(Ritual(title: es ? "Entrenar" : "Train", dimension: .body, schedule: .init(frequency: .timesPerWeek(3)), targetMinutes: 20, linkedCategories: [.training], createdAt: now))
        }
        if goals.contains(.meditate) || goals.contains(.focus) {
            rituals.append(Ritual(title: es ? "Meditar" : "Meditate", dimension: .mind, schedule: .init(frequency: .daily), targetMinutes: 5, linkedCategories: [.mind], createdAt: now))
        }
        if goals.contains(.readMore) {
            rituals.append(Ritual(title: es ? "Leer" : "Read", dimension: .life, schedule: .init(frequency: .daily), targetMinutes: 20, linkedCategories: [.life], linkedOfflineModes: [.create], createdAt: now))
        }
        if rituals.isEmpty {
            rituals.append(Ritual(title: es ? "Un momento para mí" : "A moment for myself", dimension: .mind, schedule: .init(frequency: .daily), targetMinutes: 10, linkedCategories: [.mind, .mobility], createdAt: now))
        }
        return Array(rituals.prefix(3))
    }
}

// MARK: - Programs

public enum ProgramEngine {
    public static func enroll(_ program: TransformationProgram, at now: Date) -> ProgramEnrollment {
        ProgramEnrollment(programId: program.id, programVersion: program.version, startedAt: now)
    }

    /// The next day to do: the first uncompleted day. Calendar gaps never skip days.
    public static func nextDay(_ program: TransformationProgram, enrollment: ProgramEnrollment) -> ProgramDay? {
        program.days.first { !enrollment.completedDays.contains($0.index) }
    }

    public static func progress(_ program: TransformationProgram, enrollment: ProgramEnrollment) -> Double {
        guard program.durationDays > 0 else { return 0 }
        return Double(enrollment.completedDays.count) / Double(program.durationDays)
    }

    /// Marks the current day complete when every activity of that day has been
    /// completed since enrollment (or immediately for rest days confirmed by the user).
    public static func applyCompletion(_ program: TransformationProgram, enrollment: ProgramEnrollment, sessions: [ActivitySession], offlineSessions: [OfflineSession], at now: Date) -> (ProgramEnrollment, completedDay: Int?) {
        guard enrollment.status == .active, let day = nextDay(program, enrollment: enrollment), !day.isRestDay else { return (enrollment, nil) }
        let since = enrollment.lastActivityAt ?? enrollment.startedAt
        let doneIds = Set(sessions.filter { ($0.status == .completed || $0.status == .endedEarly) && $0.startedAt >= since && $0.completionRatio >= 0.6 }.map(\.activityId))
        let activitiesDone = Set(day.activityIds).isSubset(of: doneIds)
        let offlineDone: Bool
        if let minutes = day.offlineMinutes {
            offlineDone = offlineSessions.contains { s in
                guard let end = s.endedAt, s.startedAt >= since else { return false }
                return end.timeIntervalSince(s.startedAt) >= Double(minutes * 60) * 0.9
            }
        } else {
            offlineDone = true
        }
        guard activitiesDone && offlineDone else { return (enrollment, nil) }
        var updated = enrollment
        updated.completedDays.insert(day.index)
        updated.lastActivityAt = now
        if updated.completedDays.count == program.durationDays { updated.status = .completed }
        return (updated, day.index)
    }

    public static func completeRestDay(_ program: TransformationProgram, enrollment: ProgramEnrollment, at now: Date) -> ProgramEnrollment {
        guard let day = nextDay(program, enrollment: enrollment), day.isRestDay else { return enrollment }
        var updated = enrollment
        updated.completedDays.insert(day.index)
        updated.lastActivityAt = now
        if updated.completedDays.count == program.durationDays { updated.status = .completed }
        return updated
    }

    public static func pause(_ enrollment: ProgramEnrollment, at now: Date) -> ProgramEnrollment {
        var e = enrollment
        guard e.status == .active else { return e }
        e.status = .paused
        e.pausedAt = now
        return e
    }

    public static func resume(_ enrollment: ProgramEnrollment) -> ProgramEnrollment {
        var e = enrollment
        guard e.status == .paused else { return e }
        e.status = .active
        e.pausedAt = nil
        return e
    }

    public static func leave(_ enrollment: ProgramEnrollment) -> ProgramEnrollment {
        var e = enrollment
        e.status = .left
        return e
    }

    public static func reachedMilestone(_ program: TransformationProgram, completedDay: Int) -> Bool {
        program.milestones.contains(completedDay)
    }
}
