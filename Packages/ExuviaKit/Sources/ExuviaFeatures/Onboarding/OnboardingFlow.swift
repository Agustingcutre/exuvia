import SwiftUI
import ExuviaCore
import ExuviaDesign

/// Nine short, emotional stages. Nothing is mandatory except the first answer,
/// and the flow ends with something useful to do — never a paywall.
struct OnboardingFlow: View {
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @State var stage: OnboardingStage = .manifesto
    @State var draft = OnboardingDraft()
    @State private var permission: ScreenTimePermissionState = .notDetermined
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(stage: OnboardingStage = .manifesto, draft: OnboardingDraft = OnboardingDraft()) {
        _stage = State(initialValue: stage)
        _draft = State(initialValue: draft)
    }

    var body: some View {
        VStack(spacing: 0) {
            if stage != .manifesto {
                header.padding(.horizontal, Space.margin).padding(.top, Space.s)
            }
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .id(stage)
                .transition(reduceMotion ? .opacity : .asymmetric(insertion: .opacity.combined(with: .offset(y: 16)), removal: .opacity))
        }
        .exScreenBackground()
        .onAppear { model.trackOnboardingStarted(); permission = model.restrictions.currentAuthorization() }
    }

    private var header: some View {
        HStack(spacing: Space.m) {
            Button { go(back: true) } label: {
                Image(systemName: "chevron.left").font(.system(size: 17, weight: .medium))
                    .frame(width: minimumTapTarget, height: minimumTapTarget)
                    .foregroundStyle(Palette.ink)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("common.back"))
            SegmentedProgress(total: OnboardingStage.allCases.count - 1, completed: stage.rawValue - 1, current: 1)
        }
    }

    @ViewBuilder private var content: some View {
        switch stage {
        case .manifesto: ManifestoStage(next: { go() })
        case .yourTime: YourTimeStage(draft: $draft, next: { go() })
        case .theReality: RealityStage(draft: $draft, next: { go() })
        case .yourIntention: IntentionStage(draft: $draft, next: { go() })
        case .yourBody: BodyStage(draft: $draft, next: { go() })
        case .yourCommitment: CommitmentStage(draft: $draft, next: { go() })
        case .permissions: PermissionsStage(permission: $permission, next: { go() })
        case .yourEvolution: EvolutionStageView(draft: draft, next: { go() })
        case .firstAction: FirstActionStage(draft: draft)
        }
    }

    private func go(back: Bool = false) {
        let target = OnboardingStage(rawValue: stage.rawValue + (back ? -1 : 1))
        guard let target else { return }
        model.haptics.play(.step)
        withAnimation(Motion.gentle) { stage = target }
    }
}

// MARK: - Shared layout

struct StageLayout<Content: View, Footer: View>: View {
    let eyebrow: String
    let title: String
    let subtitle: String?
    @ViewBuilder let content: Content
    @ViewBuilder let footer: Footer

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ExScrollView {
                VStack(alignment: .leading, spacing: Space.l) {
                    VStack(alignment: .leading, spacing: Space.s) {
                        Eyebrow(eyebrow)
                        Text(title).textStyle(.display).foregroundStyle(Palette.ink).fixedSize(horizontal: false, vertical: true)
                        if let subtitle {
                            Text(subtitle).textStyle(.body).foregroundStyle(Palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.top, Space.xl)
                    content
                }
                .padding(.horizontal, Space.margin)
                .padding(.bottom, Space.xl)
            }
            VStack(spacing: Space.xs) { footer }
                .padding(.horizontal, Space.margin)
                .padding(.bottom, Space.m)
        }
    }
}

// MARK: - 1 Manifesto

