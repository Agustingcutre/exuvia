import Foundation

// MARK: - Model (§22 Adaptive Daily Plan)

/// The three moments of an optional daily plan. Hours are local.
public enum PlanPart: String, Codable, CaseIterable, Sendable, Comparable, Identifiable {
    case morning, afternoon, evening
    public var id: String { rawValue }

    /// [start, end) in local hours. Before 05:00 the whole day is still ahead.
    public var hours: Range<Int> {
        switch self {
        case .morning: return 5..<12
        case .afternoon: return 12..<18
        case .evening: return 18..<24
        }
    }

    /// The hour used to ask "what fits this moment?".
    var representativeHour: Int {
        switch self {
        case .morning: return 8
        case .afternoon: return 15
        case .evening: return 20
        }
    }

    var dayPart: DayPart {
        switch self {
        case .morning: return .morning
        case .afternoon: return .afternoon
        case .evening: return .evening
        }
    }

    public func interval(on day: DayKey, calendar: Calendar) -> DateInterval {
        let start = day.startDate(calendar: calendar)
        let from = calendar.date(byAdding: .hour, value: hours.lowerBound, to: start) ?? start
        let to = hours.upperBound >= 24 ? day.interval(calendar: calendar).end : (calendar.date(byAdding: .hour, value: hours.upperBound, to: start) ?? start)
        return DateInterval(start: from, end: max(from, to))
    }

    public static func < (lhs: PlanPart, rhs: PlanPart) -> Bool {
        allCases.firstIndex(of: lhs)! < allCases.firstIndex(of: rhs)!
    }
}

/// What a moment of the plan proposes.
public enum PlanItem: Codable, Hashable, Sendable {
    case activity(String)
    /// A voluntary OFFLINE block (e.g. before sleep). Never started by itself.
    case offline(minutes: Int)
    /// Rest is a valid plan, not a failure.
    case rest
}

/// Why a moment is in the plan. One short localized sentence each.
public enum PlanReason: String, Codable, Sendable, CaseIterable {
    case wakeUp, matchesGoal, fitsYourTime, programDay, gentlerToday, recovery, windDown, disconnect, yourChoice, resting
}

public struct PlanSlot: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var part: PlanPart
    public var item: PlanItem
    public var reason: PlanReason
    /// Other compatible activities, rotated by "Change". The previous choice goes to the end.
    public var alternatives: [String]

    public init(id: UUID = UUID(), part: PlanPart, item: PlanItem, reason: PlanReason, alternatives: [String] = []) {
        self.id = id
        self.part = part
        self.item = item
        self.reason = reason
        self.alternatives = alternatives
    }

    public var activityId: String? {
        if case .activity(let id) = item { return id }
        return nil
    }
}

/// One day's optional plan. Stored once proposed so it does not shift under the
/// person during the day; completion is always derived from real sessions.
public struct DailyPlan: Codable, Hashable, Sendable {
    public var day: DayKey
    public var createdAt: Date
    public var slots: [PlanSlot]
    /// "Not today": the plan stays out of the way until tomorrow.
    public var isHidden: Bool

    public init(day: DayKey, createdAt: Date, slots: [PlanSlot], isHidden: Bool = false) {
        self.day = day
        self.createdAt = createdAt
        self.slots = slots
        self.isHidden = isHidden
    }

    /// Slots in day order; within a moment, the order they were added.
    public var ordered: [PlanSlot] {
        slots.enumerated().sorted { a, b in
            a.element.part != b.element.part ? a.element.part < b.element.part : a.offset < b.offset
        }.map(\.element)
    }
}

public enum PlanSlotStatus: Equatable, Sendable {
    case upcoming, now, done, passed
}

// MARK: - Engine

