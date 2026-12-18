import Foundation
import SwiftUI
import Observation
import ExuviaCore
import ExuviaDesign

/// A moment worth marking (shown once, calmly).
public enum Moment: Identifiable, Equatable {
    case stageReached(EvolutionStage)
    case programCompleted(String)
    public var id: String {
        switch self {
        case .stageReached(let s): return "stage-\(s.rawValue)"
        case .programCompleted(let p): return "program-\(p)"
        }
    }
}

public enum AppearancePreference: String, CaseIterable, Codable {
    case dark, light, system
}

/// The app's single observable store. Views read derived values from here and
/// call intent methods; every progress mutation goes through `ProgressLedger`.
@MainActor
@Observable
public final class AppModel {
    public private(set) var state: AppState
    public let library: ContentLibrary
    public var moment: Moment?
    public var lastError: String?
    public var appearance: AppearancePreference {
        didSet { UserDefaults.standard.set(appearance.rawValue, forKey: "exuvia.appearance") }
    }

    @ObservationIgnored let persistence: PersistenceStore
    @ObservationIgnored let clock: Clock
    @ObservationIgnored public let restrictions: RestrictionController
    @ObservationIgnored let analytics: AnalyticsSink
    @ObservationIgnored let haptics: Haptics
    @ObservationIgnored let voice: VoiceGuide
    @ObservationIgnored let notifications: NotificationService?
    @ObservationIgnored public let storeService: StoreService?
    @ObservationIgnored let wellnessProviders: [WellnessProvider]
    @ObservationIgnored var calendar: Calendar
    /// True while a wearable sync is running (drives a quiet indicator).
    public private(set) var isSyncingWellness = false

    public init(state: AppState, library: ContentLibrary, persistence: PersistenceStore, clock: Clock = SystemClock(), restrictions: RestrictionController = UnavailableRestrictionController(), analytics: AnalyticsSink = NoopAnalytics(), haptics: Haptics? = nil, voice: VoiceGuide? = nil, notifications: NotificationService? = nil, storeService: StoreService? = nil, wellnessProviders: [WellnessProvider] = [], calendar: Calendar = .current) {
        self.wellnessProviders = wellnessProviders
        self.state = state
        self.library = library
        self.persistence = persistence
        self.clock = clock
        self.restrictions = restrictions
        self.analytics = analytics
        self.haptics = haptics ?? SystemHaptics()
        self.voice = voice ?? VoiceGuide()
        self.notifications = notifications
        self.storeService = storeService
        self.calendar = calendar
        self.appearance = AppearancePreference(rawValue: UserDefaults.standard.string(forKey: "exuvia.appearance") ?? "") ?? .dark
        self.haptics.isEnabled = state.preferences.haptics
        self.voice.isEnabled = state.preferences.voiceGuidance
        storeService?.onEntitlementChange = { [weak self] entitlement in
            self?.applyEntitlement(entitlement)
        }
    }

    /// Production wiring.
    public static func live() -> AppModel {
        let persistence = FileStore(directory: SharedContainer.directory())
        var loadError: String?
        let state: AppState
        do {
            state = try persistence.load() ?? AppState()
        } catch {
            loadError = String(describing: error)
            state = AppState()
        }
        let library: ContentLibrary
        do {
            library = try ContentLibrary.bundled()
        } catch {
            fatalError("Bundled content is invalid: \(error)") // caught by unit tests before shipping
        }
        let consentBox = ConsentBox()
        let analytics = ConsentingAnalytics(sink: ConsoleAnalytics(), consent: { consentBox.value })
        let model = AppModel(state: state, library: library, persistence: persistence, restrictions: RestrictionControllerFactory.make(), analytics: analytics, notifications: NotificationService(), storeService: StoreService(), wellnessProviders: WellnessProviderFactory.make())
        consentBox.value = state.preferences.analyticsConsent
        model.consentBox = consentBox
        model.lastError = loadError
        return model
    }

    @ObservationIgnored var consentBox: ConsentBox?

    public var now: Date { clock.now }
    public var today: DayKey { DayKey(now, calendar: calendar) }
    public var isPlus: Bool { state.isPlus(at: now) }

    // MARK: Lifecycle

    public func onLaunch() async {
        storeService?.start()
        await reconcile()
        if !state.restrictionSchedules.isEmpty { _ = await restrictions.syncSchedules(state.restrictionSchedules) }
        if !state.usageLimits.isEmpty { _ = await restrictions.syncLimits(state.usageLimits) }
        await syncWellness()
    }

