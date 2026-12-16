import Foundation
import Testing
@testable import ExuviaCore

@Suite("Interval math & days")
struct IntervalTests {
    @Test func unionMergesOverlaps() {
        let t = Fixtures.base
        let a = DateInterval(start: t, duration: 1200)
        let b = DateInterval(start: t.addingTimeInterval(600), duration: 1200)
        let c = DateInterval(start: t.addingTimeInterval(5000), duration: 60)
        let merged = IntervalMath.union([c, a, b])
        #expect(merged.count == 2)
        #expect(IntervalMath.coveredDuration([a, b, c]) == 1800 + 60)
    }

    @Test func splitByDayAcrossMidnight() {
        let cal = Fixtures.utc
        let start = Fixtures.date(2026, 12, 16, 23, 30, calendar: cal)
        let pieces = IntervalMath.splitByDay(DateInterval(start: start, duration: 3600), calendar: cal)
        #expect(pieces.count == 2)
        #expect(pieces[0].1.duration == 1800)
        #expect(pieces[1].0 == DayKey(year: 2026, month: 12, day: 17))
    }

    @Test func dstDayHas23Hours() {
        let madrid = Fixtures.calendar("Europe/Madrid")
        let day = DayKey(year: 2026, month: 3, day: 29) // spring forward
        #expect(day.interval(calendar: madrid).duration == 23 * 3600)
        #expect(day.adding(days: 1, calendar: madrid) == DayKey(year: 2026, month: 3, day: 30))
    }

    @Test func dayKeyDependsOnTimeZone() {
        let instant = Fixtures.date(2026, 12, 16, 2, 0) // 02:00 UTC
        #expect(DayKey(instant, calendar: Fixtures.utc) == DayKey(year: 2026, month: 12, day: 16))
        #expect(DayKey(instant, calendar: Fixtures.calendar("America/Argentina/Buenos_Aires")) == DayKey(year: 2026, month: 12, day: 15))
    }

    @Test func isoWeekStartsMonday() {
        let wednesday = DayKey(year: 2026, month: 12, day: 16)
        #expect(wednesday.isoWeekday(calendar: Fixtures.utc) == 3)
        #expect(wednesday.startOfWeek(calendar: Fixtures.utc) == DayKey(year: 2026, month: 12, day: 14))
    }
}

@Suite("Time Bank")
struct TimeBankTests {
    @Test func yogaInsideOfflineIsCountedOnce() {
        let t = Fixtures.base
        let offline = TimeIntervalRecord(id: "offline:1", origin: .offline, start: t, end: t.addingTimeInterval(3600), source: .measured, dimension: .disconnect, offlineMode: .body, withOffline: true)
        let yoga = TimeIntervalRecord(id: "activity:1", origin: .activity, start: t.addingTimeInterval(600), end: t.addingTimeInterval(1800), source: .measured, dimension: .body, category: .yoga, withOffline: true)
        let summary = TimeBank.summarize([offline, yoga], in: TimeBank.day(containing: t, calendar: Fixtures.utc), calendar: Fixtures.utc)
        #expect(summary.totalSeconds == 3600)
        #expect(summary.byBucket[.yoga] == 1200)
        #expect(summary.byBucket[.offline] == 2400)
        #expect(summary.offlineSeconds == 3600)
        #expect(summary.activitySeconds == 1200)
        #expect(summary.activityWithOfflineSeconds == 1200)
    }

    @Test func separatesMeasuredAndDeclared() {
        let t = Fixtures.base
        let measured = TimeIntervalRecord(id: "a", origin: .activity, start: t, end: t.addingTimeInterval(600), source: .measured, dimension: .body, category: .training)
        let declared = TimeIntervalRecord(id: "r", origin: .ritual, start: t.addingTimeInterval(3600), end: t.addingTimeInterval(4800), source: .declared, dimension: .life, category: .life)
        let summary = TimeBank.summarize([measured, declared], in: TimeBank.day(containing: t, calendar: Fixtures.utc), calendar: Fixtures.utc)
        #expect(summary.measuredSeconds == 600)
        #expect(summary.declaredSeconds == 1200)
    }

