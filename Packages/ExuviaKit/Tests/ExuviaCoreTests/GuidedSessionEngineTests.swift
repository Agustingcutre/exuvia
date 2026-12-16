import Foundation
import Testing
@testable import ExuviaCore

@Suite("Session plan builder")
struct SessionPlanTests {
    let exercises = Dictionary(uniqueKeysWithValues: [
        Fixtures.exercise("a", seconds: 30),
        Fixtures.exercise("b", seconds: 20, bilateral: true),
        Fixtures.exercise("c", reps: 10),
    ].map { ($0.id, $0) })

    @Test func flattensBlocksSetsSidesAndRounds() throws {
        let activity = Fixtures.activity(blocks: [Fixtures.block([Fixtures.step("a", sets: 2, rest: 15), Fixtures.step("b")], rounds: 2, restBetweenRounds: 40)])
        let plan = try SessionPlanBuilder.build(activity, exercises: exercises)
        let kinds = plan.segments.map(\.kind)
        // Round 1: a, rest, a, transition, b(L), switch, b(R), round rest
        // Round 2: a (no transition: the round rest already announces it), rest, a, transition, b(L), switch, b(R)
        #expect(kinds == [.exercise, .rest, .exercise, .transition, .exercise, .sideSwitch, .exercise, .rest,
                          .exercise, .rest, .exercise, .transition, .exercise, .sideSwitch, .exercise])
        #expect(plan.segments[4].side == .left)
        #expect(plan.segments[6].side == .right)
        #expect(plan.segments.map(\.index) == Array(0..<plan.segments.count))
    }

    @Test func exerciseOrdinalsShareSetsAndSides() throws {
        let activity = Fixtures.activity(blocks: [Fixtures.block([Fixtures.step("a", sets: 2, rest: 15), Fixtures.step("b")])])
        let plan = try SessionPlanBuilder.build(activity, exercises: exercises)
        #expect(plan.exerciseCount == 2)
        #expect(plan.exerciseOrdinals[0] == 1)
        #expect(plan.exerciseOrdinals[2] == 1) // second set of "a"
        #expect(plan.exerciseOrdinals[6] == 2) // right side of "b"
    }

    @Test func neverEndsOnRest() throws {
        let rest = ActivityStep(id: "r", kind: .rest, exerciseId: nil, measure: nil, sets: 1, restBetweenSetsSeconds: 0, cue: nil, seconds: 30)
        let plan = try SessionPlanBuilder.build(Fixtures.activity(blocks: [Fixtures.block([Fixtures.step("a"), rest])]), exercises: exercises)
        #expect(plan.segments.last?.kind == .exercise)
    }

    @Test func missingExerciseThrows() {
        #expect(throws: SessionPlanError.missingExercise("zzz")) {
            try SessionPlanBuilder.build(Fixtures.activity(blocks: [Fixtures.block([Fixtures.step("zzz")])]), exercises: exercises)
        }
    }
}

@Suite("Guided session state machine")
struct GuidedSessionEngineTests {
    let exercises = Dictionary(uniqueKeysWithValues: [
        Fixtures.exercise("a", seconds: 30),
        Fixtures.exercise("b", seconds: 20),
        Fixtures.exercise("reps", reps: 10),
    ].map { ($0.id, $0) })

    func plan(_ steps: [ActivityStep]) throws -> SessionPlan {
        try SessionPlanBuilder.build(Fixtures.activity(blocks: [Fixtures.block(steps)]), exercises: exercises)
    }

    @Test func countdownThenActive() throws {
        var s = GuidedSessionState(plan: try plan([Fixtures.step("a")]))
        let t0 = Fixtures.base
        #expect(s.phase == .ready)
        s.handle(.start, at: t0)
        #expect(s.phase == .countdown)
        #expect(s.countdownRemaining(at: t0.addingTimeInterval(1)) == 2)
        s.handle(.tick, at: t0.addingTimeInterval(3))
        #expect(s.phase == .active)
        #expect(s.segmentRemaining(at: t0.addingTimeInterval(13)) == 20)
    }

    @Test func timeIsDerivedFromReferenceDatesAcrossBackgrounding() throws {
        // a(30) -> transition(5) -> b(20) = 55s after a 3s countdown.
        var s = GuidedSessionState(plan: try plan([Fixtures.step("a"), Fixtures.step("b")]))
        let t0 = Fixtures.base
        s.handle(.start, at: t0)
        // App suspended for 40s: one tick must catch up across two segments.
        s.handle(.tick, at: t0.addingTimeInterval(3 + 40))
        #expect(s.currentSegment?.exerciseId == "b")
        #expect(s.currentSegment?.kind == .exercise)
        #expect(s.segmentElapsed(at: t0.addingTimeInterval(43)) == 5)
        s.handle(.tick, at: t0.addingTimeInterval(3 + 55))
        #expect(s.phase == .completed)
        #expect(s.reachedEnd)
        #expect(Int(s.accumulatedActiveSeconds) == 55)
    }

