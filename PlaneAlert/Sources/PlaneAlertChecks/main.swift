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

// --- FlightScheduler ---
// Ces tests utilisent de vrais Timer à échéance courte : on fait tourner la
// RunLoop principale pour les laisser se déclencher.
let scheduler = FlightScheduler()
var flown: [String] = []
scheduler.onFlight = { flown.append($0.title) }

let realNow = Date()
let soon = Flight(eventID: "s1", title: "Vol imminent",
                  eventStartDate: realNow.addingTimeInterval(300.2),
                  triggerDate: realNow.addingTimeInterval(0.2))

scheduler.reschedule([soon])
check(scheduler.nextFlight?.title == "Vol imminent", "nextFlight expose le vol en attente")
RunLoop.main.run(until: Date().addingTimeInterval(0.6))
check(flown == ["Vol imminent"], "le timer déclenche le vol à l'heure prévue")
check(scheduler.nextFlight == nil, "un vol effectué quitte la liste d'attente")

// Resynchronisation calendrier : le même vol re-présenté ne revole pas
scheduler.reschedule([soon])
RunLoop.main.run(until: Date().addingTimeInterval(0.4))
check(flown == ["Vol imminent"], "un même vol n'est jamais effectué deux fois")

// Événement supprimé du calendrier puis recréé → il revole
scheduler.reschedule([])
let soonAgain = Flight(eventID: "s1", title: "Vol imminent",
                       eventStartDate: soon.eventStartDate,
                       triggerDate: Date().addingTimeInterval(0.2))
scheduler.reschedule([soonAgain])
RunLoop.main.run(until: Date().addingTimeInterval(0.6))
check(flown == ["Vol imminent", "Vol imminent"], "un événement supprimé puis recréé revole")

// reschedule annule les timers précédents
let cancelled = Flight(eventID: "c1", title: "Annulé",
                       eventStartDate: Date().addingTimeInterval(600),
                       triggerDate: Date().addingTimeInterval(0.2))
scheduler.reschedule([cancelled])
scheduler.reschedule([])
RunLoop.main.run(until: Date().addingTimeInterval(0.5))
check(!flown.contains("Annulé"), "reschedule annule les timers précédemment programmés")

print(failures == 0 ? "\n🎉 Tous les tests passent" : "\n💥 \(failures) échec(s)")
exit(failures == 0 ? 0 : 1)
