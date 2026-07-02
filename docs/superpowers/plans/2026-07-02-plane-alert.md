# PlaneAlert Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** App macOS barre de menus qui fait traverser l'écran à un avion tirant une banderole avec le nom de l'événement, 5 minutes avant chaque événement du Calendrier Apple.

**Architecture:** Un package SwiftPM avec trois cibles : `PlaneAlertCore` (logique pure testable : planification des vols, déduplication), `PlaneAlert` (exécutable AppKit : overlay animé, barre de menus, EventKit) et `PlaneAlertChecks` (exécutable de tests maison). L'app est ensuite empaquetée en `.app` par un script (Info.plist + codesign ad hoc) — indispensable pour que macOS accorde l'accès au calendrier.

**Tech Stack:** Swift (mode langage 5, tools 5.9), AppKit, EventKit, Core Animation, ServiceManagement. Zéro dépendance externe.

## Global Constraints

- **Spec de référence :** `docs/superpowers/specs/2026-07-02-plane-alert-design.md`
- **Machine cible :** macOS 26.5, Swift 6.3.2, Command Line Tools UNIQUEMENT (pas d'Xcode). XCTest et Swift Testing sont INDISPONIBLES — les tests s'exécutent via `swift run PlaneAlertChecks` (exit 0 = succès, 1 = échec).
- **`swift-tools-version:5.9`** obligatoire (mode langage Swift 5 : pas d'annotations de concurrence strictes nécessaires).
- **Plateforme minimale :** `.macOS(.v14)` (requis pour `requestFullAccessToEvents` et `SMAppService`).
- **Délai fixe :** 300 secondes (5 min) avant le début de l'événement.
- **Bundle ID :** `com.aymerick.planealert`
- **Textes UI en français**, exactement : « Prochain vol : \<titre\> à \<HH:mm\> », « Aucun vol prévu », « Tester l'avion », « Lancer au démarrage », « Quitter », « ⚠️ Accès au calendrier refusé », « Ouvrir les Réglages Système… ».
- **Répertoire de travail :** toutes les commandes se lancent depuis `PlaneAlert/` à la racine du repo (`/Users/aymerickvictoire/Desktop/Projet Hackaton/PlaneAlert`).
- **Important :** ne JAMAIS lancer l'accès calendrier depuis un binaire non bundlé (`swift run`) — macOS tue le process (pas d'Info.plist avec usage description). D'où le drapeau `--no-calendar` pour les runs de dev.

---

### Task 1: Scaffold SPM + modèles + FlightPlanner (TDD)

**Files:**
- Create: `PlaneAlert/Package.swift`
- Create: `PlaneAlert/.gitignore`
- Create: `PlaneAlert/Sources/PlaneAlertCore/Models.swift`
- Create: `PlaneAlert/Sources/PlaneAlertCore/FlightPlanner.swift`
- Test: `PlaneAlert/Sources/PlaneAlertChecks/main.swift`

**Interfaces:**
- Consumes: rien (première tâche).
- Produces:
  - `struct EventInfo { let id: String; let title: String; let startDate: Date; let isAllDay: Bool }` (public, Equatable, init public membre à membre)
  - `struct Flight { let eventID: String; let title: String; let eventStartDate: Date; let triggerDate: Date; var dedupKey: String }` (public, Equatable, init public membre à membre)
  - `enum FlightPlanner { static let leadTime: TimeInterval; static func flights(from events: [EventInfo], now: Date) -> [Flight] }`

- [ ] **Step 1: Créer le squelette du package**

`PlaneAlert/Package.swift` :

```swift
// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "PlaneAlert",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "PlaneAlertCore"),
        .executableTarget(name: "PlaneAlertChecks", dependencies: ["PlaneAlertCore"])
    ]
)
```

`PlaneAlert/.gitignore` :

```
.build/
build/
.DS_Store
```

- [ ] **Step 2: Écrire les tests qui échouent**

`PlaneAlert/Sources/PlaneAlertChecks/main.swift` :

```swift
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
```

- [ ] **Step 3: Vérifier que les tests échouent**

Run: `cd PlaneAlert && swift run PlaneAlertChecks`
Expected: erreur de compilation « cannot find 'EventInfo' in scope » (les types n'existent pas encore — c'est notre « test rouge »).

- [ ] **Step 4: Implémenter les modèles**

`PlaneAlert/Sources/PlaneAlertCore/Models.swift` :

```swift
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
    public var dedupKey: String {
        "\(eventID)@\(eventStartDate.timeIntervalSince1970)"
    }
}
```

- [ ] **Step 5: Implémenter FlightPlanner**

`PlaneAlert/Sources/PlaneAlertCore/FlightPlanner.swift` :

```swift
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
```

- [ ] **Step 6: Vérifier que les tests passent**

Run: `cd PlaneAlert && swift run PlaneAlertChecks`
Expected: 6 lignes `✅`, `🎉 Tous les tests passent`, exit 0.

- [ ] **Step 7: Commit**

```bash
git add PlaneAlert/
git commit -m "feat: scaffold SPM + modèles + FlightPlanner (logique de planification pure)"
```

---

### Task 2: FlightScheduler — timers et déduplication (TDD)

**Files:**
- Create: `PlaneAlert/Sources/PlaneAlertCore/FlightScheduler.swift`
- Modify: `PlaneAlert/Sources/PlaneAlertChecks/main.swift` (ajout de tests AVANT le `print`/`exit` final)

**Interfaces:**
- Consumes: `Flight` (Task 1 — init membre à membre, `dedupKey`).
- Produces:
  - `final class FlightScheduler { init(); var onFlight: ((Flight) -> Void)?; var nextFlight: Flight? { get }; func reschedule(_ flights: [Flight]) }`
  - Comportement garanti : un vol déjà effectué (même `dedupKey`) n'est jamais redéclenché par un `reschedule` ultérieur, sauf si l'événement a d'abord disparu du calendrier (clé absente d'un `reschedule`) puis est revenu.

