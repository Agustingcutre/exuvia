// ExuviaSnapshots — developer tool for visual audits without a simulator.
//
// Renders EXUVIA screens to PNG with SwiftUI's ImageRenderer on macOS at an
// iPhone 15/16 logical size (393×852 pt). Output is an approximation of iOS:
// fonts and layout are SwiftUI's, but native controls (Form, Toggle, system
// sheets) are not drawn, and there is no real safe area or status bar.
// It never replaces checking on a simulator or device.
//
// The data shown comes from `DemoData` below: a clearly fictional fixture used
// only here. It is never compiled into the app.
//
// Usage: scripts/swiftpm.sh run ExuviaSnapshots [outputDir] [--only name] [--quick] [--type-size large|xxxl|ax1…ax5]

#if os(macOS)
// Requires a debug build (`@testable import`).

import Foundation
import SwiftUI
import AppKit
@testable import ExuviaCore
@testable import ExuviaDesign
@testable import ExuviaFeatures

// MARK: - Demo fixture (snapshots only)

@MainActor
enum DemoData {
    static var calendar: Calendar = {
        // Device time zone, so times formatted by the app (which uses the
        // current time zone) match the fixture.
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        c.firstWeekday = 2
        return c
    }()

    /// Wednesday 16 Dec 2026, 18:40 local.
    static var now: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 18, minute: 40))! }
    static let socialLimit = UUID(uuidString: "0000A001-0000-4000-8000-000000000001")!
    static let videoLimit = UUID(uuidString: "0000A001-0000-4000-8000-000000000002")!

    static func at(daysAgo: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        let day = calendar.date(byAdding: .day, value: -daysAgo, to: now)!
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)!
    }

    static func draft() -> OnboardingDraft {
        var d = OnboardingDraft()
        d.dailyScreenMinutes = 270
        d.targetScreenMinutes = 150
        d.goals = [.lessPhone, .flexibility, .readMore]
        d.level = .beginner
        d.dailySelfMinutes = 30
        d.seed = 20261216 // fixed so snapshots are comparable between runs
        d.equipment = [.none, .mat]
        d.preferredCategories = [.mobility, .yoga, .outdoor]
        d.seed = 0x5EED_E0C5
        return d
    }

    /// A user ~12 days in: some OFFLINE, some sessions, rituals, a program.
    static func state(library: ContentLibrary, activeOffline: Bool = false) -> AppState {
        var s = AppState()
        let start = at(daysAgo: 12, 9)
        s.profile = UserProfile(createdAt: start, evolutionSeed: 0x5EED_E0C5)
        s.onboarding = OnboardingState(completedAt: start, lastStage: .firstAction)
        s.preferences.goals = [PersonalGoal(kind: .lessPhone), PersonalGoal(kind: .flexibility), PersonalGoal(kind: .readMore)]
        s.preferences.dailySelfMinutes = 30
        s.preferences.activity.equipment = [.none, .mat]
        s.preferences.activity.preferredCategories = [.mobility, .yoga, .outdoor]
        s.screenTime = ScreenTimeReference(declaredDailyMinutes: 270, targetDailyMinutes: 150, source: .declared, updatedAt: start)
        s.screenTimeCheckIns = [ScreenTimeCheckIn(dailyMinutes: 225, at: at(daysAgo: 2, 21))]
        s.screenTimePermission = .approved
        s.rituals = RitualEngine.starterRituals(for: [.lessPhone, .flexibility, .readMore], language: L10n.language, now: start)

        if let program = library.program("seven-days-offline") {
            ProgressLedger.enroll(program, in: &s, now: at(daysAgo: 4, 8))
        }

        // (daysAgo, hour, activityId?, offline mode?, minutes)
        let plan: [(Int, Int, String?, OfflineModeKind?, Int)] = [
            (11, 19, "morning-mobility-5", nil, 5),
            (10, 21, nil, .sleep, 45),
            (9, 8, "mindful-pause-5", nil, 5),
            (8, 18, nil, .nature, 60),
            (7, 20, "evening-mobility-15", .body, 15),
            (5, 9, "desk-reset-10", nil, 10),
            (4, 19, nil, .social, 90),
            (3, 7, "morning-mobility-5", nil, 5),
            (3, 21, nil, .create, 40),
            (2, 18, "gentle-yoga-10", .body, 10),
            (1, 20, nil, .focus, 50),
            (0, 8, "mindful-pause-5", nil, 5),
        ]
        for (daysAgo, hour, activityId, mode, minutes) in plan {
            let t = at(daysAgo: daysAgo, hour)
            var offlineId: UUID?
            if let mode {
                let total = activityId == nil ? minutes : minutes + 10
                var session = try! OfflineEngine.start(mode: mode, intention: "", plannedSeconds: total * 60, restriction: .enforced, at: t)
                offlineId = session.id
                _ = ProgressLedger.startOffline(session, in: &s)
                session = OfflineEngine.finish(session, at: t.addingTimeInterval(Double(total * 60)))
                _ = ProgressLedger.recordOfflineEnd(session, in: &s, library: library, now: session.endedAt!, calendar: calendar)
            }
            if let activityId, let activity = library.activity(activityId) {
                let begin = t.addingTimeInterval(120)
                let record = ActivitySession(id: UUID(), activityId: activityId, activityVersion: activity.version, category: activity.category, startedAt: begin, endedAt: begin.addingTimeInterval(Double(minutes * 60)), status: .completed, activeSeconds: minutes * 60, completedSegments: 12, totalSegments: 12, completions: [], offlineSessionId: offlineId, reflection: nil, perceivedEffort: 5)
                _ = ProgressLedger.recordActivity(record, in: &s, library: library, now: record.endedAt ?? begin, calendar: calendar)
            }
        }
        if let reading = s.rituals.first(where: { $0.dimension == .mind || $0.dimension == .life }) {
            for d in [6, 4, 2, 1] {
                _ = ProgressLedger.logRitual(reading.id, minutes: 20, on: DayKey(at(daysAgo: d, 22), calendar: calendar), in: &s, library: library, now: at(daysAgo: d, 22), calendar: calendar)
            }
        }
        // Fixture: Apple Health connected with a usual week of sleep (snapshots only).
        s.wellness.connections = [WearableConnection(provider: .appleHealth, connectedAt: now.addingTimeInterval(-8 * 86400), lastSyncAt: now.addingTimeInterval(-38 * 60))]
        s.wellness.metrics = (0...7).map { d -> HealthMetric in
            let end = calendar.date(byAdding: .day, value: -d, to: calendar.date(bySettingHour: 7, minute: 10, second: 0, of: now)!)!
            let hours = d == 0 ? 6.75 : 7.4
            return HealthMetric(kind: .sleepDuration, value: hours * 3600, start: end.addingTimeInterval(-hours * 3600), end: end, provider: .appleHealth, sourceName: "Apple Watch", fetchedAt: now.addingTimeInterval(-38 * 60))
        }
        let es = L10n.language == "es"
        s.restrictionSchedules = [
            RestrictionSchedule(name: es ? "Noche sin pantalla" : "Screen-free nights", mode: .sleep, weekdays: Set(1...7), start: ClockTime(hour: 22, minute: 30), end: ClockTime(hour: 7, minute: 0), createdAt: now.addingTimeInterval(-9 * 86400)),
            RestrictionSchedule(name: es ? "Trabajo profundo" : "Deep work", mode: .focus, weekdays: [2, 3, 4, 5, 6], start: ClockTime(hour: 9, minute: 0), end: ClockTime(hour: 11, minute: 30), createdAt: now.addingTimeInterval(-5 * 86400)),
        ]
        // Daily limits: one reached this afternoon, one still counting (snapshots only).
        s.usageLimits = [
            AppUsageLimit(id: DemoData.socialLimit, name: es ? "Redes sociales" : "Social apps", minutesPerDay: 30, createdAt: now.addingTimeInterval(-6 * 86400)),
            AppUsageLimit(id: DemoData.videoLimit, name: es ? "Vídeo" : "Video", minutesPerDay: 45, createdAt: now.addingTimeInterval(-3 * 86400)),
        ]
        if activeOffline {
            let session = try! OfflineEngine.start(mode: .nature, intention: L10n.language == "es" ? "Caminar hasta el río" : "Walk to the river", plannedSeconds: 60 * 60, restriction: .enforced, at: now.addingTimeInterval(-23 * 60 - 14))
            _ = ProgressLedger.startOffline(session, in: &s)
        }
        // Today's plan, proposed at 07:30; the morning moment was done at 08:02 (snapshots only).
        let morning = at(daysAgo: 0, 7, 30)
        var dayPlan = DailyPlanEngine.propose(from: library, context: RecommendationContext(availableMinutes: 30, preferences: s.preferences, recentSessions: s.activitySessions.filter { $0.startedAt < morning }, now: morning, calendar: calendar))
        if let index = dayPlan.slots.firstIndex(where: { $0.part == .morning }) { dayPlan.slots[index].item = .activity("mindful-pause-5") }
        for index in dayPlan.slots.indices where dayPlan.slots[index].part != .morning && dayPlan.slots[index].activityId == "mindful-pause-5" {
            dayPlan.slots[index].item = .activity("evening-reflection-10")
        }
        s.dailyPlans = [dayPlan]
        s.lastSeenStage = ProgressLedger.evolution(of: s, now: now, calendar: calendar).stage
        return s
    }

    /// Thursday 17 Dec, 07:40: a fresh day with the whole plan ahead.
    static var nextMorning: Date { calendar.date(byAdding: .day, value: 1, to: at(daysAgo: 0, 7, 40))! }

    static func model(library: ContentLibrary, onboarded: Bool = true, activeOffline: Bool = false, clock: Date? = nil) -> AppModel {
        let state = onboarded ? self.state(library: library, activeOffline: activeOffline) : AppState()
        return AppModel(state: state, library: library, persistence: InMemoryStore(state), clock: ManualClock(clock ?? now), restrictions: SnapshotRestrictions(socialReachedAt: now.addingTimeInterval(-3 * 3600 - 20 * 60)), analytics: NoopAnalytics(), haptics: SilentHaptics(), calendar: calendar)
    }
}