    /// Called on launch and whenever the app returns to the foreground.
    public func reconcile() async {
        // OFFLINE: finish elapsed sessions, detect revoked authorization.
        let authorization = restrictions.currentAuthorization()
        if state.screenTimePermission != authorization && authorization != .unavailable {
            mutate { $0.screenTimePermission = authorization; return [] }
        }
        if let active = state.activeOfflineSession {
            switch OfflineEngine.reconcile(active, now: now, authorization: authorization) {
            case .finished(let finished):
                await restrictions.removeRestrictions(.session(finished.id))
                mutate { ProgressLedger.recordOfflineEnd(finished, in: &$0, library: library, now: now, calendar: calendar) }
            case .stillRunning(let running):
                mutate { ProgressLedger.updateOffline(running, in: &$0); return [] }
            case .unchanged: break
            }
        }
        // Guided sessions: catch up or mark as interrupted.
        if let guided = state.inProgressGuidedSession {
            let reconciled = GuidedSessionRecovery.reconcile(guided, now: now)
            if reconciled.phase.isTerminal {
                if let record = reconciled.makeSessionRecord(at: now) {
                    mutate { ProgressLedger.recordActivity(record, in: &$0, library: library, now: now, calendar: calendar) }
                }
                mutate { $0.inProgressGuidedSession = nil; return [] }
            } else {
                mutate { $0.inProgressGuidedSession = reconciled; return [] }
            }
        }
        // An automatic OFFLINE session lives only as long as its activity (§13.10).
        if let active = state.activeOfflineSession, active.origin == .activity,
           active.linkedActivitySessionId != state.inProgressGuidedSession?.sessionId,
           now.timeIntervalSince(active.startedAt) > 10 {
            await endOffline()
        }
        // Recovery: no shield may outlive its reason (abandoned sessions,
        // crashes, restarts, deleted schedules, revoked permission).
        await restrictions.reconcile(expected: expectedRestrictions)
    }

    var expectedRestrictions: [RestrictionReason: Date] {
        RestrictionEngine.expected(sessions: state.offlineSessions, schedules: state.restrictionSchedules, limits: state.usageLimits, limitReachedAt: limitReachedAt, authorization: restrictions.currentAuthorization(), now: now, calendar: calendar)
    }

    var limitReachedAt: [UUID: Date] {
        Dictionary(uniqueKeysWithValues: state.usageLimits.compactMap { l in restrictions.limitReachedAt(l.id).map { (l.id, $0) } })
    }

    // MARK: Mutation plumbing

    func mutate(_ body: (inout AppState) -> [DomainEvent]) {
        var copy = state
        let events = body(&copy)
        state = copy
        persist()
        handle(events)
    }

    private func persist() {
        do { try persistence.save(state) } catch { lastError = String(describing: error) }
    }

    private func handle(_ events: [DomainEvent]) {
        for event in events {
            event.analytics.forEach(analytics.track)
            switch event {
            case .evolutionStageChanged(_, let to):
                moment = .stageReached(to)
                haptics.play(.success)
            case .programCompleted(let id):
                moment = .programCompleted(id)
            case .ritualCompleted(_, let partial):
                if !partial { haptics.play(.soft) }
            default: break
            }
        }
    }

    func track(_ event: AnalyticsEvent) { analytics.track(event) }

    // MARK: Onboarding

    public func trackOnboardingStarted() { analytics.track(.onboardingStarted) }

    public func completeOnboarding(_ draft: OnboardingDraft) {
        mutate { s in
            let now = self.now
            if s.profile == nil { s.profile = UserProfile(createdAt: now, evolutionSeed: draft.seed) }
            s.screenTime = ScreenTimeReference(declaredDailyMinutes: draft.dailyScreenMinutes, targetDailyMinutes: draft.targetScreenMinutes, source: .declared, updatedAt: now)
            s.preferences.goals = draft.goals.sorted { $0.rawValue < $1.rawValue }.map { PersonalGoal(kind: $0) }
            s.preferences.activity = ActivityPreference(level: draft.level, typicalMinutes: draft.dailySelfMinutes, equipment: draft.equipment.union([.none]), preferredCategories: draft.preferredCategories, intensity: draft.intensity, limitations: draft.limitations)
            s.preferences.dailySelfMinutes = draft.dailySelfMinutes
            s.preferences.notifications.enabled = draft.remindersEnabled
            s.preferences.notifications.dailyReminderMinute = draft.reminderMinute
            if s.rituals.isEmpty {
                s.rituals = RitualEngine.starterRituals(for: draft.goals, language: L10n.language, now: now)
            }
            s.onboarding = OnboardingState(completedAt: now, lastStage: .firstAction)
            return []
        }
        analytics.track(.onboardingCompleted)
        if draft.remindersEnabled { scheduleDailyReminder() }
    }