struct ManifestoStage: View {
    let next: () -> Void
    @State private var reveal = 0
    @Environment(\.exStaticRendering) private var isStatic
    private var shown: Int { isStatic ? 3 : reveal }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 0) {
            if typeSize.isAccessibilitySize {
                // Large text: a smaller organism and scrolling copy, so nothing falls off screen.
                ExScrollView {
                    VStack(spacing: Space.l) {
                        organism.frame(height: 180)
                        copy
                    }
                    .padding(.top, Space.l)
                }
            } else {
                Spacer(minLength: Space.l)
                organism.frame(height: 320)
                Spacer(minLength: Space.l)
                copy
            }
            Button(L("onboarding.manifesto.cta"), action: next)
                .buttonStyle(.exPrimary)
                .padding(.horizontal, Space.margin)
                .padding(.top, Space.xl)
                .padding(.bottom, Space.m)
                .opacity(shown >= 3 ? 1 : 0)
        }
        .onAppear {
            guard reveal == 0 else { return }
            if reduceMotion { reveal = 3; return }
            for i in 1...3 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35 * Double(i)) {
                    withAnimation(.easeOut(duration: 0.9)) { reveal = i }
                }
            }
        }
    }
}

extension ManifestoStage {
    private var organism: some View {
        EvolutionOrganism(OrganismParameters(stage: .awakening, stageProgress: 0.6, balance: [:], vitality: 1, seed: 11))
            .opacity(shown >= 1 ? 1 : 0)
            .scaleEffect(shown >= 1 ? 1 : 0.9)
            .accessibilityHidden(true)
    }

    private var copy: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            Wordmark(size: 15)
                .opacity(shown >= 2 ? 1 : 0)
            Text(L("onboarding.manifesto.title"))
                .textStyle(.hero)
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .opacity(shown >= 2 ? 1 : 0)
            Text(L("onboarding.manifesto.body"))
                .textStyle(.body)
                .foregroundStyle(Palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .opacity(shown >= 3 ? 1 : 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Space.margin)
    }
}

// MARK: - 2 Your time

struct YourTimeStage: View {
    @Binding var draft: OnboardingDraft
    let next: () -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        StageLayout(eyebrow: L("onboarding.time.eyebrow"), title: L("onboarding.time.title"), subtitle: nil) {
            VStack(alignment: .leading, spacing: Space.l) {
                HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
                    Numeral(String(draft.dailyScreenMinutes / 60), size: 112)
                    Text(L("unit.h")).textStyle(.title).foregroundStyle(Palette.inkSecondary)
                    Numeral(String(format: "%02d", draft.dailyScreenMinutes % 60), size: 112)
                    Text(L("unit.min")).textStyle(.title).foregroundStyle(Palette.inkSecondary)
                }
                .foregroundStyle(Palette.ink)
                .accessibilityElement(children: .combine)
                TickSlider(value: Binding(get: { Double(draft.dailyScreenMinutes) }, set: {
                    draft.dailyScreenMinutes = Int($0)
                    draft.targetScreenMinutes = min(draft.targetScreenMinutes, max(30, Int($0) - 30))
                    if draft.targetScreenMinutes >= draft.dailyScreenMinutes { draft.targetScreenMinutes = max(15, draft.dailyScreenMinutes - 60) }
                }), range: 30...600, step: 15, majorEvery: 4, accessibilityLabel: L("onboarding.time.title"), accessibilityValue: { Format.duration(minutes: Int($0)) }, onStep: { model.haptics.play(.step) })
                NoticeBanner(systemImage: "hourglass", text: L("onboarding.time.hint"))
            }
            .padding(.top, Space.l)
        } footer: {
            Button(L("common.continue"), action: next).buttonStyle(.exPrimary)
        }
    }
}

// MARK: - 3 The reality