/// Reports "approved, apps selected" so screens show the enforced path. Snapshots only.
final class SnapshotRestrictions: RestrictionController, @unchecked Sendable {
    func currentAuthorization() -> ScreenTimePermissionState { .approved }
    func requestAuthorization() async -> ScreenTimePermissionState { .approved }
    var hasSelection: Bool { true }
    func applyRestrictions(_ reason: RestrictionReason, until end: Date) async -> RestrictionState { .enforced }
    func removeRestrictions(_ reason: RestrictionReason) async {}
    func syncSchedules(_ schedules: [RestrictionSchedule]) async -> RestrictionState { .enforced }
    func reconcile(expected: [RestrictionReason: Date]) async {}
    func resetAll() async {}
    var canPickApps: Bool { true }
    func limitSelectionCount(_ id: UUID) -> Int { id == DemoData.socialLimit ? 4 : id == DemoData.videoLimit ? 2 : 0 }
    let socialReachedAt: Date
    init(socialReachedAt: Date) { self.socialReachedAt = socialReachedAt }
    func limitReachedAt(_ id: UUID) -> Date? { id == DemoData.socialLimit ? socialReachedAt : nil }
    func syncLimits(_ limits: [AppUsageLimit]) async -> RestrictionState { .enforced }
}

final class SilentHaptics: Haptics {
    var isEnabled = false
    func play(_ kind: HapticKind) {}
}