- [ ] **Step 1: Ajouter les tests qui échouent**

Dans `PlaneAlert/Sources/PlaneAlertChecks/main.swift`, insérer ce bloc juste AVANT les deux lignes finales (`print(failures == 0 ...)` / `exit(...)`) :

```swift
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
```

- [ ] **Step 2: Vérifier que les tests échouent**

Run: `cd PlaneAlert && swift run PlaneAlertChecks`
Expected: erreur de compilation « cannot find 'FlightScheduler' in scope ».

- [ ] **Step 3: Implémenter FlightScheduler**

`PlaneAlert/Sources/PlaneAlertCore/FlightScheduler.swift` :

```swift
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
```

- [ ] **Step 4: Vérifier que les tests passent**

Run: `cd PlaneAlert && swift run PlaneAlertChecks`
Expected: 12 lignes `✅` (6 du planner + 6 du scheduler), `🎉 Tous les tests passent`, exit 0.

- [ ] **Step 5: Commit**

```bash
git add PlaneAlert/
git commit -m "feat: FlightScheduler avec timers et déduplication des vols"
```

---

### Task 3: App AppKit — avion animé + barre de menus

**Files:**
- Modify: `PlaneAlert/Package.swift` (ajout de la cible exécutable `PlaneAlert`)
- Create: `PlaneAlert/Sources/PlaneAlert/main.swift`
- Create: `PlaneAlert/Sources/PlaneAlert/AppDelegate.swift`
- Create: `PlaneAlert/Sources/PlaneAlert/PlaneConvoyLayer.swift`
- Create: `PlaneAlert/Sources/PlaneAlert/PlaneOverlayController.swift`
- Create: `PlaneAlert/Sources/PlaneAlert/MenuBarController.swift`

