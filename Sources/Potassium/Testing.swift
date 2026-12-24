#if DEBUG
import AppKit
import SwiftUI

/// potassium://test?do=keys&keys=down,cmd+k  Only in debug builds, only in test mode.
@MainActor enum Testing {
    static func run(_ parts: URLComponents) {
        for item in parts.queryItems ?? [] {
            let v = item.value ?? ""
            switch item.name {
            case "keys": v.split(separator: ",").forEach { press(String($0)) }
            case "type": target.map { w in (w.firstResponder as? NSTextInputClient)?.insertText(v, replacementRange: NSRange(location: NSNotFound, length: 0)) }
            case "prefs": if let d = v.data(using: .utf8), let edit = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] { patch(edit) }
            case "setup": SetupWindow.open(step: Int(v) ?? 0)
            case "dump": dump(to: v)
            case "say": if let a = Asks.shared.all.first?.ask { Asks.shared.answer(a, v == "yes") }
            case "hide": LauncherWindow.shared.hide()
            // one letter at a time, like a person. | is return
            case "slowly": for (i, c) in v.enumerated() { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5 + 0.075 * Double(i) + (c == "|" ? 0.7 : 0)) { if c == "|" { press("return") } else { (target?.firstResponder as? NSTextInputClient)?.insertText(String(c), replacementRange: NSRange(location: NSNotFound, length: 0)) } } }
            case "rub": for _ in 0..<(Int(v) ?? 1) { target?.firstResponder?.doCommand(by: #selector(NSResponder.deleteBackward(_:))) }
            case "left": for _ in 0..<(Int(v) ?? 1) { target?.firstResponder?.doCommand(by: #selector(NSResponder.moveLeft(_:))) }
            case "tab": SettingsModel.shared.tab = Int(v) ?? 0
            case "notch": if v == "-1" { Notch.shared.hide() } else { Notch.shared.show(); Notch.shared.go(.init(rawValue: Int(v) ?? 0) ?? .home) }
            case "song": NowPlaying.shared.pretend(v == "words")
            // points at the notch over and over, at random spots and moments, and writes down every miss
            case "poke": let q = v.components(separatedBy: "|"); if q.count == 2 { Task { await poke(Int(q[0]) ?? 50, q[1]) } }
            case "cover": if let i = NSImage(contentsOf: URL(filePath: v)) { NowPlaying.shared.pretend(cover: i) }
            // timed words from a file, and how far into the song to be
            case "lrc": let q = v.components(separatedBy: "|"); if q.count == 2, let t = try? String(contentsOfFile: q[0], encoding: .utf8) { NowPlaying.shared.pretend(lrc: t, at: Double(q[1]) ?? 0) }
            case "pop": Pops.shared.show(v == "bright" ? .brightness(75) : v == "pods" ? .device("airpods pro", 82) : v == "say" ? .notice("timer set", bad: false) : .volume(Int(v) ?? 60, muted: false), for: 6)
            case "mode": LauncherWindow.shared.show(v == "terminal" ? .terminal : v == "loads" ? .loads : v == "walls" ? .walls : v == "shop" ? .shop : v == "ai" ? .argument("command:ai") : URL(string: v).map { .web($0) } ?? .root)
            case "snap": snap(to: v)
            // the widest hidden window's number, for a picture taken from outside
            case "note": if v == "new" { Notes.shared.show(new: true) } else if v == "list" { Notes.shared.browsing.toggle() } else { Notes.shared.show() }
            case "ntype": for c in v { c == "\n" ? Notes.shared.editor.insertNewline(nil) : Notes.shared.editor.insertText(String(c), replacementRange: .init(location: NSNotFound, length: 0)) }
            case "npic": if let d = try? Data(contentsOf: URL(filePath: v)) { Notes.shared.editor.add(picture: d, named: v) }
            case "ntick": let l = (Notes.shared.editor.string as NSString).lineRange(for: (Notes.shared.editor.string as NSString).range(of: v)); Notes.shared.editor.tick(l, true)
            // title of a window, then where to put the picture
            case "snapof": let p = v.components(separatedBy: "|"); if p.count == 2 { snap(to: p[1], NSApp.windows.first { $0.isVisible && $0.title == p[0] }) }
            case "load": if let u = URL(string: v) { Loads.shared.add(u) }
            case "noticed": Loads.shared.noticed(v)
            case "lpause": if let f = Loads.shared.files.first { f.state == .paused ? Loads.shared.resume(f.id) : Loads.shared.pause(f.id) }
            case "laccept": Loads.shared.accept()
            case "mirror":
                Mirror.shared.pretend(v == "video")
                let w = NSWindow(contentRect: .init(x: 200, y: -Home.offScreen, width: 380, height: 300), styleMask: [.borderless], backing: .buffered, defer: false)
                w.title = "mirror"; w.isReleasedWhenClosed = false
                w.contentView = NSHostingView(rootView: MirrorView(mirror: .shared).environment(\.colorScheme, .dark).foregroundStyle(Theme.text))
                w.setContentSize(w.contentView!.fittingSize); w.orderFrontRegardless()
            case "mic": Mic.shared.toggle()
            case "time": ScreenTime.shared.pretend(); ScreenTime.shared.week = v == "week"; LauncherWindow.shared.show(.time)
            case "gone": LauncherWindow.shared.show(.uninstall(AppEntry(path: v, name: "Thing", folded: "thing", bundleID: Bundle(path: v)?.bundleIdentifier)))
            case "everyday": SettingsWindow.open(.everyday); SettingsModel.shared.tab = Int(v) ?? 0
            case "page": SettingsWindow.open(SettingsPage(rawValue: v))
            case "chip": let q = v.lastIndex(of: ".").map { [String(v[..<$0]), String(v[v.index(after: $0)...])] } ?? []; if q.count == 2, let w = Extra(rawValue: q[0]) { let at: Extra.Place = q[1] == "home" ? .home : q[1] == "notch" ? .notch : .lock; w.show(at, !w.shows(at)) }
            case "word": LauncherWindow.shared.show(.dictionary(v))
            case "extra": if let e = Extra(rawValue: v) { LauncherWindow.shared.show(.extra(e)) }
            case "number": try? "\(NSApp.windows.filter { $0.isVisible && $0.frame.minY < -3000 }.max { $0.frame.width < $1.frame.width }?.windowNumber ?? 0)".write(toFile: v, atomically: true, encoding: .utf8)
            // out.png,milliseconds after now: several pictures of something moving
            case "slide": let q = v.components(separatedBy: "|"); if q.count == 2 { Notch.shared.record { try? $0.write(toFile: q[1], atomically: true, encoding: .utf8) }; q[0] == "shut" ? Notch.shared.hide() : Notch.shared.model.open ? Notch.shared.go(.init(rawValue: Int(q[0]) ?? 0) ?? .home) : Notch.shared.show(.init(rawValue: Int(q[0]) ?? 0) ?? .home) }
            // folder|pictures|milliseconds apart|notch or launcher: a little film, see-through behind
            case "roll": let q = v.components(separatedBy: "|"); if q.count == 4 { roll(q[0], Int(q[1]) ?? 30, Double(q[2]) ?? 40, notch: q[3] == "notch", sky: q[3] == "sky") }
            case "reel": for i in 0..<14 { DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(20 + i * 75)) { snap(to: v + String(format: "%02d.png", i), NSApp.windows.first { $0.contentView is NotchHost }) } }
            case "film": for (i, at) in [15, 60, 110, 170, 260, 420].enumerated() { DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(at)) { snap(to: v + "\(i).png") } }
            case "aipic": Task { await Snap.take(URL(filePath: v)) }
            case "wait": NowPlaying.shared.pretendWaiting()
            case "paused": NowPlaying.shared.pretend(paused: v == "1")
            case "skyat": SkyView.stillAt = Float(v) ?? 23.4
            case "sky": let n = v.split(separator: ",").compactMap { Int($0) }; n.count == 2 ? Sky.shared.pretend(n[0], n[1]) : Sky.shared.pretend()
            case "lock": if v == "1" { Lock.shared.show() } else if v == "words" { Lock.shared.toggleWords() } else if v == "art" { Lock.shared.toggleArt() } else if v.hasPrefix("note") { Lock.shared.note(Int(v.dropFirst(4)) ?? 1) } else { Lock.shared.hide() }
            case "ndrag": drag(v.split(separator: ",").compactMap { Double($0) }, NSApp.windows.first { $0.contentView is NotchHost })
            case "bright": if let n = Double(v) { _ = Brightness.set(Float(n)) }
            case "click": let p = v.split(separator: ",").compactMap { Double($0) }; if p.count == 2 { drag(p + p) }
            case "nclick": let p = v.split(separator: ",").compactMap { Double($0) }; if p.count == 2 { drag(p + p, NSApp.windows.first { $0 is NSPanel && $0.isVisible && $0.level.rawValue == Int(CGWindowLevelForKey(.mainMenuWindow)) + 3 }) }
            case "lclick": let p = v.split(separator: ",").compactMap { Double($0) }; if p.count == 2 { drag(p + p, NSApp.windows.first { $0 is Pane && $0.isVisible && $0.frame.height > 200 }) }
            // how far down the settings page to go, 0 to 1
            case "down":
                func find(_ v: NSView) -> [NSScrollView] { ((v as? NSScrollView).map { [$0] } ?? []) + v.subviews.flatMap(find) }
                if let w = NSApp.windows.first(where: { $0.isVisible && $0.title == "potassium settings" })?.contentView, let s = find(w).max(by: { ($0.documentView?.frame.height ?? 0) < ($1.documentView?.frame.height ?? 0) }), let d = s.documentView {
                    s.contentView.scroll(to: .init(x: 0, y: (d.frame.height - s.contentView.bounds.height) * (Double(v) ?? 0))); s.reflectScrolledClipView(s.contentView)
                }
            case "owns": try? Lock.shared.owns().write(toFile: v, atomically: true, encoding: .utf8)
            case "big": try? "\(Lock.shared.stage.big) \(Int(Lock.shared.stage.size.width)) \(Int(Lock.shared.stage.size.height))".write(toFile: v, atomically: true, encoding: .utf8)
            case "room": Notch.shared.pretendRoom = Double(v); Notch.shared.settle()
            case "link": Launcher.shared.pretend(link: v)
            case "arrange": LauncherWindow.shared.show(.arrange)
            case "home": try? "\(Store.shared.prefs.extHome) notch \(Notch.shared.model.open) wing \(Notch.shared.model.lyric?.wing ?? 0) live \(Notch.shared.model.live) launcher \(LauncherWindow.shared.isOpen) \(Launcher.shared.mode)".write(toFile: v, atomically: true, encoding: .utf8)
            case "plug": Power.shared.flash()
            case "timer": Timers.shared.add(Double(v) ?? 60, "tea")
            case "shelf": Shelf.shared.add([URL(filePath: v)])
            case "drag": drag(v.split(separator: ",").compactMap { Double($0) })
            default: break
            }
        }
    }