struct RealityStage: View {
    @Binding var draft: OnboardingDraft
    let next: () -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        let daily = draft.dailyScreenMinutes
        let reclaim = max(0, daily - draft.targetScreenMinutes)
        StageLayout(eyebrow: L("onboarding.reality.eyebrow"), title: L("onboarding.reality.title", Format.duration(minutes: daily)), subtitle: nil) {
            VStack(alignment: .leading, spacing: Space.l) {
                realityRow(value: Format.number(ScreenTimeMath.weeklyHours(dailyMinutes: daily), fractionDigits: 0), unit: L("onboarding.reality.week"))
                Rule()
                realityRow(value: Format.number(ScreenTimeMath.yearlyHours(dailyMinutes: daily)), unit: L("onboarding.reality.year"))
                Rule()
                realityRow(value: Format.number(ScreenTimeMath.yearlyDays(dailyMinutes: daily), fractionDigits: 1), unit: L("onboarding.reality.days"), emphasis: true)

                VStack(alignment: .leading, spacing: Space.m) {
                    Eyebrow(L("onboarding.reality.goal"))
                    Text(L("onboarding.reality.goalValue", Format.duration(minutes: draft.targetScreenMinutes)))
                        .textStyle(.title).foregroundStyle(Palette.ink)
                    TickSlider(value: Binding(get: { Double(draft.targetScreenMinutes) }, set: { draft.targetScreenMinutes = Int($0) }), range: 15...Double(max(30, daily - 15)), step: 15, majorEvery: 4, accessibilityLabel: L("onboarding.reality.goal"), accessibilityValue: { Format.duration(minutes: Int($0)) }, onStep: { model.haptics.play(.step) })
                    Text(L("onboarding.reality.reclaim", Format.duration(minutes: reclaim), Format.number(ScreenTimeMath.yearlyDays(dailyMinutes: reclaim), fractionDigits: 1)))
                        .textStyle(.body).foregroundStyle(Palette.accent)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, Space.l)
                NoticeBanner(text: L("onboarding.reality.estimate"))
            }
        } footer: {
            Button(L("common.continue"), action: next).buttonStyle(.exPrimary)
        }
    }

    private func realityRow(value: String, unit: String, emphasis: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.m) {
            Numeral(value, size: emphasis ? 76 : 56, weight: emphasis ? .ultraLight : .thin)
                .foregroundStyle(emphasis ? Palette.accent : Palette.ink)
            Text(unit).textStyle(.callout).foregroundStyle(Palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - 4 Intention

struct IntentionStage: View {
    @Binding var draft: OnboardingDraft
    let next: () -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        StageLayout(eyebrow: L("onboarding.intention.eyebrow"), title: L("onboarding.intention.title"), subtitle: L("onboarding.intention.subtitle")) {
            FlowLayout(spacing: Space.xs) {
                ForEach(PersonalGoalKind.allCases) { goal in
                    Chip(goal.title, isSelected: draft.goals.contains(goal)) {
                        if draft.goals.contains(goal) { draft.goals.remove(goal) } else { draft.goals.insert(goal) }
                        draft.preferredCategories = Set(draft.goals.flatMap(\.preferredCategories))
                        model.haptics.play(.tap)
                    }
                }
            }
        } footer: {
            Button(L("common.continue"), action: next).buttonStyle(.exPrimary).disabled(draft.goals.isEmpty)
        }
    }
}

// MARK: - 5 Body

struct BodyStage: View {
    @Binding var draft: OnboardingDraft
    let next: () -> Void

    var body: some View {
        StageLayout(eyebrow: L("onboarding.body.eyebrow"), title: L("onboarding.body.title"), subtitle: L("onboarding.body.subtitle")) {
            VStack(alignment: .leading, spacing: Space.xl) {
                group(L("onboarding.body.level")) {
                    ForEach(Level.allCases, id: \.self) { level in
                        Chip(level.title, isSelected: draft.level == level) { draft.level = level }
                    }
                }
                group(L("onboarding.body.intensity")) {
                    ForEach(Intensity.allCases, id: \.self) { value in
                        Chip(value.title, isSelected: draft.intensity == value) { draft.intensity = value }
                    }
                }
                group(L("onboarding.body.equipment")) {
                    ForEach([Equipment.mat, .dumbbells, .band, .block, .gym], id: \.self) { item in
                        Chip(item.title, isSelected: draft.equipment.contains(item)) {
                            if draft.equipment.contains(item) { draft.equipment.remove(item) } else { draft.equipment.insert(item) }
                        }
                    }
                }
                VStack(alignment: .leading, spacing: Space.s) {
                    group(L("onboarding.body.limitations")) {
                        ForEach(MovementLimitation.allCases) { item in
                            Chip(item.title, isSelected: draft.limitations.contains(item)) {
                                if draft.limitations.contains(item) { draft.limitations.remove(item) } else { draft.limitations.insert(item) }
                            }
                        }
                    }
                    Text(L("onboarding.body.limitationsNote")).textStyle(.caption).foregroundStyle(Palette.inkTertiary).fixedSize(horizontal: false, vertical: true)
                }
            }
        } footer: {
            Button(L("common.continue"), action: next).buttonStyle(.exPrimary)
            Button(L("common.skip"), action: next).buttonStyle(.exQuiet)
        }
    }

    private func group<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Eyebrow(title)
            FlowLayout(spacing: Space.xs) { content() }
        }
    }
}

