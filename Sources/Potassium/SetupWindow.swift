import AppKit
import SwiftUI

@MainActor @Observable final class SetupModel {
    var step = 0
    static let last = 7
}

@MainActor final class SetupWindow: NSObject, NSWindowDelegate {
    private static let shared = SetupWindow()
    private var window: NSWindow?
    private var model = SetupModel()

    static func open(step: Int = 0) { shared.present(step) }
    static func finish() { shared.window?.close() }

    private func present(_ step: Int) {
        model.step = min(max(step, 0), SetupModel.last)
        AppIndex.shared.refresh()
        if window == nil {
            let w = AppWindow.make(size: size(model.step), title: "potassium setup", color: Theme.setup, SetupView(model: model))
            w.styleMask.remove(.miniaturizable)
            w.delegate = self
            w.center()
            window = w
        }
        resize()
        AppDelegate.shared.showsWindow(true)
        if let window { AppWindow.front(window) }
    }

    private func size(_ step: Int) -> NSSize { step == 1 ? .init(width: 1000, height: 672) : .init(width: 760, height: 580) }

    static func go(_ step: Int) {
        // nothing to bring over if raycast isn't here
        var step = step
        if step == 6, RaycastPanel.installed == nil { step = shared.model.step < 6 ? 7 : 5 }
        withAnimation(Motion.step) { shared.model.step = step }
        Feedback.tap()
        shared.resize()
    }

    /// Grows and shrinks around its middle for the tour.
    private func resize() {
        guard let w = window else { return }
        let s = size(model.step), f = w.frame
        guard f.size != s else { return }
        var to = NSRect(x: (f.midX - s.width / 2).rounded(), y: (f.midY - s.height / 2).rounded(), width: s.width, height: s.height)
        if let v = w.screen?.visibleFrame { to.origin.y = max(v.minY, min(to.origin.y, v.maxY - s.height)); to.origin.x = max(v.minX, min(to.origin.x, v.maxX - s.width)) }
        if Motion.off || !w.isVisible { return w.setFrame(to, display: true) }
        NSAnimationContext.runAnimationGroup { c in
            c.duration = 0.45
            c.timingFunction = CAMediaTimingFunction(controlPoints: 0.32, 0.72, 0, 1)
            w.animator().setFrame(to, display: true)
        }
    }

    /// Closing early is fine. It won't come back unless you ask for it.
    func windowWillClose(_ notification: Notification) {
        window?.contentView = nil
        window = nil
        Store.shared.change { $0.setupDone = true }
        DispatchQueue.main.async { AppDelegate.shared.showsWindow(false) }
    }
}

struct SetupView: View {
    let model: SetupModel

    var body: some View {
        ZStack {
            Theme.setup
            switch model.step {
            case 0: Welcome().transition(.opacity)
            case 1: Tour().transition(.opacity)
            case 2: step("one key to open it", "press it anywhere. you can change it later.") { KeyStep() }
            case 3: step("pick what you want", "everything here can be changed later in settings.") { PickStep() }
            case 4: step("a few permissions", "only for what you just switched on. macos asks you to confirm each one.") { PermissionStep() }
            case 5: step("bring your ai", "ask questions straight from the launcher. set it up any time in settings.") { AIStep() }
            case 6: step("coming from raycast?", "bring your things over and hand potassium the shortcut. or just continue.") { ScrollView { RaycastPanel() }.scrollIndicators(.never).frame(height: 340) }
            default: Done()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .bottom) { if (2...6).contains(model.step) { footer } }
    }

    private func step(_ title: String, _ sub: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(spacing: 0) {
            Rise(0) {
                VStack(spacing: 8) {
                    Text(title).font(.system(size: 27, weight: .semibold)).tracking(-0.6).accessibilityAddTraits(.isHeader)
                    Text(sub).font(.system(size: 13.5)).foregroundStyle(Theme.dim).multilineTextAlignment(.center)
                }
            }
            .padding(.top, 56).padding(.bottom, 26)
            content().padding(.horizontal, 120)
            Spacer(minLength: 72)
        }
        .frame(width: 760, height: 580).transition(.opacity)
    }

    private var footer: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Theme.over(0.07)).frame(height: 1)
            HStack {
                Pill("back", height: 36, wide: 104) { SetupWindow.go(model.step - 1) }
                Spacer()
                HStack(spacing: 6) {
                    ForEach(1..<7, id: \.self) { i in Capsule().fill(i == model.step ? .white : Theme.over(0.2)).frame(width: i == model.step ? 20 : 6, height: 6) }
                }
                .accessibilityLabel("step \(model.step) of 6")
                Spacer()
                Pill("continue", strong: true, height: 36, wide: 104) { SetupWindow.go(model.step + 1) }.keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 22).frame(height: 71)
        }
        .frame(width: 760).background(Theme.setup)
    }
}

