import AppKit

// an extension's own little process, or someone trying out theirs. neither is the app
if CommandLine.arguments.dropFirst().first == "--extension-child" { ExtChild.run() }
if CommandLine.arguments.dropFirst().first == "--try" { ExtTry.run(Array(CommandLine.arguments.dropFirst(2))) }

let app = NSApplication.shared
MainActor.assumeIsolated {
    let delegate = AppDelegate()
    AppDelegate.shared = delegate
    app.delegate = delegate
}
app.setActivationPolicy(.accessory)
app.run()
