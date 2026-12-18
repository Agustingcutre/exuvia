import Foundation
import Testing
@testable import ExuviaCore

@Suite("Adaptive daily plan (§22)")
struct DailyPlanTests {
    let cal = Fixtures.utc

    func context(at hour: Int, minutes: Int = 30, goals: [PersonalGoalKind] = [.fitness], wellness: WellnessHint = .noData, recent: [ActivitySession] = [], program: [String] = []) -> RecommendationContext {
        var prefs = UserPreferences(goals: goals.map { PersonalGoal(kind: $0) }, activity: ActivityPreference(level: .beginner, equipment: [.none, .mat, .chair], intensity: .moderate))
        prefs.dailySelfMinutes = minutes
        return RecommendationContext(availableMinutes: minutes, preferences: prefs, recentSessions: recent, now: Fixtures.date(2026, 12, 16, hour, calendar: cal), programActivityIds: program, calendar: cal, wellness: wellness)
    }

    func activities(_ plan: DailyPlan, _ library: ContentLibrary) -> [GuidedActivity] {
        plan.slots.compactMap(\.activityId).compactMap { library.activity($0) }
    }

    @Test func earlyPlanCoversTheWholeDayWithinTheIntention() throws {
        let library = try Fixtures.library
        let plan = DailyPlanEngine.propose(from: library, context: context(at: 7))
        #expect(plan.ordered.map(\.part) == [.morning, .afternoon, .evening, .evening])
        #expect(plan.slots.first?.reason == .wakeUp)
        #expect(plan.slots.last?.item == .offline(minutes: DailyPlanEngine.eveningOfflineMinutes))
        let minutes = activities(plan, library).reduce(0) { $0 + $1.minutes }
        #expect(minutes <= 30)
        #expect(Set(plan.slots.compactMap(\.activityId)).count == plan.slots.compactMap(\.activityId).count)
        // Every activity fits its moment.
        for slot in plan.slots {
            guard let id = slot.activityId, let a = library.activity(id) else { continue }
            #expect(a.bestDayParts.contains(DayPart(date: Fixtures.date(2026, 12, 16, slot.part == .morning ? 8 : slot.part == .afternoon ? 15 : 20, calendar: cal), calendar: cal)))
        }
    }

    @Test func momentsAlreadyOverAreLeftOut() throws {
        let plan = DailyPlanEngine.propose(from: try Fixtures.library, context: context(at: 13))
        #expect(!plan.slots.contains { $0.part == .morning })
        #expect(plan.slots.contains { $0.part == .afternoon })
        let late = DailyPlanEngine.propose(from: try Fixtures.library, context: context(at: 21))
        #expect(late.slots.allSatisfy { $0.part == .evening })
    }

    @Test func lighterDayMakesTheMainSessionGentle() throws {
        let library = try Fixtures.library
        let hint = WellnessHint(level: .lighter, signals: [.declaredLowEnergy])
        let plan = DailyPlanEngine.propose(from: library, context: context(at: 7, minutes: 45, wellness: hint))
        let main = try #require(plan.slots.first { $0.part == .afternoon })
        #expect(main.reason == .gentlerToday)
        #expect(library.activity(main.activityId!)?.intensity == .gentle)
        #expect(activities(plan, library).allSatisfy { $0.intensity != .vigorous })
    }

    @Test func recentHardSessionSuggestsRecovery() throws {
        let library = try Fixtures.library
        let hard = Fixtures.activitySession(library, activityId: "full-body-25", start: Fixtures.date(2026, 12, 15, 19, calendar: cal), activeSeconds: 1500)
        var ctx = context(at: 7, minutes: 45, recent: [hard])
        ctx.isPlus = true
        let plan = DailyPlanEngine.propose(from: library, context: ctx)
        let main = try #require(plan.slots.first { $0.part == .afternoon })
        #expect(main.reason == .recovery)
        #expect(library.activity(main.activityId!)?.intensity == .gentle)
    }

    @Test func programDayLeadsTheAfternoon() throws {
        let plan = DailyPlanEngine.propose(from: try Fixtures.library, context: context(at: 7, program: ["beginner-strength-20"]))
        let main = try #require(plan.slots.first { $0.part == .afternoon })
        #expect(main.activityId == "beginner-strength-20")
        #expect(main.reason == .programDay)
    }

    @Test func proposalIsDeterministic() throws {
        let library = try Fixtures.library
        let a = DailyPlanEngine.propose(from: library, context: context(at: 7))
        let b = DailyPlanEngine.propose(from: library, context: context(at: 7))
        #expect(a.slots.map(\.item) == b.slots.map(\.item))
        #expect(a.slots.map(\.alternatives) == b.slots.map(\.alternatives))
        #expect(a.slots.map(\.id) == b.slots.map(\.id))
    }