    @Test func pauseFreezesAndResumeShiftsAnchors() throws {
        var s = GuidedSessionState(plan: try plan([Fixtures.step("a")]))
        let t0 = Fixtures.base
        s.handle(.start, at: t0)
        s.handle(.tick, at: t0.addingTimeInterval(13)) // 10s into "a"
        s.handle(.pause, at: t0.addingTimeInterval(13))
        #expect(s.phase == .paused)
        #expect(s.segmentRemaining(at: t0.addingTimeInterval(500)) == 20) // frozen
        s.handle(.resume, at: t0.addingTimeInterval(513))
        #expect(s.phase == .active)
        #expect(s.segmentRemaining(at: t0.addingTimeInterval(513)) == 20)
        s.handle(.tick, at: t0.addingTimeInterval(533))
        #expect(s.phase == .completed)
        #expect(Int(s.accumulatedActiveSeconds) == 30) // pause excluded
    }

    @Test func repBasedSegmentsWaitForConfirmation() throws {
        var s = GuidedSessionState(plan: try plan([Fixtures.step("reps"), Fixtures.step("a")]))
        let t0 = Fixtures.base
        s.handle(.start, at: t0)
        s.handle(.tick, at: t0.addingTimeInterval(300))
        #expect(s.currentSegment?.exerciseId == "reps")
        #expect(s.phase == .active)
        s.handle(.completeSegment, at: t0.addingTimeInterval(300))
        #expect(s.phase == .transitioning)
    }

    @Test func skipRecordsSkippedCompletion() throws {
        var s = GuidedSessionState(plan: try plan([Fixtures.step("a"), Fixtures.step("b")]))
        let t0 = Fixtures.base
        s.handle(.start, at: t0)
        s.handle(.tick, at: t0.addingTimeInterval(4))
        s.handle(.skip, at: t0.addingTimeInterval(4))
        #expect(s.completions.first?.skipped == true)
        #expect(s.completedExerciseSegments == 0)
        #expect(s.phase == .transitioning)
    }

    @Test func repeatExerciseRestartsCurrentExercise() throws {
        var s = GuidedSessionState(plan: try plan([Fixtures.step("a"), Fixtures.step("b")]))
        let t0 = Fixtures.base
        s.handle(.start, at: t0)
        s.handle(.tick, at: t0.addingTimeInterval(3 + 30 + 5 + 10)) // 10s into b
        let index = s.segmentIndex
        s.handle(.repeatExercise, at: t0.addingTimeInterval(48))
        #expect(s.segmentIndex == index)
        #expect(s.segmentRemaining(at: t0.addingTimeInterval(48)) == 20)
    }

    @Test func endEarlyRecordsPartialCompletion() throws {
        var s = GuidedSessionState(plan: try plan([Fixtures.step("a"), Fixtures.step("b")]))
        let t0 = Fixtures.base
        s.handle(.start, at: t0)
        s.handle(.tick, at: t0.addingTimeInterval(3 + 30 + 5 + 5))
        s.handle(.endEarly, at: t0.addingTimeInterval(43))
        let record = try #require(s.makeSessionRecord(at: t0.addingTimeInterval(43)))
        #expect(record.status == .endedEarly)
        #expect(record.completedSegments == 1)
        #expect(record.totalSegments == 2)
        #expect(record.activeSeconds == 40)
    }

    @Test func terminalStatesIgnoreFurtherActions() throws {
        var s = GuidedSessionState(plan: try plan([Fixtures.step("a")]))
        s.handle(.start, at: Fixtures.base)
        s.handle(.cancel, at: Fixtures.base.addingTimeInterval(5))
        #expect(s.phase == .cancelled)
        #expect(s.handle(.resume, at: Fixtures.base.addingTimeInterval(6)).isEmpty)
        #expect(s.phase == .cancelled)
    }

    @Test func recoveryCatchesUpOrInterrupts() throws {
        var s = GuidedSessionState(plan: try plan([Fixtures.step("a"), Fixtures.step("b")]))
        s.handle(.start, at: Fixtures.base)
        // Relaunched shortly after: catches up.
        let caught = GuidedSessionRecovery.reconcile(s, now: Fixtures.base.addingTimeInterval(20))
        #expect(caught.phase == .active)
        // Relaunched hours later: interrupted, with only plausible time kept.
        let stale = GuidedSessionRecovery.reconcile(s, now: Fixtures.base.addingTimeInterval(4 * 3600))
        #expect(stale.phase == .interrupted)
        #expect(stale.accumulatedActiveSeconds <= 60)
    }

    @Test func persistedStateRoundTrips() throws {
        var s = GuidedSessionState(plan: try plan([Fixtures.step("a")]))
        s.handle(.start, at: Fixtures.base)
        let data = try JSONEncoder().encode(s)
        let decoded = try JSONDecoder().decode(GuidedSessionState.self, from: data)
        #expect(decoded == s)
    }
}