// MARK: - Rendering

struct Shot {
    let name: String
    let height: CGFloat
    let tabBar: MainTab?
    let build: @MainActor (AppModel, Router) -> AnyView
}

@MainActor
func render(_ shot: Shot, model: AppModel, router: Router, scheme: ColorScheme, typeSize: DynamicTypeSize = .large, to url: URL) -> Bool {
    let width: CGFloat = 393
    let content = NavigationStack { shot.build(model, router) }
    let screen = ZStack(alignment: .bottom) {
        content
            .safeAreaPadding(.top, 54) // status bar / Dynamic Island area
            .frame(width: width, height: shot.height, alignment: .top)
            .clipped()
        if let tab = shot.tabBar {
            ExTabBar(selection: .constant(tab), offlineActive: model.activeOffline != nil)
                .padding(.bottom, 20)
                .background(Rectangle().fill(Palette.background).opacity(0.96))
        }
    }
    .frame(width: width, height: shot.height)
    .background(Rectangle().fill(Palette.background))
    .environment(model)
    .environment(router)
    .environment(\.exStaticRendering, true)
    .environment(\.colorScheme, scheme)
    .environment(\.locale, L10n.locale)
    .environment(\.dynamicTypeSize, typeSize)

    let renderer = ImageRenderer(content: screen)
    renderer.scale = 2
    guard let cg = renderer.cgImage else { return false }
    let rep = NSBitmapImageRep(cgImage: cg)
    guard let png = rep.representation(using: .png, properties: [:]) else { return false }
    do { try png.write(to: url); return true } catch { return false }
}