    @Test func changeMoveRestAndRemove() throws {
        let plan = DailyPlanEngine.propose(from: try Fixtures.library, context: context(at: 7))
        let slot = try #require(plan.slots.first { $0.part == .afternoon && !$0.alternatives.isEmpty })
        let original = slot.activityId!

        let changed = DailyPlanEngine.change(plan, slot: slot.id)
        let c = changed.slots.first { $0.id == slot.id }!
        #expect(c.activityId == slot.alternatives.first)
        #expect(c.alternatives.last == original)
        #expect(c.reason == .yourChoice)

        let moved = DailyPlanEngine.move(plan, slot: slot.id, to: .evening)
        #expect(moved.ordered.last { $0.part == .evening }?.id == slot.id)

        let rested = DailyPlanEngine.rest(plan, slot: slot.id)
        let r = rested.slots.first { $0.id == slot.id }!
        #expect(r.item == .rest)
        #expect(r.reason == .resting)
        // "Change" on a rest brings the activity back.
        #expect(DailyPlanEngine.change(rested, slot: slot.id).slots.first { $0.id == slot.id }?.activityId == original)

        let removed = DailyPlanEngine.remove(plan, slot: slot.id)
        #expect(removed.slots.count == plan.slots.count - 1)
    }

    @Test func statusIsDerivedFromRealSessions() throws {
        let library = try Fixtures.library
        let plan = DailyPlanEngine.propose(from: library, context: context(at: 7))
        let morning = try #require(plan.slots.first { $0.part == .morning })
        let evening = try #require(plan.slots.first { $0.item == .offline(minutes: DailyPlanEngine.eveningOfflineMinutes) })
        let at10 = Fixtures.date(2026, 12, 16, 10, calendar: cal)
        func status(_ slot: PlanSlot, now: Date, activities: [ActivitySession] = [], offline: [OfflineSession] = []) -> PlanSlotStatus {
            DailyPlanEngine.status(of: slot, in: plan, activitySessions: activities, offlineSessions: offline, now: now, calendar: cal)
        }
        #expect(status(morning, now: at10) == .now)
        #expect(status(morning, now: Fixtures.date(2026, 12, 16, 13, calendar: cal)) == .passed)
        #expect(status(evening, now: at10) == .upcoming)

        let did = Fixtures.activitySession(library, activityId: morning.activityId!, start: Fixtures.date(2026, 12, 16, 9, calendar: cal), activeSeconds: 300)
        #expect(status(morning, now: at10, activities: [did]) == .done)
        // Yesterday's session does not count for today.
        let yesterday = Fixtures.activitySession(library, activityId: morning.activityId!, start: Fixtures.date(2026, 12, 15, 9, calendar: cal), activeSeconds: 300)
        #expect(status(morning, now: at10, activities: [yesterday]) == .now)

        let offline = try OfflineEngine.start(mode: .custom, intention: "", plannedSeconds: 3600, restriction: .voluntary, at: Fixtures.date(2026, 12, 16, 21, calendar: cal))
        #expect(status(evening, now: Fixtures.date(2026, 12, 16, 21, 30, calendar: cal), offline: [offline]) == .done)
    }

    @Test func storeKeepsOnePlanPerDayAndTwoWeeks() throws {
        var plans: [DailyPlan] = []
        for offset in 0..<20 {
            let day = DayKey(year: 2026, month: 12, day: 1).adding(days: offset, calendar: cal)
            plans = DailyPlanEngine.store(DailyPlan(day: day, createdAt: Fixtures.base, slots: []), in: plans, calendar: cal)
        }
        let last = DayKey(year: 2026, month: 12, day: 20)
        plans = DailyPlanEngine.store(DailyPlan(day: last, createdAt: Fixtures.base, slots: [], isHidden: true), in: plans, calendar: cal)
        #expect(plans.count == DailyPlanEngine.retentionDays)
        #expect(plans.filter { $0.day == last }.count == 1)
        #expect(plans.last?.isHidden == true)
    }

    @Test func planRoundTripsThroughPersistence() throws {
        var state = Fixtures.onboardedState(now: Fixtures.base)
        var plan = DailyPlanEngine.propose(from: try Fixtures.library, context: context(at: 7))
        plan = DailyPlanEngine.rest(plan, slot: plan.slots[0].id)
        state.dailyPlans = [plan]
        let decoded = try StateCoding.decode(StateCoding.encode(state))
        #expect(decoded.dailyPlans == state.dailyPlans)
    }
}
