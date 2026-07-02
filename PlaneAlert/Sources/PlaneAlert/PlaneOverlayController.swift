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
        // orderOut + ARC (jamais close()) : la fenêtre est libérée par la
        // remise à nil, sans risque de double libération via isReleasedWhenClosed.
        window?.orderOut(nil)
        window = nil
        isFlying = false
        flyNextIfIdle()
    }
}