// MARK: - 6 Commitment

struct CommitmentStage: View {
    @Binding var draft: OnboardingDraft
    let next: () -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        StageLayout(eyebrow: L("onboarding.commitment.eyebrow"), title: L("onboarding.commitment.title"), subtitle: nil) {
            VStack(alignment: .leading, spacing: Space.xl) {
                VStack(alignment: .leading, spacing: Space.s) {
                    HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
                        Numeral(String(draft.dailySelfMinutes), size: 96)
                        Text(L("onboarding.commitment.perDay")).textStyle(.title).foregroundStyle(Palette.inkSecondary)
                    }
                    .foregroundStyle(Palette.ink)
                    TickSlider(value: Binding(get: { Double(draft.dailySelfMinutes) }, set: { draft.dailySelfMinutes = Int($0) }), range: 5...90, step: 5, majorEvery: 3, accessibilityLabel: L("onboarding.commitment.title"), accessibilityValue: { Format.duration(minutes: Int($0)) }, onStep: { model.haptics.play(.step) })
                }
                VStack(alignment: .leading, spacing: Space.s) {
                    Eyebrow(L("onboarding.commitment.categories"))
                    FlowLayout(spacing: Space.xs) {
                        ForEach(ActivityCategory.allCases) { category in
                            Chip(category.title, isSelected: draft.preferredCategories.contains(category)) {
                                if draft.preferredCategories.contains(category) { draft.preferredCategories.remove(category) } else { draft.preferredCategories.insert(category) }
                            }
                        }
                    }
                }
                VStack(alignment: .leading, spacing: Space.s) {
                    Toggle(isOn: $draft.remindersEnabled) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L("onboarding.commitment.reminders")).textStyle(.headline).foregroundStyle(Palette.ink)
                            Text(L("onboarding.commitment.remindersNote")).textStyle(.caption).foregroundStyle(Palette.inkSecondary)
                        }
                    }
                    .tint(Palette.accent)
                    if draft.remindersEnabled {
                        DatePicker(L("onboarding.commitment.reminderTime"), selection: Binding(get: {
                            Calendar.current.date(bySettingHour: draft.reminderMinute / 60, minute: draft.reminderMinute % 60, second: 0, of: Date()) ?? Date()
                        }, set: { date in
                            let c = Calendar.current.dateComponents([.hour, .minute], from: date)
                            draft.reminderMinute = (c.hour ?? 19) * 60 + (c.minute ?? 0)
                        }), displayedComponents: .hourAndMinute)
                        .textStyle(.body)
                    }
                }
            }
            .padding(.top, Space.m)
        } footer: {
            Button(L("common.continue")) {
                if draft.remindersEnabled { Task { _ = await model.requestNotificationAuthorization() } }
                next()
            }
            .buttonStyle(.exPrimary)
        }
    }
}

// MARK: - 7 Permissions

