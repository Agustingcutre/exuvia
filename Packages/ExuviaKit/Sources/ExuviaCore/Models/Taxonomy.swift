import Foundation

/// The four dimensions that feed the single progress system (EVOLUTION is the
/// representation of all of them, not a silo of its own).
public enum DimensionKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case disconnect, body, mind, life
    public var id: String { rawValue }
}

/// Activity library categories. New categories can be added here and in content
/// JSON without touching engines: engines only depend on `dimension`.
public enum ActivityCategory: String, Codable, CaseIterable, Sendable, Identifiable {
    case mobility, training, yoga, mind, outdoor, life
    public var id: String { rawValue }

    public var dimension: DimensionKind {
        switch self {
        case .mobility, .training, .yoga, .outdoor: return .body
        case .mind: return .mind
        case .life: return .life
        }
    }

    /// Allowed duration range in minutes for content validation.
    public var durationRange: ClosedRange<Int> {
        switch self {
        case .mobility: return 5...30
        case .training: return 10...60
        case .yoga: return 10...60
        case .mind: return 3...30
        case .outdoor: return 10...120
        case .life: return 10...180
        }
    }
}

public enum Level: String, Codable, CaseIterable, Sendable, Comparable {
    case beginner, intermediate, advanced
    private var rank: Int { Self.allCases.firstIndex(of: self) ?? 0 }
    public static func < (a: Level, b: Level) -> Bool { a.rank < b.rank }
}

public enum Intensity: String, Codable, CaseIterable, Sendable, Comparable {
    case gentle, moderate, vigorous
    private var rank: Int { Self.allCases.firstIndex(of: self) ?? 0 }
    public static func < (a: Intensity, b: Intensity) -> Bool { a.rank < b.rank }
}

public enum Equipment: String, Codable, CaseIterable, Sendable, Identifiable {
    case none, mat, dumbbells, gym, band, block, chair
    public var id: String { rawValue }
}

/// Movement areas a user can declare as sensitive. Used only to filter
/// content; EXUVIA never diagnoses.
public enum MovementLimitation: String, Codable, CaseIterable, Sendable, Identifiable {
    case knees, lowerBack, shoulders, wrists, neck, hips
    public var id: String { rawValue }
}

/// What the user wants to achieve (onboarding "Your intention").
public enum PersonalGoalKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case lessPhone, fitness, trainRegularly, flexibility, yoga, meditate, readMore, focus, creativity, experiences, discipline
    public var id: String { rawValue }

    /// Dimensions this goal pulls the user's balance towards.
    public var dimensions: [DimensionKind] {
        switch self {
        case .lessPhone, .discipline: return [.disconnect]
        case .fitness, .trainRegularly, .flexibility, .yoga: return [.body]
        case .meditate, .focus: return [.mind]
        case .readMore, .creativity, .experiences: return [.life]
        }
    }

    public var preferredCategories: [ActivityCategory] {
        switch self {
        case .lessPhone: return [.outdoor, .life]
        case .fitness, .trainRegularly: return [.training]
        case .flexibility: return [.mobility, .yoga]
        case .yoga: return [.yoga]
        case .meditate, .focus: return [.mind]
        case .readMore, .creativity: return [.life]
        case .experiences: return [.outdoor, .life]
        case .discipline: return [.training, .mind]
        }
    }
}

/// Where a number comes from. Time Bank never mixes these silently.
public enum MetricSource: String, Codable, Sendable {
    /// Measured by EXUVIA timers or authorized system APIs.
    case measured
    /// Entered by the user (e.g. "I read for 20 minutes").
    case declared
    /// Computed from other numbers (e.g. projected screen-time reduction).
    case estimated
}

public enum OfflineModeKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case focus, body, mind, social, nature, create, sleep, custom
    public var id: String { rawValue }

    public var dimension: DimensionKind {
        switch self {
        case .focus, .mind: return .mind
        case .body: return .body
        case .social, .nature, .create: return .life
        case .sleep, .custom: return .disconnect
        }
    }

    public var suggestedMinutes: [Int] {
        switch self {
        case .focus: return [25, 50, 90]
        case .mind: return [10, 20, 30]
        case .body: return [20, 30, 45, 60]
        case .social: return [45, 60, 90, 120]
        case .nature: return [30, 60, 90]
        case .create: return [20, 40, 60]
        case .sleep: return [480, 540, 600]
        case .custom: return [15, 30, 60]
        }
    }
}

public enum DayPart: String, Codable, Sendable, CaseIterable {
    case morning, midday, afternoon, evening, night

    public init(date: Date, calendar: Calendar = .current) {
        let hour = calendar.component(.hour, from: date)
        switch hour {
        case 5..<11: self = .morning
        case 11..<14: self = .midday
        case 14..<18: self = .afternoon
        case 18..<22: self = .evening
        default: self = .night
        }
    }
}
