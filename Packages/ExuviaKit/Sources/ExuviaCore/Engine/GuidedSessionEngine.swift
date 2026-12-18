import Foundation

/// Universal guided-session state machine (mobility, training, yoga, mind, freeform).
///
/// Time is NEVER accumulated from ticks. The engine stores reference dates
/// (`segmentAnchor`, `pausedAt`) and derives everything from `now`, so the
/// session stays correct after the app is suspended, the screen is locked or
/// the process is relaunched from persisted state. `tick(at:)` only applies
/// transitions that are already due — it can catch up across several segments.
public struct GuidedSessionState: Codable, Hashable, Sendable {
    public enum Phase: String, Codable, Sendable {
        case ready, countdown, active, resting, transitioning, paused, completed, cancelled, interrupted

        public var isTerminal: Bool { self == .completed || self == .cancelled || self == .interrupted }
    }

    public enum Action: Equatable, Sendable {
        case start
        case tick
        case pause
        case resume
        /// Completes a rep-based segment (or advances any segment early).
        case completeSegment
        case skip
        /// Restarts the current exercise from its first segment.
        case repeatExercise
        case previous
        /// User chose to finish now; partial completion is recorded.
        case endEarly
        /// User abandoned the session; nothing is recorded if under the minimum.
        case cancel
        /// The app relaunched and found the session stale.
        case interrupt
    }

    public enum Effect: Equatable, Sendable {
        case segmentStarted(Int)
        case countdownStarted
        case halfway(Int)
        case finished(Phase)
    }

    public private(set) var sessionId: UUID
    public private(set) var plan: SessionPlan
    public private(set) var phase: Phase
    public private(set) var phaseBeforePause: Phase?
    public private(set) var segmentIndex: Int
    /// When the current segment started, shifted forward by pauses.
    public private(set) var segmentAnchor: Date?
    public private(set) var countdownAnchor: Date?
    public private(set) var pausedAt: Date?
    public private(set) var startedAt: Date?
    public private(set) var endedAt: Date?
    /// Active seconds of finished segments (excludes pauses and the countdown).
    public private(set) var accumulatedActiveSeconds: Double
    public private(set) var completions: [ExerciseCompletion]
    public private(set) var log: [ActivitySessionEvent]
    public private(set) var linkedOfflineSessionId: UUID?
    private var halfwayAnnounced: Set<Int>

    public init(plan: SessionPlan, sessionId: UUID = UUID(), linkedOfflineSessionId: UUID? = nil) {
        self.sessionId = sessionId
        self.plan = plan
        self.phase = .ready
        self.phaseBeforePause = nil
        self.segmentIndex = 0
        self.segmentAnchor = nil
        self.countdownAnchor = nil
        self.pausedAt = nil
        self.startedAt = nil
        self.endedAt = nil
        self.accumulatedActiveSeconds = 0
        self.completions = []
        self.log = []
        self.linkedOfflineSessionId = linkedOfflineSessionId
        self.halfwayAnnounced = []
    }

    // MARK: Derived values

    public var currentSegment: SessionSegment? {
        plan.segments.indices.contains(segmentIndex) ? plan.segments[segmentIndex] : nil
    }

    public var nextExerciseSegment: SessionSegment? {
        let start = segmentIndex + 1
        guard start < plan.segments.count else { return nil }
        let current = currentSegment
        return plan.segments[start...].first { $0.countsAsExercise && ($0.exerciseId != current?.exerciseId || $0.round != current?.round) }
    }

    /// Seconds elapsed in the current segment (frozen while paused).
    public func segmentElapsed(at now: Date) -> Double {
        guard let anchor = segmentAnchor else { return 0 }
        let reference = (phase == .paused ? pausedAt : nil) ?? now
        return max(0, reference.timeIntervalSince(anchor))
    }

    public func segmentRemaining(at now: Date) -> Double {
        guard let segment = currentSegment else { return 0 }
        return max(0, Double(segment.seconds) - segmentElapsed(at: now))
    }

    public func countdownRemaining(at now: Date) -> Double {
        guard phase == .countdown || (phase == .paused && phaseBeforePause == .countdown), let anchor = countdownAnchor else { return 0 }
        let reference = (phase == .paused ? pausedAt : nil) ?? now
        return max(0, Double(SessionPlanBuilder.countdownSeconds) - reference.timeIntervalSince(anchor))
    }

    public func activeSeconds(at now: Date) -> Double {
        let inSegment: Double
        switch phase {
        case .active, .resting, .transitioning: inSegment = segmentElapsed(at: now)
        case .paused where phaseBeforePause != .countdown: inSegment = segmentElapsed(at: now)
        default: inSegment = 0
        }
        return accumulatedActiveSeconds + inSegment
    }

    /// Planned seconds still ahead: the rest of the current segment plus every later one.
    public func remainingSeconds(at now: Date) -> Int {
        guard !phase.isTerminal else { return 0 }
        let later = plan.segments.dropFirst(segmentIndex + 1).reduce(0) { $0 + $1.seconds }
        let current = currentSegment.map { max(0, Double($0.seconds) - segmentElapsed(at: now)) } ?? 0
        return later + Int(current.rounded(.up))
    }