**Interfaces:**
- Consumes: `Flight` (Task 1 : `.title`, `.eventStartDate`).
- Produces:
  - `final class PlaneOverlayController { func enqueueFlight(title: String) }` — file d'attente interne : les vols simultanés passent l'un après l'autre.
  - `final class MenuBarController: NSObject { override init(); var onTestFlight: (() -> Void)?; func updateNextFlight(_ flight: Flight?); func showAccessDenied() }`
  - `enum PlaneConvoyLayer { static func make(title: String, scale: CGFloat) -> CALayer }`
  - `AppDelegate` (sera réécrit en Task 5 pour brancher le calendrier).

_Pas de test automatisé possible pour du rendu AppKit : la vérification est visuelle, avec des critères précis (Step 8)._

- [ ] **Step 1: Ajouter la cible exécutable au Package.swift**

Remplacer intégralement `PlaneAlert/Package.swift` par :

```swift
// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "PlaneAlert",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "PlaneAlertCore"),
        .executableTarget(name: "PlaneAlert", dependencies: ["PlaneAlertCore"]),
        .executableTarget(name: "PlaneAlertChecks", dependencies: ["PlaneAlertCore"])
    ]
)
```

- [ ] **Step 2: Le calque « avion + banderole »**

`PlaneAlert/Sources/PlaneAlert/PlaneConvoyLayer.swift` :

```swift
import AppKit

/// Construit le calque complet « banderole ← corde ← avion », prêt à animer.
/// L'avion est le glyphe système ✈️ (qualité vectorielle, rendu par macOS).
enum PlaneConvoyLayer {

    static func make(title: String, scale: CGFloat) -> CALayer {
        let font = NSFont.systemFont(ofSize: 22, weight: .semibold)
        let textSize = (title as NSString).size(withAttributes: [.font: font])

        let bannerHeight = max(44, textSize.height + 18)
        let bannerWidth = textSize.width + 28
        let ropeLength: CGFloat = 34
        let planeSide: CGFloat = 52
        let totalWidth = bannerWidth + ropeLength + planeSide
        let midY = planeSide / 2 + 6

        let container = CALayer()
        container.bounds = CGRect(x: 0, y: 0, width: totalWidth, height: planeSide + 12)

        // Banderole : fond blanc, liseré rouge, coins arrondis
        let banner = CALayer()
        banner.bounds = CGRect(x: 0, y: 0, width: bannerWidth, height: bannerHeight)
        banner.position = CGPoint(x: bannerWidth / 2, y: midY)
        banner.backgroundColor = NSColor(calibratedWhite: 1.0, alpha: 0.92).cgColor
        banner.borderColor = NSColor.systemRed.cgColor
        banner.borderWidth = 2
        banner.cornerRadius = 8
        banner.shadowOpacity = 0.25
        banner.shadowOffset = CGSize(width: 0, height: -2)
        banner.shadowRadius = 3

        let label = CATextLayer()
        label.string = title
        label.font = font
        label.fontSize = 22
        label.foregroundColor = NSColor.black.cgColor
        label.alignmentMode = .center
        label.contentsScale = scale
        label.bounds = CGRect(x: 0, y: 0, width: textSize.width + 6, height: textSize.height)
        label.position = CGPoint(x: bannerWidth / 2, y: bannerHeight / 2)
        banner.addSublayer(label)

        // Corde entre la banderole et l'avion
        let rope = CAShapeLayer()
        let path = CGMutablePath()
        path.move(to: CGPoint(x: bannerWidth - 2, y: midY))
        path.addLine(to: CGPoint(x: bannerWidth + ropeLength, y: midY))
        rope.path = path
        rope.strokeColor = NSColor.darkGray.cgColor
        rope.lineWidth = 2

        // Avion : glyphe ✈️ rendu en image (CATextLayer rend mal les émojis couleur)
        let plane = CALayer()
        plane.bounds = CGRect(x: 0, y: 0, width: planeSide, height: planeSide)
        plane.position = CGPoint(x: bannerWidth + ropeLength + planeSide / 2, y: midY)
        plane.contentsScale = scale
        if let image = emojiImage("✈️", pointSize: planeSide - 8) {
            plane.contents = image
        }

        container.addSublayer(rope)
        container.addSublayer(banner)
        container.addSublayer(plane)
        return container
    }

    private static func emojiImage(_ emoji: String, pointSize: CGFloat) -> CGImage? {
        let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: pointSize)]
        let size = (emoji as NSString).size(withAttributes: attributes)
        guard size.width > 0, size.height > 0 else { return nil }
        let image = NSImage(size: size)
        image.lockFocus()
        (emoji as NSString).draw(at: .zero, withAttributes: attributes)
        image.unlockFocus()
        return image.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }
}
```

