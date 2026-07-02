import Foundation
import PlaneAlertCore

var failures = 0
func check(_ condition: Bool, _ label: String) {
    if condition { print("✅ \(label)") } else { print("❌ \(label)"); failures += 1 }
}

// Date de référence fixe pour des tests déterministes
let now = Date(timeIntervalSince1970: 1_000_000)

// --- FlightPlanner ---
let meeting = EventInfo(id: "e1", title: "Réunion équipe", startDate: now.addingTimeInterval(2 * 3600), isAllDay: false)
let holiday = EventInfo(id: "e2", title: "Vacances", startDate: now.addingTimeInterval(3600), isAllDay: true)
let imminent = EventInfo(id: "e3", title: "Standup", startDate: now.addingTimeInterval(180), isAllDay: false)
let past = EventInfo(id: "e4", title: "Déjà commencé", startDate: now.addingTimeInterval(-60), isAllDay: false)

let flights = FlightPlanner.flights(from: [meeting, holiday, imminent, past], now: now)

check(flights.count == 2, "le planner ne garde que les événements futurs hors journée-entière")
check(flights.first?.title == "Standup", "les vols sont triés par date de déclenchement")
check(flights.first?.triggerDate == now, "un événement à moins de 5 min déclenche immédiatement")
check(flights.last?.triggerDate == meeting.startDate.addingTimeInterval(-300), "un événement normal déclenche 5 min avant")
check(flights.last?.eventStartDate == meeting.startDate, "le vol conserve l'heure de début de l'événement")
check(flights.first?.dedupKey == "e3@\(imminent.startDate.timeIntervalSince1970)", "la clé de dédup combine id d'événement et heure de début")

print(failures == 0 ? "\n🎉 Tous les tests passent" : "\n💥 \(failures) échec(s)")
exit(failures == 0 ? 0 : 1)
