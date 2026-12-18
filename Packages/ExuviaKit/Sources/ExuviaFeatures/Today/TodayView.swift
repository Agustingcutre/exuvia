import SwiftUI
import ExuviaCore
import ExuviaDesign

/// TODAY — an editorial composition that answers, in order:
/// how am I using my time, what do I want back, what can I do now, how am I evolving.
/// One primary action; everything else is quiet.
struct TodayView: View {
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router

    var body: some View {
        ExScrollView {
            TodayContent()
                .padding(.bottom, Space.xxl)
        }
        .exScreenBackground()
        .exHideNavigationBar()
    }
}

struct TodayContent: View {
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router

    var body: some View {
        let minutesLeft = model.minutesLeftToday
        let available = max(5, minutesLeft == 0 ? model.state.preferences.dailySelfMinutes : minutesLeft)
        let recommendations = model.recommendations(availableMinutes: available, limit: 3)

        VStack(alignment: .leading, spacing: Space.xl) {
            topBar
            hero(minutesLeft: minutesLeft)
            TodayCheckIn()

            if let active = model.activeOffline {
                ActiveOfflineBanner(session: active) { router.route = .offlineActive }
            } else if let guided = model.state.inProgressGuidedSession, let activity = model.library.activity(guided.plan.activityId) {
                ResumeBanner(title: activity.title.text, progress: guided.progress(at: model.now)) { router.route = .resumePlayer }
            }

            if let first = recommendations.first {
                FeaturedRecommendation(recommendation: first)
            }

            DailyPlanCard()

            OfflineQuickStart()

            RitualsToday()

            if let current = model.currentProgramDay {
                ProgramTodayRow(program: current.program, enrollment: current.enrollment, day: current.day)
            }

            if recommendations.count > 1 {
                VStack(alignment: .leading, spacing: Space.m) {
                    SectionHeader(eyebrow: L("today.alsoFits.eyebrow"), title: L("today.alsoFits.title"))
                    ForEach(recommendations.dropFirst()) { rec in
                        NavigationLink(value: rec.activity) {
                            ActivityRow(activity: rec.activity, reason: rec.reason)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            WeekGlance()
        }
        .padding(.horizontal, Space.margin)
        .navigationDestination(for: GuidedActivity.self) { ActivityDetailView(activity: $0) }
    }

    private var topBar: some View {
        HStack {
            Eyebrow(Format.weekdayAndDay(model.now))
            Spacer()
            Button { router.showsProfile = true } label: {
                ExuviaMark(lineColor: Palette.ink.color(.dark), seedColor: Palette.growth)
                    .padding(9)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Palette.forest))
                    .frame(width: minimumTapTarget, height: minimumTapTarget)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("profile.title"))
        }
        .padding(.top, Space.s)
    }

    private func hero(minutesLeft: Int) -> some View {
        let evolution = model.evolution
        return HStack(alignment: .center, spacing: 0) {
            VStack(alignment: .leading, spacing: Space.s) {
                Text(greeting).textStyle(.display).foregroundStyle(Palette.ink)
                if minutesLeft > 0 {
                    HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
                        Numeral("\(minutesLeft)", size: 88).foregroundStyle(Palette.accent)
                        Text(L("unit.min")).textStyle(.title).foregroundStyle(Palette.inkSecondary)
                    }
                    Text(L("today.hero.minutesLeft")).textStyle(.callout).foregroundStyle(Palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
                        Numeral("\(model.minutesInvestedToday)", size: 88).foregroundStyle(Palette.accent)
                        Text(L("unit.min")).textStyle(.title).foregroundStyle(Palette.inkSecondary)
                    }
                    Text(L("today.hero.done")).textStyle(.callout).foregroundStyle(Palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            Button { router.tab = .evolution } label: {
                EvolutionOrganism(OrganismParameters(evolution))
                    .frame(width: 150, height: 170)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("today.evolution.a11y", evolution.stage.title))
        }
    }

    private var greeting: String {
        switch DayPart(date: model.now, calendar: model.calendar) {
        case .morning: return L("today.greeting.morning")
        case .midday, .afternoon: return L("today.greeting.afternoon")
        case .evening: return L("today.greeting.evening")
        case .night: return L("today.greeting.night")
        }
    }
}

// MARK: - Featured recommendation

struct FeaturedRecommendation: View {
    let recommendation: Recommendation
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let activity = recommendation.activity
        let fade = scheme == .dark ? Palette.obsidian.opacity(0.75) : Palette.bone50.opacity(0.9)
        VStack(alignment: .leading, spacing: 0) {
            NavigationLink(value: activity) {
                ZStack(alignment: .bottomLeading) {
                    CoverArt(category: activity.category, seed: activity.artSeed)
                        .frame(height: 210)
                    LinearGradient(colors: [.clear, fade], startPoint: .center, endPoint: .bottom)
                    VStack(alignment: .leading, spacing: Space.xxs) {
                        Text("\(activity.category.title) · \(Format.duration(minutes: activity.minutes))")
                            .textStyle(.eyebrow).foregroundStyle(Palette.inkSecondary)
                        Text(activity.title.text).textStyle(.title).foregroundStyle(Palette.ink)
                            .multilineTextAlignment(.leading)
                    }
                    .padding(Space.l)
                }
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: Radius.l, topTrailingRadius: Radius.l, style: .continuous))
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: Space.m) {
                HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
                    Image(systemName: "sparkle").font(.system(size: 11)).foregroundStyle(Palette.accent)
                    Text(recommendation.reason.title).textStyle(.callout).foregroundStyle(Palette.inkSecondary)
                    Spacer()
                    Button { model.dismissRecommendation(activity.id) } label: {
                        Image(systemName: "xmark").font(.system(size: 12, weight: .medium)).foregroundStyle(Palette.inkTertiary)
                            .frame(width: minimumTapTarget, height: minimumTapTarget)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L("today.dismiss"))
                }
                if model.immersiveAvailability == .automatic || model.activeOffline != nil {
                    // Apps pause by themselves: one button, one decision (§13).
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Button(L("common.start")) { router.startActivity(activity, model: model) }
                            .buttonStyle(.exPrimary)
                        Label(model.activeOffline != nil ? L("activity.offlineAlreadyOn") : L("activity.autoOffline"), systemImage: "moon.zzz")
                            .textStyle(.caption).foregroundStyle(Palette.inkSecondary)
                    }
                } else {
                    HStack(spacing: Space.s) {
                        Button(L("common.start")) { router.startActivity(activity, model: model) }
                            .buttonStyle(.exPrimary)
                        Button { router.startActivity(activity, withOffline: true, model: model) } label: {
                            Label(L("activity.startOffline.short"), systemImage: "moon.zzz").lineLimit(1)
                        }
                        .buttonStyle(ExButtonStyle(.secondary, fullWidth: false))
                        .accessibilityLabel(L("activity.startOffline.a11y"))
                    }
                }
            }
            .padding(Space.m)
        }
        .background(RoundedRectangle(cornerRadius: Radius.l, style: .continuous).fill(Palette.surface))
        .overlay(RoundedRectangle(cornerRadius: Radius.l, style: .continuous).strokeBorder(Palette.hairline, lineWidth: 1))
    }
}