    // MARK: Permissions

    public func requestScreenTimeAuthorization() async -> ScreenTimePermissionState {
        let result = await restrictions.requestAuthorization()
        mutate { $0.screenTimePermission = result; return [] }
        if result == .approved { analytics.track(.permissionGranted("screen_time")) }
        return result
    }

    public func requestNotificationAuthorization() async -> Bool {
        guard let notifications else { return false }
        let granted = await notifications.requestAuthorization()
        if granted { analytics.track(.permissionGranted("notifications")) }
        return granted
    }

    // MARK: OFFLINE

    public var activeOffline: OfflineSession? { state.activeOfflineSession }

    @discardableResult
    public func startOffline(mode: OfflineModeKind, intention: String, minutes: Int) async -> OfflineSession? {
        await startOffline(mode: mode, intention: intention, seconds: minutes * 60, origin: .manual, linkedActivity: nil)
    }

    private func startOffline(mode: OfflineModeKind, intention: String, seconds: Int, origin: OfflineSessionOrigin, linkedActivity: UUID?) async -> OfflineSession? {
        guard state.activeOfflineSession == nil else { return state.activeOfflineSession }
        let id = UUID()
        let start = now
        let end = start.addingTimeInterval(Double(seconds))
        let restriction = await restrictions.applyRestrictions(.session(id), until: end)
        do {
            let session = try OfflineEngine.start(mode: mode, intention: intention, plannedSeconds: seconds, restriction: restriction, at: start, id: id, origin: origin, linkedActivitySessionId: linkedActivity)
            mutate { ProgressLedger.startOffline(session, in: &$0) }
            haptics.play(.success)
            if state.preferences.notifications.sessionEndAlerts {
                notifications?.scheduleOfflineEnd(sessionId: id, at: end, title: L("notification.offlineEnd.title"), body: L("notification.offlineEnd.body"))
            }
            return session
        } catch {
            await restrictions.removeRestrictions(.session(id))
            lastError = L("offline.error.duration")
            return nil
        }
    }

    /// Ends the active session (early or on time). Always safe and always free.
    @discardableResult
    public func endOffline() async -> OfflineSession? {
        guard let active = state.activeOfflineSession else { return nil }
        let finished = OfflineEngine.finish(active, at: now)
        await restrictions.removeRestrictions(.session(active.id))
        notifications?.cancelOffline(sessionId: active.id)
        mutate { ProgressLedger.recordOfflineEnd(finished, in: &$0, library: library, now: now, calendar: calendar) }
        haptics.play(.soft)
        return state.offlineSessions.first { $0.id == active.id }
    }

    // MARK: Wearables and wellness (§20, §22)

    func wellnessProvider(_ kind: WearableProviderKind) -> WellnessProvider? {
        wellnessProviders.first { $0.kind == kind && $0.isAvailable }
    }

    /// Whether this device and build can connect the provider right now.
    public func canConnect(_ kind: WearableProviderKind) -> Bool {
        kind.integration == .available && wellnessProvider(kind) != nil
    }

    public var wellnessHint: WellnessHint {
        WellnessEngine.hint(state.wellness, now: now, calendar: calendar)
    }

    public var todaysEnergy: DeclaredEnergy? {
        WellnessEngine.todaysCheckIn(state.wellness.checkIns, now: now, calendar: calendar)?.energy
    }

    /// The person's own word about today. Tapping the same value again clears it.
    public func checkInEnergy(_ energy: DeclaredEnergy?) {
        mutate { s in
            s.wellness.checkIns.removeAll { calendar.isDate($0.at, inSameDayAs: now) }
            if let energy { s.wellness.checkIns.append(EnergyCheckIn(energy: energy, at: now)) }
            s.wellness.checkIns = s.wellness.checkIns.filter { now.timeIntervalSince($0.at) < Double(WellnessEngine.retentionDays) * 86_400 }
            return []
        }
        haptics.play(.tap)
    }

    @discardableResult
    public func connectWearable(_ kind: WearableProviderKind) async -> Bool {
        guard canConnect(kind), let provider = wellnessProvider(kind) else { return false }
        guard await provider.requestAccess() else {
            lastError = L("devices.error.request")
            return false
        }
        mutate { s in
            s.wellness.connections.removeAll { $0.provider == kind }
            s.wellness.connections.append(WearableConnection(provider: kind, connectedAt: now))
            return []
        }
        analytics.track(.wearableConnected(kind))
        await syncWellness(force: true)
        return true
    }

