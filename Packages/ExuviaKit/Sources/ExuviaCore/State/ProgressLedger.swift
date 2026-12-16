import Foundation

/// Domain events emitted by ledger operations. Consumed by analytics, haptics,
/// celebrations and notifications — never by persistence (state is the truth).
public enum DomainEvent: Equatable, Sendable {
    case activityRecorded(sessionId: UUID, category: ActivityCategory, minutes: Int, status: ActivitySessionStatus)
    case offlineStarted(sessionId: UUID, mode: OfflineModeKind, enforced: Bool, isFirst: Bool)
    case offlineRecorded(sessionId: UUID, mode: OfflineModeKind, minutes: Int, status: OfflineSessionStatus)
    case ritualCompleted(ritualId: UUID, partial: Bool)
    case programDayCompleted(programId: String, day: Int, milestone: Bool)
    case programCompleted(programId: String)
    case evolutionStageChanged(from: EvolutionStage, to: EvolutionStage)
    case firstActivityStarted
}

/// All state mutations that touch progress. Each operation is idempotent:
/// recording the same session twice (e.g. after a crash/relaunch) changes nothing.
public enum ProgressLedger {

    // MARK: Guided activities

    @discardableResult
    public static func recordActivity(_ session: ActivitySession, in state: inout AppState, library: ContentLibrary, now: Date, calendar: Calendar = .current) -> [DomainEvent] {
        guard !state.activitySessions.contains(where: { $0.id == session.id }) else { return [] }
        var events: [DomainEvent] = []
        state.activitySessions.append(session)
        if state.inProgressGuidedSession?.sessionId == session.id { state.inProgressGuidedSession = nil }

        let minutes = Int((Double(session.activeSeconds) / 60).rounded())
        events.append(.activityRecorded(sessionId: session.id, category: session.category, minutes: minutes, status: session.status))

        // Cancelled sessions and anything under a minute are history only.
        guard session.status != .cancelled, session.activeSeconds >= 60, let end = session.endedAt else {
            return events
        }

        let withOffline = state.offlineSessions.contains { offline in
            let offEnd = offline.endedAt ?? offline.plannedEnd
            return offline.startedAt < end && offEnd > session.startedAt
        } || session.offlineSessionId != nil
        // Interval spans active time only, anchored at the start, so pauses never inflate it.
        let intervalEnd = min(end, session.startedAt.addingTimeInterval(Double(session.activeSeconds)))
        upsertInterval(TimeIntervalRecord(id: "activity:\(session.id.uuidString)", origin: .activity, start: session.startedAt, end: intervalEnd, source: .measured, dimension: session.category.dimension, category: session.category, withOffline: withOffline), in: &state)

        appendEvolution(EvolutionEvent(id: "activity:\(session.id.uuidString)", kind: .activity, dimension: session.category.dimension, day: DayKey(session.startedAt, calendar: calendar), minutes: Double(session.activeSeconds) / 60, at: end), in: &state)

        for completion in RitualEngine.autoCompletions(for: session, rituals: state.rituals, calendar: calendar) {
            events += addRitualCompletion(completion, in: &state)
        }
        events += advancePrograms(in: &state, library: library, now: now)
        events += refreshEvolutionStage(in: &state, calendar: calendar, now: now)
        return events
    }

    // MARK: OFFLINE

    public static func startOffline(_ session: OfflineSession, in state: inout AppState) -> [DomainEvent] {
        guard state.activeOfflineSession == nil, !state.offlineSessions.contains(where: { $0.id == session.id }) else { return [] }
        let isFirst = state.offlineSessions.isEmpty
        state.offlineSessions.append(session)
        return [.offlineStarted(sessionId: session.id, mode: session.mode, enforced: session.restriction == .enforced, isFirst: isFirst)]
    }

    /// Replaces the stored session (e.g. after reconcile) without recording progress.
    public static func updateOffline(_ session: OfflineSession, in state: inout AppState) {
        guard let index = state.offlineSessions.firstIndex(where: { $0.id == session.id }) else { return }
        state.offlineSessions[index] = session
    }