- [ ] **Step 3: La fenêtre overlay et l'animation de vol**

`PlaneAlert/Sources/PlaneAlert/PlaneOverlayController.swift` :

```swift
import AppKit
import QuartzCore

/// Fait traverser l'écran à l'avion. Gère une file d'attente : si un avion
/// est déjà en vol, le suivant attend son tour (événements simultanés).
/// La fenêtre overlay n'existe QUE pendant un vol.
final class PlaneOverlayController {
    private var pendingTitles: [String] = []
    private var isFlying = false
    private var window: NSWindow?

    private let flightDuration: CFTimeInterval = 10

    func enqueueFlight(title: String) {
        pendingTitles.append(title)
        flyNextIfIdle()
    }

    private func flyNextIfIdle() {
        guard !isFlying, !pendingTitles.isEmpty, let screen = NSScreen.main else { return }
        isFlying = true
        let title = pendingTitles.removeFirst()

        // Fenêtre transparente plein écran, au-dessus de tout, clics traversants
        let win = NSWindow(contentRect: screen.frame, styleMask: .borderless,
                           backing: .buffered, defer: false)
        win.backgroundColor = .clear
        win.isOpaque = false
        win.hasShadow = false
        win.ignoresMouseEvents = true
        win.level = .screenSaver
        win.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let contentView = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
        contentView.wantsLayer = true
        win.contentView = contentView

        let convoy = PlaneConvoyLayer.make(title: title, scale: screen.backingScaleFactor)
        contentView.layer?.addSublayer(convoy)

        // Vol de gauche à droite dans le tiers supérieur de l'écran
        let flightY = screen.frame.height * 0.75
        let startX = -convoy.bounds.width / 2
        let endX = screen.frame.width + convoy.bounds.width / 2

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        convoy.position = CGPoint(x: startX, y: flightY)
        CATransaction.commit()

        win.orderFrontRegardless()
        window = win

        // Balancement vertical (transaction implicite séparée : ne retarde
        // pas le bloc de complétion du vol principal)
        let bob = CABasicAnimation(keyPath: "position.y")
        bob.fromValue = flightY - 8
        bob.toValue = flightY + 8
        bob.duration = 1.2
        bob.autoreverses = true
        bob.repeatCount = .infinity
        bob.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        convoy.add(bob, forKey: "bob")

        // Traversée principale, avec complétion → atterrissage
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            self?.landPlane()
        }
        let fly = CABasicAnimation(keyPath: "position.x")
        fly.fromValue = startX
        fly.toValue = endX
        fly.duration = flightDuration
        fly.timingFunction = CAMediaTimingFunction(name: .linear)
        convoy.add(fly, forKey: "fly")
        CATransaction.setDisableActions(true)
        convoy.position = CGPoint(x: endX, y: flightY)
        CATransaction.commit()
    }

    private func landPlane() {
        window?.orderOut(nil)
        window = nil
        isFlying = false
        flyNextIfIdle()
    }
}
```

- [ ] **Step 4: La barre de menus**

`PlaneAlert/Sources/PlaneAlert/MenuBarController.swift` :

```swift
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
```

- [ ] **Step 5: AppDelegate minimal + point d'entrée**

`PlaneAlert/Sources/PlaneAlert/AppDelegate.swift` :

```swift
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let overlay = PlaneOverlayController()
    private var menuBar: MenuBarController!

    func applicationDidFinishLaunching(_ notification: Notification) {
        menuBar = MenuBarController()
        menuBar.onTestFlight = { [weak self] in
            self?.overlay.enqueueFlight(title: "Vol d'essai PlaneAlert")
        }
        if CommandLine.arguments.contains("--test-flight") {
            overlay.enqueueFlight(title: "Vol d'essai PlaneAlert")
        }
    }
}
```

