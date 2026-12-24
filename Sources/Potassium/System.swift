import AppKit
import CoreAudio

/// Things macOS can do, asked for politely.
enum System {
    // MARK: power

    static func lock() -> Bool {
        guard let lib = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_LAZY),
              let f = dlsym(lib, "SACLockScreenImmediate") else { return false }
        return unsafeBitCast(f, to: (@convention(c) () -> Int32).self)() == 0
    }

    static func sleep() { run("/usr/bin/pmset", ["sleepnow"]) }
    static func sleepDisplay() { run("/usr/bin/pmset", ["displaysleepnow"]) }
    static func screenSaver() { NSWorkspace.outside?.open(URL(filePath: "/System/Library/CoreServices/ScreenSaverEngine.app")) }

    /// These three bring up Apple's own "are you sure" window.
    static func restart(_ done: @escaping (String?) -> Void) { script("tell application \"loginwindow\" to «event aevtrrst»", done) }
    static func shutDown(_ done: @escaping (String?) -> Void) { script("tell application \"loginwindow\" to «event aevtrsdn»", done) }
    static func logOut(_ done: @escaping (String?) -> Void) { script("tell application \"loginwindow\" to «event aevtlogo»", done) }

    // MARK: toggles

    private static let sky = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)

    static var isDark: Bool { UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark" }

    static func setDark(_ on: Bool) -> Bool {
        guard let sky, let f = dlsym(sky, "SLSSetAppearanceThemeLegacy") else { return false }
        unsafeBitCast(f, to: (@convention(c) (Bool) -> Void).self)(on)
        return true
    }

    static var desktopIconsHidden: Bool { flag("StandardHideDesktopIcons", "com.apple.WindowManager") }
    static func setDesktopIconsHidden(_ on: Bool) { set("StandardHideDesktopIcons", on, "com.apple.WindowManager") }

    static var hiddenFilesShown: Bool { flag("AppleShowAllFiles", "com.apple.finder") }
    static func setHiddenFilesShown(_ on: Bool) {
        set("AppleShowAllFiles", on, "com.apple.finder")
        run("/usr/bin/killall", ["Finder"])     // macOS starts it again by itself
    }

    private static func flag(_ key: String, _ app: String) -> Bool {
        CFPreferencesAppSynchronize(app as CFString)
        let v = CFPreferencesCopyAppValue(key as CFString, app as CFString)
        return (v as? NSNumber)?.boolValue ?? ["1", "yes", "true"].contains((v as? String)?.lowercased() ?? "")
    }

    private static func set(_ key: String, _ on: Bool, _ app: String) {
        CFPreferencesSetAppValue(key as CFString, on as CFBoolean, app as CFString)
        CFPreferencesAppSynchronize(app as CFString)
    }

    static func ejectable() -> [URL] {
        let keys: [URLResourceKey] = [.volumeIsEjectableKey, .volumeIsRemovableKey, .volumeIsInternalKey, .volumeIsLocalKey, .volumeIsBrowsableKey]
        return (FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: .skipHiddenVolumes) ?? []).filter { u in
            guard u.path != "/", let v = try? u.resourceValues(forKeys: Set(keys)), v.volumeIsBrowsable == true, v.volumeIsLocal == true else { return false }
            return v.volumeIsEjectable == true || v.volumeIsRemovable == true || v.volumeIsInternal == false
        }
    }

    static func eject(_ done: @escaping (String) -> Void) {
        let all = ejectable()
        if all.isEmpty { return done("nothing to eject") }
        DispatchQueue.global().async {
            var stuck: [String] = []
            for u in all { do { try NSWorkspace.shared.unmountAndEjectDevice(at: u) } catch { stuck.append(u.lastPathComponent) } }
            DispatchQueue.main.async { done(stuck.isEmpty ? "ejected" : "still in use: " + stuck.joined(separator: ", ")) }
        }
    }

    static func emptyBin(_ done: @escaping (String?) -> Void) {
        script("tell application \"Finder\"\nif (count of items of trash) > 0 then empty trash\nend tell", done)
    }

    // MARK: media

    enum MediaKey: Int { case play = 16, next = 17, previous = 18 }

    /// The same as pressing the key on the keyboard, so it works with any player.
    static func press(_ key: MediaKey) {
        for down in [true, false] {
            let state = down ? 0xA : 0xB
            NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: .init(rawValue: UInt(state << 8)), timestamp: 0, windowNumber: 0,
                               context: nil, subtype: 8, data1: key.rawValue << 16 | state << 8, data2: -1)?.cgEvent?.post(tap: .cghidEventTap)
        }
    }

    enum Seek { case by(Int), to(Int) }

    /// There's no key for this, so it asks Music or Spotify directly. Never opens them.
    static func seek(_ s: Seek, _ done: @escaping (String?) -> Void) {
        let ids = ["com.spotify.client", "com.apple.Music"].filter { !NSRunningApplication.runningApplications(withBundleIdentifier: $0).isEmpty }
        guard !ids.isEmpty else { return done("seeking works with music and spotify") }
        let line = switch s {
        case .by(let n): "set player position to (player position + (\(n)))"
        case .to(let n): "set player position to \(max(0, n))"
        }
        let source = ids.map { "tell application id \"\($0)\"\nif player state is playing then\n\(line)\nreturn \"ok\"\nend if\nend tell" }.joined(separator: "\n") + "\nreturn \"idle\""
        script(source, output: { out, error in done(error ?? (out == "ok" ? nil : "nothing is playing")) })
    }

    // MARK: volume

    private static var output: AudioObjectID? {
        var a = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var id = AudioObjectID(0), size = UInt32(MemoryLayout<AudioObjectID>.size)
        return AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &id) == noErr && id != 0 ? id : nil
    }
    private static let loudness = AudioObjectPropertyAddress(mSelector: 0x766D7663 /* vmvc */, mScope: kAudioObjectPropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
    private static let silence = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyMute, mScope: kAudioObjectPropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)

    static var volume: Int? {
        guard let output else { return nil }
        var a = loudness, v = Float32(0), size = UInt32(MemoryLayout<Float32>.size)
        return AudioObjectGetPropertyData(output, &a, 0, nil, &size, &v) == noErr ? Int((v * 100).rounded()) : nil
    }

    static func setVolume(_ n: Int) -> Bool {
        guard let output else { return false }
        var a = loudness, v = Float32(min(100, max(0, n))) / 100
        guard AudioObjectSetPropertyData(output, &a, 0, nil, UInt32(MemoryLayout<Float32>.size), &v) == noErr else { return false }
        if n > 0, isMuted == true { _ = setMuted(false) }
        return true
    }

    static var isMuted: Bool? {
        guard let output else { return nil }
        var a = silence, v = UInt32(0), size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(output, &a, 0, nil, &size, &v) == noErr ? v != 0 : nil
    }

    static func setMuted(_ on: Bool) -> Bool {
        guard let output else { return false }
        var a = silence, v = UInt32(on ? 1 : 0)
        return AudioObjectSetPropertyData(output, &a, 0, nil, UInt32(MemoryLayout<UInt32>.size), &v) == noErr
    }

    // MARK: helpers

    private static func run(_ tool: String, _ args: [String]) {
        let p = Process()
        p.executableURL = URL(filePath: tool)
        p.arguments = args
        try? p.run()
    }

    private static func script(_ source: String, _ done: @escaping (String?) -> Void) { script(source, output: { done($1) }) }

    /// Runs off the main thread: these can sit waiting for a permission prompt.
    private static func script(_ source: String, output: @escaping (String, String?) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let p = Process(), out = Pipe(), err = Pipe()
            p.executableURL = URL(filePath: "/usr/bin/osascript")
            p.arguments = ["-e", source]
            p.standardOutput = out
            p.standardError = err
            var said = "", problem: String?
            do {
                try p.run()
                said = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
                let e = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                p.waitUntilExit()
                if p.terminationStatus != 0 { problem = e.contains("-1743") ? "allow it in system settings, automation" : "macos said no" }
            } catch { problem = "couldn't run that" }
            let result = said, why = problem
            DispatchQueue.main.async { output(result, why) }
        }
    }
}