    /// Stops reading and deletes what EXUVIA stored from the provider. System
    /// permissions (Health app) stay with the person; the UI says where to revoke them.
    public func disconnectWearable(_ kind: WearableProviderKind) {
        mutate { s in
            s.wellness.connections.removeAll { $0.provider == kind }
            s.wellness.metrics.removeAll { $0.provider == kind }
            return []
        }
    }

    public func setWritesWorkouts(_ kind: WearableProviderKind, _ on: Bool) {
        mutate { s in
            if let i = s.wellness.connections.firstIndex(where: { $0.provider == kind }) { s.wellness.connections[i].writesWorkouts = on }
            return []
        }
    }

    /// Reads the last two weeks from every connected provider (at most every 15 min unless forced).
    public func syncWellness(force: Bool = false) async {
        let due = state.wellness.connections.filter { c in
            c.status == .connected && (force || c.lastSyncAt.map { now.timeIntervalSince($0) > 15 * 60 } ?? true)
        }
        guard !due.isEmpty, !isSyncingWellness else { return }
        isSyncingWellness = true
        defer { isSyncingWellness = false }
        let since = now.addingTimeInterval(-Double(WellnessEngine.baselineDays + 1) * 86_400)
        for connection in due {
            guard let provider = wellnessProvider(connection.provider) else { continue }
            let fetchedAt = now
            do {
                let incoming = try await provider.fetch(since: since, now: fetchedAt)
                mutate { s in
                    s.wellness.metrics = WellnessEngine.merge(s.wellness.metrics, with: incoming, now: fetchedAt)
                    if let i = s.wellness.connections.firstIndex(where: { $0.provider == connection.provider }) {
                        s.wellness.connections[i].lastSyncAt = fetchedAt
                        s.wellness.connections[i].lastError = nil
                    }
                    return []
                }
            } catch {
                mutate { s in
                    if let i = s.wellness.connections.firstIndex(where: { $0.provider == connection.provider }) {
                        s.wellness.connections[i].lastError = L("devices.error.sync")
                    }
                    return []
                }
            }
        }
    }

    public func latestMetric(_ kind: HealthMetricKind) -> HealthMetric? {
        kind == .sleepDuration
            ? WellnessEngine.lastNightSleep(state.wellness.metrics, now: now)
            : state.wellness.metrics.filter { $0.kind == kind && $0.end <= now }.max { $0.end < $1.end }
    }

    // MARK: Automatic immersive mode (§13)

    public enum ImmersiveAvailability: Equatable {
        /// Activities pause the chosen apps by themselves.
        case automatic
        /// The user turned automatic mode off in settings.
        case off
        /// Screen Time is not authorized (or not available on this device).
        case needsAuthorization
        /// Authorized, but no app or category is selected yet.
        case needsSelection
    }

    public var immersiveAvailability: ImmersiveAvailability {
        guard state.preferences.automaticOfflineDuringActivities else { return .off }
        guard restrictions.currentAuthorization() == .approved else { return .needsAuthorization }
        guard restrictions.hasSelection else { return .needsSelection }
        return .automatic
    }

    /// Called when a guided activity begins. Links to an OFFLINE session already
    /// running (which keeps running afterwards) or, in automatic mode, starts
    /// one owned by the activity. Returns the linked session id, if any.
    public func beginImmersion(activity: GuidedActivity, guidedSessionId: UUID, plannedSeconds: Int) async -> UUID? {
        if let active = state.activeOfflineSession { return active.id }
        guard immersiveAvailability == .automatic else { return nil }
        let seconds = ImmersiveOfflinePolicy.plannedSeconds(forActivitySeconds: plannedSeconds)
        return await startOffline(mode: activity.suggestedOfflineMode, intention: activity.title.text, seconds: seconds, origin: .activity, linkedActivity: guidedSessionId)?.id
    }

    /// Called when a guided activity ends in any way. Ends only the OFFLINE
    /// session the activity started; a manual session or a schedule stays (§13.10–11).
    public func endImmersion(guidedSessionId: UUID) async {
        guard let active = state.activeOfflineSession, active.origin == .activity,
              active.linkedActivitySessionId == guidedSessionId else { return }
        await endOffline()
    }