@MainActor
func shots(library: ContentLibrary) -> [Shot] {
    let phone: CGFloat = 852
    var list: [Shot] = []
    func add(_ name: String, height: CGFloat = phone, tab: MainTab? = nil, _ build: @escaping @MainActor (AppModel, Router) -> some View) {
        list.append(Shot(name: name, height: height, tabBar: tab) { m, r in AnyView(build(m, r)) })
    }

    add("00-splash") { _, _ in SplashView() }
    for stage in OnboardingStage.allCases {
        add(String(format: "01-onboarding-%d-%@", stage.rawValue + 1, String(describing: stage))) { _, _ in
            OnboardingFlow(stage: stage, draft: DemoData.draft())
        }
    }
    add("02-today", tab: .today) { _, _ in TodayView() }
    add("02-today-full", height: 2200, tab: .today) { _, _ in TodayView() }
    add("02-today-plan", height: 1100) { m, _ in
        ExScrollView {
            DailyPlanCard(expanded: m.todayPlan?.slots.first { $0.part == .afternoon }?.id)
                .padding(.horizontal, Space.margin)
        }
        .exScreenBackground()
    }
    add("03-activities", tab: .activities) { _, _ in ActivitiesView() }
    add("03-activities-full", height: 2600, tab: .activities) { _, _ in ActivitiesView() }
    if let activity = library.activity("morning-mobility-5") {
        add("04-activity-detail") { _, _ in ActivityDetailView(activity: activity) }
        add("04-activity-detail-full", height: 2000) { _, _ in ActivityDetailView(activity: activity) }
    }
    if let collection = library.collections.first {
        add("04-collection") { _, _ in CollectionDetailView(collection: collection) }
    }
    add("04-generator") { _, _ in SessionGeneratorView() }
    add("04-filters") { _, _ in FilterSheet(filter: .constant(ActivityFilter())) }
    if let activity = library.activity("morning-mobility-5") {
        add("05-player-exercise") { m, _ in PlayerView(player: demoPlayer(activity, model: m, advance: 1, seconds: 12)) }

        add("05-player-complete") { m, _ in PlayerView(player: demoPlayer(activity, model: m, finish: true)) }
    }
    if let training = library.activity("bodyweight-activation-10") {
        add("05-player-rest") { m, _ in PlayerView(player: demoPlayer(training, model: m, seconds: 9, restFirst: true)) }
    }
    add("06-offline-home", tab: .offline) { _, _ in OfflineHomeView() }
    add("06-offline-home-full", height: 2450, tab: .offline) { _, _ in OfflineHomeView() }
    add("06-offline-limit-editor") { m, _ in NavigationStack { LimitEditor(limit: m.state.usageLimits[0], isNew: false) } }
    add("06-offline-schedule-editor") { m, _ in NavigationStack { ScheduleEditor(schedule: m.state.restrictionSchedules[0], isNew: false) } }
    add("06-offline-setup") { _, _ in OfflineSetupView(initialMode: .nature, pairedActivity: nil) }
    add("07-offline-active") { m, _ in OfflineActiveView() }
    if let session = DemoData.state(library: library).offlineSessions.last {
        add("07-offline-complete") { _, _ in OfflineCompleteView(session: session) }
    }
    add("08-evolution", tab: .evolution) { _, _ in EvolutionView() }
    add("08-evolution-full", height: 3400, tab: .evolution) { _, _ in EvolutionView() }
    add("08-contemplation") { _, _ in ContemplationView() }
    if let program = library.program("seven-days-offline") {
        add("09-program-detail", height: 1500) { _, _ in ProgramDetailView(program: program) }
    }
    add("09-moment-stage") { _, _ in MomentView(moment: .stageReached(.awakening)) }
    add("10-share-card") { m, _ in
        ReportCard(snapshot: m.reportSnapshot(.week), staticOrganism: true)
            .frame(width: 360, height: 640)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .padding(.top, 40)
    }
    add("11-paywall", height: 1200) { _, _ in PaywallView(source: "snapshot") }
    return list
}

@MainActor
func demoPlayer(_ activity: GuidedActivity, model: AppModel, advance: Int = 0, seconds: Double = 0, restFirst: Bool = false, finish: Bool = false) -> PlayerModel {
    let plan = model.plan(for: activity)!
    var state = GuidedSessionState(plan: plan)
    var t = DemoData.now.addingTimeInterval(-900)
    _ = state.handle(.start, at: t)
    t = t.addingTimeInterval(Double(SessionPlanBuilder.countdownSeconds) + 0.1)
    _ = state.handle(.tick, at: t)
    if finish {
        while !state.phase.isTerminal {
            t = t.addingTimeInterval(Double(state.currentSegment?.seconds ?? 30))
            _ = state.handle(.completeSegment, at: t)
        }
    } else if restFirst {
        while let s = state.currentSegment, s.kind != .rest, !state.phase.isTerminal {
            t = t.addingTimeInterval(Double(max(s.seconds, 20)))
            _ = state.handle(.completeSegment, at: t)
        }
        t = t.addingTimeInterval(seconds)
        _ = state.handle(.tick, at: t)
    } else {
        for _ in 0..<advance {
            t = t.addingTimeInterval(Double(state.currentSegment?.seconds ?? 30))
            _ = state.handle(.completeSegment, at: t)
            if state.phase == .transitioning { t = t.addingTimeInterval(Double(SessionPlanBuilder.transitionSeconds) + 0.1); _ = state.handle(.tick, at: t) }
        }
        t = t.addingTimeInterval(seconds)
        _ = state.handle(.tick, at: t)
    }
    let player = PlayerModel(activity: activity, plan: plan, app: model, resume: state)
    player.syncForSnapshot(now: t)
    if finish, let record = state.makeSessionRecord(at: t) { player.setFinishedForSnapshot(record) }
    return player
}