struct PermissionsStage: View {
    @Binding var permission: ScreenTimePermissionState
    let next: () -> Void
    @Environment(AppModel.self) private var model
    @State private var requesting = false

    var body: some View {
        StageLayout(eyebrow: L("onboarding.permissions.eyebrow"), title: L("onboarding.permissions.title"), subtitle: L("onboarding.permissions.subtitle")) {
            VStack(alignment: .leading, spacing: Space.l) {
                point("lock.shield", L("onboarding.permissions.point1"))
                point("eye.slash", L("onboarding.permissions.point2"))
                point("hand.raised", L("onboarding.permissions.point3"))
                PermissionStatusView(state: permission)
                if model.canConnect(.appleHealth) {
                    // CONNECT YOUR DEVICES (§10): optional, skippable, never required.
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Eyebrow(L("onboarding.devices.eyebrow"))
                        if model.state.wellness.connection(.appleHealth) != nil {
                            Label(L("onboarding.devices.connected"), systemImage: "checkmark").textStyle(.callout).foregroundStyle(Palette.accent)
                        } else {
                            Text(L("onboarding.devices.explain")).textStyle(.callout).foregroundStyle(Palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                            Button(L("devices.connect", WearableProviderKind.appleHealth.title)) {
                                Task { await model.connectWearable(.appleHealth) }
                            }
                            .buttonStyle(ExButtonStyle(.secondary, fullWidth: false))
                        }
                    }
                }
            }
            .padding(.top, Space.m)
        } footer: {
            if permission == .approved {
                Button(L("common.continue"), action: next).buttonStyle(.exPrimary)
            } else if permission == .unavailable {
                Button(L("onboarding.permissions.continueLimited"), action: next).buttonStyle(.exPrimary)
            } else {
                Button(L("onboarding.permissions.allow")) {
                    requesting = true
                    Task {
                        permission = await model.requestScreenTimeAuthorization()
                        requesting = false
                    }
                }
                .buttonStyle(.exPrimary)
                .disabled(requesting)
                Button(L("onboarding.permissions.later"), action: next).buttonStyle(.exQuiet)
            }
        }
    }

    private func point(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: Space.m) {
            Image(systemName: icon).font(.system(size: 18, weight: .light)).foregroundStyle(Palette.accent).frame(width: 28)
            Text(text).textStyle(.body).foregroundStyle(Palette.ink).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Explicit, honest status of the Screen Time permission.
struct PermissionStatusView: View {
    let state: ScreenTimePermissionState
    var body: some View {
        switch state {
        case .approved:
            NoticeBanner(systemImage: "checkmark.circle", text: L("permission.approved"), tone: Palette.accent)
        case .denied:
            NoticeBanner(systemImage: "exclamationmark.circle", text: L("permission.denied"), tone: Palette.warning)
        case .unavailable:
            NoticeBanner(systemImage: "info.circle", text: L("permission.unavailable"), tone: Palette.warning)
        case .notDetermined:
            EmptyView()
        }
    }
}

// MARK: - 8 Your evolution

struct EvolutionStageView: View {
    let draft: OnboardingDraft
    let next: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 0) {
            if typeSize.isAccessibilitySize {
                ExScrollView {
                    VStack(spacing: Space.l) {
                        organism.frame(height: 180)
                        copy
                    }
                    .padding(.top, Space.l)
                }
            } else {
                Spacer()
                organism.frame(height: 340)
                Spacer()
                copy
            }
            Button(L("common.continue"), action: next).buttonStyle(.exPrimary)
                .padding(.horizontal, Space.margin).padding(.vertical, Space.m)
        }
    }

    private var organism: some View {
        EvolutionOrganism(OrganismParameters(stage: .seed, stageProgress: 0.3, balance: balance, vitality: 1, seed: draft.seed))
            .accessibilityHidden(true)
    }

