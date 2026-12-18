import Foundation

public protocol PersistenceStore: Sendable {
    func load() throws -> AppState?
    func save(_ state: AppState) throws
    func deleteAll() throws
}

public enum PersistenceError: Error, CustomStringConvertible {
    case unsupportedSchema(Int)
    case corrupted(String)

    public var description: String {
        switch self {
        case .unsupportedSchema(let v): return "State schema \(v) is newer than this app supports."
        case .corrupted(let message): return "Saved state could not be read: \(message)"
        }
    }
}

/// Codable coding configuration shared by the store, exports and tests.
public enum StateCoding {
    public static func encoder(pretty: Bool = false) -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = pretty ? [.prettyPrinted, .sortedKeys] : [.sortedKeys]
        return encoder
    }

    public static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    /// Fractional seconds are dropped by ISO-8601; normalising keeps round-trips stable.
    public static func encode(_ state: AppState, pretty: Bool = false) throws -> Data {
        try encoder(pretty: pretty).encode(state)
    }

    public static func decode(_ data: Data) throws -> AppState {
        // Peek at the schema version before full decoding to support migrations.
        struct Header: Decodable { var schemaVersion: Int }
        let header = try decoder().decode(Header.self, from: data)
        guard header.schemaVersion <= AppState.currentSchemaVersion else {
            throw PersistenceError.unsupportedSchema(header.schemaVersion)
        }
        let migrated = try StateMigrations.migrate(data, from: header.schemaVersion)
        return try decoder().decode(AppState.self, from: migrated)
    }
}

/// Versioned migrations. Each step transforms raw JSON from version N to N+1.
public enum StateMigrations {
    public static func migrate(_ data: Data, from version: Int) throws -> Data {
        var data = data
        var current = version
        while current < AppState.currentSchemaVersion {
            switch current {
            case 1: data = try migrate1to2(data)
            default: break
            }
            current += 1
        }
        // Schema 2 is still unreleased and grows additively: development builds may
        // hold a schema-2 file from before a field existed. The step is idempotent.
        if version == 2 { data = try migrate1to2(data) }
        return data
    }

    /// Schema 2: recurring schedules, OFFLINE session origin, automatic
    /// immersive mode, wellness (wearables, energy check-ins) and daily plans. Every pre-existing session was started by the user.
    static func migrate1to2(_ data: Data) throws -> Data {
        guard var root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { return data }
        root["schemaVersion"] = 2
        if root["restrictionSchedules"] == nil { root["restrictionSchedules"] = [Any]() }
        if root["usageLimits"] == nil { root["usageLimits"] = [Any]() }
        if root["dailyPlans"] == nil { root["dailyPlans"] = [Any]() }
        if root["wellness"] == nil { root["wellness"] = ["connections": [Any](), "metrics": [Any](), "checkIns": [Any]()] }
        if var prefs = root["preferences"] as? [String: Any] {
            if prefs["automaticOfflineDuringActivities"] == nil { prefs["automaticOfflineDuringActivities"] = true }
            if prefs["showsDailyPlan"] == nil { prefs["showsDailyPlan"] = true }
            root["preferences"] = prefs
        }
        if let sessions = root["offlineSessions"] as? [[String: Any]] {
            root["offlineSessions"] = sessions.map { s -> [String: Any] in
                var s = s
                if s["origin"] == nil { s["origin"] = "manual" }
                return s
            }
        }
        return try JSONSerialization.data(withJSONObject: root, options: [.sortedKeys])
    }
}

/// Local-first JSON store with atomic writes and a rolling backup.
///
/// Rationale (see ARCHITECTURE.md): the state graph is small (thousands of
/// records at most), must be readable from app extensions via the App Group
/// container, must be exportable for the user, and must be easy to sync to
/// Supabase later. A single versioned JSON document satisfies all of these and
/// is fully testable without a simulator. It can be swapped for SwiftData
/// behind this protocol if data volume grows.
public final class FileStore: PersistenceStore, @unchecked Sendable {
    private let url: URL
    private let backupURL: URL
    private let queue = DispatchQueue(label: "app.exuvia.filestore")

    public init(directory: URL, fileName: String = "exuvia-state.json") {
        url = directory.appendingPathComponent(fileName)
        backupURL = directory.appendingPathComponent(fileName + ".bak")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    public func load() throws -> AppState? {
        try queue.sync {
            guard FileManager.default.fileExists(atPath: url.path) else { return nil }
            do {
                return try StateCoding.decode(try Data(contentsOf: url))
            } catch let error as PersistenceError {
                throw error
            } catch {
                // Fall back to the last good backup rather than losing everything.
                if FileManager.default.fileExists(atPath: backupURL.path), let backup = try? StateCoding.decode(try Data(contentsOf: backupURL)) {
                    return backup
                }
                throw PersistenceError.corrupted(String(describing: error))
            }
        }
    }

    public func save(_ state: AppState) throws {
        let data = try StateCoding.encode(state)
        try queue.sync {
            if FileManager.default.fileExists(atPath: url.path) {
                try? FileManager.default.removeItem(at: backupURL)
                try? FileManager.default.copyItem(at: url, to: backupURL)
            }
            #if os(iOS)
            try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            #else
            try data.write(to: url, options: [.atomic])
            #endif
        }
    }

    public func deleteAll() throws {
        try queue.sync {
            for target in [url, backupURL] where FileManager.default.fileExists(atPath: target.path) {
                try FileManager.default.removeItem(at: target)
            }
        }
    }
}

public final class InMemoryStore: PersistenceStore, @unchecked Sendable {
    private let lock = NSLock()
    private var state: AppState?
    public init(_ state: AppState? = nil) { self.state = state }
    public func load() throws -> AppState? { lock.lock(); defer { lock.unlock() }; return state }
    public func save(_ state: AppState) throws { lock.lock(); self.state = state; lock.unlock() }
    public func deleteAll() throws { lock.lock(); state = nil; lock.unlock() }
}

/// Shared identifiers between the app and its extensions.
public enum SharedContainer {
    public static let appGroupIdentifier = "group.app.exuvia.shared"

    public static func directory() -> URL {
        if let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier) {
            return url.appendingPathComponent("State", isDirectory: true)
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("EXUVIA", isDirectory: true)
    }
}
