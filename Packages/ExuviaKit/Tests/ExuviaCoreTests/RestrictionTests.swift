import Foundation
import Testing
@testable import ExuviaCore

@Suite("Restriction engine: reasons, schedules, recovery")
struct RestrictionTests {
    let cal = Fixtures.utc

    func schedule(_ days: Set<Int>, _ start: (Int, Int), _ end: (Int, Int), enabled: Bool = true) -> RestrictionSchedule {
        RestrictionSchedule(name: "", mode: .sleep, weekdays: days, start: ClockTime(hour: start.0, minute: start.1), end: ClockTime(hour: end.0, minute: end.1), isEnabled: enabled, createdAt: Fixtures.base)
    }

    func activitySession(startedAt: Date, minutes: Int) -> OfflineSession {
        try! OfflineEngine.start(mode: .body, intention: "yoga", plannedSeconds: minutes * 60, restriction: .enforced, at: startedAt, origin: .activity, linkedActivitySessionId: UUID())
    }

    // Spec §43, case 3: a recurring schedule and a guided activity overlap. When
    // the activity ends, only its store is cleared; the schedule keeps shielding.
    @Test func activityEndingKeepsScheduleInForce() {
        let night = schedule(Set(1...7), (22, 30), (7, 0))
        let at2300 = Fixtures.date(2026, 12, 16, 23, 0)
        var yoga = activitySession(startedAt: at2300, minutes: 30)

        let during = RestrictionEngine.expected(sessions: [yoga], schedules: [night], authorization: .approved, now: at2300.addingTimeInterval(600), calendar: cal)
        #expect(Set(during.keys) == [.session(yoga.id), night.reason])

        yoga = OfflineEngine.finish(yoga, at: at2300.addingTimeInterval(1200))
        let after = RestrictionEngine.expected(sessions: [yoga], schedules: [night], authorization: .approved, now: at2300.addingTimeInterval(1200), calendar: cal)
        #expect(Set(after.keys) == [night.reason])
        #expect(after[night.reason] == Fixtures.date(2026, 12, 17, 7, 0))

        let applied: Set<String> = [RestrictionReason.session(yoga.id).storeName, night.reason.storeName]
        #expect(RestrictionEngine.storesToClear(applied: applied, expected: after.keys) == [RestrictionReason.session(yoga.id).storeName])
    }

    @Test func manualSessionOutlivesNothingElse() {
        let start = Fixtures.date(2026, 12, 16, 10, 0)
        let session = try! OfflineEngine.start(mode: .focus, intention: "", plannedSeconds: 3600, restriction: .enforced, at: start)
        // Past its planned end the session no longer justifies a shield, even if the
        // app never ran to finish it: reconciliation clears the store.
        let late = RestrictionEngine.expected(sessions: [session], schedules: [], authorization: .approved, now: start.addingTimeInterval(3601), calendar: cal)
        #expect(late.isEmpty)
        #expect(RestrictionEngine.storesToClear(applied: [RestrictionReason.session(session.id).storeName, "exuvia.session.orphan"], expected: late.keys).count == 2)
    }

    @Test func voluntarySessionsAndRevokedPermissionClaimNoShield() {
        let start = Fixtures.date(2026, 12, 16, 10, 0)
        let voluntary = try! OfflineEngine.start(mode: .focus, intention: "", plannedSeconds: 3600, restriction: .voluntary, at: start)
        let enforced = try! OfflineEngine.start(mode: .focus, intention: "", plannedSeconds: 3600, restriction: .enforced, at: start)
        let night = schedule(Set(1...7), (9, 0), (12, 0))
        #expect(RestrictionEngine.expected(sessions: [voluntary], schedules: [], authorization: .approved, now: start, calendar: cal).isEmpty)
        #expect(RestrictionEngine.expected(sessions: [enforced], schedules: [night], authorization: .denied, now: start, calendar: cal).isEmpty)
    }