// MARK: - Main

@MainActor
func main() {
    var args = Array(CommandLine.arguments.dropFirst())
    var only: String?
    var quick = false
    if let i = args.firstIndex(of: "--only"), i + 1 < args.count { only = args[i + 1]; args.removeSubrange(i...(i + 1)) }
    if let i = args.firstIndex(of: "--quick") { quick = true; args.remove(at: i) }
    var typeSize = DynamicTypeSize.large
    var typeSuffix = ""
    if let i = args.firstIndex(of: "--type-size"), i + 1 < args.count {
        let sizes: [String: DynamicTypeSize] = ["large": .large, "xxxl": .xxxLarge, "ax1": .accessibility1, "ax2": .accessibility2,
                                               "ax3": .accessibility3, "ax4": .accessibility4, "ax5": .accessibility5]
        guard let size = sizes[args[i + 1]] else { print("unknown --type-size \(args[i + 1])"); exit(2) }
        typeSize = size
        typeSuffix = size == .large ? "" : "-\(args[i + 1])"
        args.removeSubrange(i...(i + 1))
    }
    let out = URL(fileURLWithPath: args.first ?? "snapshots-tmp", isDirectory: true)
    try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

    let library: ContentLibrary
    do { library = try ContentLibrary.bundled() } catch { print("content invalid: \(error)"); exit(1) }

    // Brand assets
    func export(_ view: some View, _ name: String, scale: CGFloat = 1, opaque: Bool = true) {
        let r = ImageRenderer(content: view.environment(\.colorScheme, .dark))
        r.scale = scale
        r.isOpaque = opaque
        if let cg = r.cgImage, let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]) {
            try? png.write(to: out.appendingPathComponent(name))
        }
    }
    export(AppIconArtwork().frame(width: 1024, height: 1024), "AppIcon-1024.png")
    // Transparent marks for the shield extension and the launch screen (@3x of 60 pt / 84 pt).
    export(ExuviaMark(lineColor: Palette.bone, seedColor: Palette.growth).frame(width: 60, height: 60), "ShieldMark@3x.png", scale: 3, opaque: false)
    export(ExuviaMark(lineColor: Palette.bone, seedColor: Palette.growth).frame(width: 84, height: 84), "LaunchMark@3x.png", scale: 3, opaque: false)

    let variants: [(String, ColorScheme)] = quick ? [("en", .dark)] : [("en", .dark), ("es", .dark), ("en", .light), ("es", .light)]
    var count = 0, failures = 0
    for (lang, scheme) in variants {
        L10n.language = lang
        let dir = out.appendingPathComponent("\(lang)-\(scheme == .dark ? "dark" : "light")\(typeSuffix)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for shot in shots(library: library) where only == nil || shot.name.contains(only!) {
            let model = DemoData.model(library: library, onboarded: !shot.name.hasPrefix("01-"), activeOffline: shot.name.hasPrefix("07-offline-active") || shot.name.contains("player"), clock: shot.name == "02-today-plan" ? DemoData.nextMorning : nil)
            let router = Router()
            if render(shot, model: model, router: router, scheme: scheme, typeSize: typeSize, to: dir.appendingPathComponent(shot.name + ".png")) { count += 1 } else { failures += 1; print("failed: \(shot.name)") }
        }
    }
    print("Rendered \(count) screens to \(out.path) (\(failures) failures)")
    exit(failures == 0 ? 0 : 1)
}

MainActor.assumeIsolated { main() }

#else
// ImageRenderer + AppKit export only exist here on macOS; on iOS the target builds as a no-op
// so `xcodebuild -scheme ExuviaKit-Package` works for an iOS destination.
print("ExuviaSnapshots runs on macOS only.")
#endif