/// Exchange rates from the European Central Bank. Fetched only when you type a
/// currency sum, at most twice a day, and nothing about the sum is sent.
@MainActor final class Rates {
    static let shared = Rates()
    private struct Saved: Codable { var at: Date; var rates: [String: Double] }
    private var saved: Saved?
    private var loading = false
    private var failedAt = Date.distantPast
    private let file = Home.folder.appending(path: "rates.json")
    static let source = URL(string: "https://www.ecb.europa.eu/stats/eurofxref/eurofxref-daily.xml")!

    var current: [String: Double] { Store.shared.prefs.rates ? (load()?.rates ?? [:]) : [:] }

    private func load() -> Saved? {
        if saved == nil, let d = try? Data(contentsOf: file) { saved = try? JSONDecoder().decode(Saved.self, from: d) }
        return saved
    }

    func refreshIfOld(_ done: @escaping () -> Void) {
        guard Store.shared.prefs.rates, !loading, Date().timeIntervalSince(failedAt) > 30, Date().timeIntervalSince(load()?.at ?? .distantPast) > 43200 else { return }
        loading = true
        Task {
            defer { loading = false }
            let session = URLSession(configuration: .ephemeral)
            guard let (data, reply) = try? await session.data(from: Self.source), (reply as? HTTPURLResponse)?.statusCode == 200 else { failedAt = Date(); return }
            var rates = ["EUR": 1.0]
            for m in String(decoding: data, as: UTF8.self).matches(of: /currency='([A-Z]{3})' rate='([0-9.]+)'/) { rates[String(m.1)] = Double(String(m.2)) }
            guard rates.count > 10 else { failedAt = Date(); return }
            let fresh = Saved(at: Date(), rates: rates)
            saved = fresh
            try? JSONEncoder().encode(fresh).write(to: file, options: .atomic)
            done()
        }
    }

    func forget() { saved = nil; try? FileManager.default.removeItem(at: file) }
}