    /// Keeps an automatic session covering a paused or slow activity.
    public func extendImmersionIfNeeded(guidedSessionId: UUID, activityRemainingSeconds: Int) async {
        guard let active = state.activeOfflineSession, active.linkedActivitySessionId == guidedSessionId,
              let seconds = ImmersiveOfflinePolicy.extendedPlannedSeconds(session: active, activityRemainingSeconds: activityRemainingSeconds, now: now) else { return }
        let extended = OfflineEngine.extend(active, toPlannedSeconds: seconds, at: now)
        guard extended.plannedSeconds != active.plannedSeconds else { return }
        if extended.restriction == .enforced {
            _ = await restrictions.applyRestrictions(.session(extended.id), until: extended.plannedEnd)
        }
        mutate { ProgressLedger.updateOffline(extended, in: &$0); return [] }
    }

    // MARK: Recurring schedules (§12)

    public enum ScheduleStatus: Equatable {
        case activeUntil(Date)
        case next(Date)
        case paused
        case needsSetup
    }

    public func scheduleStatus(_ schedule: RestrictionSchedule) -> ScheduleStatus {
        guard schedule.isEnabled else { return .paused }
        guard restrictions.currentAuthorization() == .approved, restrictions.hasSelection else { return .needsSetup }
        if let w = RestrictionScheduleEngine.activeWindow(of: schedule, at: now, calendar: calendar) { return .activeUntil(w.end) }
        if let w = RestrictionScheduleEngine.nextWindow(of: schedule, after: now, calendar: calendar) { return .next(w.start) }
        return .paused
    }

    /// Validates, stores and registers a schedule. Returns false (with `lastError`) when invalid.
    @discardableResult
    public func saveSchedule(_ schedule: RestrictionSchedule) async -> Bool {
        do {
            try RestrictionScheduleEngine.validate(schedule, among: state.restrictionSchedules, limits: state.usageLimits)
        } catch RestrictionScheduleError.noWeekdays {
            lastError = L("schedule.error.days"); return false
        } catch RestrictionScheduleError.tooShort {
            lastError = L("schedule.error.short"); return false
        } catch {
            lastError = L("schedule.error.tooMany"); return false
        }
        mutate { s in
            if let i = s.restrictionSchedules.firstIndex(where: { $0.id == schedule.id }) { s.restrictionSchedules[i] = schedule } else { s.restrictionSchedules.append(schedule) }
            return []
        }
        await syncSchedules()
        return true
    }

    public func setScheduleEnabled(_ id: UUID, _ enabled: Bool) async {
        guard var schedule = state.restrictionSchedules.first(where: { $0.id == id }) else { return }
        schedule.isEnabled = enabled
        await saveSchedule(schedule)
    }

    public func deleteSchedule(_ id: UUID) async {
        mutate { $0.restrictionSchedules.removeAll { $0.id == id }; return [] }
        await restrictions.removeRestrictions(.schedule(id))
        await syncSchedules()
    }

    /// Registers schedules with the system and applies any window already open.
    public func syncSchedules() async {
        _ = await restrictions.syncSchedules(state.restrictionSchedules)
        await restrictions.reconcile(expected: expectedRestrictions)
    }

    // MARK: Daily usage limits (§12)

    public enum LimitStatus: Equatable {
        /// iOS reported the limit reached; the apps are paused until this time (next midnight).
        case reachedUntil(Date)
        /// Registered: iOS counts today's use and will report the limit.
        case watching
        case paused
        /// No apps chosen yet.
        case needsApps
        /// No Screen Time permission (or a build without it): nothing can be enforced.
        case needsSetup
    }

    public func limitStatus(_ limit: AppUsageLimit) -> LimitStatus {
        guard limit.isEnabled else { return .paused }
        guard restrictions.currentAuthorization() == .approved else { return .needsSetup }
        guard restrictions.limitSelectionCount(limit.id) > 0 else { return .needsApps }
        if let until = UsageLimitEngine.pausedUntil(limit, reachedAt: restrictions.limitReachedAt(limit.id), now: now, calendar: calendar) {
            return .reachedUntil(until)
        }
        return .watching
    }

    /// Validates, stores and registers a limit. Returns false (with `lastError`) when invalid.
    @discardableResult
    public func saveLimit(_ limit: AppUsageLimit) async -> Bool {
        do {
            try UsageLimitEngine.validate(limit, selectedItems: restrictions.limitSelectionCount(limit.id), schedules: state.restrictionSchedules, limits: state.usageLimits)
        } catch UsageLimitError.noApps {
            lastError = L("limit.error.noApps"); return false
        } catch UsageLimitError.outOfRange {
            lastError = L("limit.error.range"); return false
        } catch {
            lastError = L("limit.error.tooMany"); return false
        }
        mutate { s in
            if let i = s.usageLimits.firstIndex(where: { $0.id == limit.id }) { s.usageLimits[i] = limit } else { s.usageLimits.append(limit) }
            return []
        }
        await syncLimits()
        return true
    }

