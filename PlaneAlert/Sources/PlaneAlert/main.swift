import AppKit

let app = NSApplication.shared
app.setActivationPolicy(.accessory) // pas d'icône Dock
let delegate = AppDelegate()
app.delegate = delegate
app.run()