/// Slides up into place, one after another.
struct Rise<C: View>: View {
    let delay: Double
    @ViewBuilder let content: C
    @State private var up = false
    init(_ delay: Double, @ViewBuilder _ content: () -> C) { self.delay = delay; self.content = content() }
    var body: some View {
        content.opacity(up || Motion.off ? 1 : 0).offset(y: up || Motion.off ? 0 : 10)
            .onAppear { withAnimation(Motion.rise(delay)) { up = true } }
    }
}

private struct Welcome: View {
    @State private var drawn = false
    var body: some View {
        VStack(spacing: 0) {
            Drawing("girl-white.svg").aspectRatio(contentMode: .fit).frame(width: 220, height: 260)
                .mask(alignment: .top) {
                    LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.82), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom)
                        .frame(height: drawn || Motion.off ? 340 : 1).frame(maxHeight: .infinity, alignment: .top)
                }
                .onAppear { withAnimation(Motion.off ? nil : .easeInOut(duration: 1.5)) { drawn = true } }
                .accessibilityHidden(true)
            Rise(0.5) {
                VStack(spacing: 8) {
                    Text("potassium").font(.system(size: 36, weight: .semibold)).tracking(-1.1)
                    Text("a lightweight launcher, notch and lock screen for your mac.").font(.system(size: 14)).foregroundStyle(Theme.dim)
                }
            }
            .padding(.top, 16)
            Rise(0.75) {
                VStack(spacing: 14) {
                    Pill("get started", strong: true, height: 42, wide: 180) { SetupWindow.go(1) }.keyboardShortcut(.defaultAction)
                    Text("free. no account. about a minute.").font(.system(size: 12)).foregroundStyle(Theme.quiet)
                }
            }
            .padding(.top, 26)
            Spacer()
            Rise(1) { Credit(size: 12) }.padding(.bottom, 22)
        }
        .padding(.top, 46).frame(width: 760, height: 580)
    }
}

private struct KeyStep: View {
    var body: some View {
        let key = Store.shared.prefs.launcherKey, caps = key.caps
        VStack(spacing: 0) {
            Rise(0.1) {
                HStack(spacing: 14) { ForEach(Array(caps.enumerated()), id: \.offset) { cap($0.element) } }
            }
            .padding(.top, 16)
            Rise(0.18) {
                HStack(spacing: 10) {
                    choice("⌥ space", "recommended", .optionSpace)
                    choice("⌘ space", "replaces spotlight", .commandSpace)
                    choice("double-tap ⌘", "nothing to turn off", .doubleCommand)
                }
            }
            .padding(.top, 42)
            KeyNote().padding(.top, 22)
        }
    }

    private func cap(_ t: String) -> some View {
        Text(t).font(.system(size: 26, weight: .medium)).frame(width: t.count > 1 ? 230 : 92, height: 84)
            .background(LinearGradient(colors: [Color(hex: 0x25252A), Color(hex: 0x19191D)], startPoint: .top, endPoint: .bottom), in: .rect(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(LinearGradient(colors: [Theme.over(0.2), Theme.over(0.07)], startPoint: .top, endPoint: .center)))
            .background(Color(hex: 0x050506), in: .rect(cornerRadius: 18).offset(y: 5))
            .shadow(color: .black.opacity(0.5), radius: 15, y: 12)
    }

    private func choice(_ title: String, _ sub: String, _ key: LauncherKey) -> some View {
        let on = Store.shared.prefs.launcherKey == key
        return Button { withAnimation(Motion.snap) { Store.shared.change { $0.launcherKey = key } }; Feedback.tap() } label: {
            VStack(spacing: 4) { Text(title).font(.system(size: 13.5, weight: .semibold)); Text(sub).font(.system(size: 11)).foregroundStyle(Theme.quiet) }
                .frame(maxWidth: .infinity).frame(height: 62).background(Theme.over(on ? 0.1 : 0.04), in: .rect(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(on ? .white : Theme.over(0.07), lineWidth: on ? 1.5 : 1)).contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
    }
}

private struct PickStep: View {
    private let now: [(Glyph, String, String, WritableKeyPath<Prefs, Bool>)] = [
        (.search, "search files", "find and preview anything on this mac", \.files), (.window, "windows and menus", "switch windows, run any menu command", \.windows),
        (.calc, "calculator", "sums, units, time zones and dates", \.calculator), (.coin, "currency rates", "downloads daily rates from the european central bank", \.rates),
        (.smile, "emoji and symbols", "a picker, right in the launcher", \.emoji), (.text, "emoji as you type", "type :smile in any app. nothing you type is kept", \.emojiTyping),
        (.notch, "notch", "music, calendar, files, your mac and tools", \.notch), (.clip, "clipboard history", "text and pictures you copy, kept on this mac", \.clipboard),
        (.close, "quit on close", "closing an app’s last window quits it", \.quitOnClose), (.lyrics, "lyrics", "sends song and artist to lrclib.net to find them", \.lyrics),
    ]
    private let later: [(Glyph, String, String)] = [
        (.lock, "lock screen widgets", "widgets and music when locked"),
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 6) {
                ForEach(now, id: \.1) { g, name, sub, path in row(g, name, sub) { Toggle2(name, path) } }
                ForEach(later, id: \.1) { g, name, sub in row(g, name, sub) { Soon() }.opacity(0.5) }
            }
            .padding(.bottom, 20)
        }
        .scrollIndicators(.automatic).frame(height: 372)
        .mask { VStack(spacing: 0) { Color.black; LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 24) } }
    }

