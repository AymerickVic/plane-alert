import Foundation

/// Programme un Timer par vol et garantit qu'un vol ne part qu'une fois,
/// même si le calendrier est resynchronisé entre-temps.
public final class FlightScheduler {
    public var onFlight: ((Flight) -> Void)?
    public private(set) var pendingFlights: [Flight] = []
    private var timers: [Timer] = []
    private var flownKeys: Set<String> = []

    public init() {}

    public var nextFlight: Flight? {
        pendingFlights.min { $0.triggerDate < $1.triggerDate }
    }

    public func reschedule(_ flights: [Flight]) {
        timers.forEach { $0.invalidate() }
        timers.removeAll()

        // Oublie les vols effectués dont l'événement a disparu du calendrier,
        // pour qu'un événement supprimé puis recréé puisse revoler.
        flownKeys.formIntersection(Set(flights.map(\.dedupKey)))

        pendingFlights = flights.filter { !flownKeys.contains($0.dedupKey) }
        for flight in pendingFlights {
            // Une fireDate déjà passée déclenche au prochain tour de RunLoop :
            // c'est ce qui fait décoller immédiatement les événements imminents.
            let timer = Timer(fire: flight.triggerDate, interval: 0, repeats: false) { [weak self] _ in
                self?.fire(flight)
            }
            timer.tolerance = 1
            RunLoop.main.add(timer, forMode: .common)
            timers.append(timer)
        }
    }

    private func fire(_ flight: Flight) {
        flownKeys.insert(flight.dedupKey)
        pendingFlights.removeAll { $0.dedupKey == flight.dedupKey }
        onFlight?(flight)
    }
}