    @Test func overnightWindowBelongsToTheDayItStarts() {
        // Only Wednesdays (Calendar weekday 4). 2026-12-16 is a Wednesday.
        let wed = schedule([4], (22, 30), (7, 0))
        #expect(wed.crossesMidnight)
        #expect(wed.durationMinutes == 510)
        // Thursday 06:00 is inside Wednesday's window.
        let thu6 = Fixtures.date(2026, 12, 17, 6, 0)
        #expect(RestrictionScheduleEngine.activeWindow(of: wed, at: thu6, calendar: cal)?.start == Fixtures.date(2026, 12, 16, 22, 30))
        // Wednesday 06:00 would belong to Tuesday's window, which is not selected.
        #expect(RestrictionScheduleEngine.activeWindow(of: wed, at: Fixtures.date(2026, 12, 16, 6, 0), calendar: cal) == nil)
        // The end is exclusive.
        #expect(RestrictionScheduleEngine.activeWindow(of: wed, at: Fixtures.date(2026, 12, 17, 7, 0), calendar: cal) == nil)
    }

    @Test func nextWindowSkipsUnselectedDaysAndDisabledSchedules() {
        let weekdays = schedule([2, 3, 4, 5, 6], (9, 0), (11, 30))
        // Friday 2026-12-18 at 12:00 → next is Monday 2026-12-21 09:00.
        let next = RestrictionScheduleEngine.nextWindow(of: weekdays, after: Fixtures.date(2026, 12, 18, 12, 0), calendar: cal)
        #expect(next?.start == Fixtures.date(2026, 12, 21, 9, 0))
        #expect(next?.duration == TimeInterval(150 * 60))
        var off = weekdays
        off.isEnabled = false
        #expect(RestrictionScheduleEngine.nextWindow(of: off, after: Fixtures.base, calendar: cal) == nil)
        #expect(RestrictionScheduleEngine.activeWindow(of: off, at: Fixtures.date(2026, 12, 16, 10, 0), calendar: cal) == nil)
    }

    @Test func daylightSavingNightIsOneHourShorter() {
        // Europe/Madrid springs forward on 2026-03-29 (02:00 → 03:00).
        let madrid = Fixtures.calendar("Europe/Madrid")
        let night = schedule(Set(1...7), (22, 0), (7, 0))
        let saturday = Fixtures.date(2026, 3, 28, 12, 0, calendar: madrid)
        let w = RestrictionScheduleEngine.window(of: night, startingOn: saturday, calendar: madrid)
        #expect(w?.duration == TimeInterval(8 * 3600))
        // Wall-clock end is still 07:00 local.
        #expect(w.map { madrid.component(.hour, from: $0.end) } == 7)
    }

    @Test func validationFollowsSystemLimits() {
        #expect(throws: RestrictionScheduleError.noWeekdays) { try RestrictionScheduleEngine.validate(schedule([], (9, 0), (10, 0)), among: []) }
        #expect(throws: RestrictionScheduleError.tooShort) { try RestrictionScheduleEngine.validate(schedule([2], (9, 0), (9, 10)), among: []) }
        // Weekday schedules use one monitor per day: 3 × 5 = 15, a fourth would make 20 > 19.
        let existing = (0..<3).map { _ in schedule([2, 3, 4, 5, 6], (9, 0), (10, 0)) }
        #expect(throws: RestrictionScheduleError.tooMany) { try RestrictionScheduleEngine.validate(schedule([2, 3, 4, 5, 6], (18, 0), (19, 0)), among: existing) }
        // Every-day schedules use a single monitor, and disabled ones none.
        #expect(throws: Never.self) { try RestrictionScheduleEngine.validate(schedule(Set(1...7), (18, 0), (19, 0)), among: existing) }
        var paused = existing
        paused[0].isEnabled = false
        #expect(throws: Never.self) { try RestrictionScheduleEngine.validate(schedule([2, 3, 4, 5, 6], (18, 0), (19, 0)), among: paused) }
    }