    private func row(_ g: Glyph, _ name: String, _ sub: String, @ViewBuilder _ right: () -> some View) -> some View {
        Card(radius: 14) {
            HStack(spacing: 13) {
                Tile(glyph: g, size: 28)
                VStack(alignment: .leading, spacing: 2) { Text(name).font(.system(size: 13, weight: .semibold)); Text(sub).font(.system(size: 12)).foregroundStyle(Theme.quiet) }
                Spacer()
                right()
            }
            .padding(.horizontal, 14).frame(height: 48)
        }
    }
}

private struct PermissionStep: View {
    var body: some View {
        let perms = Permissions.shared, why = perms.accessibilityReasons
        VStack(spacing: 8) {
            if why.isEmpty {
                Card(radius: 14) { Text("nothing you picked needs a permission. nice.").font(.system(size: 13)).foregroundStyle(Theme.dim).frame(maxWidth: .infinity).frame(height: 64) }
            } else {
                Card(radius: 14) {
                    HStack(spacing: 14) {
                        Tile(glyph: .keyboard, size: 30)
                        VStack(alignment: .leading, spacing: 3) { Text("accessibility").font(.system(size: 13, weight: .semibold)); Text("so it can " + why.joined(separator: ", ")).font(.system(size: 12)).foregroundStyle(Theme.quiet).lineLimit(2) }
                        Spacer()
                        if perms.accessibility { HStack(spacing: 6) { Icon(.tick, 13); Text("allowed") }.font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Theme.good).padding(.trailing, 4) }
                        else { Pill("allow", height: 30, wide: 82) { perms.askForAccessibility() } }
                    }
                    .padding(.horizontal, 14).frame(height: 64)
                }
            }
            Text("skip it and those features just stay quiet.\nchange your mind any time in system settings.").font(.system(size: 12)).lineSpacing(4).foregroundStyle(Theme.quiet).multilineTextAlignment(.center).padding(.top, 18)
        }
        .onAppear { perms.refresh(); perms.watch() }
    }
}

private struct AIStep: View {
    var body: some View {
        VStack(spacing: 8) {
            row("claude", "uses claude code on this mac, with your own login", white: true)
            row("your own key", "anthropic, openai, gemini, openrouter or a local model", white: false)
            Text("nothing is sent anywhere until you ask something.").font(.system(size: 12)).foregroundStyle(Theme.quiet).padding(.top, 14)
        }
    }

    private func row(_ name: String, _ sub: String, white: Bool) -> some View {
        Card(radius: 14) {
            HStack(spacing: 14) {
                if white { WhiteTile(glyph: .spark, size: 30) } else { Tile(glyph: name == "your own key" ? .tag : .spark, size: 30) }
                VStack(alignment: .leading, spacing: 3) { Text(name).font(.system(size: 13, weight: .semibold)); Text(sub).font(.system(size: 12)).foregroundStyle(Theme.quiet) }
                Spacer()
            }
            .padding(.horizontal, 14).frame(height: 64)
        }
    }
}

private struct Done: View {
    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            Rise(0) { Drawing("eyes-white.svg").frame(width: 92, height: 92) }.accessibilityHidden(true)
            Rise(0.1) {
                VStack(spacing: 8) {
                    Text("you’re set").font(.system(size: 30, weight: .semibold)).tracking(-0.8)
                    Text("press \(Store.shared.prefs.launcherKey.spoken) anywhere to open potassium.").font(.system(size: 14)).foregroundStyle(Theme.dim)
                }
            }
            .padding(.top, 14)
            Rise(0.2) {
                HStack(spacing: 10) {
                    Pill("open settings", height: 42, wide: 160) { SetupWindow.finish(); SettingsWindow.open(.features) }
                    Pill("try the launcher", strong: true, height: 42, wide: 160) {
                        SetupWindow.finish()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { LauncherWindow.shared.show() }
                    }
                    .keyboardShortcut(.defaultAction)
                }
            }
            .padding(.top, 28)
            Spacer()
            Button { SetupWindow.go(6) } label: { Text("back").font(.system(size: 12)).foregroundStyle(Theme.quiet).padding(8).contentShape(.rect) }.buttonStyle(.plain).padding(.bottom, 14)
        }
        .frame(width: 760, height: 580).transition(.opacity)
    }
}
