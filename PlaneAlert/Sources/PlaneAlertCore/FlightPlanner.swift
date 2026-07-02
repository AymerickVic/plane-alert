import Foundation

/// Transforme les événements du calendrier en vols planifiés.
/// Logique pure : aucune dépendance à EventKit ni aux Timer.
public enum FlightPlanner {
    /// L'avion passe 5 minutes avant le début de l'événement.
    public static let leadTime: TimeInterval = 5 * 60

    public static func flights(from events: [EventInfo], now: Date) -> [Flight] {
        events
            .filter { !$0.isAllDay && $0.startDate > now }
            .map { event in
                Flight(
                    eventID: event.id,
                    title: event.title,
                    eventStartDate: event.startDate,
                    // Événement créé à moins de 5 min du début → décollage immédiat
                    triggerDate: max(now, event.startDate.addingTimeInterval(-leadTime))
                )
            }
            .sorted { $0.triggerDate < $1.triggerDate }
    }
}