`PlaneAlert/Sources/PlaneAlert/main.swift` :

```swift
import AppKit

let app = NSApplication.shared
app.setActivationPolicy(.accessory) // pas d'icône Dock
let delegate = AppDelegate()
app.delegate = delegate
app.run()
```

- [ ] **Step 6: Compiler**

Run: `cd PlaneAlert && swift build`
Expected: `Build complete!` sans erreur ni warning bloquant.

- [ ] **Step 7: Vérifier que les tests Core passent toujours**

Run: `cd PlaneAlert && swift run PlaneAlertChecks`
Expected: 12 `✅`, exit 0.

- [ ] **Step 8: Vérification visuelle**

Run: `cd PlaneAlert && swift run PlaneAlert --test-flight` (laisser tourner ~15 s puis Ctrl-C)
Expected — vérifier CHACUN de ces points :
1. Une icône ✈️ apparaît dans la barre de menus.
2. Un avion ✈️ tirant une banderole blanche à liseré rouge « Vol d'essai PlaneAlert » traverse l'écran de gauche à droite en ~10 s, dans le tiers supérieur, avec un léger balancement.
3. Pendant le vol, cliquer sur une fenêtre SOUS l'avion fonctionne normalement (clics traversants).
4. Le menu ✈️ contient « Aucun vol prévu » (grisé), « Tester l'avion », « Lancer au démarrage », « Quitter » — et « Tester l'avion » relance un vol.
5. « Quitter » ferme l'app proprement.

- [ ] **Step 9: Commit**

```bash
git add PlaneAlert/
git commit -m "feat: avion animé en overlay + barre de menus"
```

---

### Task 4: Empaquetage en .app (Info.plist + codesign)

**Files:**
- Create: `PlaneAlert/Resources/Info.plist`
- Create: `PlaneAlert/scripts/build-app.sh`

**Interfaces:**
- Consumes: le binaire `PlaneAlert` produit par `swift build -c release` (Task 3).
- Produces: `PlaneAlert/build/PlaneAlert.app` — bundle signé ad hoc, SEUL contexte où macOS accepte de demander l'accès au calendrier (Task 5 en dépend).

- [ ] **Step 1: Écrire l'Info.plist**

`PlaneAlert/Resources/Info.plist` :

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDevelopmentRegion</key>
	<string>fr</string>
	<key>CFBundleExecutable</key>
	<string>PlaneAlert</string>
	<key>CFBundleIdentifier</key>
	<string>com.aymerick.planealert</string>
	<key>CFBundleInfoDictionaryVersion</key>
	<string>6.0</string>
	<key>CFBundleName</key>
	<string>PlaneAlert</string>
	<key>CFBundleDisplayName</key>
	<string>PlaneAlert</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>CFBundleShortVersionString</key>
	<string>1.0</string>
	<key>CFBundleVersion</key>
	<string>1</string>
	<key>LSMinimumSystemVersion</key>
	<string>14.0</string>
	<key>LSUIElement</key>
	<true/>
	<key>NSCalendarsFullAccessUsageDescription</key>
	<string>PlaneAlert lit votre calendrier pour faire passer un avion 5 minutes avant chaque événement.</string>
	<key>NSCalendarsUsageDescription</key>
	<string>PlaneAlert lit votre calendrier pour faire passer un avion 5 minutes avant chaque événement.</string>
</dict>
</plist>
```

- [ ] **Step 2: Écrire le script de build**

`PlaneAlert/scripts/build-app.sh` :

```bash
#!/bin/bash
# Assemble PlaneAlert.app : binaire release + Info.plist + signature ad hoc.
# La signature ad hoc suffit pour un usage local ; macOS peut redemander
# l'autorisation calendrier après un rebuild (l'identité du code change).
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release

APP="build/PlaneAlert.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp .build/release/PlaneAlert "$APP/Contents/MacOS/PlaneAlert"
cp Resources/Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"