// MARK: - OFFLINE quick start

struct OfflineQuickStart: View {
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router

    var body: some View {
        if model.activeOffline == nil {
            VStack(alignment: .leading, spacing: Space.m) {
                SectionHeader(eyebrow: L("tab.offline"), title: L("today.offline.title"))
                ExScrollView(.horizontal) {
                    HStack(spacing: Space.s) {
                        ForEach([OfflineModeKind.focus, .body, .nature, .social, .create, .sleep]) { mode in
                            Button { router.route = .offlineSetup(mode, activity: nil) } label: {
                                VStack(alignment: .leading, spacing: Space.s) {
                                    OfflineModeGlyph(mode).foregroundStyle(Palette.accent).frame(width: 26, height: 26)
                                    Spacer(minLength: 0)
                                    Text(mode.title).textStyle(.headline).foregroundStyle(Palette.ink)
                                    Text(Format.duration(minutes: mode.suggestedMinutes.first ?? 30)).textStyle(.caption).foregroundStyle(Palette.inkSecondary)
                                }
                                .padding(Space.m)
                                .frame(width: 124, height: 132, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: Radius.m, style: .continuous).fill(Palette.forestSurface))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(mode.title), \(Format.duration(minutes: mode.suggestedMinutes.first ?? 30))")
                        }
                    }
                }
            }
        }
    }
}

