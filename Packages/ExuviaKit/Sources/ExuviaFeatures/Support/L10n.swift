import Foundation
import ExuviaCore

/// UI localization. Strings live in `Resources/<lang>.lproj/Localizable.strings`
/// (English is the development language). `scripts/check_strings.py` verifies
/// that every key used in code exists in every language.
public enum L10n {
    /// Current UI + content language ("en" or "es"). Overridable for snapshots/tests.
    public static var language: String = Language.current {
        didSet { cachedBundle = nil }
    }

    private static var cachedBundle: Bundle?

    static var bundle: Bundle {
        if let cachedBundle { return cachedBundle }
        let resolved = Bundle.module.path(forResource: language, ofType: "lproj").flatMap(Bundle.init(path:)) ?? .module
        cachedBundle = resolved
        return resolved
    }

    public static var locale: Locale { Locale(identifier: language == "es" ? "es" : "en") }
}

/// Localized string for a key.
func L(_ key: String) -> String {
    NSLocalizedString(key, bundle: L10n.bundle, comment: "")
}

/// Localized format string.
func L(_ key: String, _ args: CVarArg...) -> String {
    String(format: L(key), locale: L10n.locale, arguments: args)
}

extension LocalizedText {
    /// Resolves content text in the current UI language.
    var text: String { resolve(L10n.language) }
}

// MARK: - Formatting

enum Format {
    /// "25 min", "1 h 20 min"
    static func duration(minutes: Int) -> String {
        if minutes < 60 { return L("format.minutes", minutes) }
        let h = minutes / 60, m = minutes % 60
        return m == 0 ? L("format.hours", h) : L("format.hoursMinutes", h, m)
    }

    /// "30 seconds" / "2 minutes" for voice prompts.
    static func spoken(seconds: Int) -> String {
        seconds < 60 ? L("format.secondsLong", seconds) : L("format.minutesLong", Int((Double(seconds) / 60).rounded()))
    }

    static func duration(seconds: TimeInterval) -> String {
        duration(minutes: Int((seconds / 60).rounded()))
    }

    /// "04:38" or "1:04:38"
    static func clock(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded(.up)))
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
    }

    /// Big hero number for hours: "1.5" / "28"
    static func hours(_ minutes: Int) -> String {
        let hours = Double(minutes) / 60
        let formatter = NumberFormatter()
        formatter.locale = L10n.locale
        formatter.maximumFractionDigits = hours < 10 && hours != hours.rounded() ? 1 : 0
        formatter.minimumFractionDigits = 0
        return formatter.string(from: NSNumber(value: hours)) ?? String(format: "%.1f", hours)
    }

    static func number(_ value: Double, fractionDigits: Int = 0) -> String {
        let formatter = NumberFormatter()
        formatter.locale = L10n.locale
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = fractionDigits
        formatter.minimumFractionDigits = fractionDigits
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    static func weekdayAndDay(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = L10n.locale
        f.setLocalizedDateFormatFromTemplate("EEEEd")
        return f.string(from: date)
    }

    static func shortDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = L10n.locale
        f.setLocalizedDateFormatFromTemplate("MMMd")
        return f.string(from: date)
    }

    /// "Tue 22:30"
    static func weekdayAndTime(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = L10n.locale
        f.setLocalizedDateFormatFromTemplate("EEEjmm")
        return f.string(from: date)
    }

    static func time(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = L10n.locale
        f.timeStyle = .short
        return f.string(from: date)
    }
}

// MARK: - Taxonomy names

extension ActivityCategory {
    var title: String { L("category.\(rawValue)") }
}

extension DimensionKind {
    var title: String { L("dimension.\(rawValue)") }
}

extension OfflineModeKind {
    var title: String { L("offline.mode.\(rawValue)") }
    var subtitle: String { L("offline.mode.\(rawValue).subtitle") }
}

extension Level { var title: String { L("level.\(rawValue)") } }
extension Intensity { var title: String { L("intensity.\(rawValue)") } }
extension Equipment { var title: String { L("equipment.\(rawValue)") } }
extension MovementLimitation { var title: String { L("limitation.\(rawValue)") } }
extension PersonalGoalKind { var title: String { L("goal.\(rawValue)") } }
extension EvolutionStage { var title: String { L("stage.\(String(describing: self))") }
    var meaning: String { L("stage.\(String(describing: self)).meaning") } }
extension TimeBankBucket { var title: String { L("bucket.\(rawValue)") } }
extension RecommendationReason { var title: String { L("reason.\(rawValue)") } }
extension PlanPart { var title: String { L("plan.part.\(rawValue)") } }
extension PlanReason { var title: String { L("plan.reason.\(rawValue)") } }