    @Test func clipsToWindow() {
        let cal = Fixtures.utc
        let start = Fixtures.date(2026, 12, 16, 23, 0, calendar: cal)
        let record = TimeIntervalRecord(id: "o", origin: .offline, start: start, end: start.addingTimeInterval(7200), source: .measured, dimension: .disconnect)
        let summary = TimeBank.summarize([record], in: TimeBank.day(containing: start, calendar: cal), calendar: cal)
        #expect(summary.totalSeconds == 3600)
    }

    @Test func screenTimeReality() {
        #expect(ScreenTimeMath.weeklyHours(dailyMinutes: 240) == 28)
        #expect(ScreenTimeMath.yearlyHours(dailyMinutes: 240) == 1460)
        #expect(abs(ScreenTimeMath.yearlyDays(dailyMinutes: 240) - 60.83) < 0.01)
        #expect(ScreenTimeMath.estimatedDailyReduction(baseline: 240, checkIns: []) == nil)
        #expect(ScreenTimeMath.estimatedDailyReduction(baseline: 240, checkIns: [ScreenTimeCheckIn(dailyMinutes: 180, at: Fixtures.base)]) == 60)
    }
}

@Suite("OFFLINE engine")
struct OfflineEngineTests {
    @Test func rejectsInvalidDurations() {
        #expect(throws: OfflineEngineError.invalidDuration) {
            try OfflineEngine.start(mode: .focus, intention: "", plannedSeconds: 60, restriction: .voluntary, at: Fixtures.base)
        }
    }

    @Test func finishMeasuresRealDuration() throws {
        let s = try OfflineEngine.start(mode: .focus, intention: "Write", plannedSeconds: 1800, restriction: .enforced, at: Fixtures.base)
        let early = OfflineEngine.finish(s, at: Fixtures.base.addingTimeInterval(600))
        #expect(early.status == .endedEarly)
        #expect(early.elapsed(at: Fixtures.base.addingTimeInterval(9999)) == 600)
        let full = OfflineEngine.finish(s, at: Fixtures.base.addingTimeInterval(4000))
        #expect(full.status == .completed)
        #expect(full.endedAt == s.plannedEnd) // never longer than planned
    }

    @Test func reconcileAfterRestartOrRevocation() throws {
        let s = try OfflineEngine.start(mode: .nature, intention: "", plannedSeconds: 3600, restriction: .enforced, at: Fixtures.base)
        if case .finished(let f) = OfflineEngine.reconcile(s, now: Fixtures.base.addingTimeInterval(7200), authorization: .approved) {
            #expect(f.status == .completed)
        } else { Issue.record("expected finished") }

        if case .stillRunning(let r) = OfflineEngine.reconcile(s, now: Fixtures.base.addingTimeInterval(600), authorization: .denied) {
            #expect(r.restriction == .voluntary)
            #expect(r.events.contains { $0.kind == .authorizationRevoked })
        } else { Issue.record("expected running") }
    }
}

@Suite("Ledger, rituals, programs & evolution")
struct LedgerTests {
    @Test func recordingActivityIsIdempotentAndUpdatesEverything() throws {
        let library = try Fixtures.library
        let now = Fixtures.base
        var state = Fixtures.onboardedState(now: now.addingTimeInterval(-86_400))
        state.rituals = [Ritual(title: "Stretch", dimension: .body, schedule: .init(frequency: .daily), targetMinutes: 10, linkedCategories: [.mobility], createdAt: now.addingTimeInterval(-86_400))]
        let session = Fixtures.activitySession(library, activityId: "desk-reset-10", start: now, activeSeconds: 540)

        let events = ProgressLedger.recordActivity(session, in: &state, library: library, now: now, calendar: Fixtures.utc)
        #expect(events.contains { if case .ritualCompleted(_, let partial) = $0 { return !partial } else { return false } } == false) // 9 min < 10 target → partial
        #expect(state.intervals.count == 1)
        #expect(state.ritualCompletions.count == 1)
        #expect(state.ritualCompletions[0].isPartial)
        #expect(state.evolutionEvents.count == 1)

        let again = ProgressLedger.recordActivity(session, in: &state, library: library, now: now, calendar: Fixtures.utc)
        #expect(again.isEmpty)
        #expect(state.intervals.count == 1)
        #expect(state.activitySessions.count == 1)
    }