    @Test func reasonNamesRoundTrip() {
        let id = UUID()
        let reason = RestrictionReason.schedule(id)
        #expect(RestrictionReason(name: reason.storeName) == reason)
        #expect(RestrictionReason(name: reason.storeName + ".3") == reason) // weekday monitor
        #expect(RestrictionReason(name: "exuvia.offline") == nil)             // legacy store
        #expect(RestrictionReason(name: "exuvia.session.not-a-uuid") == nil)
        #expect(RestrictionReason.session(id).storeName != reason.storeName)
    }

    @Test func clockTimeWrapsAndOrders() {
        #expect(ClockTime(hour: 23, minute: 90) == ClockTime(hour: 0, minute: 30))
        #expect(ClockTime(hour: 7, minute: 0).adding(minutes: -30) == ClockTime(hour: 6, minute: 30))
        #expect(ClockTime(hour: 6, minute: 0) < ClockTime(hour: 22, minute: 0))
    }
}

@Suite("Automatic immersive mode")
struct ImmersiveTests {
    @Test func plannedLengthCoversActivityWithGraceAndCap() {
        #expect(ImmersiveOfflinePolicy.plannedSeconds(forActivitySeconds: 600) == 600 + 15 * 60)
        #expect(ImmersiveOfflinePolicy.plannedSeconds(forActivitySeconds: 0) == 15 * 60)
        #expect(ImmersiveOfflinePolicy.plannedSeconds(forActivitySeconds: 5 * 3600) == ImmersiveOfflinePolicy.maximumSeconds)
    }

    @Test func pausedActivityExtendsItsSessionButNotManualOnes() {
        let start = Fixtures.base
        let auto = try! OfflineEngine.start(mode: .body, intention: "", plannedSeconds: 25 * 60, restriction: .enforced, at: start, origin: .activity)
        // 20 minutes in (long pause), 10 minutes of activity still ahead: 5 left < 10 + 2.
        let now = start.addingTimeInterval(20 * 60)
        let wanted = ImmersiveOfflinePolicy.extendedPlannedSeconds(session: auto, activityRemainingSeconds: 600, now: now)
        #expect(wanted == 20 * 60 + 600 + ImmersiveOfflinePolicy.graceSeconds)
        let extended = OfflineEngine.extend(auto, toPlannedSeconds: wanted!, at: now)
        #expect(extended.plannedEnd > now.addingTimeInterval(600))
        #expect(extended.events.last?.kind == .extended)
        // Plenty of time left: nothing to do.
        #expect(ImmersiveOfflinePolicy.extendedPlannedSeconds(session: auto, activityRemainingSeconds: 60, now: start.addingTimeInterval(60)) == nil)
        // A manual session is the user's decision: never lengthened.
        let manual = try! OfflineEngine.start(mode: .body, intention: "", plannedSeconds: 25 * 60, restriction: .enforced, at: start)
        #expect(ImmersiveOfflinePolicy.extendedPlannedSeconds(session: manual, activityRemainingSeconds: 600, now: now) == nil)
    }

    @Test func extensionNeverPassesTheCap() {
        let start = Fixtures.base
        let auto = try! OfflineEngine.start(mode: .body, intention: "", plannedSeconds: ImmersiveOfflinePolicy.maximumSeconds, restriction: .enforced, at: start, origin: .activity)
        let now = start.addingTimeInterval(Double(ImmersiveOfflinePolicy.maximumSeconds - 60))
        #expect(ImmersiveOfflinePolicy.extendedPlannedSeconds(session: auto, activityRemainingSeconds: 1800, now: now) == nil)
    }
}

