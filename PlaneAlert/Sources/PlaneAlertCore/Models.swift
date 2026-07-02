import Foundation

/// Photographie minimale d'un événement calendrier, découplée d'EventKit
/// pour que la logique soit testable sans accès au vrai calendrier.
public struct EventInfo: Equatable {
    public let id: String
    public let title: String
    public let startDate: Date
    public let isAllDay: Bool

    public init(id: String, title: String, startDate: Date, isAllDay: Bool) {
        self.id = id
        self.title = title
        self.startDate = startDate
        self.isAllDay = isAllDay
    }
}

/// Un passage d'avion planifié.
public struct Flight: Equatable {
    public let eventID: String
    public let title: String
    public let eventStartDate: Date
    public let triggerDate: Date

    public init(eventID: String, title: String, eventStartDate: Date, triggerDate: Date) {
        self.eventID = eventID
        self.title = title
        self.eventStartDate = eventStartDate
        self.triggerDate = triggerDate
    }

    /// Identifie un vol de façon stable entre deux resynchronisations :
    /// même événement + même heure de début = même vol (les événements
    /// récurrents partagent un eventID, l'heure de début les distingue).
    /// Le titre est volontairement exclu : renommer un événement dont l'avion
    /// est déjà passé ne déclenche pas de second passage.
    public var dedupKey: String {
        "\(eventID)@\(eventStartDate.timeIntervalSince1970)"
    }
}
