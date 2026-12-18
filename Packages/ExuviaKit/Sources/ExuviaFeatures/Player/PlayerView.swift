import SwiftUI
import ExuviaCore
import ExuviaDesign

/// Owns the PlayerModel lifecycle and optionally starts OFFLINE first.
struct PlayerContainer: View {
    let activity: GuidedActivity
    let startOffline: Bool
    var resume: GuidedSessionState? = nil
    @Environment(AppModel.self) private var model
    @State private var player: PlayerModel?
    @State private var failed = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            if let player {
                PlayerView(player: player)
            } else if failed {
                ErrorStateView(title: L("player.error.title"), message: L("player.error.body"), retryTitle: L("common.close")) { dismiss() }
            } else {
                LoadingSeed()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.background)
        .task {
            guard player == nil else { return }
            guard let plan = resume?.plan ?? model.plan(for: activity) else { failed = true; return }
            let p = PlayerModel(activity: activity, plan: plan, app: model, resume: resume)
            var offlineId: UUID? = model.activeOffline?.id
            if offlineId == nil && resume == nil {
                if startOffline {
                    // Explicit "with OFFLINE": a manual session that outlives the activity.
                    let minutes = max(OfflineEngine.minimumSeconds / 60, activity.minutes + 5)
                    offlineId = await model.startOffline(mode: activity.suggestedOfflineMode, intention: activity.title.text, minutes: minutes)?.id
                } else {
                    // Automatic immersive mode (§13): ends with the activity.
                    offlineId = await model.beginImmersion(activity: activity, guidedSessionId: p.state.sessionId, plannedSeconds: plan.totalSeconds)
                }
            }
            player = p
            p.begin(linkOffline: offlineId)
        }
    }
}

struct PlayerView: View {
    @Bindable var player: PlayerModel
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var confirmExit = false
    @State private var showsAlternative = false

    var body: some View {
        ZStack {
            Rectangle().fill(Palette.background).ignoresSafeArea()
            if player.state.phase.isTerminal {
                PlayerCompletionView(player: player)
                    .transition(.opacity)
            } else {
                PlayerStage(player: player, confirmExit: $confirmExit, showsAlternative: $showsAlternative)
            }
        }
        .animation(Motion.gentle, value: player.state.phase.isTerminal)
        .confirmationDialog(L("player.exit.title"), isPresented: $confirmExit, titleVisibility: .visible) {
            Button(L("player.exit.save")) { player.apply(.endEarly) }
            Button(L("player.exit.discard"), role: .destructive) {
                player.apply(.cancel)
                dismiss()
            }
            Button(L("player.exit.continue"), role: .cancel) {}
        } message: {
            Text(L("player.exit.message"))
        }
        .sheet(isPresented: $showsAlternative) {
            AlternativeSheet(segment: player.segment)
                .presentationDetents([.medium])
        }
        .onDisappear { player.stopLoop() }
    }
}