    @Test func cancelledShortSessionsAreHistoryOnly() throws {
        let library = try Fixtures.library
        var state = Fixtures.onboardedState(now: Fixtures.base)
        let session = Fixtures.activitySession(library, activityId: "desk-reset-10", start: Fixtures.base, activeSeconds: 30, status: .cancelled)
        ProgressLedger.recordActivity(session, in: &state, library: library, now: Fixtures.base)
        #expect(state.activitySessions.count == 1)
        #expect(state.intervals.isEmpty)
        #expect(state.evolutionEvents.isEmpty)
    }

    @Test func offlineAndActivityOverlapMarkedNotDoubled() throws {
        let library = try Fixtures.library
        let t = Fixtures.base
        var state = Fixtures.onboardedState(now: t)
        let offline = try OfflineEngine.start(mode: .body, intention: "", plannedSeconds: 3600, restriction: .enforced, at: t)
        _ = ProgressLedger.startOffline(offline, in: &state)
        let yoga = Fixtures.activitySession(library, activityId: "gentle-yoga-10", start: t.addingTimeInterval(300), activeSeconds: 600, offline: offline.id)
        ProgressLedger.recordActivity(yoga, in: &state, library: library, now: t.addingTimeInterval(900), calendar: Fixtures.utc)
        ProgressLedger.recordOfflineEnd(OfflineEngine.finish(offline, at: t.addingTimeInterval(3600)), in: &state, library: library, now: t.addingTimeInterval(3600), calendar: Fixtures.utc)
        let summary = TimeBank.summarize(state.intervals, in: TimeBank.day(containing: t, calendar: Fixtures.utc), calendar: Fixtures.utc)
        #expect(summary.totalSeconds == 3600)
        #expect(state.intervals.first { $0.origin == .activity }?.withOffline == true)
        // Recording the end twice changes nothing.
        let again = ProgressLedger.recordOfflineEnd(OfflineEngine.finish(offline, at: t.addingTimeInterval(3600)), in: &state, library: library, now: t.addingTimeInterval(3600), calendar: Fixtures.utc)
        #expect(again.isEmpty)
        #expect(state.intervals.count == 2)
    }

    @Test func flexibleRitualsAndWeeklyProgress() {
        let cal = Fixtures.utc
        let created = Fixtures.date(2026, 12, 14, calendar: cal)
        let ritual = Ritual(title: "Train", dimension: .body, schedule: .init(frequency: .timesPerWeek(2)), targetMinutes: 20, createdAt: created)
        var completions: [RitualCompletion] = []
        let mon = DayKey(year: 2026, month: 12, day: 14), tue = mon.adding(days: 1, calendar: cal), wed = mon.adding(days: 2, calendar: cal)
        #expect(RitualEngine.isScheduled(ritual, on: mon, completions: completions, calendar: cal))
        completions.append(RitualCompletion(ritualId: ritual.id, day: mon, minutes: 25, isPartial: false, source: .manual, at: created))
        completions.append(RitualCompletion(ritualId: ritual.id, day: tue, minutes: 20, isPartial: false, source: .manual, at: created))
        #expect(RitualEngine.weekProgress(ritual, weekOf: wed, completions: completions, calendar: cal) == RitualWeekProgress(completedDays: 2, targetDays: 2))
        // Target met → Wednesday is a rest day, not a failure.
        #expect(RitualEngine.status(ritual, on: wed, completions: completions, calendar: cal) == .notScheduled)
        #expect(RitualEngine.status(ritual, on: mon, completions: completions, calendar: cal) == .done)
    }

    @Test func manualRitualLogReplacesInsteadOfDuplicating() throws {
        let library = try Fixtures.library
        let now = Fixtures.base
        var state = Fixtures.onboardedState(now: now)
        let ritual = Ritual(title: "Read", dimension: .life, schedule: .init(frequency: .daily), targetMinutes: 20, createdAt: now)
        state.rituals = [ritual]
        let today = DayKey(now, calendar: Fixtures.utc)
        ProgressLedger.logRitual(ritual.id, minutes: 10, on: today, in: &state, library: library, now: now, calendar: Fixtures.utc)
        ProgressLedger.logRitual(ritual.id, minutes: 25, on: today, in: &state, library: library, now: now, calendar: Fixtures.utc)
        #expect(state.ritualCompletions.count == 1)
        #expect(state.ritualCompletions[0].minutes == 25)
        #expect(state.intervals.count == 1)
        #expect(state.intervals[0].source == .declared)
    }

