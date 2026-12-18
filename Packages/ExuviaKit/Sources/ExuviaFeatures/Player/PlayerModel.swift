import Foundation
import Observation
import ExuviaCore

/// Drives one guided session: wraps the pure state machine, adds voice,
/// haptics and persistence. The UI renders from `state` + `now`.
@MainActor
@Observable
final class PlayerModel {
    private(set) var state: GuidedSessionState
    private(set) var now: Date
    let activity: GuidedActivity
    private(set) var finishedSession: ActivitySession?
    var linkedOfflineId: UUID?

    @ObservationIgnored private let app: AppModel
    @ObservationIgnored private var lastAnnouncedSecond: Int?
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var lastImmersionCheck: Date?

    init(activity: GuidedActivity, plan: SessionPlan, app: AppModel, resume: GuidedSessionState? = nil) {
        self.activity = activity
        self.app = app
        self.state = resume ?? GuidedSessionState(plan: plan)
        self.now = app.now
    }

    var plan: SessionPlan { state.plan }
    var segment: SessionSegment? { state.currentSegment }
    var isRunning: Bool { [.countdown, .active, .resting, .transitioning].contains(state.phase) }

    func begin(linkOffline: UUID?) {
        linkedOfflineId = linkOffline
        app.voice.prepare()
        if state.phase == .ready {
            if linkOffline != nil { state = GuidedSessionState(plan: state.plan, sessionId: state.sessionId, linkedOfflineSessionId: linkOffline) }
            app.noteActivityStarted()
            apply(.start)
        } else {
            apply(.tick)
        }
        startLoop()
    }

    func startLoop() {
        loop?.cancel()
        loop = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 250_000_000)
                self?.apply(.tick)
            }
        }
    }

    func stopLoop() {
        loop?.cancel()
        loop = nil
    }

    func apply(_ action: GuidedSessionState.Action) {
        now = app.now
        let previousIndex = state.segmentIndex
        let previousPhase = state.phase
        let effects = state.handle(action, at: now)
        for effect in effects { react(to: effect) }
        countdownTicks()
        if action != .tick || state.segmentIndex != previousIndex || state.phase != previousPhase {
            if state.phase.isTerminal {
                finish()
            } else {
                app.saveInProgress(state)
            }
        }
        keepImmersionCovering()
        if action == .pause { app.haptics.play(.soft); app.voice.stop() }
        if action == .resume { app.haptics.play(.soft) }
    }

    private func react(to effect: GuidedSessionState.Effect) {
        switch effect {
        case .countdownStarted:
            app.say(L("player.voice.getReady", activity.title.text))
        case .segmentStarted(let index):
            let segment = plan.segments[index]
            app.haptics.play(.segment)
            announce(segment)
        case .halfway(let index):
            let cues = plan.segments[index].cues
            if cues.count > 1 { app.say(cues[1].text) } else { app.say(L("player.voice.halfway")) }
        case .finished(let phase):
            if phase == .completed { app.say(L("player.voice.complete")); app.haptics.play(.success) }
        }
    }

    private func announce(_ segment: SessionSegment) {
        switch segment.kind {
        case .rest:
            if let next = state.nextExerciseSegment {
                app.say(L("player.voice.restNext", Format.spoken(seconds: segment.seconds), next.title.text))
            } else {
                app.say(L("player.voice.rest"))
            }
        case .transition:
            app.say(L("player.voice.next", segment.title.text))
        case .sideSwitch:
            app.say(L("player.voice.switchSides"))
        default:
            var text = segment.title.text
            if let side = segment.side { text += ". " + (side == .left ? L("player.side.left") : L("player.side.right")) }
            if let reps = segment.reps { text += ". " + L("player.voice.reps", reps) }
            if let cue = segment.cues.first { text += ". " + cue.text }
            app.say(text)
        }
    }

    /// Light haptic + voice count for the last three seconds of timed segments.
    private func countdownTicks() {
        guard let segment, !segment.isRepBased, [.active, .resting, .transitioning].contains(state.phase), segment.seconds >= 10 else { return }
        let remaining = Int(state.segmentRemaining(at: now).rounded(.up))
        if remaining <= 3 && remaining >= 1 && lastAnnouncedSecond != remaining {
            lastAnnouncedSecond = remaining
            app.haptics.play(.step)
        } else if remaining > 3 {
            lastAnnouncedSecond = nil
        }
    }

    private func finish() {
        stopLoop()
        guard finishedSession == nil else { return }
        finishedSession = app.finishActivity(state)
        // Lift only the restriction this activity started (§13.10).
        let id = state.sessionId
        Task { await app.endImmersion(guidedSessionId: id) }
    }

    /// Every 30 s, extends an automatic OFFLINE session that pauses would otherwise outlast.
    private func keepImmersionCovering() {
        guard linkedOfflineId != nil, !state.phase.isTerminal else { return }
        if let last = lastImmersionCheck, now.timeIntervalSince(last) < 30 { return }
        lastImmersionCheck = now
        let id = state.sessionId
        let remaining = state.remainingSeconds(at: now)
        Task { await app.extendImmersionIfNeeded(guidedSessionId: id, activityRemainingSeconds: remaining) }
    }

    /// Text currently shown as a subtitle: rotates through cues over the segment.
    func currentCue() -> String? {
        guard let segment, !segment.cues.isEmpty else { return nil }
        let elapsed = state.segmentElapsed(at: now)
        let per = max(8, Double(segment.seconds) / Double(segment.cues.count))
        let index = min(segment.cues.count - 1, Int(elapsed / per))
        return segment.cues[index].text
    }

    var exerciseOrdinal: Int { plan.exerciseOrdinals[state.segmentIndex] ?? plan.exerciseOrdinals.filter { $0.key <= state.segmentIndex }.max { $0.key < $1.key }?.value ?? 1 }

    // MARK: Snapshot support (ExuviaSnapshots only; no effect on the running app)
    func syncForSnapshot(now: Date) { self.now = now }
    func setFinishedForSnapshot(_ session: ActivitySession) { finishedSession = session }
}
