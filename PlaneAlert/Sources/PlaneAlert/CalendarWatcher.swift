import AppKit
import EventKit
import PlaneAlertCore

/// Lit le Calendrier Apple et publie les événements des prochaines 24 h.
/// Republication automatique : changement dans le calendrier, réveil de
/// veille, et toutes les 15 min (fait glisser la fenêtre de 24 h).
final class CalendarWatcher {
    private let store = EKEventStore()
    private var refreshTimer: Timer?
    var onEventsChanged: (([EventInfo]) -> Void)?
    var onAccessDenied: (() -> Void)?

    func start() {
        store.requestFullAccessToEvents { [weak self] granted, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                if granted {
                    self.observeChanges()
                    self.publishEvents()
                } else {
                    self.onAccessDenied?()
                }
            }
        }
    }

    private func observeChanges() {
        NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged, object: store, queue: .main
        ) { [weak self] _ in
            self?.publishEvents()
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.publishEvents()
        }
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 15 * 60, repeats: true) { [weak self] _ in
            self?.publishEvents()
        }
    }

    private func publishEvents() {
        let now = Date()
        let predicate = store.predicateForEvents(
            withStart: now, end: now.addingTimeInterval(24 * 3600), calendars: nil
        )
        let events = store.events(matching: predicate).map { event in
            EventInfo(
                id: event.eventIdentifier ?? UUID().uuidString,
                title: event.title ?? "Événement",
                startDate: event.startDate,
                isAllDay: event.isAllDay
            )
        }
        onEventsChanged?(events)
    }
}