@Suite("Persistence migration 1 → 2")
struct MigrationTests {
    @Test func schemaOneStateGainsSchedulesOriginAndAutomaticMode() throws {
        var state = AppState()
        let session = try OfflineEngine.start(mode: .focus, intention: "x", plannedSeconds: 1800, restriction: .enforced, at: Fixtures.base)
        state.offlineSessions = [OfflineEngine.finish(session, at: Fixtures.base.addingTimeInterval(1800))]
        // Write it as a schema-1 document would have looked.
        var root = try JSONSerialization.jsonObject(with: StateCoding.encode(state)) as! [String: Any]
        root["schemaVersion"] = 1
        root.removeValue(forKey: "restrictionSchedules")
        root.removeValue(forKey: "usageLimits")
        root.removeValue(forKey: "wellness")
        root.removeValue(forKey: "dailyPlans")
        var prefs = root["preferences"] as! [String: Any]
        prefs.removeValue(forKey: "automaticOfflineDuringActivities")
        prefs.removeValue(forKey: "showsDailyPlan")
        root["preferences"] = prefs
        root["offlineSessions"] = (root["offlineSessions"] as! [[String: Any]]).map { var s = $0; s.removeValue(forKey: "origin"); return s }
        let v1 = try JSONSerialization.data(withJSONObject: root)
        #expect(throws: (any Error).self) { try StateCoding.decoder().decode(AppState.self, from: v1) }

        let migrated = try StateCoding.decode(v1)
        #expect(migrated.schemaVersion == 2)
        #expect(migrated.restrictionSchedules.isEmpty)
        #expect(migrated.usageLimits.isEmpty)
        #expect(migrated.wellness.metrics.isEmpty)
        #expect(migrated.preferences.automaticOfflineDuringActivities)
        #expect(migrated.dailyPlans.isEmpty)
        #expect(migrated.preferences.showsDailyPlan)
        #expect(migrated.offlineSessions.first?.origin == .manual)
        #expect(migrated.offlineSessions.first?.id == session.id)
    }

    /// Schema 2 is unreleased and grows additively: an older schema-2 file still opens.
    @Test func earlySchemaTwoFileGainsNewFields() throws {
        var root = try JSONSerialization.jsonObject(with: StateCoding.encode(AppState())) as! [String: Any]
        root.removeValue(forKey: "dailyPlans")
        var prefs = root["preferences"] as! [String: Any]
        prefs.removeValue(forKey: "showsDailyPlan")
        root["preferences"] = prefs
        let early = try JSONSerialization.data(withJSONObject: root)
        let state = try StateCoding.decode(early)
        #expect(state.dailyPlans.isEmpty)
        #expect(state.preferences.showsDailyPlan)
    }

}

@Suite("Daily usage limits")
struct UsageLimitTests {
    let cal = Fixtures.utc
    let afternoon = Fixtures.date(2026, 12, 16, 15, 20)

    func limit(_ minutes: Int = 30, enabled: Bool = true) -> AppUsageLimit {
        AppUsageLimit(name: "Social", minutesPerDay: minutes, isEnabled: enabled, createdAt: Fixtures.base)
    }

    @Test func reachedLimitPausesAppsUntilMidnightOnly() {
        let social = limit()
        let midnight = Fixtures.date(2026, 12, 17, 0, 0)
        #expect(UsageLimitEngine.pausedUntil(social, reachedAt: afternoon, now: afternoon.addingTimeInterval(3600), calendar: cal) == midnight)
        // Next day: a fresh allowance, even if the extension never ran at midnight.
        #expect(UsageLimitEngine.pausedUntil(social, reachedAt: afternoon, now: midnight.addingTimeInterval(60), calendar: cal) == nil)
        // Not reached, or paused by the person: nothing is shielded.
        #expect(UsageLimitEngine.pausedUntil(social, reachedAt: nil, now: afternoon, calendar: cal) == nil)
        #expect(UsageLimitEngine.pausedUntil(limit(enabled: false), reachedAt: afternoon, now: afternoon.addingTimeInterval(60), calendar: cal) == nil)
    }