    /// Overall 0...1 progress based on planned durations.
    public func progress(at now: Date) -> Double {
        let total = Double(plan.totalSeconds)
        guard total > 0 else { return 0 }
        if phase == .completed { return 1 }
        let done = plan.segments.prefix(segmentIndex).reduce(0) { $0 + Double($1.seconds) }
        let current = min(Double(currentSegment?.seconds ?? 0), segmentElapsed(at: now))
        return min(1, (done + current) / total)
    }

    public var completedExerciseSegments: Int {
        completions.filter { !$0.skipped }.count
    }

    public var totalExerciseSegments: Int {
        plan.segments.filter(\.countsAsExercise).count
    }

    // MARK: Transitions

    @discardableResult
    public mutating func handle(_ action: Action, at now: Date) -> [Effect] {
        if phase.isTerminal { return [] }
        var effects: [Effect] = []
        switch action {
        case .start:
            guard phase == .ready else { return [] }
            startedAt = now
            countdownAnchor = now
            phase = .countdown
            record("start", at: now)
            effects.append(.countdownStarted)
            effects += catchUp(at: now)

        case .tick:
            effects += catchUp(at: now)

        case .pause:
            guard [.countdown, .active, .resting, .transitioning].contains(phase) else { return [] }
            effects += catchUp(at: now)
            guard !phase.isTerminal else { return effects }
            phaseBeforePause = phase
            pausedAt = now
            phase = .paused
            record("pause", at: now)

        case .resume:
            guard phase == .paused, let pausedAt, let previous = phaseBeforePause else { return [] }
            let shift = now.timeIntervalSince(pausedAt)
            segmentAnchor = segmentAnchor?.addingTimeInterval(shift)
            countdownAnchor = countdownAnchor?.addingTimeInterval(shift)
            self.pausedAt = nil
            phase = previous
            phaseBeforePause = nil
            record("resume", at: now)
            effects += catchUp(at: now)

        case .completeSegment:
            guard isRunningSegment else { return [] }
            effects += finishSegment(at: now, skipped: false, nextAnchor: now)

        case .skip:
            guard isRunningSegment || phase == .countdown else { return [] }
            if phase == .countdown {
                effects += beginSegment(0, at: now)
            } else {
                record("skip", at: now)
                effects += finishSegment(at: now, skipped: true, nextAnchor: now)
            }

        case .repeatExercise:
            guard isRunningSegment || phase == .paused, let segment = currentSegment else { return [] }
            let first = plan.segments.firstIndex { $0.exerciseId == segment.exerciseId && $0.round == segment.round && $0.kind == segment.kind } ?? segmentIndex
            accumulatedActiveSeconds += segmentElapsed(at: now)
            completions.removeAll { $0.segmentIndex >= first }
            resetPause()
            record("repeat", at: now)
            effects += beginSegment(first, at: now)

        case .previous:
            guard isRunningSegment || phase == .paused else { return [] }
            let target = plan.segments[..<segmentIndex].lastIndex { $0.countsAsExercise && $0.setNumber == 1 && $0.side != .right } ?? 0
            accumulatedActiveSeconds += segmentElapsed(at: now)
            completions.removeAll { $0.segmentIndex >= target }
            resetPause()
            record("previous", at: now)
            effects += beginSegment(target, at: now)

        case .endEarly:
            accumulatedActiveSeconds += activeSecondsInCurrent(at: now)
            resetPause()
            finish(.completed, at: now)
            record("endEarly", at: now)
            effects.append(.finished(.completed))

        case .cancel:
            accumulatedActiveSeconds += activeSecondsInCurrent(at: now)
            resetPause()
            finish(.cancelled, at: now)
            record("cancel", at: now)
            effects.append(.finished(.cancelled))

        case .interrupt:
            // Only time up to the moment we last knew the session was alive counts.
            // A rep-based segment left waiting is capped at 1.5x its estimate.
            if let pausedAt, phaseBeforePause != .countdown {
                let inSegment = max(0, pausedAt.timeIntervalSince(segmentAnchor ?? pausedAt))
                accumulatedActiveSeconds += min(inSegment, Double(currentSegment?.seconds ?? 0) * 1.5)
            }
            resetPause()
            finish(.interrupted, at: now)
            record("interrupt", at: now)
            effects.append(.finished(.interrupted))
        }
        return effects
    }

    /// True when the whole plan ran to its end (not ended early).
    public var reachedEnd: Bool {
        phase == .completed && segmentIndex >= plan.segments.count
    }

    /// Converts the finished state into a persisted `ActivitySession`.
    public func makeSessionRecord(at now: Date) -> ActivitySession? {
        guard let startedAt, phase.isTerminal else { return nil }
        let status: ActivitySessionStatus
        switch phase {
        case .completed: status = reachedEnd ? .completed : .endedEarly
        case .cancelled: status = .cancelled
        default: status = .interrupted
        }
        return ActivitySession(
            id: sessionId,
            activityId: plan.activityId,
            activityVersion: plan.activityVersion,
            category: plan.category,
            startedAt: startedAt,
            endedAt: endedAt ?? now,
            status: status,
            activeSeconds: Int(accumulatedActiveSeconds.rounded()),
            completedSegments: completedExerciseSegments,
            totalSegments: totalExerciseSegments,
            completions: completions,
            offlineSessionId: linkedOfflineSessionId,
            reflection: nil,
            perceivedEffort: nil
        )
    }

