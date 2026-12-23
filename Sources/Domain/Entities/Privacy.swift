import Foundation

/// The notice a student accepts before giving health data (LGPD art. 11, I: specific and highlighted consent).
/// Bump `currentVersion` whenever what is collected, why, or with whom it is shared changes. `docs/lgpd/inventory.json` carries the
/// same number and CI fails when they differ.
public enum HealthDataConsent {
    public static let currentVersion = 1
}

/// What the app holds about a person, in a file they can keep (LGPD art. 18, II and V).
public struct PersonalDataExport: Codable, Equatable, Sendable {
    public var exportedAt: Date
    public var name: String
    public var workouts: [WorkoutLog]
    public var plans: [WorkoutPlan]
    public var bodyMeasurements: [BodyCompositionCheckpoint]
    public var checkIns: [GymCheckIn]
    public var cards: [ActivityPost]
    public var externalActivities: [ExternalActivity]
    /// Listening history kept on this device only.
    public var songsPlayed: [TrackPlay]

    public init(exportedAt: Date, name: String, workouts: [WorkoutLog] = [], plans: [WorkoutPlan] = [], bodyMeasurements: [BodyCompositionCheckpoint] = [],
                checkIns: [GymCheckIn] = [], cards: [ActivityPost] = [], externalActivities: [ExternalActivity] = [], songsPlayed: [TrackPlay] = []) {
        self.exportedAt = exportedAt
        self.name = name
        self.workouts = workouts
        self.plans = plans
        self.bodyMeasurements = bodyMeasurements
        self.checkIns = checkIns
        self.cards = cards
        self.externalActivities = externalActivities
        self.songsPlayed = songsPlayed
    }

    public func json() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }
}

public enum AccountDeletionError: Error, Equatable, Sendable {
    case wrongPassword, offline, notConfigured, failed
}