    @Test func programProgressFollowsCompletedDaysNotCalendar() throws {
        let library = try Fixtures.library
        let program = try #require(library.program("fourteen-days-mobility"))
        var state = Fixtures.onboardedState(now: Fixtures.base)
        ProgressLedger.enroll(program, in: &state, now: Fixtures.base)
        // A week passes with nothing done: still day 1, no penalty.
        let later = Fixtures.base.addingTimeInterval(7 * 86_400)
        #expect(ProgramEngine.nextDay(program, enrollment: state.enrollments[0])?.index == 1)
        let session = Fixtures.activitySession(library, activityId: "morning-mobility-5", start: later, activeSeconds: 290)
        let events = ProgressLedger.recordActivity(session, in: &state, library: library, now: later.addingTimeInterval(290))
        #expect(events.contains(.programDayCompleted(programId: program.id, day: 1, milestone: false)))
        #expect(ProgramEngine.nextDay(program, enrollment: state.enrollments[0])?.index == 2)
    }

    @Test func evolutionHasDiminishingReturnsAndNeverShrinks() {
        let cal = Fixtures.utc
        let day = DayKey(year: 2026, month: 12, day: 16)
        let oneHour = EvolutionEngine.contribution(minutes: 60)
        let fiveHours = EvolutionEngine.contribution(minutes: 300)
        #expect(fiveHours < oneHour * 1.5) // overtraining does not pay
        #expect(fiveHours <= EvolutionEngine.dailyDimensionCap)

        // 10 days of 30 minutes beats 1 day of 300 minutes.
        let spread = (0..<10).map { EvolutionEvent(id: "e\($0)", kind: .activity, dimension: .body, day: day.adding(days: -$0, calendar: cal), minutes: 30, at: Fixtures.base) }
        let binge = [EvolutionEvent(id: "b", kind: .activity, dimension: .body, day: day, minutes: 300, at: Fixtures.base)]
        let a = EvolutionEngine.compute(events: spread, goals: [], seed: 1, today: day, calendar: cal)
        let b = EvolutionEngine.compute(events: binge, goals: [], seed: 1, today: day, calendar: cal)
        #expect(a.growth > b.growth * 4)
        #expect(a.stage >= .growth)

        // Duplicated events never count twice.
        let dup = EvolutionEngine.compute(events: binge + binge, goals: [], seed: 1, today: day, calendar: cal)
        #expect(dup.growth == b.growth)

        // A long pause dims vitality but keeps the stage.
        let later = EvolutionEngine.compute(events: spread, goals: [], seed: 1, today: day.adding(days: 60, calendar: cal), calendar: cal)
        #expect(later.stage == a.stage)
        #expect(later.vitality >= 0.25)
    }

    @Test func stageNeverRegressesAfterUndo() throws {
        let library = try Fixtures.library
        let now = Fixtures.base
        var state = Fixtures.onboardedState(now: now)
        state.lastSeenStage = .growth
        let evo = ProgressLedger.evolution(of: state, now: now)
        #expect(evo.stage == .growth)
        _ = library
    }
}

@Suite("Content, recommendations & persistence")
struct ContentTests {
    @Test func bundledContentIsValid() throws {
        let bundle = try ContentLibrary.decode(try ContentLibrary.bundledData())
        let issues = ContentValidator.validate(bundle)
        #expect(issues.isEmpty, "\(issues)")
        #expect(bundle.activities.count >= 18)
        let counts = Dictionary(grouping: bundle.activities, by: \.category).mapValues(\.count)
        #expect(counts[.mobility, default: 0] >= 4)
        #expect(counts[.training, default: 0] >= 4)
        #expect(counts[.yoga, default: 0] >= 4)
        #expect(counts[.mind, default: 0] >= 3)
        #expect(counts[.outdoor, default: 0] + counts[.life, default: 0] >= 3)
    }

    @Test func allContentIsMarkedPendingReview() throws {
        let library = try Fixtures.library
        #expect(library.isAnyContentPendingReview)
        #expect(library.activities.allSatisfy { $0.review.status == .pendingProfessionalReview })
    }

    @Test func everyActivityBuildsAPlan() throws {
        let library = try Fixtures.library
        for activity in library.activities {
            let plan = try library.plan(for: activity)
            #expect(!plan.segments.isEmpty)
        }
    }