    /// Pausing lifts a reached limit at once: the person can always take back control (§43 case 11).
    public func setLimitEnabled(_ id: UUID, _ enabled: Bool) async {
        guard var limit = state.usageLimits.first(where: { $0.id == id }) else { return }
        limit.isEnabled = enabled
        await saveLimit(limit)
    }

    public func deleteLimit(_ id: UUID) async {
        mutate { $0.usageLimits.removeAll { $0.id == id }; return [] }
        await syncLimits()
    }

    /// Drops the app choice of a limit that was never saved (editor cancelled).
    public func discardUnsavedLimit(_ id: UUID) async {
        guard !state.usageLimits.contains(where: { $0.id == id }) else { return }
        await syncLimits()
    }

    public func syncLimits() async {
        _ = await restrictions.syncLimits(state.usageLimits)
        await restrictions.reconcile(expected: expectedRestrictions)
    }

    public func addOfflineReflection(_ text: String, mood: Int?, sessionId: UUID) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || mood != nil else { return }
        mutate { ProgressLedger.addOfflineReflection(Reflection(text: text, mood: mood, createdAt: now), sessionId: sessionId, in: &$0); return [] }
    }

    // MARK: Guided activities

    public func plan(for activity: GuidedActivity) -> SessionPlan? {
        try? library.plan(for: activity)
    }

    public func canStart(_ activity: GuidedActivity) -> Bool { !activity.isPremium || isPlus }

    public func noteActivityStarted() {
        if state.activitySessions.isEmpty { analytics.track(.firstActivityStarted) }
    }

    public func saveInProgress(_ guided: GuidedSessionState) {
        mutate { $0.inProgressGuidedSession = guided.phase.isTerminal ? nil : guided; return [] }
    }

    @discardableResult
    public func finishActivity(_ guided: GuidedSessionState) -> ActivitySession? {
        guard let record = guided.makeSessionRecord(at: now) else { return nil }
        mutate { s in
            s.inProgressGuidedSession = nil
            return ProgressLedger.recordActivity(record, in: &s, library: library, now: now, calendar: calendar)
        }
        // Apple Health workout, once per session, only if the person allowed it.
        if let connection = state.wellness.connection(.appleHealth), connection.writesWorkouts,
           let provider = wellnessProvider(.appleHealth), record.status != .cancelled {
            let title = library.activity(record.activityId)?.title.text ?? ""
            Task { _ = await provider.record(record, title: title) }
        }
        return state.activitySessions.first { $0.id == record.id }
    }

    public func addActivityReflection(_ text: String, effort: Int?, sessionId: UUID) {
        mutate { ProgressLedger.addActivityReflection(Reflection(text: text, createdAt: now), effort: effort, sessionId: sessionId, in: &$0); return [] }
    }

    public func toggleFavorite(_ id: String) {
        mutate { s in
            if s.preferences.favoriteActivityIds.contains(id) { s.preferences.favoriteActivityIds.remove(id) } else { s.preferences.favoriteActivityIds.insert(id) }
            return []
        }
        haptics.play(.tap)
    }

    public func dismissRecommendation(_ id: String) {
        mutate { $0.preferences.dismissedRecommendationIds[id] = now; return [] }
    }

    func recommendationContext(availableMinutes: Int) -> RecommendationContext {
        let programIds = currentProgramDay?.day.activityIds ?? []
        return RecommendationContext(availableMinutes: availableMinutes, preferences: state.preferences, recentSessions: state.activitySessions, now: now, programActivityIds: programIds, isPlus: isPlus, calendar: calendar, wellness: wellnessHint)
    }

    public func recommendations(availableMinutes: Int, limit: Int = 5) -> [Recommendation] {
        RecommendationEngine.recommend(from: library, context: recommendationContext(availableMinutes: availableMinutes), limit: limit)
    }

    // MARK: Daily plan (§22)

    /// Today's optional plan: the stored one, or a fresh proposal until the person
    /// first sees it (`keepTodayPlan`). Nil when they turned the plan off.
    public var todayPlan: DailyPlan? {
        guard state.preferences.showsDailyPlan, state.onboarding.isComplete else { return nil }
        let today = DayKey(now, calendar: calendar)
        if let stored = state.dailyPlans.last(where: { $0.day == today }) { return stored }
        return DailyPlanEngine.propose(from: library, context: recommendationContext(availableMinutes: state.preferences.dailySelfMinutes))
    }

    /// Stores today's proposal so it stays put during the day while sessions are recorded.
    public func keepTodayPlan() {
        let today = DayKey(now, calendar: calendar)
        guard let plan = todayPlan, !state.dailyPlans.contains(where: { $0.day == today }) else { return }
        mutate { s in s.dailyPlans = DailyPlanEngine.store(plan, in: s.dailyPlans, calendar: calendar); return [] }
    }

    public func planStatus(_ slot: PlanSlot, in plan: DailyPlan) -> PlanSlotStatus {
        DailyPlanEngine.status(of: slot, in: plan, activitySessions: state.activitySessions, offlineSessions: state.offlineSessions, now: now, calendar: calendar)
    }

    private func editTodayPlan(_ change: (DailyPlan) -> DailyPlan) {
        guard let plan = todayPlan else { return }
        let edited = change(plan)
        mutate { s in s.dailyPlans = DailyPlanEngine.store(edited, in: s.dailyPlans, calendar: calendar); return [] }
        haptics.play(.tap)
    }

    public func changePlanSlot(_ id: UUID) { editTodayPlan { DailyPlanEngine.change($0, slot: id) } }
    public func movePlanSlot(_ id: UUID, to part: PlanPart) { editTodayPlan { DailyPlanEngine.move($0, slot: id, to: part) } }
    public func restPlanSlot(_ id: UUID) { editTodayPlan { DailyPlanEngine.rest($0, slot: id) } }
    public func removePlanSlot(_ id: UUID) { editTodayPlan { DailyPlanEngine.remove($0, slot: id) } }
    public func setTodayPlanHidden(_ hidden: Bool) { editTodayPlan { var p = $0; p.isHidden = hidden; return p } }

    public func generateSession(_ config: SessionGeneratorConfig) -> GuidedActivity? {
        try? SessionGenerator.generate(config, library: library)
    }

    // MARK: Rituals

    public func saveRitual(_ ritual: Ritual) {
        mutate { s in
            if let i = s.rituals.firstIndex(where: { $0.id == ritual.id }) { s.rituals[i] = ritual } else { s.rituals.append(ritual) }
            return []
        }
        notifications?.scheduleRitualReminder(ritual, body: L("notification.ritual.body"))
    }

    public func deleteRitual(_ id: UUID) {
        mutate { s in
            if let i = s.rituals.firstIndex(where: { $0.id == id }) { s.rituals[i].archivedAt = now }
            return []
        }
        notifications?.cancelRitualReminders(id)
    }

    public func setRitualPaused(_ id: UUID, paused: Bool) {
        mutate { s in
            if let i = s.rituals.firstIndex(where: { $0.id == id }) { s.rituals[i].isPaused = paused }
            return []
        }
    }

    public func logRitual(_ id: UUID, minutes: Int) {
        mutate { ProgressLedger.logRitual(id, minutes: minutes, on: today, in: &$0, library: library, now: now, calendar: calendar) }
    }

    public func undoRitual(_ id: UUID) {
        mutate { ProgressLedger.undoManualRitual(id, on: today, in: &$0, calendar: calendar, now: now); return [] }
    }

    public var activeRituals: [Ritual] { state.rituals.filter { $0.archivedAt == nil } }

    public func ritualStatus(_ ritual: Ritual, on day: DayKey? = nil) -> RitualDayStatus {
        RitualEngine.status(ritual, on: day ?? today, completions: state.ritualCompletions, calendar: calendar)
    }

    public func ritualWeek(_ ritual: Ritual) -> RitualWeekProgress {
        RitualEngine.weekProgress(ritual, weekOf: today, completions: state.ritualCompletions, calendar: calendar)
    }

    // MARK: Programs

    public func enroll(_ program: TransformationProgram) {
        guard !program.isPremium || isPlus else { return }
        mutate { ProgressLedger.enroll(program, in: &$0, now: now); return [] }
        analytics.track(.programStarted(program.id))
        haptics.play(.success)
    }

    public func setProgramPaused(_ paused: Bool) {
        mutate { s in
            guard let i = s.enrollments.lastIndex(where: { $0.status == .active || $0.status == .paused }) else { return [] }
            s.enrollments[i] = paused ? ProgramEngine.pause(s.enrollments[i], at: now) : ProgramEngine.resume(s.enrollments[i])
            return []
        }
    }

    public func leaveProgram() {
        mutate { s in
            guard let i = s.enrollments.lastIndex(where: { $0.status == .active || $0.status == .paused }) else { return [] }
            s.enrollments[i] = ProgramEngine.leave(s.enrollments[i])
            return []
        }
    }

    public func completeRestDay() {
        mutate { ProgressLedger.completeRestDay(in: &$0, library: library, now: now) }
    }

    public var currentProgramDay: (program: TransformationProgram, enrollment: ProgramEnrollment, day: ProgramDay)? {
        guard let enrollment = state.activeEnrollment, enrollment.status == .active, let program = library.program(enrollment.programId), let day = ProgramEngine.nextDay(program, enrollment: enrollment) else { return nil }
        return (program, enrollment, day)
    }

    // MARK: Derived progress

    public var evolution: EvolutionState { ProgressLedger.evolution(of: state, now: now, calendar: calendar) }

    public func timeBank(_ window: DateInterval) -> TimeBankSummary {
        TimeBank.summarize(state.intervals, in: window, calendar: calendar)
    }

    public var todayBank: TimeBankSummary { timeBank(TimeBank.day(containing: now, calendar: calendar)) }
    public var weekBank: TimeBankSummary { timeBank(TimeBank.week(containing: now, calendar: calendar)) }
    public var previousWeekBank: TimeBankSummary {
        timeBank(TimeBank.week(containing: now.addingTimeInterval(-7 * 86_400), calendar: calendar))
    }

    public var minutesInvestedToday: Int { todayBank.totalMinutes }

    /// Minutes still available today towards the user's own daily intention.
    public var minutesLeftToday: Int { max(0, state.preferences.dailySelfMinutes - minutesInvestedToday) }

    // MARK: Settings & data

    public func updatePreferences(_ change: (inout UserPreferences) -> Void) {
        mutate { change(&$0.preferences); return [] }
        haptics.isEnabled = state.preferences.haptics
        voice.isEnabled = state.preferences.voiceGuidance
        consentBox?.value = state.preferences.analyticsConsent
    }

    public func updateScreenTime(declared: Int, target: Int) {
        mutate { $0.screenTime = ScreenTimeReference(declaredDailyMinutes: declared, targetDailyMinutes: target, source: .declared, updatedAt: now); return [] }
    }

    public func addScreenTimeCheckIn(minutes: Int) {
        mutate { $0.screenTimeCheckIns.append(ScreenTimeCheckIn(dailyMinutes: minutes, at: now)); return [] }
    }

    public func scheduleDailyReminder() {
        let prefs = state.preferences.notifications
        guard prefs.enabled else { notifications?.cancelDaily(); return }
        notifications?.scheduleDailyReminder(minuteOfDay: prefs.dailyReminderMinute, title: L("notification.daily.title"), body: L("notification.daily.body"))
    }

    /// The user's own data as JSON (Settings → Export).
    public func exportData() -> Data {
        (try? StateCoding.encode(state, pretty: true)) ?? Data()
    }

    /// Deletes everything stored locally and returns to onboarding.
    public func deleteAllData() async {
        // Shields and the saved app selection go too, even with no session running.
        await restrictions.resetAll()
        notifications?.cancelAll()
        try? persistence.deleteAll()
        state = AppState()
        persist()
    }

    func applyEntitlement(_ entitlement: SubscriptionEntitlement) {
        let wasPlus = state.entitlement.tier == .plus
        guard entitlement != state.entitlement else { return }
        mutate { $0.entitlement = entitlement; return [] }
        if !wasPlus && entitlement.tier == .plus { analytics.track(.subscriptionStarted(productId: entitlement.productId ?? "")) }
        if wasPlus && entitlement.tier == .free { analytics.track(.subscriptionExpired) }
    }

    func say(_ text: String) { voice.speak(text, language: L10n.language) }
}

/// Thread-safe flag box for analytics consent.
final class ConsentBox: @unchecked Sendable {
    private let lock = NSLock()
    private var _value = false
    var value: Bool {
        get { lock.lock(); defer { lock.unlock() }; return _value }
        set { lock.lock(); _value = newValue; lock.unlock() }
    }
}

/// Answers collected during onboarding before they are committed.
public struct OnboardingDraft: Equatable {
    public var dailyScreenMinutes = 240
    public var targetScreenMinutes = 180
    public var goals: Set<PersonalGoalKind> = []
    public var level: Level = .beginner
    public var dailySelfMinutes = 25
    public var equipment: Set<Equipment> = [.none]
    public var preferredCategories: Set<ActivityCategory> = []
    public var intensity: Intensity = .moderate
    public var limitations: Set<MovementLimitation> = []
    public var remindersEnabled = false
    public var reminderMinute = 19 * 60
    public var seed: UInt64 = UInt64.random(in: 1...UInt64.max)
    public init() {}
}