    @discardableResult
    public static func recordOfflineEnd(_ finished: OfflineSession, in state: inout AppState, library: ContentLibrary, now: Date, calendar: Calendar = .current) -> [DomainEvent] {
        guard let index = state.offlineSessions.firstIndex(where: { $0.id == finished.id }) else { return [] }
        let alreadyRecorded = state.intervals.contains { $0.id == "offline:\(finished.id.uuidString)" } || state.offlineSessions[index].status != .active
        state.offlineSessions[index] = finished
        guard !alreadyRecorded, finished.status != .active, let end = finished.endedAt else { return [] }

        let minutes = Int((end.timeIntervalSince(finished.startedAt) / 60).rounded())
        var events: [DomainEvent] = [.offlineRecorded(sessionId: finished.id, mode: finished.mode, minutes: minutes, status: finished.status)]
        guard OfflineEngine.countsTowardTimeBank(finished) else { return events }

        upsertInterval(TimeIntervalRecord(id: "offline:\(finished.id.uuidString)", origin: .offline, start: finished.startedAt, end: end, source: .measured, dimension: .disconnect, offlineMode: finished.mode, withOffline: true), in: &state)
        // Mark overlapping activity intervals as performed with OFFLINE.
        for i in state.intervals.indices where state.intervals[i].origin == .activity && state.intervals[i].start < end && state.intervals[i].end > finished.startedAt {
            state.intervals[i].withOffline = true
        }
        appendEvolution(EvolutionEvent(id: "offline:\(finished.id.uuidString)", kind: .offline, dimension: .disconnect, day: DayKey(finished.startedAt, calendar: calendar), minutes: end.timeIntervalSince(finished.startedAt) / 60, at: end), in: &state)

        for completion in RitualEngine.autoCompletions(for: finished, rituals: state.rituals, calendar: calendar) {
            events += addRitualCompletion(completion, in: &state)
        }
        events += advancePrograms(in: &state, library: library, now: now)
        events += refreshEvolutionStage(in: &state, calendar: calendar, now: now)
        return events
    }

    public static func addOfflineReflection(_ reflection: Reflection, sessionId: UUID, in state: inout AppState) {
        guard let index = state.offlineSessions.firstIndex(where: { $0.id == sessionId }) else { return }
        state.offlineSessions[index].reflection = reflection
        state.offlineSessions[index].events.append(OfflineSessionEvent(.reflectionAdded, at: reflection.createdAt))
    }

    public static func addActivityReflection(_ reflection: Reflection, effort: Int?, sessionId: UUID, in state: inout AppState) {
        guard let index = state.activitySessions.firstIndex(where: { $0.id == sessionId }) else { return }
        state.activitySessions[index].reflection = reflection
        state.activitySessions[index].perceivedEffort = effort.map { min(10, max(1, $0)) }
    }

    // MARK: Rituals

    /// Manual (declared) completion: e.g. "I read for 20 minutes".
    @discardableResult
    public static func logRitual(_ ritualId: UUID, minutes: Int, on day: DayKey, in state: inout AppState, library: ContentLibrary, now: Date, calendar: Calendar = .current) -> [DomainEvent] {
        guard let ritual = state.rituals.first(where: { $0.id == ritualId }) else { return [] }
        let clamped = max(1, min(600, minutes))
        let completion = RitualCompletion(ritualId: ritualId, day: day, minutes: clamped, isPartial: clamped < ritual.targetMinutes, source: .manual, at: now)
        // Manual entries for the same ritual/day replace each other (idempotent).
        state.ritualCompletions.removeAll { $0.id == completion.id }
        var events = addRitualCompletion(completion, in: &state)

        // Declared time enters Time Bank as a declared interval ending now (or end of that day).
        let dayInterval = day.interval(calendar: calendar)
        let end = min(now, dayInterval.end)
        let start = max(dayInterval.start, end.addingTimeInterval(-Double(clamped * 60)))
        upsertInterval(TimeIntervalRecord(id: "ritual:\(completion.id)", origin: .ritual, start: start, end: end, source: .declared, dimension: ritual.dimension, category: ritual.linkedCategories.sorted { $0.rawValue < $1.rawValue }.first), in: &state)
        appendEvolution(EvolutionEvent(id: "ritual:\(completion.id)", kind: .ritual, dimension: ritual.dimension, day: day, minutes: Double(clamped), at: now), in: &state, replacing: true)
        events += refreshEvolutionStage(in: &state, calendar: calendar, now: now)
        return events
    }

    public static func undoManualRitual(_ ritualId: UUID, on day: DayKey, in state: inout AppState, calendar: Calendar = .current, now: Date) {
        let id = RitualCompletion(ritualId: ritualId, day: day, minutes: 0, isPartial: true, source: .manual, at: now).id
        state.ritualCompletions.removeAll { $0.id == id }
        state.intervals.removeAll { $0.id == "ritual:\(id)" }
        state.evolutionEvents.removeAll { $0.id == "ritual:\(id)" }
        // Growth is recomputed from events; stages already reached are kept (never destroyed).
    }