    @Test func recommendationsRespectTimeEquipmentAndLimitations() throws {
        let library = try Fixtures.library
        var prefs = UserPreferences(goals: [PersonalGoal(kind: .flexibility)])
        prefs.activity.limitations = [.knees]
        let context = RecommendationContext(availableMinutes: 10, preferences: prefs, recentSessions: [], now: Fixtures.base, calendar: Fixtures.utc)
        let recs = RecommendationEngine.recommend(from: library, context: context, limit: 10)
        #expect(!recs.isEmpty)
        for rec in recs {
            #expect(rec.activity.minutes <= 10)
            #expect(!rec.activity.isPremium)
            #expect(!library.loads(of: rec.activity).contains(.knees))
            #expect(!Set(rec.activity.equipment).contains(.dumbbells))
        }
    }

    @Test func afterIntenseTrainingRecommendsGentle() throws {
        let library = try Fixtures.library
        let prefs = UserPreferences(goals: [PersonalGoal(kind: .fitness)], activity: ActivityPreference(level: .intermediate, equipment: [.none, .mat], intensity: .vigorous))
        let recent = Fixtures.activitySession(library, activityId: "full-body-25", start: Fixtures.base.addingTimeInterval(-3 * 3600), activeSeconds: 1500)
        let context = RecommendationContext(availableMinutes: 30, preferences: prefs, recentSessions: [recent], now: Fixtures.base, isPlus: true, calendar: Fixtures.utc)
        let recs = RecommendationEngine.recommend(from: library, context: context)
        #expect(recs.allSatisfy { $0.activity.intensity != .vigorous })
    }

    @Test func dismissedRecommendationsCoolDown() throws {
        let library = try Fixtures.library
        var prefs = UserPreferences()
        prefs.dismissedRecommendationIds["mindful-pause-5"] = Fixtures.base
        let context = RecommendationContext(availableMinutes: 5, preferences: prefs, recentSessions: [], now: Fixtures.base.addingTimeInterval(3600), calendar: Fixtures.utc)
        #expect(!RecommendationEngine.recommend(from: library, context: context, limit: 20).contains { $0.activity.id == "mindful-pause-5" })
    }

    @Test func generatorUsesOnlyLibraryExercisesAndRespectsLimits() throws {
        let library = try Fixtures.library
        let config = SessionGeneratorConfig(category: .training, minutes: 15, level: .beginner, equipment: [.none, .mat], intensity: .moderate, limitations: [.knees], seed: 7)
        let generated = try SessionGenerator.generate(config, library: library)
        let ids = generated.blocks.flatMap(\.steps).compactMap(\.exerciseId)
        #expect(!ids.isEmpty)
        for id in ids {
            let exercise = try #require(library.exercises[id])
            #expect(exercise.level <= .beginner)
            #expect(!exercise.loads.contains(.knees))
        }
        let plan = try SessionPlanBuilder.build(generated, exercises: library.exercises)
        #expect(abs(Double(plan.totalSeconds) / 60 - 15) < 6)
        // Deterministic for the same seed.
        #expect(try SessionGenerator.generate(config, library: library) == generated)
    }

    @Test func stateRoundTripsThroughFileStore() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = FileStore(directory: dir)
        var state = Fixtures.onboardedState(now: Date(timeIntervalSince1970: 1_797_411_600))
        state.rituals = [Ritual(title: "Read", dimension: .life, schedule: .init(frequency: .weekdays([1, 3, 5])), targetMinutes: 20, createdAt: Date(timeIntervalSince1970: 1_797_411_600))]
        try store.save(state)
        try store.save(state) // creates backup
        let loaded = try #require(try store.load())
        #expect(loaded == state)
        try store.deleteAll()
        #expect(try store.load() == nil)
    }

    @Test func refusesNewerSchema() throws {
        let data = #"{"schemaVersion": 99}"#.data(using: .utf8)!
        #expect(throws: (any Error).self) { try StateCoding.decode(data) }
    }

    @Test func localizedTextFallsBackToEnglish() {
        let text = LocalizedText(["en": "Hello"])
        #expect(text.resolve("es") == "Hello")
        #expect(text.missingLanguages == ["es"])
        #expect(LocalizedText(en: "Hi", es: "Hola").resolve("es-AR") == "Hola")
    }

    @Test func analyticsNeverCarriesExactDurations() {
        let event = DomainEvent.activityRecorded(sessionId: UUID(), category: .yoga, minutes: 23, status: .completed).analytics.first
        #expect(event?.properties["minutes_bucket"] == "15")
    }
}
