import AppKit
import CoreAudio
import Observation

/// Short things the notch shows and then puts away: volume, brightness, headphones, messages.
@MainActor @Observable final class Pops {
    static let shared = Pops()
    enum Pop: Equatable {
        case volume(Int, muted: Bool), brightness(Int), device(String, Int?), notice(String, bad: Bool)
        var tall: Bool { if case .device = self { return false }; return true }
    }
    private(set) var now: Pop?
    @ObservationIgnored private var hide: DispatchWorkItem?

    func show(_ p: Pop, for seconds: Double = 1.6) {
        hide?.cancel()
        now = p
        Notch.shared.settle()
        let w = DispatchWorkItem { Pops.shared.now = nil; Notch.shared.settle() }
        hide = w
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: w)
    }

    /// Something the notch has to say. Without a notch it goes where every other message goes.
    static func say(_ text: String, bad: Bool = false) {
        guard Notch.shared.isUp else { return HUD.show(text, bad: bad) }
        if bad { Feedback.no() }
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
        shared.show(.notice(text, bad: bad), for: bad ? 3 : 2.2)
    }
}

/// Watches the volume, and with Accessibility takes the volume and brightness keys so Apple's own pop-up stays away.
@MainActor final class Levels {
    static let shared = Levels()
    private var device = AudioObjectID(0)
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var on = false
    private var last: (Int?, Bool?) = (nil, nil)
    private static let queue = DispatchQueue.main
    private lazy var heard: AudioObjectPropertyListenerBlock = { _, _ in MainActor.assumeIsolated { Levels.shared.changed() } }
    private lazy var swapped: AudioObjectPropertyListenerBlock = { _, _ in MainActor.assumeIsolated { Levels.shared.follow(announce: true) } }

    private static var output = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    private static let watched = [0x766D7663 /* vmvc */, kAudioDevicePropertyMute].map { AudioObjectPropertyAddress(mSelector: $0, mScope: kAudioObjectPropertyScopeOutput, mElement: kAudioObjectPropertyElementMain) }

    func sync() {
        let want = Store.shared.prefs.notchVolume && Notch.shared.isUp
        if want != on {
            on = want
            if on {
                AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &Self.output, Self.queue, swapped)
                follow(announce: false)
            } else {
                AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &Self.output, Self.queue, swapped)
                unfollow()
            }
        }
        keys(on && Permissions.shared.accessibility && Home.testing == nil)
    }

    private func unfollow() {
        guard device != 0 else { return }
        for var a in Self.watched { AudioObjectRemovePropertyListenerBlock(device, &a, Self.queue, heard) }
        device = 0
    }

    private func follow(announce: Bool) {
        unfollow()
        guard let d = Audio.current(input: false) else { return }
        device = d
        for var a in Self.watched { AudioObjectAddPropertyListenerBlock(d, &a, Self.queue, heard) }
        last = (System.volume, System.isMuted)
        guard announce, Audio.isBluetooth(d) else { return }
        let name = Audio.name(d)
        Pops.shared.show(.device(name.lowercased(), nil), for: 4)
        Task {
            let level = await Batteries.read().first { $0.name == name }?.level
            if let level, case .device(let n, _) = Pops.shared.now { Pops.shared.show(.device(n, level), for: 3) }
        }
    }

    private func changed() {
        let now = (System.volume, System.isMuted)
        guard now != last else { return }
        last = now
        show()
    }

    private func show() {
        // the slider on the tools page already shows it
        let n = Notch.shared.model
        if n.open, n.page == .tools { return }
        guard let v = System.volume else { return }
        Pops.shared.show(.volume(v, muted: System.isMuted == true))
    }

    // MARK: keys

    private func keys(_ want: Bool) {
        if !want {
            if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
            if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
            tap = nil; source = nil
            return
        }
        guard tap == nil else { return }
        // 14 is "system defined", which is how the media keys arrive
        tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: 1 << 14, callback: { _, type, e, _ in
            MainActor.assumeIsolated { Levels.shared.pressed(type, e) ? nil : Unmanaged.passUnretained(e) }
        }, userInfo: nil)
        guard let tap else { return }
        source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    }

    /// True when we dealt with it. Anything we can't do is left for macOS.
    private func pressed(_ type: CGEventType, _ e: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput { if let tap { CGEvent.tapEnable(tap: tap, enable: true) }; return false }
        guard let n = NSEvent(cgEvent: e), n.type == .systemDefined, n.subtype.rawValue == 8 else { return false }
        let key = n.data1 >> 16 & 0xFFFF, down = n.data1 >> 8 & 0xFF == 0xA
        let mods = n.modifierFlags.intersection([.command, .option, .control, .shift])
        // ⌥ alone opens Apple's settings page, ⇧⌥ is their quarter step
        guard mods.isEmpty || mods == [.shift, .option] else { return false }
        let step = mods.isEmpty ? 6.25 : 1.5625
        func moved(_ v: Double, _ by: Double) -> Double { min(100, max(0, ((v / step).rounded() + by) * step)) }
        switch key {
        case 0, 1:
            guard let v = System.volume else { return false }
            if down {
                let to = Int(moved(Double(v), key == 0 ? 1 : -1).rounded())
                guard System.setVolume(to) else { return false }
                if to == 0 || to == 100 { Feedback.done() }
                last = (System.volume, System.isMuted)
                show()
            }
            return true
        case 7:
            guard let m = System.isMuted else { return false }
            if down { guard System.setMuted(!m) else { return false }; last = (System.volume, System.isMuted); show() }
            return true
        case 2, 3:
            guard let b = Brightness.value else { return false }
            if down {
                let to = moved(Double(b) * 100, key == 2 ? 1 : -1)
                guard Brightness.set(Float(to / 100)) else { return false }
                if to == 0 || to == 100 { Feedback.done() }
                Pops.shared.show(.brightness(Int(to.rounded())))
            }
            return true
        default: return false
        }
    }
}

