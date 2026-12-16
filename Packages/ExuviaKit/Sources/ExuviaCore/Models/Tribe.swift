import Foundation

// TRIBE — future social dimension.
//
// These types document the planned data model so persistence and sync can be
// designed with them in mind. They are intentionally NOT used by any screen in
// the MVP: no empty tabs, no fake social features. Before enabling them:
// privacy controls, blocking, reporting and moderation must exist (see ROADMAP.md).

public struct Friendship: Codable, Hashable, Sendable {
    public enum Status: String, Codable, Sendable { case pending, accepted, blocked }
    public var userId: UUID
    public var friendId: UUID
    public var status: Status
    public var createdAt: Date
}

public struct Tribe: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var ownerId: UUID
    public var isPrivate: Bool
    public var createdAt: Date
}

public struct TribeMember: Codable, Hashable, Sendable {
    public enum Role: String, Codable, Sendable { case owner, member }
    public var tribeId: UUID
    public var userId: UUID
    public var role: Role
    public var joinedAt: Date
}

public struct Challenge: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var tribeId: UUID
    public var title: String
    public var startsOn: DayKey
    public var endsOn: DayKey
    /// Collective target; there are no public individual rankings by design.
    public var collectiveTargetMinutes: Int
}

public struct ChallengeParticipant: Codable, Hashable, Sendable {
    public var challengeId: UUID
    public var userId: UUID
    public var joinedAt: Date
}

/// A voluntary group session. Each member starts OFFLINE on their own device;
/// nobody can control another person's device.
public struct GroupOfflineSession: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var tribeId: UUID?
    public var hostId: UUID
    public var mode: OfflineModeKind
    public var startedAt: Date
    public var plannedSeconds: Int
    public var participantIds: [UUID]
}