    /// The biggest hidden window, drawn by the app itself on a mid grey.
    private static func snap(to path: String, _ window: NSWindow? = nil) {
        guard let v = window?.contentView ?? NSApp.windows.filter({ $0.isVisible && $0.frame.minY < -3000 }).max(by: { $0.frame.width < $1.frame.width })?.contentView, let r = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return }
        v.cacheDisplay(in: v.bounds, to: r)
        let i = NSImage(size: v.bounds.size, flipped: false) { b in NSColor(white: 0.45, alpha: 1).setFill(); b.fill(); r.draw(in: b); return true }
        if let t = i.tiffRepresentation, let b = NSBitmapImageRep(data: t) { try? b.representation(using: .png, properties: [:])?.write(to: URL(filePath: path)) }
    }

    /// Kept in memory until the end, as saving each one would slow it all down. times.txt says when each was taken.
    private static func roll(_ folder: String, _ count: Int, _ every: Double, notch: Bool, sky: Bool) {
        var kept: [(Double, NSBitmapImageRep)] = []
        let began = CACurrentMediaTime()
        let t = Timer(timeInterval: every / 1000, repeats: true) { t in
            MainActor.assumeIsolated {
                let w = notch ? NSApp.windows.first { $0.contentView is NotchHost } : NSApp.windows.first { $0 is LauncherPanel && $0.isVisible }
                if let v = w?.contentView, let r = v.bitmapImageRepForCachingDisplay(in: v.bounds) { v.cacheDisplay(in: v.bounds, to: r); kept.append((CACurrentMediaTime() - began, r)) }
                if sky { SkyView.stillAt += Float(every / 1000); Sky.shared.again() }
                guard kept.count >= count || CACurrentMediaTime() - began > 40 else { return }
                t.invalidate()
                try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
                for (i, k) in kept.enumerated() { try? k.1.representation(using: .png, properties: [:])?.write(to: URL(filePath: folder + String(format: "/%04d.png", i))) }
                try? kept.map { String(format: "%.4f", $0.0) }.joined(separator: "\n").write(toFile: folder + "/times.txt", atomically: true, encoding: .utf8)
            }
        }
        RunLoop.main.add(t, forMode: .common)
    }

    private static func patch(_ edit: [String: Any]) {
        Store.shared.change { p in
            guard var all = (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(p))) as? [String: Any] else { return }
            all.merge(edit) { _, new in new }
            if let d = try? JSONSerialization.data(withJSONObject: all), let q = try? JSONDecoder().decode(Prefs.self, from: d) { p = q }
        }
    }

    /// x1,y1,x2,y2 from the window's top left.
    private static func drag(_ p: [Double], _ window: NSWindow? = nil) {
        guard p.count == 4, let w = window ?? target else { return }
        func send(_ t: NSEvent.EventType, _ x: Double, _ y: Double) {
            NSEvent.mouseEvent(with: t, location: .init(x: x, y: w.frame.height - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1).map { NSApp.postEvent($0, atStart: false) }
        }
        // from another thread, as a held slider keeps the main one busy
        for i in 0...21 {
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.5 + 0.016 * Double(i)) {
                RunLoop.main.perform(inModes: [.common, .eventTracking]) {
                    MainActor.assumeIsolated {
                        let t = Double(min(i, 20)) / 20
                        send(i == 0 ? .leftMouseDown : i == 21 ? .leftMouseUp : .leftMouseDragged, p[0] + (p[2] - p[0]) * t, p[1] + (p[3] - p[1]) * t)
                    }
                }
                CFRunLoopWakeUp(CFRunLoopGetMain())
            }
        }
    }

    private static func dump(to path: String) {
        let l = Launcher.shared
        var out = "open \(LauncherWindow.shared.isOpen) mode \(l.mode) query '\(l.query)' selected \(l.selected) count \(l.count) sheet \(l.sheet?.title ?? "-") confirming \(l.confirming ?? "-")\n"
        out += "clear \(Store.shared.prefs.clear) grain \(Store.shared.prefs.grain) tone \(Store.shared.prefs.skinTone)\n"
        out += "bright \(Brightness.value ?? -1) volume \(System.volume ?? -1) muted \(System.isMuted ?? false)\n"
        out += "timings " + LauncherWindow.shared.timings.map { String(format: "%.1f", $0) }.joined(separator: " ") + "\n"
        let n = Notch.shared.model
        out += "notch open \(n.open) page \(n.page) live \(n.live) words \(n.words) size \(n.left) \(n.right) \(n.height) shown \(n.shown) wide \(n.wide) pointer \(NSEvent.mouseLocation)\n"
        out += "web \(MiniWeb.shared.url?.absoluteString ?? "-") '\(MiniWeb.shared.title)' loading \(MiniWeb.shared.loading) problem \(MiniWeb.shared.problem ?? "-")\n"
        out += "ai \(Asker.shared.provider.name) now \(AIModels.shared.current?.id ?? "nil") effort \(Asker.shared.effort) deep \(Asker.shared.deep) team \(Asker.shared.team) blind \(AIModels.shared.blind ?? "no") pics \(Asker.shared.pictures.count) chats \(Chats.shared.rows.count) models \(AIModels.shared.list(Asker.shared.provider).map(\.name))\n"
        func inks(_ v: NSView) -> [Ink] { (v as? Ink).map { [$0] } ?? v.subviews.flatMap(inks) }
        for w in NSApp.windows { for i in w.contentView.map(inks) ?? [] { out += "ink \(i.about)\n" } }
        out += "sessions claude \(Sessions.shared.rows.filter { !$0.codex }.count) codex \(Sessions.shared.rows.filter(\.codex).count) looking \(Sessions.shared.looking) going \(Talks.shared.going.count) next \(Asker.shared.next.count) folder \(Asker.shared.folder ?? "-") thread \(Asker.shared.source?.id ?? "-") more \(Asker.shared.more) turns \(Asker.shared.turns.count)\n"
        out += "asks \(Asks.shared.all.map { "\($0.ask.title): \($0.ask.detail) fits \($0.ask.fits)" }) up \(Asks.shared.up != nil)\n"
        out += "notes \(Notes.shared.rows.map(\.title)) open \(Notes.shared.open ?? "-") words \(Notes.shared.words) unsaved \(Notes.shared.unsaved)\n"
        for f in Loads.shared.files { out += "load \(f.name) \(f.state) \(f.got)/\(f.total) \(f.why) \(f.path)\n" }
        out += "loads speed \(Int(Loads.shared.speed)) ticks \(Loads.shared.ticks.count) offer \(Loads.shared.offer?.name ?? "-")\n"
        out += "mic muted \(Mic.shared.muted) \(Mic.shared.name)\n"
        out += "sky \(SkyView.cost) ms locks \(Extra.allCases.filter { $0.shows(.lock) }.map(\.rawValue)) ext \(Store.shared.prefs.extensions) limits \(ClaudeUsage.shared.limits.map { "\($0.name) \($0.used)" })\n"
        let sp = SpeedTest.shared
        out += "speed \(sp.stage) \(sp.downs.count) \(sp.ups.count) \(sp.short) \(sp.delay ?? 0) \(sp.busyDelay ?? 0)\n"
        if let t = Asker.shared.turns.last { out += "long \(t.answer.count) \(t.state)\n" }
        for t in Asker.shared.turns where !t.steps.isEmpty { out += "steps \(t.steps)\n" }
        for t in Asker.shared.turns { out += "turn \(t.state) [\(t.model)] \(t.question) -> \(t.answer.replacing("\n", with: "⏎").prefix(200))\n" }
        for t in Terms.shared.all { out += "tab \(t.id == Terms.shared.selected ? "*" : " ") \(t.name) | \(t.logo ?? t.glyph.rawValue.prefix(6).description) | \(t.program) | \(t.folder) | busy \(t.busy) \(t.screen.cols)x\(t.screen.rows)\n" }
        if l.mode == .terminal, let t = Terms.shared.current { out += t.screen.screen.joined(separator: "\n") + "\n" }
        for s in l.sections { out += "[\(s.title)]\n" + s.items.prefix(12).map { "  \($0.title) | \($0.sub) | \($0.kind) | \($0.calc?.outputTag ?? "")\n" }.joined() }
        try? out.write(toFile: path, atomically: true, encoding: .utf8)
    }

    private static var target: NSWindow? { NSApp.keyWindow ?? (Home.offScreen > 0 ? NSApp.windows.first { $0 is LauncherPanel && $0.isVisible } : nil) }
    private static let codes: [String: UInt16] = ["down": 125, "up": 126, "left": 123, "right": 124, "return": 36, "esc": 53, "tab": 48, "space": 49, "back": 51]
    private static func poke(_ times: Int, _ file: String) async {
        let n = Notch.shared, real = Notch.pointer
        func rest(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }
        var missed: [String] = [], stuck = 0
        for i in 0..<times {
            let r = n.reach, top = r.maxY - 20
            let far = NSPoint(x: r.midX, y: r.minY - 400), spot = NSPoint(x: .random(in: r.minX + 2...r.maxX - 2), y: i % 2 == 0 ? top : .random(in: r.minY + 2...top))
            Notch.pointer = { spot }
            // every third time nobody says the pointer arrived, only that the shape changed
            if i % 3 == 2 { n.pretendRoom = i % 2 == 0 ? 200 : 400; n.settle() } else { n.look() }
            await rest(20); n.settle()
            await rest(180)
            if !n.model.open, n.isPointedAt { missed.append("\(i) \(Int(spot.x - r.midX)),\(Int(top - spot.y))") }
            Notch.pointer = { far }
            n.look()
            await rest(i % 4 == 0 ? 190 : 420)
            if n.model.open { stuck += 1 }
        }
        Notch.pointer = real
        try? "\(times) tries, \(missed.count) missed, \(stuck) stuck open. \(missed.prefix(8))".write(toFile: file, atomically: true, encoding: .utf8)
    }
    private static func press(_ s: String) {
        guard let w = target else { return }
        var mods: NSEvent.ModifierFlags = [], parts = s.split(separator: "+").map(String.init)
        let key = parts.removeLast()
        for m in parts { mods.insert(m == "cmd" ? .command : m == "alt" ? .option : m == "ctrl" ? .control : .shift) }
        var letters: [String: UInt16] = [:]
        for c in UInt16(0)..<50 { letters[KeyCombo.name(c).lowercased(), default: c] = min(letters[KeyCombo.name(c).lowercased()] ?? c, c) }
        guard let code = codes[key] ?? letters[key],
              let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: mods, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil,
                                       characters: key == "space" ? " " : key, charactersIgnoringModifiers: key == "space" ? " " : key, isARepeat: false, keyCode: code) else { return }
        w.sendEvent(e)
    }
}
#endif