    @Test func limitIsItsOwnReasonAlongsideSessionsAndSchedules() {
        let social = limit()
        let night = RestrictionSchedule(name: "", mode: .sleep, weekdays: Set(1...7), start: ClockTime(hour: 22, minute: 30), end: ClockTime(hour: 7, minute: 0), createdAt: Fixtures.base)
        let at2300 = Fixtures.date(2026, 12, 16, 23, 0)
        let expected = RestrictionEngine.expected(sessions: [], schedules: [night], limits: [social], limitReachedAt: [social.id: afternoon], authorization: .approved, now: at2300, calendar: cal)
        #expect(Set(expected.keys) == [night.reason, social.reason])
        #expect(expected[social.reason] == Fixtures.date(2026, 12, 17, 0, 0))

        // Pausing the limit releases only its apps; the night schedule keeps going.
        var paused = social; paused.isEnabled = false
        let after = RestrictionEngine.expected(sessions: [], schedules: [night], limits: [paused], limitReachedAt: [social.id: afternoon], authorization: .approved, now: at2300, calendar: cal)
        #expect(RestrictionEngine.storesToClear(applied: [night.reason.storeName, social.reason.storeName], expected: after.keys) == [social.reason.storeName])

        // Without Screen Time permission nothing is claimed.
        #expect(RestrictionEngine.expected(sessions: [], schedules: [], limits: [social], limitReachedAt: [social.id: afternoon], authorization: .denied, now: at2300, calendar: cal).isEmpty)
    }

    @Test func validationAndSharedMonitorBudget() {
        #expect(throws: UsageLimitError.noApps) { try UsageLimitEngine.validate(limit(), selectedItems: 0, schedules: [], limits: []) }
        #expect(throws: UsageLimitError.outOfRange) { try UsageLimitEngine.validate(limit(4), selectedItems: 1, schedules: [], limits: []) }
        #expect(throws: UsageLimitError.outOfRange) { try UsageLimitEngine.validate(limit(245), selectedItems: 1, schedules: [], limits: []) }

        // Schedules and limits share the 19 DeviceActivity monitors.
        let weekdays = (0..<3).map { _ in RestrictionSchedule(name: "", mode: .focus, weekdays: [2, 3, 4, 5, 6], start: ClockTime(hour: 9, minute: 0), end: ClockTime(hour: 11, minute: 0), createdAt: Fixtures.base) }
        let three = (0..<3).map { _ in limit() }
        #expect(RestrictionScheduleEngine.monitorsInUse(schedules: weekdays, limits: three) == 18)
        #expect(throws: Never.self) { try UsageLimitEngine.validate(limit(), selectedItems: 2, schedules: weekdays, limits: three) }
        let four = three + [limit()]
        #expect(throws: UsageLimitError.tooMany) { try UsageLimitEngine.validate(limit(), selectedItems: 2, schedules: weekdays, limits: four) }
        #expect(throws: RestrictionScheduleError.tooMany) { try RestrictionScheduleEngine.validate(weekdays[0], among: Array(weekdays.dropFirst()) + [RestrictionSchedule(name: "", mode: .sleep, weekdays: [1, 7], start: ClockTime(hour: 22, minute: 0), end: ClockTime(hour: 7, minute: 0), createdAt: Fixtures.base)], limits: four) }
        // Paused limits free their monitor.
        #expect(RestrictionScheduleEngine.monitorsInUse(schedules: [], limits: [limit(enabled: false)]) == 0)
    }

    @Test func minutesStepInFivesWithinRange() {
        #expect(UsageLimitEngine.stepped(30, by: 1) == 35)
        #expect(UsageLimitEngine.stepped(30, by: -1) == 25)
        #expect(UsageLimitEngine.stepped(32, by: 1) == 35)
        #expect(UsageLimitEngine.stepped(32, by: -1) == 30)
        #expect(UsageLimitEngine.stepped(5, by: -1) == 5)
        #expect(UsageLimitEngine.stepped(240, by: 1) == 240)
    }

    @Test func limitNamesFollowTheStoreContract() {
        let id = UUID()
        let reason = RestrictionReason.limit(id)
        #expect(reason.storeName == "exuvia.limit.\(id.uuidString.lowercased())")
        #expect(RestrictionReason(name: reason.storeName) == reason)
        // Keys for the app choice and "reached at" never parse as a reason.
        #expect(RestrictionReason(name: "exuvia.limit.selection.\(id.uuidString.lowercased())") == nil)
    }
}
