import SwiftUI
import ExuviaCore
import ExuviaDesign

struct ActivityDetailView: View {
    let activity: GuidedActivity
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router

    var body: some View {
        ExScrollView {
            ActivityDetailContent(activity: activity)
                .padding(.bottom, 140)
        }
        .ignoresSafeArea(edges: .top)
        .exScreenBackground()
        .safeAreaInset(edge: .bottom) {
            ActivityStartBar(activity: activity)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { model.toggleFavorite(activity.id) } label: {
                    Image(systemName: model.state.preferences.favoriteActivityIds.contains(activity.id) ? "heart.fill" : "heart")
                }
                .accessibilityLabel(L("activity.favorite"))
            }
        }
    }
}

struct ActivityStartBar: View {
    let activity: GuidedActivity
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router

    var body: some View {
        VStack(spacing: Space.xs) {
            if model.canStart(activity) {
                Button(L("activity.start", Format.duration(minutes: activity.minutes))) {
                    router.startActivity(activity, model: model)
                }
                .buttonStyle(.exPrimary)
                if model.immersiveAvailability == .automatic || model.activeOffline != nil {
                    // Automatic immersive mode: no second decision to make (§13).
                    Label(model.activeOffline != nil ? L("activity.offlineAlreadyOn") : L("activity.autoOffline"), systemImage: "moon.zzz")
                        .textStyle(.caption).foregroundStyle(Palette.inkSecondary)
                        .frame(minHeight: 32)
                } else {
                    Button {
                        router.startActivity(activity, withOffline: true, model: model)
                    } label: {
                        Label(L("activity.startOffline", activity.suggestedOfflineMode.title), systemImage: "moon.zzz")
                    }
                    .buttonStyle(.exQuiet)
                }
            } else {
                Button(L("paywall.unlock")) { router.route = .paywall(source: "activity_detail") }
                    .buttonStyle(.exPrimary)
            }
        }
        .padding(.horizontal, Space.margin)
        .padding(.top, Space.s)
        .padding(.bottom, Space.xs)
        .background(.ultraThinMaterial)
    }
}

struct ActivityDetailContent: View {
    let activity: GuidedActivity
    @Environment(AppModel.self) private var model