/// Deterministic, explainable daily plan built on top of `RecommendationEngine`.
///
/// Rules:
/// - The plan is optional and never grows beyond the person's own daily intention.
/// - Morning wakes the body gently; afternoon carries the main session; evening
///   winds down and proposes a voluntary OFFLINE hour before sleep.
/// - A lighter day (the person's word or two agreeing device signals) or a recent
///   hard session turns the main session gentle. No single metric decides.
/// - Moments already over when the plan is made are left out, so nothing starts "missed".
public enum DailyPlanEngine {
    public static let retentionDays = 14
    public static let eveningOfflineMinutes = 60
    static let alternativesCount = 3

    public static func propose(from library: ContentLibrary, context: RecommendationContext) -> DailyPlan {
        let calendar = context.calendar
        let day = DayKey(context.now, calendar: calendar)
        let budget = max(15, context.preferences.dailySelfMinutes)
        let morningMinutes = budget <= 20 ? 5 : 10
        let eveningMinutes = budget <= 15 ? 5 : 10
        let mainMinutes = min(45, max(10, budget - morningMinutes - eveningMinutes))

        let recentHard = context.recentSessions.contains { session in
            guard let activity = library.activity(session.activityId) else { return false }
            let end = session.endedAt ?? session.startedAt
            return activity.intensity == .vigorous && session.activeSeconds >= 600 && context.now.timeIntervalSince(end) < 20 * 3600 && end <= context.now
        }
        let lighter = context.wellness.level == .lighter
        let gentleDay = lighter || recentHard

        var used = Set<String>()
        var slots: [PlanSlot] = []

        func candidates(_ part: PlanPart, minutes: Int, categories: Set<ActivityCategory>, gentleOnly: Bool) -> [Recommendation] {
            var ctx = context
            ctx.now = time(part, on: day, calendar: calendar)
            ctx.availableMinutes = minutes
            return RecommendationEngine.recommend(from: library, context: ctx, limit: library.activities.count)
                .filter { categories.contains($0.activity.category) }
                .filter { !gentleOnly || $0.activity.intensity == .gentle }
                .filter { $0.activity.bestDayParts.contains(part.dayPart) }
                .filter { !used.contains($0.activity.id) }
        }

        func add(_ part: PlanPart, _ pool: [Recommendation], reason: (Recommendation) -> PlanReason) {
            guard let first = pool.first else { return }
            used.insert(first.activity.id)
            let alternatives = pool.dropFirst().prefix(alternativesCount).map(\.activity.id)
            slots.append(PlanSlot(id: slotId(day, slots.count), part: part, item: .activity(first.activity.id), reason: reason(first), alternatives: Array(alternatives)))
        }

        let open = PlanPart.allCases.filter { isOpen($0, on: day, now: context.now, calendar: calendar) }

        if open.contains(.morning) {
            add(.morning, candidates(.morning, minutes: morningMinutes, categories: [.mobility, .yoga, .mind], gentleOnly: false)) { _ in .wakeUp }
        }

        if open.contains(.afternoon) {
            let goals = context.preferences.goalKinds
            let program = context.programActivityIds.compactMap { library.activity($0) }.first { !used.contains($0.id) }
            if let program {
                used.insert(program.id)
                slots.append(PlanSlot(id: slotId(day, slots.count), part: .afternoon, item: .activity(program.id), reason: .programDay))
            } else {
                let categories: Set<ActivityCategory> = gentleDay ? [.mobility, .yoga, .outdoor, .mind] : [.training, .yoga, .outdoor, .mobility]
                add(.afternoon, candidates(.afternoon, minutes: mainMinutes, categories: categories, gentleOnly: gentleDay)) { rec in
                    if lighter { return .gentlerToday }
                    if recentHard { return .recovery }
                    return rec.activity.goals.contains(where: goals.contains) ? .matchesGoal : .fitsYourTime
                }
            }
        }

        if open.contains(.evening) {
            add(.evening, candidates(.evening, minutes: eveningMinutes, categories: [.mind, .yoga, .mobility], gentleOnly: true)) { _ in .windDown }
            slots.append(PlanSlot(id: slotId(day, slots.count), part: .evening, item: .offline(minutes: eveningOfflineMinutes), reason: .disconnect))
        }

        return DailyPlan(day: day, createdAt: context.now, slots: slots)
    }