echo "✅ App construite : $APP"
echo "   Lancer avec : open $APP"
```

Puis : `chmod +x PlaneAlert/scripts/build-app.sh`

- [ ] **Step 3: Construire et vérifier le bundle**

Run: `cd PlaneAlert && ./scripts/build-app.sh`
Expected: `✅ App construite : build/PlaneAlert.app`, et `codesign -dv build/PlaneAlert.app` affiche `Signature=adhoc`.

- [ ] **Step 4: Vérification visuelle du bundle**

Run: `cd PlaneAlert && open build/PlaneAlert.app`
Expected :
1. Aucune icône dans le Dock (LSUIElement).
2. L'icône ✈️ apparaît dans la barre de menus.
3. « Tester l'avion » fait passer l'avion.
4. « Lancer au démarrage » se coche sans erreur dans les logs (`log stream` non nécessaire, l'état de la case suffit) — le recocher pour le désactiver si tu ne veux pas le garder.
5. Quitter l'app via le menu.

- [ ] **Step 5: Commit**

```bash
git add PlaneAlert/
git commit -m "feat: empaquetage .app avec Info.plist et signature ad hoc"
```

---

### Task 5: CalendarWatcher + câblage final + test de bout en bout

**Files:**
- Create: `PlaneAlert/Sources/PlaneAlert/CalendarWatcher.swift`
- Modify: `PlaneAlert/Sources/PlaneAlert/AppDelegate.swift` (remplacement intégral)

**Interfaces:**
- Consumes: `EventInfo`, `FlightPlanner.flights(from:now:)`, `FlightScheduler` (`.reschedule`, `.onFlight`, `.nextFlight`), `PlaneOverlayController.enqueueFlight(title:)`, `MenuBarController` (`.updateNextFlight`, `.showAccessDenied`, `.onTestFlight`).
- Produces: l'app complète et fonctionnelle.
  - `final class CalendarWatcher { func start(); var onEventsChanged: (([EventInfo]) -> Void)?; var onAccessDenied: (() -> Void)? }`

- [ ] **Step 1: Implémenter CalendarWatcher**

`PlaneAlert/Sources/PlaneAlert/CalendarWatcher.swift` :

```swift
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
```

- [ ] **Step 2: Câbler le tout dans AppDelegate**

Remplacer intégralement `PlaneAlert/Sources/PlaneAlert/AppDelegate.swift` par :

```swift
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
```

- [ ] **Step 3: Compiler et vérifier les tests Core**

Run: `cd PlaneAlert && swift build && swift run PlaneAlertChecks`
Expected: `Build complete!`, 12 `✅`, exit 0.

- [ ] **Step 4: Reconstruire le bundle**

Run: `cd PlaneAlert && ./scripts/build-app.sh && open build/PlaneAlert.app`
Expected: au premier lancement, macOS affiche la demande « "PlaneAlert" souhaite accéder à votre calendrier » avec le texte français de l'Info.plist. **Accorder l'accès complet.**

- [ ] **Step 5: Test de bout en bout (critères de succès de la spec)**

1. Créer dans l'app Calendrier un événement « Test avion » démarrant dans **7 minutes**.
2. Ouvrir le menu ✈️ : il affiche « Prochain vol : Test avion à \<HH:mm\> ».
3. Attendre ~2 minutes : l'avion passe avec la banderole « Test avion » (5 min avant le début).
4. Créer un événement démarrant dans **3 minutes** : l'avion passe immédiatement (cas < 5 min).
5. Créer un événement « Annulé » dans 10 min, puis le supprimer aussitôt : le menu ne le mentionne plus, aucun avion ne passe à H−5.
6. Créer un événement « journée entière » demain : le menu ne le compte pas comme prochain vol.

Expected: les 6 points se comportent comme décrit.

- [ ] **Step 6: Commit final**

```bash
git add PlaneAlert/
git commit -m "feat: lecture du Calendrier Apple et câblage complet de PlaneAlert"
```
