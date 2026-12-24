import AppKit

let app = NSApplication.shared
MainActor.assumeIsolated {
    let delegate = AppDelegate()
    AppDelegate.shared = delegate
    app.delegate = delegate
}
app.setActivationPolicy(.accessory)
app.run()
