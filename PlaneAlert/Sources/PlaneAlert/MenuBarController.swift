import AppKit
import ServiceManagement
import PlaneAlertCore

/// Icône ✈️ dans la barre de menus : prochain vol, test, lancement au
/// démarrage, quitter.
final class MenuBarController: NSObject {
    private let statusItem: NSStatusItem
    private let nextFlightItem = NSMenuItem(title: "Aucun vol prévu", action: nil, keyEquivalent: "")
    private let launchAtLoginItem: NSMenuItem
    var onTestFlight: (() -> Void)?

    private static let settingsItemTag = 99

    override init() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        launchAtLoginItem = NSMenuItem(title: "Lancer au démarrage",
                                       action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        super.init()

        statusItem.button?.title = "✈️"

        let menu = NSMenu()
        menu.autoenablesItems = false

        nextFlightItem.isEnabled = false
        menu.addItem(nextFlightItem)
        menu.addItem(.separator())

        let testItem = NSMenuItem(title: "Tester l'avion", action: #selector(testFlight), keyEquivalent: "t")
        testItem.target = self
        menu.addItem(testItem)

        launchAtLoginItem.target = self
        launchAtLoginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(launchAtLoginItem)

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quitter", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))

        statusItem.menu = menu
    }

    func updateNextFlight(_ flight: Flight?) {
        if let flight {
            let formatter = DateFormatter()
            formatter.timeStyle = .short
            formatter.dateStyle = .none
            nextFlightItem.title = "Prochain vol : \(flight.title) à \(formatter.string(from: flight.eventStartDate))"
        } else {
            nextFlightItem.title = "Aucun vol prévu"
        }
    }

    func showAccessDenied() {
        nextFlightItem.title = "⚠️ Accès au calendrier refusé"
        guard statusItem.menu?.item(withTag: Self.settingsItemTag) == nil else { return }
        let openItem = NSMenuItem(title: "Ouvrir les Réglages Système…",
                                  action: #selector(openPrivacySettings), keyEquivalent: "")
        openItem.target = self
        openItem.tag = Self.settingsItemTag
        statusItem.menu?.insertItem(openItem, at: 1)
    }

    @objc private func testFlight() {
        onTestFlight?()
    }

    @objc private func toggleLaunchAtLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            // Échoue notamment quand l'app n'est pas bundlée (swift run) : sans gravité
            NSLog("Lancement au démarrage : échec du basculement — \(error)")
        }
        launchAtLoginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    @objc private func openPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
            NSWorkspace.shared.open(url)
        }
    }
}
