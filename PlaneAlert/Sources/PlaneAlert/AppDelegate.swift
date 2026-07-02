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
