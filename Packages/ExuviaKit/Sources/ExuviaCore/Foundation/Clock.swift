import Foundation

/// Source of "now". Every engine receives time explicitly so behaviour is
/// deterministic and testable, and so that timers are always derived from
/// reference dates instead of accumulating ticks (which drift and break when
/// the app is suspended in the background).
public protocol Clock: Sendable {
    var now: Date { get }
}

public struct SystemClock: Clock {
    public init() {}
    public var now: Date { Date() }
}

/// A clock for tests, previews and snapshots.
public final class ManualClock: Clock, @unchecked Sendable {
    private let lock = NSLock()
    private var current: Date

    public init(_ date: Date) { current = date }

    public var now: Date {
        lock.lock(); defer { lock.unlock() }
        return current
    }

    public func advance(by seconds: TimeInterval) {
        lock.lock(); current = current.addingTimeInterval(seconds); lock.unlock()
    }

    public func set(_ date: Date) {
        lock.lock(); current = date; lock.unlock()
    }
}