/// The running session. Layout: header · demonstration · name & time · cue · controls.
struct PlayerStage: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Bindable var player: PlayerModel
    @Binding var confirmExit: Bool
    @Binding var showsAlternative: Bool
    @Environment(AppModel.self) private var model

    var body: some View {
        let state = player.state
        let segment = player.segment
        let now = player.now
        VStack(spacing: 0) {
            header(state: state)
                .padding(.horizontal, Space.margin)
                .padding(.top, Space.s)

            if typeSize.isAccessibilitySize {
                // Large text: no decorative placeholder; the information scrolls and the
                // controls below stay on screen.
                ExScrollView {
                    VStack(alignment: .leading, spacing: Space.m) {
                        if state.phase == .countdown || (state.phase == .paused && state.phaseBeforePause == .countdown) {
                            Numeral("\(Int(state.countdownRemaining(at: now).rounded(.up)))", size: 96, weight: .ultraLight)
                                .foregroundStyle(Palette.accent)
                                .frame(maxWidth: .infinity)
                        }
                        info(segment: segment, state: state, now: now)
                    }
                    .padding(.vertical, Space.m)
                }
            } else {
                ZStack {
                    demonstration(segment: segment, state: state, now: now)
                    if state.phase == .countdown || (state.phase == .paused && state.phaseBeforePause == .countdown) {
                        Numeral("\(Int(state.countdownRemaining(at: now).rounded(.up)))", size: 160, weight: .ultraLight)
                            .foregroundStyle(Palette.accent)
                            .transition(.opacity)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                info(segment: segment, state: state, now: now)
            }

            controls(state: state, segment: segment)
                .padding(.horizontal, Space.margin)
                .padding(.vertical, Space.l)
        }
    }

    private func info(segment: SessionSegment?, state: GuidedSessionState, now: Date) -> some View {
        VStack(alignment: .leading, spacing: Space.s) {
            if let segment {
                HStack(spacing: Space.xs) {
                    Eyebrow(phaseLabel(segment: segment, state: state), color: segment.kind == .rest ? Palette.inkSecondary : Palette.accent)
                    if let side = segment.side {
                        Text("· \(side == .left ? L("player.side.left") : L("player.side.right"))").textStyle(.eyebrow).foregroundStyle(Palette.accent)
                    }
                }
                Text(segment.kind == .rest ? L("player.rest") : segment.title.text)
                    .textStyle(.display).foregroundStyle(Palette.ink)
                    .lineLimit(2).minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.updatesFrequently)
            }
            timer(segment: segment, state: state, now: now)
            if let cue = segment?.kind == .rest ? nil : player.currentCue() {
                Text(cue).textStyle(.body).foregroundStyle(Palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .id(cue)
                    .transition(.opacity)
                    .accessibilityLabel(L("player.cue.a11y", cue))
            }
            if let next = state.nextExerciseSegment {
                Text(L("player.upNext", next.title.text)).textStyle(.callout).foregroundStyle(Palette.inkTertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Space.margin)
        .animation(Motion.fade, value: player.currentCue())
    }

    private func header(state: GuidedSessionState) -> some View {
        VStack(spacing: Space.s) {
            HStack {
                IconButton("xmark", label: L("player.exit.a11y")) { confirmExit = true }
                Spacer()
                VStack(spacing: 2) {
                    Text(player.activity.title.text).textStyle(.eyebrow).foregroundStyle(Palette.ink)
                    if !player.plan.isFreeform {
                        Text(L("player.exerciseOf", player.exerciseOrdinal, player.plan.exerciseCount)).textStyle(.caption).foregroundStyle(Palette.inkSecondary)
                    }
                }
                Spacer()
                IconButton(model.voice.isEnabled ? "speaker.wave.2" : "speaker.slash", label: L("player.voice.toggle")) {
                    model.updatePreferences { $0.voiceGuidance.toggle() }
                    if !model.voice.isEnabled { model.voice.stop() }
                }
            }
            SegmentedProgress(total: max(1, player.plan.exerciseCount), completed: max(0, player.exerciseOrdinal - 1), current: segmentFraction(state))
            if let offline = model.activeOffline {
                HStack(spacing: Space.xs) {
                    Circle().fill(Palette.accent).frame(width: 6, height: 6)
                    Text(offline.restriction == .enforced ? L("player.offline.enforced") : L("player.offline.voluntary")).textStyle(.caption).foregroundStyle(Palette.inkSecondary)
                }
                .accessibilityElement(children: .combine)
            } else if model.immersiveAvailability == .needsAuthorization || model.immersiveAvailability == .needsSelection {
                // §13.14: say plainly that nothing is blocked, without nagging.
                HStack(spacing: Space.xs) {
                    Circle().strokeBorder(Palette.inkTertiary, lineWidth: 1).frame(width: 6, height: 6)
                    Text(L("player.offline.notPaused")).textStyle(.caption).foregroundStyle(Palette.inkTertiary)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func segmentFraction(_ state: GuidedSessionState) -> Double {
        guard let s = state.currentSegment, s.seconds > 0 else { return 0 }
        return min(1, state.segmentElapsed(at: player.now) / Double(s.seconds))
    }

    @ViewBuilder
    private func demonstration(segment: SessionSegment?, state: GuidedSessionState, now: Date) -> some View {
        if let segment {
            switch segment.kind {
            case .rest, .breathing, .freeform, .reflection, .transition, .sideSwitch:
                BreathingOrb(progress: min(1, state.segmentElapsed(at: now) / Double(max(1, segment.seconds))), tint: player.activity.category.hue)
                    .frame(maxWidth: 300, maxHeight: 300)
                    .padding(Space.l)
            default:
                MovementPlaceholder(category: player.activity.category, seed: segment.exerciseId?.count ?? 1, paused: state.phase == .paused)
                    .padding(.horizontal, Space.margin)
                    .padding(.vertical, Space.m)
            }
        }
    }

    @ViewBuilder
    private func timer(segment: SessionSegment?, state: GuidedSessionState, now: Date) -> some View {
        if let segment, state.phase != .countdown {
            if let reps = segment.reps {
                HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                    Numeral("\(reps)", size: 96).foregroundStyle(Palette.ink)
                    Text(L("player.reps")).textStyle(.title).foregroundStyle(Palette.inkSecondary)
                    Spacer()
                    Text(Format.clock(state.segmentElapsed(at: now))).scaledFont(size: 17, weight: .light, maxScale: 1.8).monospacedDigit().foregroundStyle(Palette.inkTertiary)
                }
                .accessibilityElement(children: .combine)
            } else {
                Numeral(Format.clock(state.segmentRemaining(at: now)), size: 96)
                    .foregroundStyle(state.phase == .paused ? Palette.inkTertiary : Palette.ink)
                    .accessibilityLabel(L("player.remaining.a11y", Int(state.segmentRemaining(at: now))))
            }
        }
    }

    private func controls(state: GuidedSessionState, segment: SessionSegment?) -> some View {
        VStack(spacing: Space.m) {
            if let segment, segment.isRepBased, state.phase != .paused {
                Button(L("player.repsDone")) { player.apply(.completeSegment) }
                    .buttonStyle(.exPrimary)
            }
            HStack(spacing: Space.l) {
                IconButton("backward.end", label: L("player.previous"), size: 52) { player.apply(.previous) }
                    .disabled(state.phase == .countdown)
                Spacer()
                Button {
                    player.apply(state.phase == .paused ? .resume : .pause)
                } label: {
                    Image(systemName: state.phase == .paused ? "play.fill" : "pause.fill")
                        .font(.system(size: 28, weight: .medium))
                        .frame(width: 84, height: 84)
                        .foregroundStyle(Palette.onAccent)
                        .background(Circle().fill(Palette.accentFill))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(state.phase == .paused ? L("player.resume") : L("player.pause"))
                Spacer()
                IconButton("forward.end", label: L("player.skip"), size: 52) { player.apply(.skip) }
            }
            // Side by side normally; stacked at accessibility sizes so no label is truncated.
            let stacked = typeSize.isAccessibilitySize
            let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.xs)) : AnyLayout(HStackLayout(spacing: Space.l))
            layout {
                Button { player.apply(.repeatExercise) } label: { Label(L("player.repeat"), systemImage: "arrow.counterclockwise") }
                    .buttonStyle(.exQuiet)
                    .disabled(segment?.countsAsExercise != true)
                if !stacked { Spacer() }
                if let id = segment?.exerciseId, let exercise = model.library.exercises[id], !exercise.easierAlternatives.isEmpty {
                    Button { showsAlternative = true } label: { Label(L("player.easier"), systemImage: "leaf") }
                        .buttonStyle(.exQuiet)
                }
                if !stacked { Spacer() }
                Button { confirmExit = true } label: { Text(L("player.finish")) }
                    .buttonStyle(.exQuiet)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .scaledFont(size: 14, relativeTo: .subheadline, maxScale: 1.8)
        }
    }

    private func phaseLabel(segment: SessionSegment, state: GuidedSessionState) -> String {
        if state.phase == .paused { return L("player.paused") }
        switch segment.kind {
        case .warmup: return L("player.phase.warmup")
        case .cooldown: return L("player.phase.cooldown")
        case .rest: return L("player.phase.rest")
        case .transition: return L("player.phase.getReady")
        case .sideSwitch: return L("player.phase.switch")
        case .breathing: return L("player.phase.breathe")
        case .reflection: return L("player.phase.reflect")
        case .freeform: return L("player.phase.experience")
        case .exercise:
            return segment.roundCount > 1 ? L("player.phase.round", segment.round, segment.roundCount) : (segment.setCount > 1 ? L("player.phase.set", segment.setNumber, segment.setCount) : player.activity.category.title)
        }
    }
}

/// Explicit placeholder for exercise demonstrations. No definitive movement
/// media exists yet; decoration is never presented as correct technique.
struct MovementPlaceholder: View {
    let category: ActivityCategory
    let seed: Int
    let paused: Bool

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            RoundedRectangle(cornerRadius: Radius.xl, style: .continuous)
                .fill(Palette.surface)
            BreathingOrb(progress: 0, tint: category.hue, breathsPerMinute: paused ? 0.001 : 12)
                .padding(Space.xxl)
                .opacity(0.8)
            HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
                Image(systemName: "figure.mind.and.body").font(.system(size: 11))
                Text(L("player.demoPending")).textStyle(.caption).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(Palette.inkTertiary)
            .padding(Space.m)
        }
        .accessibilityElement()
        .accessibilityLabel(L("player.demoPending"))
    }
}

struct AlternativeSheet: View {
    let segment: SessionSegment?
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            Eyebrow(L("player.easier"))
            if let id = segment?.exerciseId, let exercise = model.library.exercises[id] {
                ForEach(exercise.easierAlternatives.compactMap { model.library.exercises[$0] }) { alt in
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Text(alt.name.text).textStyle(.title).foregroundStyle(Palette.ink)
                        Text(alt.description.text).textStyle(.callout).foregroundStyle(Palette.inkSecondary)
                        ForEach(alt.instructions, id: \.self) { Text("— \($0.text)").textStyle(.callout).foregroundStyle(Palette.ink) }
                    }
                }
                Text(L("player.easier.note")).textStyle(.caption).foregroundStyle(Palette.inkTertiary)
            }
            Spacer()
        }
        .padding(Space.margin)
        .exScreenBackground()
    }
}

// MARK: - Completion

struct PlayerCompletionView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Bindable var player: PlayerModel
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var effort: Double = 5
    @State private var note = ""

    var body: some View {
        let session = player.finishedSession
        ExScrollView {
            VStack(alignment: .leading, spacing: Space.xl) {
                EvolutionOrganism(OrganismParameters(model.evolution))
                    .frame(height: 240)
                    .frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: Space.s) {
                    Eyebrow(statusEyebrow(session), color: Palette.accent)
                    Text(player.activity.title.text).textStyle(.display).foregroundStyle(Palette.ink)
                }
                if let session {
                    let withOffline = session.offlineSessionId != nil || model.activeOffline != nil
                    let large = typeSize.isAccessibilitySize
                    HStack(alignment: .top, spacing: Space.xl) {
                        stat(value: "\(Int((Double(session.activeSeconds) / 60).rounded()))", label: L("completion.minutes"))
                        stat(value: "\(session.completedSegments)/\(session.totalSegments)", label: L("completion.steps"))
                        if withOffline && !large {
                            stat(value: "✓", label: L("completion.withOffline"))
                        }
                    }
                    if withOffline && large {
                        // A third narrow column cannot hold the label at accessibility sizes.
                        Label(L("completion.withOffline"), systemImage: "checkmark").textStyle(.callout).foregroundStyle(Palette.ink)
                    }
                    if session.status == .cancelled || session.activeSeconds < 60 {
                        Text(L("completion.notCounted")).textStyle(.callout).foregroundStyle(Palette.inkSecondary)
                    } else {
                        Text(L("completion.counted")).textStyle(.callout).foregroundStyle(Palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                    }

                    if player.plan.category.dimension == .body && session.activeSeconds >= 60 {
                        VStack(alignment: .leading, spacing: Space.s) {
                            HStack {
                                Eyebrow(L("completion.effort"))
                                Spacer()
                                Text("\(Int(effort))/10").textStyle(.headline).foregroundStyle(Palette.ink)
                            }
                            TickSlider(value: $effort, range: 1...10, step: 1, majorEvery: 3, accessibilityLabel: L("completion.effort"), accessibilityValue: { "\(Int($0))" })
                        }
                    }
                    VStack(alignment: .leading, spacing: Space.s) {
                        Eyebrow(L("completion.reflection"))
                        ExTextField(L("completion.reflection.placeholder"), text: $note, multiline: true)
                            .textStyle(.body)
                            .padding(Space.m)
                            .background(RoundedRectangle(cornerRadius: Radius.m, style: .continuous).fill(Palette.surface))
                    }
                }
                if let offline = model.activeOffline, offline.origin == .manual {
                    VStack(alignment: .leading, spacing: Space.s) {
                        Text(L("completion.offlineStillOn", Format.duration(seconds: offline.remaining(at: model.now)))).textStyle(.callout).foregroundStyle(Palette.inkSecondary)
                        Button(L("offline.end")) { Task { await model.endOffline() } }.buttonStyle(.exSecondary)
                    }
                }
            }
            .padding(Space.margin)
        }
        .safeAreaInset(edge: .bottom) {
            Button(L("common.done")) {
                if let id = session?.id, session?.status != .cancelled {
                    model.addActivityReflection(note, effort: player.plan.category.dimension == .body ? Int(effort) : nil, sessionId: id)
                }
                model.voice.stop()
                dismiss()
            }
            .buttonStyle(.exPrimary)
            .padding(Space.margin)
        }
    }

    private func statusEyebrow(_ session: ActivitySession?) -> String {
        switch session?.status {
        case .completed: return L("completion.complete")
        case .endedEarly: return L("completion.partial")
        case .interrupted: return L("completion.interrupted")
        default: return L("completion.ended")
        }
    }

    private func stat(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Numeral(value, size: 48).foregroundStyle(Palette.ink)
            Text(label).textStyle(.caption).foregroundStyle(Palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}
