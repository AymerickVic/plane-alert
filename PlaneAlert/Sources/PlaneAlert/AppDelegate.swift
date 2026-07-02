import AppKit
import PlaneAlertCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let watcher = CalendarWatcher()
    private let scheduler = FlightScheduler()
    private let overlay = PlaneOverlayController()
    private var menuBar: MenuBarController!

    func applicationDidFinishLaunching(_ notification: Notification) {
        menuBar = MenuBarController()

        menuBar.onTestFlight = { [weak self] in
            self?.overlay.enqueueFlight(title: "Vol d'essai PlaneAlert")
        }

        scheduler.onFlight = { [weak self] flight in
            guard let self else { return }
            self.overlay.enqueueFlight(title: flight.title)
            self.menuBar.updateNextFlight(self.scheduler.nextFlight)
        }

        watcher.onEventsChanged = { [weak self] events in
            guard let self else { return }
            self.scheduler.reschedule(FlightPlanner.flights(from: events, now: Date()))
            self.menuBar.updateNextFlight(self.scheduler.nextFlight)
        }

        watcher.onAccessDenied = { [weak self] in
            self?.menuBar.showAccessDenied()
        }

        if CommandLine.arguments.contains("--test-flight") {
            overlay.enqueueFlight(title: "Vol d'essai PlaneAlert")
        }

        // L'accès calendrier plante hors bundle (.app) : --no-calendar permet
        // les runs de dev via `swift run`.
        if !CommandLine.arguments.contains("--no-calendar") {
            watcher.start()
        }
    }
}