struct ActiveOfflineBanner: View {
    let session: OfflineSession
    let action: () -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        Button(action: action) {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                HStack(spacing: Space.m) {
                    ProgressArc(progress: session.progress(at: model.now), lineWidth: 2).frame(width: 40, height: 40)
                        .overlay(OfflineModeGlyph(session.mode).foregroundStyle(Palette.accent).padding(11))
                    VStack(alignment: .leading, spacing: 2) {
                        Eyebrow(L("offline.active.eyebrow"), color: Palette.accent)
                        Text(session.intention.isEmpty ? session.mode.title : session.intention).textStyle(.headline).foregroundStyle(Palette.ink).lineLimit(1)
                    }
                    Spacer()
                    Text(Format.clock(session.remaining(at: model.now))).scaledFont(size: 22, weight: .light, relativeTo: .title2, maxScale: 1.6).monospacedDigit().foregroundStyle(Palette.ink)
                }
                .padding(Space.m)
                .background(RoundedRectangle(cornerRadius: Radius.l, style: .continuous).fill(Palette.forestSurface))
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L("offline.active.a11y", Format.duration(seconds: session.remaining(at: model.now))))
    }
}

struct ResumeBanner: View {
    let title: String
    let progress: Double
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.m) {
                ProgressArc(progress: progress).frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Eyebrow(L("today.resume.eyebrow"))
                    Text(title).textStyle(.headline).foregroundStyle(Palette.ink)
                }
                Spacer()
                Image(systemName: "play.fill").foregroundStyle(Palette.accent)
            }
            .padding(Space.m)
            .background(RoundedRectangle(cornerRadius: Radius.l, style: .continuous).strokeBorder(Palette.hairlineStrong, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Rituals today

struct RitualsToday: View {
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router

    var body: some View {
        let rituals = model.activeRituals.filter { $0.isActive && model.ritualStatus($0) != .notScheduled }
        if !rituals.isEmpty {
            VStack(alignment: .leading, spacing: Space.s) {
                SectionHeader(eyebrow: L("rituals.eyebrow"), title: L("today.rituals.title"), trailing: L("common.all")) { router.tab = .evolution }
                VStack(spacing: 0) {
                    ForEach(rituals) { ritual in
                        RitualCheckRow(ritual: ritual)
                        if ritual.id != rituals.last?.id { Rule() }
                    }
                }
            }
        }
    }
}

struct RitualCheckRow: View {
    let ritual: Ritual
    @Environment(AppModel.self) private var model

    var body: some View {
        let status = model.ritualStatus(ritual)
        let week = model.ritualWeek(ritual)
        HStack(spacing: Space.m) {
            Button {
                if status == .done {
                    model.undoRitual(ritual.id)
                } else {
                    model.logRitual(ritual.id, minutes: ritual.targetMinutes)
                }
            } label: {
                ZStack {
                    Circle().strokeBorder(status == .done ? AnyShapeStyle(Color.clear) : AnyShapeStyle(Palette.hairlineStrong), lineWidth: 1.2)
                    if status == .done {
                        Circle().fill(Palette.accentFill)
                        Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Palette.onAccent)
                    } else if case .partial(let minutes) = status {
                        ProgressArc(progress: Double(minutes) / Double(ritual.targetMinutes), lineWidth: 2)
                    }
                }
                .frame(width: 28, height: 28)
                .frame(width: minimumTapTarget, height: minimumTapTarget)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(status == .done ? L("ritual.a11y.undo", ritual.title) : L("ritual.a11y.complete", ritual.title))

            VStack(alignment: .leading, spacing: 2) {
                Text(ritual.title).textStyle(.body).foregroundStyle(status == .done ? Palette.inkSecondary : Palette.ink)
                Text("\(Format.duration(minutes: ritual.targetMinutes)) · \(L("ritual.week", week.completedDays, week.targetDays))")
                    .textStyle(.caption).foregroundStyle(Palette.inkTertiary)
            }
            Spacer()
            Circle().fill(ritual.dimension.hue).frame(width: 6, height: 6).accessibilityHidden(true)
        }
        .padding(.vertical, Space.xxs)
    }
}

// MARK: - Program

struct ProgramTodayRow: View {
    let program: TransformationProgram
    let enrollment: ProgramEnrollment
    let day: ProgramDay
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router

    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            HStack {
                Eyebrow(L("program.dayOf", day.index, program.durationDays))
                Spacer()
                Text(program.title.text).textStyle(.caption).foregroundStyle(Palette.inkSecondary)
            }
            Text(day.title.text).textStyle(.title).foregroundStyle(Palette.ink)
            ProgressLine(progress: ProgramEngine.progress(program, enrollment: enrollment))
            if day.isRestDay {
                Text(L("program.restDay")).textStyle(.callout).foregroundStyle(Palette.inkSecondary)
                Button(L("program.restDay.done")) { model.completeRestDay() }.buttonStyle(ExButtonStyle(.secondary, fullWidth: false))
            } else {
                ForEach(day.activityIds, id: \.self) { id in
                    if let activity = model.library.activity(id) {
                        let done = model.state.activitySessions.contains { $0.activityId == id && $0.startedAt >= (enrollment.lastActivityAt ?? enrollment.startedAt) && $0.completionRatio >= 0.6 }
                        Button { router.startActivity(activity, model: model) } label: {
                            HStack {
                                Image(systemName: done ? "checkmark.circle.fill" : "play.circle").foregroundStyle(Palette.accent)
                                Text(activity.title.text).textStyle(.body).foregroundStyle(Palette.ink)
                                Spacer()
                                Text(Format.duration(minutes: activity.minutes)).textStyle(.caption).foregroundStyle(Palette.inkTertiary)
                            }
                            .frame(minHeight: minimumTapTarget)
                        }
                        .buttonStyle(.plain)
                    }
                }
                if let minutes = day.offlineMinutes {
                    Button { router.route = .offlineSetup(.custom, activity: nil, minutes: minutes) } label: {
                        HStack {
                            Image(systemName: "moon.circle").foregroundStyle(Palette.accent)
                            Text(L("program.offlineTarget", Format.duration(minutes: minutes))).textStyle(.body).foregroundStyle(Palette.ink)
                            Spacer()
                        }
                        .frame(minHeight: minimumTapTarget)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(Space.l)
        .background(RoundedRectangle(cornerRadius: Radius.l, style: .continuous).strokeBorder(Palette.hairline, lineWidth: 1))
    }
}

// MARK: - Week glance

struct WeekGlance: View {
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router

    var body: some View {
        let week = model.weekBank
        let today = model.todayBank
        Button { router.tab = .evolution } label: {
            VStack(alignment: .leading, spacing: Space.m) {
                Eyebrow(L("today.week.eyebrow"))
                HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
                    Numeral(Format.hours(week.totalMinutes), size: 48)
                    Text(L("today.week.hoursInvested")).textStyle(.callout).foregroundStyle(Palette.inkSecondary)
                }
                .foregroundStyle(Palette.ink)
                TimeRibbon(marks: ribbonMarks(today), nowFraction: dayFraction(model.now))
                    .frame(height: 22)
                HStack {
                    Text("00").textStyle(.caption)
                    Spacer(); Text("12").textStyle(.caption)
                    Spacer(); Text("24").textStyle(.caption)
                }
                .foregroundStyle(Palette.inkTertiary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    func ribbonMarks(_ summary: TimeBankSummary) -> [TimeRibbon.Mark] {
        let window = summary.window
        return model.state.intervals.compactMap { record in
            guard let clipped = IntervalMath.clip(record.interval, to: window) else { return nil }
            let total = window.duration
            return TimeRibbon.Mark(start: clipped.start.timeIntervalSince(window.start) / total, end: clipped.end.timeIntervalSince(window.start) / total, bucket: TimeBankBucket(record: record), withOffline: record.withOffline)
        }
    }

    func dayFraction(_ date: Date) -> Double {
        let interval = DayKey(date).interval()
        return date.timeIntervalSince(interval.start) / interval.duration
    }
}