/// The built-in screen. Apple has no public way to do this; if it goes, the keys go back to macOS.
@MainActor enum Brightness {
    private static let lib = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)
    private static var screen: CGDirectDisplayID? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 8), n: UInt32 = 0
        CGGetActiveDisplayList(8, &ids, &n)
        return ids.prefix(Int(n)).first { CGDisplayIsBuiltin($0) != 0 }
    }
    static var value: Float? {
        guard let lib, let screen, let f = dlsym(lib, "DisplayServicesGetBrightness") else { return nil }
        var v: Float = 0
        return unsafeBitCast(f, to: (@convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32).self)(screen, &v) == 0 ? v : nil
    }
    static func set(_ v: Float) -> Bool {
        guard let lib, let screen, let f = dlsym(lib, "DisplayServicesSetBrightness") else { return false }
        return unsafeBitCast(f, to: (@convention(c) (CGDirectDisplayID, Float) -> Int32).self)(screen, v) == 0
    }
}

@MainActor enum Audio {
    struct Device: Identifiable { let id: AudioObjectID; let name: String; let current: Bool }

    private static func address(_ s: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress { .init(mSelector: s, mScope: scope, mElement: kAudioObjectPropertyElementMain) }
    private static func number(_ d: AudioObjectID, _ a: AudioObjectPropertyAddress) -> UInt32? {
        var a = a, v = UInt32(0), size = UInt32(4)
        return AudioObjectGetPropertyData(d, &a, 0, nil, &size, &v) == noErr ? v : nil
    }
    static func current(input: Bool) -> AudioObjectID? {
        number(AudioObjectID(kAudioObjectSystemObject), address(input ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice)).flatMap { $0 == 0 ? nil : $0 }
    }
    static func name(_ d: AudioObjectID) -> String {
        var a = address(kAudioObjectPropertyName), v: Unmanaged<CFString>?, size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        return AudioObjectGetPropertyData(d, &a, 0, nil, &size, &v) == noErr ? (v?.takeRetainedValue() as String?) ?? "" : ""
    }
    static func isBluetooth(_ d: AudioObjectID) -> Bool {
        let t = number(d, address(kAudioDevicePropertyTransportType))
        return t == kAudioDeviceTransportTypeBluetooth || t == kAudioDeviceTransportTypeBluetoothLE
    }
    static func all(input: Bool) -> [Device] {
        var a = address(kAudioHardwarePropertyDevices), size = UInt32(0)
        let sys = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(sys, &a, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / 4)
        guard AudioObjectGetPropertyData(sys, &a, 0, nil, &size, &ids) == noErr else { return [] }
        let now = current(input: input)
        return ids.filter { d in
            var s = address(kAudioDevicePropertyStreams, input ? kAudioObjectPropertyScopeInput : kAudioObjectPropertyScopeOutput), n = UInt32(0)
            return AudioObjectGetPropertyDataSize(d, &s, 0, nil, &n) == noErr && n > 0 && number(d, address(kAudioDevicePropertyIsHidden)) != 1
        }.map { Device(id: $0, name: name($0), current: $0 == now) }
    }
    static func use(_ d: AudioObjectID, input: Bool) -> Bool {
        var a = address(input ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice), d = d
        return AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, 4, &d) == noErr
    }
}

/// Things connected over Bluetooth that say how charged they are.
enum Batteries {
    struct Level: Identifiable, Sendable, Equatable { let name: String; let level: Int; var id: String { name } }

    static func read() async -> [Level] {
        await Task.detached {
            guard let d = Shell.run("/usr/sbin/system_profiler", ["SPBluetoothDataType", "-json"], limit: 8)?.data(using: .utf8) else { return [] }
            return parse(d)
        }.value
    }

    static func parse(_ d: Data) -> [Level] {
        guard let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let top = j["SPBluetoothDataType"] as? [[String: Any]] else { return [] }
        return top.flatMap { $0["device_connected"] as? [[String: Any]] ?? [] }.flatMap { $0 }.compactMap { name, info in
            guard let info = info as? [String: Any] else { return nil }
            let found = ["device_batteryLevelMain", "device_batteryLevelLeft", "device_batteryLevelRight"].compactMap { (info[$0] as? String).flatMap { Int($0.filter(\.isNumber)) } }
            return found.min().map { Level(name: name, level: $0) }
        }
    }
}

enum Shell {
    /// What it printed, or nil if it failed or took too long. Call it off the main thread.
    static func run(_ tool: String, _ args: [String], limit: Double = 10) -> String? {
        let p = Process(), out = Pipe()
        p.executableURL = URL(filePath: tool)
        p.arguments = args
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        p.standardInput = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return nil }
        let stop = DispatchWorkItem { if p.isRunning { p.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + limit, execute: stop)
        let d = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        stop.cancel()
        return p.terminationStatus == 0 ? String(decoding: d, as: UTF8.self) : nil
    }
}