    // MARK: Private

    private var isRunningSegment: Bool {
        phase == .active || phase == .resting || phase == .transitioning
    }

    private func activeSecondsInCurrent(at now: Date) -> Double {
        switch phase {
        case .active, .resting, .transitioning: return segmentElapsed(at: now)
        case .paused where phaseBeforePause != .countdown: return segmentElapsed(at: now)
        default: return 0
        }
    }

    private mutating func resetPause() {
        pausedAt = nil
        phaseBeforePause = nil
    }

    private mutating func catchUp(at now: Date) -> [Effect] {
        var effects: [Effect] = []
        var guardCount = 0
        while guardCount < plan.segments.count + 2 {
            guardCount += 1
            switch phase {
            case .countdown:
                guard let anchor = countdownAnchor else { return effects }
                let end = anchor.addingTimeInterval(Double(SessionPlanBuilder.countdownSeconds))
                guard now >= end else { return effects }
                effects += beginSegment(0, at: end)
            case .active, .resting, .transitioning:
                guard let segment = currentSegment, let anchor = segmentAnchor else { return effects }
                let elapsed = now.timeIntervalSince(anchor)
                if elapsed >= Double(segment.seconds) / 2, segment.seconds >= 20, !halfwayAnnounced.contains(segmentIndex), segment.kind == .exercise || segment.kind == .breathing {
                    halfwayAnnounced.insert(segmentIndex)
                    effects.append(.halfway(segmentIndex))
                }
                // Rep-based segments wait for the user; everything else auto-advances.
                guard !segment.isRepBased, elapsed >= Double(segment.seconds) else { return effects }
                let end = anchor.addingTimeInterval(Double(segment.seconds))
                effects += finishSegment(at: end, skipped: false, nextAnchor: end)
            default:
                return effects
            }
        }
        return effects
    }

    private mutating func finishSegment(at time: Date, skipped: Bool, nextAnchor: Date) -> [Effect] {
        guard let segment = currentSegment else { return [] }
        let active = max(0, time.timeIntervalSince(segmentAnchor ?? time))
        accumulatedActiveSeconds += active
        if segment.countsAsExercise {
            completions.append(ExerciseCompletion(segmentIndex: segment.index, exerciseId: segment.exerciseId, skipped: skipped, activeSeconds: Int(active.rounded())))
        }
        let next = segmentIndex + 1
        if next >= plan.segments.count {
            segmentIndex = next
            finish(.completed, at: time)
            record("complete", at: time)
            return [.finished(.completed)]
        }
        return beginSegment(next, at: nextAnchor)
    }

    private mutating func beginSegment(_ index: Int, at time: Date) -> [Effect] {
        segmentIndex = index
        segmentAnchor = time
        countdownAnchor = nil
        switch plan.segments[index].kind {
        case .rest: phase = .resting
        case .transition, .sideSwitch: phase = .transitioning
        default: phase = .active
        }
        return [.segmentStarted(index)]
    }

    private mutating func finish(_ terminal: Phase, at time: Date) {
        phase = terminal
        endedAt = time
        segmentAnchor = nil
        countdownAnchor = nil
    }

    private mutating func record(_ kind: String, at time: Date) {
        log.append(ActivitySessionEvent(kind: kind, at: time, segmentIndex: segmentIndex))
    }
}

public enum GuidedSessionRecovery {
    /// Grace period after the planned end during which a relaunched session is
    /// still considered alive (e.g. the user finished the last exercise offline).
    public static let staleGrace: TimeInterval = 15 * 60

    /// Decides what to do with a persisted in-progress session on launch.
    public static func reconcile(_ state: GuidedSessionState, now: Date) -> GuidedSessionState {
        var state = state
        guard !state.phase.isTerminal else { return state }
        switch state.phase {
        case .paused:
            // Paused sessions can be resumed later the same day; stale after 6 hours.
            if let pausedAt = state.pausedAt, now.timeIntervalSince(pausedAt) > 6 * 3600 {
                state.handle(.interrupt, at: now)
            }
        case .ready:
            break
        default:
            let remaining = state.plan.segments[min(state.segmentIndex, state.plan.segments.count - 1)...].reduce(0) { $0 + $1.seconds }
            let expectedEnd = (state.segmentAnchor ?? state.startedAt ?? now).addingTimeInterval(Double(remaining))
            if now > expectedEnd.addingTimeInterval(staleGrace) {
                // Keep only what demonstrably happened, then mark as interrupted.
                state.handle(.pause, at: expectedEnd)
                state.handle(.interrupt, at: now)
            } else {
                state.handle(.tick, at: now)
            }
        }
        return state
    }
}