    var body: some View {
        let exercises = model.library.exercises(of: activity)
        VStack(alignment: .leading, spacing: Space.xl) {
            CoverArt(category: activity.category, seed: activity.artSeed)
                .frame(height: 380)
                .clipped()

            VStack(alignment: .leading, spacing: Space.m) {
                Eyebrow(activity.category.title, color: Palette.accent)
                Text(activity.title.text).textStyle(.display).foregroundStyle(Palette.ink).fixedSize(horizontal: false, vertical: true)
                Text(activity.description.text).textStyle(.body).foregroundStyle(Palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                ActivityMeta(activity: activity).padding(.top, Space.xs)
            }
            .padding(.horizontal, Space.margin)

            VStack(alignment: .leading, spacing: Space.s) {
                Eyebrow(L("activity.objective"))
                Text(activity.objective.text).textStyle(.title).foregroundStyle(Palette.ink).fixedSize(horizontal: false, vertical: true)
                if !activity.equipment.filter({ $0 != .none }).isEmpty {
                    Text(L("activity.equipment", activity.equipment.filter { $0 != .none }.map(\.title).joined(separator: ", ")))
                        .textStyle(.callout).foregroundStyle(Palette.inkSecondary)
                } else {
                    Text(L("activity.noEquipment")).textStyle(.callout).foregroundStyle(Palette.inkSecondary)
                }
            }
            .padding(.horizontal, Space.margin)

            if !exercises.isEmpty {
                VStack(alignment: .leading, spacing: Space.s) {
                    SectionHeader(eyebrow: L("activity.sequence.eyebrow"), title: L("activity.sequence.title", exercises.count))
                    ForEach(Array(exercises.enumerated()), id: \.element.id) { index, exercise in
                        ExerciseRow(index: index + 1, exercise: exercise)
                        Rule()
                    }
                }
                .padding(.horizontal, Space.margin)
            } else if let plan = model.plan(for: activity) {
                VStack(alignment: .leading, spacing: Space.s) {
                    SectionHeader(eyebrow: L("activity.sequence.eyebrow"), title: L("activity.freeform.title"))
                    ForEach(plan.segments) { segment in
                        HStack(alignment: .firstTextBaseline, spacing: Space.m) {
                            Text(Format.duration(minutes: max(1, segment.seconds / 60))).textStyle(.caption).foregroundStyle(Palette.inkTertiary).frame(width: 56, alignment: .leading)
                            Text(segment.cues.first?.text ?? segment.title.text).textStyle(.body).foregroundStyle(Palette.ink).fixedSize(horizontal: false, vertical: true)
                        }
                        Rule()
                    }
                }
                .padding(.horizontal, Space.margin)
            }

            if !activity.warnings.isEmpty {
                VStack(alignment: .leading, spacing: Space.s) {
                    Eyebrow(L("activity.safety"), color: Palette.warning)
                    ForEach(activity.warnings, id: \.self) { warning in
                        HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                            Circle().fill(Palette.warning).frame(width: 4, height: 4).offset(y: -3)
                            Text(warning.text).textStyle(.callout).foregroundStyle(Palette.ink).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Text(L("activity.notMedical")).textStyle(.caption).foregroundStyle(Palette.inkTertiary).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, Space.margin)
            }

            let alternatives = activity.alternativeIds.compactMap { model.library.activity($0) }
            if !alternatives.isEmpty {
                VStack(alignment: .leading, spacing: Space.s) {
                    Eyebrow(L("activity.alternatives"))
                    ForEach(alternatives) { alt in
                        NavigationLink(value: alt) { ActivityRow(activity: alt, reason: nil) }.buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, Space.margin)
            }

            if activity.review.status != .approved {
                NoticeBanner(systemImage: "checkmark.seal", text: L("content.pendingReview")).padding(.horizontal, Space.margin)
            }
        }
    }
}

struct ExerciseRow: View {
    let index: Int
    let exercise: Exercise
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Button { withAnimation(Motion.snappy) { expanded.toggle() } } label: {
                HStack(alignment: .firstTextBaseline, spacing: Space.m) {
                    Text(String(format: "%02d", index)).scaledFont(size: 13, weight: .medium, relativeTo: .footnote, maxScale: 1.8).monospacedDigit().foregroundStyle(Palette.inkTertiary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(exercise.name.text).textStyle(.headline).foregroundStyle(Palette.ink)
                        Text(measureText).textStyle(.caption).foregroundStyle(Palette.inkSecondary)
                    }
                    Spacer()
                    Image(systemName: expanded ? "chevron.up" : "chevron.down").font(.system(size: 12)).foregroundStyle(Palette.inkTertiary)
                }
                .frame(minHeight: minimumTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(L("exercise.expand.hint"))
            if expanded {
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text(exercise.description.text).textStyle(.callout).foregroundStyle(Palette.inkSecondary)
                    ForEach(exercise.instructions, id: \.self) { step in
                        Text("— \(step.text)").textStyle(.callout).foregroundStyle(Palette.ink)
                    }
                    ForEach(exercise.precautions, id: \.self) { p in
                        Text(p.text).textStyle(.caption).foregroundStyle(Palette.warning)
                    }
                }
                .padding(.leading, 36)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var measureText: String {
        switch exercise.defaultMeasure {
        case .time(let s): return exercise.bilateral ? L("exercise.secondsPerSide", s) : L("exercise.seconds", s)
        case .reps(let n, _): return exercise.bilateral ? L("exercise.repsPerSide", n) : L("exercise.reps", n)
        }
    }
}

// MARK: - Session generator (PLUS)

struct SessionGeneratorView: View {
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var category: ActivityCategory = .mobility
    @State private var minutes = 15.0
    @State private var level: Level = .beginner
    @State private var intensity: Intensity = .moderate
    @State private var seed: UInt64 = 1
    @State private var failed = false

    var body: some View {
        ExScrollView {
            VStack(alignment: .leading, spacing: Space.xl) {
                VStack(alignment: .leading, spacing: Space.s) {
                    Eyebrow(L("generator.eyebrow"), color: Palette.accent)
                    Text(L("generator.title")).textStyle(.display).foregroundStyle(Palette.ink)
                    Text(L("generator.explain")).textStyle(.callout).foregroundStyle(Palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                }
                VStack(alignment: .leading, spacing: Space.s) {
                    Eyebrow(L("filters.category"))
                    FlowLayout {
                        ForEach([ActivityCategory.mobility, .training, .yoga, .mind]) { c in
                            Chip(c.title, isSelected: category == c) { category = c }
                        }
                    }
                }
                VStack(alignment: .leading, spacing: Space.s) {
                    HStack(alignment: .firstTextBaseline) {
                        Eyebrow(L("filters.duration"))
                        Spacer()
                        Text(Format.duration(minutes: Int(minutes))).textStyle(.headline).foregroundStyle(Palette.ink)
                    }
                    TickSlider(value: $minutes, range: 10...45, step: 5, majorEvery: 2, accessibilityLabel: L("filters.duration"), accessibilityValue: { Format.duration(minutes: Int($0)) })
                }
                VStack(alignment: .leading, spacing: Space.s) {
                    Eyebrow(L("filters.level"))
                    FlowLayout { ForEach(Level.allCases, id: \.self) { l in Chip(l.title, isSelected: level == l) { level = l } } }
                }
                VStack(alignment: .leading, spacing: Space.s) {
                    Eyebrow(L("filters.intensity"))
                    FlowLayout { ForEach(Intensity.allCases, id: \.self) { i in Chip(i.title, isSelected: intensity == i) { intensity = i } } }
                }
                if failed {
                    NoticeBanner(systemImage: "exclamationmark.circle", text: L("generator.failed"), tone: Palette.warning)
                }
            }
            .padding(Space.margin)
        }
        .exScreenBackground()
        .safeAreaInset(edge: .bottom) {
            Button(model.isPlus ? L("generator.build") : L("paywall.unlock")) { build() }
                .buttonStyle(.exPrimary)
                .padding(Space.margin)
                .background(.ultraThinMaterial)
        }
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("common.close")) { dismiss() } } }
        .onAppear {
            level = model.state.preferences.activity.level
            intensity = model.state.preferences.activity.intensity
        }
    }

    private func build() {
        guard model.isPlus else {
            dismiss()
            router.route = .paywall(source: "generator")
            return
        }
        seed &+= 1
        let prefs = model.state.preferences.activity
        let config = SessionGeneratorConfig(category: category, minutes: Int(minutes), level: level, equipment: prefs.equipment, intensity: intensity, limitations: prefs.limitations, seed: UInt64(model.now.timeIntervalSince1970) &+ seed)
        guard let activity = model.generateSession(config) else { failed = true; return }
        dismiss()
        router.route = .player(activity, withOffline: false)
    }
}
