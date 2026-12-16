import Foundation

/// A calendar day in the user's local time zone, e.g. 2026-12-16.
///
/// Days are the unit for rituals, programs and daily progress. They are always
/// computed from an absolute `Date` plus a `Calendar` (with time zone), never by
/// adding 86 400 seconds, so daylight-saving transitions and travel are safe.
public struct DayKey: Codable, Hashable, Comparable, Sendable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    public init(_ date: Date, calendar: Calendar = .current) {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: c.year ?? 1970, month: c.month ?? 1, day: c.day ?? 1)
    }

    /// Parses "yyyy-MM-dd".
    public init?(string: String) {
        let parts = string.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        self.init(year: parts[0], month: parts[1], day: parts[2])
    }

    public var description: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    public init(from decoder: Decoder) throws {
        let s = try decoder.singleValueContainer().decode(String.self)
        guard let key = DayKey(string: s) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid day key \(s)"))
        }
        self = key
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(description)
    }

    public static func < (lhs: DayKey, rhs: DayKey) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    /// Start of this day in the given calendar's time zone.
    public func startDate(calendar: Calendar = .current) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? Date(timeIntervalSince1970: 0)
    }

    /// The half-open interval [start of day, start of next day). Can be 23 or 25 hours on DST days.
    public func interval(calendar: Calendar = .current) -> DateInterval {
        let start = startDate(calendar: calendar)
        let end = calendar.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86_400)
        return DateInterval(start: start, end: end)
    }

    public func adding(days: Int, calendar: Calendar = .current) -> DayKey {
        let date = calendar.date(byAdding: .day, value: days, to: startDate(calendar: calendar)) ?? startDate(calendar: calendar)
        return DayKey(date, calendar: calendar)
    }

    /// Whole days from `self` to `other` (positive if `other` is later).
    public func days(to other: DayKey, calendar: Calendar = .current) -> Int {
        calendar.dateComponents([.day], from: startDate(calendar: calendar), to: other.startDate(calendar: calendar)).day ?? 0
    }

    /// ISO weekday where 1 = Monday ... 7 = Sunday.
    public func isoWeekday(calendar: Calendar = .current) -> Int {
        let weekday = calendar.component(.weekday, from: startDate(calendar: calendar)) // 1 = Sunday
        return weekday == 1 ? 7 : weekday - 1
    }

    /// Monday of the ISO week containing this day.
    public func startOfWeek(calendar: Calendar = .current) -> DayKey {
        adding(days: -(isoWeekday(calendar: calendar) - 1), calendar: calendar)
    }
}