    // MARK: Programs

    public static func enroll(_ program: TransformationProgram, in state: inout AppState, now: Date) {
        for i in state.enrollments.indices where state.enrollments[i].status == .active || state.enrollments[i].status == .paused {
            state.enrollments[i] = ProgramEngine.leave(state.enrollments[i])
        }
        state.enrollments.removeAll { $0.programId == program.id && $0.status != .completed }
        state.enrollments.append(ProgramEngine.enroll(program, at: now))
    }

    @discardableResult
    public static func completeRestDay(in state: inout AppState, library: ContentLibrary, now: Date) -> [DomainEvent] {
        guard let index = state.enrollments.lastIndex(where: { $0.status == .active }), let program = library.program(state.enrollments[index].programId) else { return [] }
        let before = state.enrollments[index]
        let after = ProgramEngine.completeRestDay(program, enrollment: before, at: now)
        state.enrollments[index] = after
        guard let day = after.completedDays.subtracting(before.completedDays).first else { return [] }
        var events: [DomainEvent] = [.programDayCompleted(programId: program.id, day: day, milestone: ProgramEngine.reachedMilestone(program, completedDay: day))]
        if after.status == .completed { events.append(.programCompleted(programId: program.id)) }
        return events
    }

    // MARK: Helpers

    private static func advancePrograms(in state: inout AppState, library: ContentLibrary, now: Date) -> [DomainEvent] {
        guard let index = state.enrollments.lastIndex(where: { $0.status == .active }), let program = library.program(state.enrollments[index].programId) else { return [] }
        let (updated, day) = ProgramEngine.applyCompletion(program, enrollment: state.enrollments[index], sessions: state.activitySessions, offlineSessions: state.offlineSessions, at: now)
        state.enrollments[index] = updated
        guard let day else { return [] }
        var events: [DomainEvent] = [.programDayCompleted(programId: program.id, day: day, milestone: ProgramEngine.reachedMilestone(program, completedDay: day))]
        state.evolutionEvents.append(EvolutionEvent(id: "program:\(program.id):\(day)", kind: .programDay, dimension: program.dimension, day: DayKey(now), minutes: 5, at: now))
        if updated.status == .completed { events.append(.programCompleted(programId: program.id)) }
        return events
    }

    private static func addRitualCompletion(_ completion: RitualCompletion, in state: inout AppState) -> [DomainEvent] {
        guard !state.ritualCompletions.contains(where: { $0.id == completion.id }) else { return [] }
        state.ritualCompletions.append(completion)
        return [.ritualCompleted(ritualId: completion.ritualId, partial: completion.isPartial)]
    }

    private static func upsertInterval(_ record: TimeIntervalRecord, in state: inout AppState) {
        if let i = state.intervals.firstIndex(where: { $0.id == record.id }) {
            state.intervals[i] = record
        } else {
            state.intervals.append(record)
        }
    }

    private static func appendEvolution(_ event: EvolutionEvent, in state: inout AppState, replacing: Bool = false) {
        if let i = state.evolutionEvents.firstIndex(where: { $0.id == event.id }) {
            if replacing { state.evolutionEvents[i] = event }
            return
        }
        state.evolutionEvents.append(event)
    }

    public static func evolution(of state: AppState, now: Date, calendar: Calendar = .current) -> EvolutionState {
        var computed = EvolutionEngine.compute(events: state.evolutionEvents, goals: state.preferences.goalKinds, seed: state.profile?.evolutionSeed ?? 1, today: DayKey(now, calendar: calendar), calendar: calendar)
        // Stages are never lost: an undo or data correction cannot shrink the entity.
        if computed.stage < state.lastSeenStage {
            computed.stage = state.lastSeenStage
            computed.stageProgress = 0
        }
        return computed
    }

    private static func refreshEvolutionStage(in state: inout AppState, calendar: Calendar, now: Date) -> [DomainEvent] {
        let stage = evolution(of: state, now: now, calendar: calendar).stage
        guard stage > state.lastSeenStage else { return [] }
        let from = state.lastSeenStage
        state.lastSeenStage = stage
        return [.evolutionStageChanged(from: from, to: stage)]
    }
}