    private var copy: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Eyebrow(L("onboarding.evolution.eyebrow"))
            Text(L("onboarding.evolution.title")).textStyle(.display).foregroundStyle(Palette.ink).fixedSize(horizontal: false, vertical: true)
            Text(L("onboarding.evolution.body")).textStyle(.body).foregroundStyle(Palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Space.margin)
    }

    private var balance: [DimensionKind: Double] {
        let dims = draft.goals.flatMap(\.dimensions)
        guard !dims.isEmpty else { return [:] }
        return Dictionary(grouping: dims, by: { $0 }).mapValues { Double($0.count) / Double(dims.count) }
    }
}

// MARK: - 9 First action

struct FirstActionStage: View {
    let draft: OnboardingDraft
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router

    var body: some View {
        let recommendation = firstRecommendation
        StageLayout(eyebrow: L("onboarding.first.eyebrow"), title: L("onboarding.first.title", Format.duration(minutes: draft.dailySelfMinutes)), subtitle: L("onboarding.first.subtitle")) {
            VStack(spacing: Space.m) {
                if let activity = recommendation {
                    Button {
                        finish()
                        router.startActivity(activity, model: model)
                    } label: {
                        FirstActionRow(eyebrow: activity.category.title, title: activity.title.text, detail: Format.duration(minutes: activity.minutes), category: activity.category, seed: activity.artSeed)
                    }
                    .buttonStyle(.plain)
                }
                Button {
                    finish()
                    router.tab = .offline
                    router.route = .offlineSetup(.focus, activity: nil)
                } label: {
                    FirstActionRow(eyebrow: L("tab.offline"), title: L("onboarding.first.offline"), detail: L("onboarding.first.offlineDetail"), category: nil, seed: 3)
                }
                .buttonStyle(.plain)
            }
        } footer: {
            Button(L("onboarding.first.explore")) {
                finish()
                router.tab = .today
            }
            .buttonStyle(.exSecondary)
        }
    }

    private var firstRecommendation: GuidedActivity? {
        var prefs = UserPreferences(goals: draft.goals.map { PersonalGoal(kind: $0) })
        prefs.activity = ActivityPreference(level: draft.level, typicalMinutes: draft.dailySelfMinutes, equipment: draft.equipment.union([.none]), preferredCategories: draft.preferredCategories, intensity: draft.intensity, limitations: draft.limitations)
        let context = RecommendationContext(availableMinutes: min(15, max(5, draft.dailySelfMinutes)), preferences: prefs, recentSessions: [], now: model.now)
        return RecommendationEngine.recommend(from: model.library, context: context, limit: 1).first?.activity
    }

    private func finish() {
        model.completeOnboarding(draft)
    }
}

struct FirstActionRow: View {
    let eyebrow: String
    let title: String
    let detail: String
    let category: ActivityCategory?
    let seed: Int
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: Space.m) {
            // The cover is decorative; at accessibility sizes the text gets the full width.
            if !typeSize.isAccessibilitySize { cover }
            VStack(alignment: .leading, spacing: Space.xxs) {
                Eyebrow(eyebrow)
                Text(title).textStyle(.headline).foregroundStyle(Palette.ink).multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Text(detail).textStyle(.caption).foregroundStyle(Palette.inkSecondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "arrow.right").foregroundStyle(Palette.accent)
        }
        .padding(typeSize.isAccessibilitySize ? Space.m : Space.s)
        .background(RoundedRectangle(cornerRadius: Radius.l, style: .continuous).fill(Palette.surface))
        .overlay(RoundedRectangle(cornerRadius: Radius.l, style: .continuous).strokeBorder(Palette.hairline, lineWidth: 1))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private var cover: some View {
            Group {
                if let category {
                    CoverArt(category: category, seed: seed, showsGlyph: false)
                } else {
                    ZStack {
                        Rectangle().fill(Palette.forestSurface)
                        ExuviaMark(lineColor: Palette.bone, seedColor: Palette.growth).padding(18)
                    }
                }
            }
            .frame(width: 84, height: 84)
            .clipShape(RoundedRectangle(cornerRadius: Radius.m, style: .continuous))
    }
}
