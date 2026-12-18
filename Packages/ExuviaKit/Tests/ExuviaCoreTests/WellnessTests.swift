import Foundation
import Testing
@testable import ExuviaCore

@Suite("Wellness: provenance, baselines, gentle hints")
struct WellnessTests {
    let cal = Fixtures.utc
    let now = Fixtures.date(2026, 12, 16, 9, 0)

    func night(_ daysAgo: Int, hours: Double, provider: WearableProviderKind = .appleHealth) -> HealthMetric {
        let end = cal.date(byAdding: .day, value: -daysAgo, to: Fixtures.date(2026, 12, 16, 7, 0))!
        return HealthMetric(kind: .sleepDuration, value: hours * 3600, start: end.addingTimeInterval(-hours * 3600), end: end, provider: provider, sourceName: "Apple Watch", fetchedAt: now)
    }

    func daily(_ kind: HealthMetricKind, _ daysAgo: Int, _ value: Double, method: String? = nil) -> HealthMetric {
        let start = cal.date(byAdding: .day, value: -daysAgo, to: cal.startOfDay(for: now))!
        let end = daysAgo == 0 ? now : start.addingTimeInterval(86_400)
        return HealthMetric(kind: kind, value: value, start: start, end: end, provider: .appleHealth, sourceName: "Apple Watch", method: method, fetchedAt: now)
    }

    var usualWeek: [HealthMetric] { (1...7).map { night($0, hours: 7.5) } }

    @Test func everyMetricCarriesItsProvenance() {
        let m = night(0, hours: 7)
        #expect(m.unit == "s")
        #expect(m.provider == .appleHealth)
        #expect(m.sourceName == "Apple Watch")
        #expect(m.fetchedAt == now)
        #expect(HealthMetricKind.providerRecovery.isProprietary)
    }

    @Test func mergeDeduplicatesAndRespectsRetention() {
        let old = night(40, hours: 7)
        var first = night(0, hours: 6)
        first.fetchedAt = now.addingTimeInterval(-3600)
        let refreshed = night(0, hours: 6.5)
        let merged = WellnessEngine.merge([old, first], with: [refreshed], now: now)
        #expect(merged.count == 1)
        #expect(merged.first?.value == 6.5 * 3600)
    }

    @Test func noDeviceAndNoDeclarationMeansPreferencesOnly() {
        // §43 case 5: without any wearable the experience is complete; the hint is simply "no data".
        #expect(WellnessEngine.hint(WellnessState(), now: now, calendar: cal) == .noData)
    }

    @Test func oneShortNightAloneDoesNotChangeThePlan() {
        let state = WellnessState(metrics: usualWeek + [night(0, hours: 5)])
        let hint = WellnessEngine.hint(state, now: now, calendar: cal)
        #expect(hint.level == .neutral)
        #expect(hint.signals.count == 1)
    }

    @Test func twoAgreeingSignalsSuggestALighterDay() {
        let hrv = (1...7).map { daily(.heartRateVariability, $0, 60, method: "SDNN") } + [daily(.heartRateVariability, 0, 40, method: "SDNN")]
        let state = WellnessState(metrics: usualWeek + [night(0, hours: 5)] + hrv)
        let hint = WellnessEngine.hint(state, now: now, calendar: cal)
        #expect(hint.level == .lighter)
        #expect(hint.signals.contains(.lowHRV(provider: .appleHealth)))
    }

    @Test func hrvMethodsAreNeverCompared() {
        // A WHOOP-style RMSSD value must not be judged against an SDNN baseline.
        let sdnn = (1...7).map { daily(.heartRateVariability, $0, 60, method: "SDNN") }
        let rmssd = daily(.heartRateVariability, 0, 30, method: "RMSSD")
        #expect(WellnessEngine.deviceSignals(sdnn + [rmssd], now: now).isEmpty)
    }

    @Test func theirWordWinsOverSensors() {
        let checkInLow = EnergyCheckIn(energy: .low, at: now.addingTimeInterval(-600))
        #expect(WellnessEngine.hint(WellnessState(checkIns: [checkInLow]), now: now, calendar: cal).level == .lighter)

        let hrv = (1...7).map { daily(.heartRateVariability, $0, 60, method: "SDNN") } + [daily(.heartRateVariability, 0, 40, method: "SDNN")]
        let feelsGreat = EnergyCheckIn(energy: .high, at: now.addingTimeInterval(-600))
        let state = WellnessState(metrics: usualWeek + [night(0, hours: 5)] + hrv, checkIns: [feelsGreat])
        #expect(WellnessEngine.hint(state, now: now, calendar: cal).level == .neutral)

        // Yesterday's check-in does not speak for today.
        let yesterday = EnergyCheckIn(energy: .low, at: now.addingTimeInterval(-86_400))
        #expect(WellnessEngine.hint(WellnessState(checkIns: [yesterday]), now: now, calendar: cal) == .noData)
    }

    @Test func sleepNightsMergeOverlapsAndSkipNaps() {
        let tz = Fixtures.calendar("Europe/Madrid")
        func at(_ d: Int, _ h: Int, _ m: Int = 0) -> Date { Fixtures.date(2026, 12, d, h, m, calendar: tz) }
        let samples: [(interval: DateInterval, source: String)] = [
            (DateInterval(start: at(15, 23), end: at(16, 3)), "Apple Watch"),
            (DateInterval(start: at(16, 2), end: at(16, 7)), "iPhone"),       // overlaps the watch by 1 h
            (DateInterval(start: at(16, 15), end: at(16, 16)), "Apple Watch"), // nap: not a night
        ]
        let nights = WellnessEngine.sleepNights(samples, provider: .appleHealth, fetchedAt: now, calendar: tz)
        #expect(nights.count == 1)
        #expect(nights.first?.value == TimeInterval(8 * 3600))
        #expect(nights.first?.sourceName == "Apple Watch, iPhone")
    }

    @Test func lighterHintFavoursGentleAndRemovesVigorous() throws {
        let library = try ContentLibrary.bundled()
        let base = RecommendationContext(availableMinutes: 30, preferences: UserPreferences(goals: [PersonalGoal(kind: .fitness)], activity: ActivityPreference(level: .intermediate, equipment: [.none, .mat], intensity: .vigorous)), recentSessions: [], now: now, calendar: cal)
        var lighter = base
        lighter.wellness = WellnessHint(level: .lighter, signals: [.declaredLowEnergy])
        let recs = RecommendationEngine.recommend(from: library, context: lighter, limit: 10)
        #expect(!recs.isEmpty)
        #expect(recs.allSatisfy { $0.activity.intensity != .vigorous })
        #expect(recs.first?.reason == .gentlerToday)
        #expect(recs.first?.activity.intensity == .gentle)
    }
}