    /// Stable ids, so the same proposal keeps its identity until it is stored.
    static func slotId(_ day: DayKey, _ index: Int) -> UUID {
        let number = (day.year * 10_000 + day.month * 100 + day.day) * 100 + index
        return UUID(uuidString: String(format: "DA1E0000-0000-4000-8000-%012d", number))!
    }

    /// A moment is open while its end is still ahead.
    static func isOpen(_ part: PlanPart, on day: DayKey, now: Date, calendar: Calendar) -> Bool {
        part.interval(on: day, calendar: calendar).end > now
    }

    static func time(_ part: PlanPart, on day: DayKey, calendar: Calendar) -> Date {
        calendar.date(byAdding: .hour, value: part.representativeHour, to: day.startDate(calendar: calendar)) ?? day.startDate(calendar: calendar)
    }

    // MARK: Status (derived, never stored)

    public static func status(of slot: PlanSlot, in plan: DailyPlan, activitySessions: [ActivitySession], offlineSessions: [OfflineSession], now: Date, calendar: Calendar) -> PlanSlotStatus {
        let window = slot.part.interval(on: plan.day, calendar: calendar)
        let dayWindow = plan.day.interval(calendar: calendar)
        switch slot.item {
        case .activity(let id):
            let done = activitySessions.contains { s in
                s.activityId == id && dayWindow.contains(s.startedAt) && (s.status == .completed || s.completionRatio >= 0.6)
            }
            if done { return .done }
        case .offline:
            let done = offlineSessions.contains { s in
                window.contains(s.startedAt) && (s.status == .completed || s.status == .active)
            }
            if done { return .done }
        case .rest:
            break
        }
        if now < window.start { return .upcoming }
        if now < window.end { return .now }
        return .passed
    }

    // MARK: Edits (pure, so they are testable)

    /// Rotates to the next compatible alternative. On a rest slot it brings back the last activity.
    public static func change(_ plan: DailyPlan, slot id: UUID) -> DailyPlan {
        edit(plan, id) { slot in
            guard let next = slot.alternatives.first else { return }
            var rest = Array(slot.alternatives.dropFirst())
            if let current = slot.activityId { rest.append(current) }
            slot.item = .activity(next)
            slot.alternatives = rest
            slot.reason = .yourChoice
        }
    }

    /// Moves a moment to another part of the day; it goes last there.
    public static func move(_ plan: DailyPlan, slot id: UUID, to part: PlanPart) -> DailyPlan {
        var plan = plan
        guard let index = plan.slots.firstIndex(where: { $0.id == id }), plan.slots[index].part != part else { return plan }
        var slot = plan.slots.remove(at: index)
        slot.part = part
        slot.reason = .yourChoice
        plan.slots.append(slot)
        return plan
    }

    /// Rest instead. The activity stays first in the alternatives so it can come back.
    public static func rest(_ plan: DailyPlan, slot id: UUID) -> DailyPlan {
        edit(plan, id) { slot in
            if let current = slot.activityId { slot.alternatives.insert(current, at: 0) }
            slot.item = .rest
            slot.reason = .resting
        }
    }

    public static func remove(_ plan: DailyPlan, slot id: UUID) -> DailyPlan {
        var plan = plan
        plan.slots.removeAll { $0.id == id }
        return plan
    }

    private static func edit(_ plan: DailyPlan, _ id: UUID, _ body: (inout PlanSlot) -> Void) -> DailyPlan {
        var plan = plan
        if let index = plan.slots.firstIndex(where: { $0.id == id }) { body(&plan.slots[index]) }
        return plan
    }

    /// Keeps today's plan (replacing any older one for the same day) and drops plans past retention.
    public static func store(_ plan: DailyPlan, in plans: [DailyPlan], calendar: Calendar) -> [DailyPlan] {
        let oldest = plan.day.adding(days: -retentionDays, calendar: calendar)
        return (plans.filter { $0.day != plan.day && $0.day > oldest } + [plan]).sorted { $0.day < $1.day }
    }
}
