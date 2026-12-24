import AppKit
import Observation
import PotassiumCore

/// What Music or Spotify is playing. They announce each change themselves; the cover and the place
/// in the song need macOS's permission, asked for the first time you open the notch while one is playing.
@MainActor @Observable final class NowPlaying {
    static let shared = NowPlaying()
    private(set) var title = ""
    private(set) var artist = ""
    private(set) var playing = false
    private(set) var length = 0.0
    private(set) var art: NSImage?
    private(set) var lyrics: Lyrics?
    private(set) var fetching = false       // the song or its cover
    private(set) var finding = false        // the lyrics
    private var position = 0.0
    private var at = Date()

    @ObservationIgnored private var app: String?
    @ObservationIgnored private var quits: NSObjectProtocol?
    @ObservationIgnored private var tokens: [NSObjectProtocol] = []
    @ObservationIgnored private var asks = 0
    @ObservationIgnored private var lyricsFor = ""
    @ObservationIgnored private var refused = false
    @ObservationIgnored private var clock: Timer?
    /// Asking makes macOS ask you, so not before you first open the notch. After that it can be straight away.
    @ObservationIgnored private var mayAsk = Home.defaults.bool(forKey: "playerAllowed")

    nonisolated private static let music = "com.apple.Music", spotify = "com.spotify.client"
    private var song: String { title + "\n" + artist }

    func elapsed(_ now: Date = Date()) -> Double {
        let t = position + (playing ? now.timeIntervalSince(at) : 0)
        return length > 0 ? min(length, max(0, t)) : max(0, t)
    }

    func start() {
        guard tokens.isEmpty else { return }
        for (name, id) in [("com.apple.Music.playerInfo", Self.music), ("com.spotify.client.PlaybackStateChanged", Self.spotify)] {
            tokens.append(DistributedNotificationCenter.default().addObserver(forName: .init(name), object: nil, queue: .main) { note in
                let i = note.userInfo, t = i?["Name"] as? String ?? "", a = i?["Artist"] as? String ?? "", s = i?["Player State"] as? String
                let ms = (i?["Total Time"] ?? i?["Duration"]) as? NSNumber, p = i?["Playback Position"] as? NSNumber
                MainActor.assumeIsolated { NowPlaying.shared.heard(id, t, a, s == "Playing", (ms?.doubleValue ?? 0) / 1000, p?.doubleValue) }
            })
        }
        // a paused song stays in the notch, so it has to go when its player does
        quits = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { n in
            let id = (n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
            MainActor.assumeIsolated { let s = NowPlaying.shared; if id != nil, id == s.app { s.clear(); Notch.shared.settle() } }
        }
    }

    func stop() {
        quits.map(NSWorkspace.shared.notificationCenter.removeObserver)
        quits = nil
        tokens.forEach { DistributedNotificationCenter.default().removeObserver($0) }
        tokens = []
        clear()
        refused = false
        SoundMeter.shared.follow(nil)
    }

    private func clear() { title = ""; artist = ""; playing = false; length = 0; position = 0; art = nil; lyrics = nil; lyricsFor = ""; app = nil; finding = false }

    private func heard(_ id: String, _ t: String, _ a: String, _ on: Bool, _ seconds: Double, _ place: Double?) {
        // a paused player shouldn't take over from the one that's playing
        if playing, let app, app != id, !on { return }
        // whatever we were waiting for was about an earlier moment
        asks += 1
        fetching = false
        guard !t.isEmpty else { if app == id || app == nil { clear() }; Notch.shared.settle(); return }
        let same = t == title && a == artist, was = elapsed()
        become(t, a, seconds)
        app = id
        position = place ?? (same ? was : 0)
        at = Date()
        playing = on
        if mayAsk { refresh() }
        findLyrics()
        Notch.shared.settle()
    }

    /// Called when the notch opens.
    func opened() { mayAsk = true; refresh() }

    /// Listens only while something is playing and there are bars to move.
    func meter() {
        let show = playing && Store.shared.prefs.notchSound && mayAsk && Home.testing == nil && !Motion.off && (Notch.shared.isUp || Lock.shared.locked)
        SoundMeter.shared.follow(show ? app : nil)
    }

    /// Checks the place in the song now and then, so the words don't drift from the voice.
    private func keepTime() {
        guard clock == nil else { return }
        clock = Timer.scheduledTimer(withTimeInterval: 8, repeats: true) { _ in
            MainActor.assumeIsolated { let s = NowPlaying.shared; if s.playing, s.lyrics != nil, s.mayAsk { s.refresh() } else { s.clock?.invalidate(); s.clock = nil } }
        }
    }

    /// Asks the player itself, for the cover and the exact place.
    private func refresh() {
        guard !refused, Home.testing == nil else { return }
        let running = [app, Self.spotify, Self.music].compactMap { $0 }.first { !NSRunningApplication.runningApplications(withBundleIdentifier: $0).isEmpty }
        guard let id = running else { return }
        asks += 1
        let mine = asks
        if title.isEmpty || art == nil { fetching = true }
        Task {
            let info = await Task.detached { Self.ask(id) }.value
            // the song moved on while we were asking, and a newer question is already out
            guard mine == asks else { return }
            guard case .playing(let t, let a, let on, let seconds, let place) = info else { if case .refused = info { refused = true }; fetching = false; return }
            if !Home.defaults.bool(forKey: "playerAllowed") { Home.defaults.set(true, forKey: "playerAllowed") }
            become(t, a, seconds)
            // the answer takes a moment to get back here
            app = id; playing = on; position = place; at = Date().addingTimeInterval(-0.04)
            if lyrics != nil { keepTime() }
            findLyrics()
            Notch.shared.settle()
            guard art == nil else { fetching = false; return }
            let wanted = song
            let d = await Task.detached { MusicCache.cover(wanted) ?? Self.cover(id, for: wanted) }.value
            guard mine == asks else { return }
            fetching = false
            if wanted == song, let d { art = NSImage(data: d) }
        }
    }

    /// The one place the song changes, so nothing from the last one can stay behind.
    private func become(_ t: String, _ a: String, _ seconds: Double) {
        length = seconds
        guard t != title || a != artist else { return }
        title = t; artist = a
        art = nil; lyrics = nil; lyricsFor = ""; finding = false
    }

    private enum Reply: Sendable { case refused, nothing, playing(String, String, Bool, Double, Double) }

    nonisolated private static func ask(_ id: String) -> Reply {
        let out = osascript("""
        tell application id "\(id)"
        if player state is stopped then return ""
        set t to current track
        return (name of t) & linefeed & (artist of t) & linefeed & ((player state is playing) as text) & linefeed & (duration of t) & linefeed & (player position)
        end tell
        """)
        guard let out else { return .refused }
        let p = out.components(separatedBy: "\n")
        guard p.count >= 5 else { return .nothing }
        let number = { (s: String) in Double(s.replacing(",", with: ".")) ?? 0 }
        return .playing(p[0], p[1], p[2] == "true", number(p[3]) / (id == spotify ? 1000 : 1), number(p[4]))
    }

    /// The cover, saved for next time. Nil if the song changed while it was coming.
    nonisolated private static func cover(_ id: String, for wanted: String) -> Data? {
        var found: Data?
        if id == spotify {
            if let s = osascript("tell application id \"\(id)\" to return artwork url of current track"), let u = URL(string: s), u.scheme == "https" { found = try? Data(contentsOf: u) }
        } else {
            let file = FileManager.default.temporaryDirectory.appending(path: "potassium-cover-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: file) }
            _ = osascript("""
            tell application id "\(id)" to set d to raw data of artwork 1 of current track
            set f to open for access POSIX file "\(file.path)" with write permission
            write d to f
            close access f
            """)
            found = try? Data(contentsOf: file)
        }
        guard let found, NSImage(data: found) != nil, case .playing(let t, let a, _, _, _) = ask(id), t + "\n" + a == wanted else { return nil }
        MusicCache.save(cover: found, wanted)
        return found
    }

    /// Nil when macOS or the player said no.
    nonisolated private static func osascript(_ source: String) -> String? {
        let p = Process(), out = Pipe()
        p.executableURL = URL(filePath: "/usr/bin/osascript")
        p.arguments = ["-e", source]
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return nil }
        let d = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return p.terminationStatus == 0 ? String(decoding: d, as: UTF8.self).trimmingCharacters(in: .newlines) : nil
    }

    enum Move: String { case toggle = "playpause", next = "next track", previous = "previous track" }

    func press(_ m: Move) {
        Feedback.tap()
        guard let id = app else {
            guard Permissions.shared.accessibility else { Pops.say("play something in music or spotify first", bad: true); return }
            return System.press(m == .toggle ? .play : m == .next ? .next : .previous)
        }
        Task {
            let ok = await Task.detached { Self.osascript("tell application id \"\(id)\" to \(m.rawValue)") != nil }.value
            if !ok { Pops.say("allow potassium to control it in system settings, automation", bad: true) }
        }
    }

    func jump(to seconds: Double) {
        guard length > 0 else { return }
        position = min(length, max(0, seconds)); at = Date()
        position == 0 || position == length ? Feedback.done() : Feedback.tick()
        System.seek(.to(Int(position))) { if let problem = $0 { Pops.say(problem, bad: true) } }
    }

    // MARK: lyrics

    /// Sends the song and artist to lrclib.net, once per song, and only while lyrics are on.
    func findLyrics() {
        guard Store.shared.prefs.lyrics else { lyrics = nil; lyricsFor = ""; finding = false; return }
        guard !title.isEmpty, lyricsFor != song, Home.testing == nil else { return }
        lyricsFor = song
        lyrics = nil
        finding = true
        let wanted = song, t = title, a = artist, seconds = length
        Task {
            let found = await Task.detached { await Self.lyrics(t, a, seconds) }.value
            guard wanted == song else { return }
            finding = false
            // offline isn't the same as having no lyrics, so it asks again next time
            guard let found else { lyricsFor = ""; return }
            lyrics = found.isEmpty ? nil : Lyrics(lrc: found)
            if lyrics != nil { if mayAsk { refresh() }; keepTime() }
            Notch.shared.settle()
        }
    }

    /// Empty when there are none, nil when we couldn't find out.
    nonisolated private static func lyrics(_ t: String, _ a: String, _ seconds: Double) async -> String? {
        if let kept = MusicCache.lyrics(t + "\n" + a) { return kept }
        var u = URLComponents(string: "https://lrclib.net/api/get")!
        u.queryItems = [.init(name: "track_name", value: t), .init(name: "artist_name", value: a)] + (seconds > 0 ? [.init(name: "duration", value: "\(Int(seconds.rounded()))")] : [])
        u.percentEncodedQuery = u.percentEncodedQuery?.replacing("+", with: "%2B")
        guard let url = u.url, let (d, r) = try? await URLSession(configuration: .ephemeral).data(from: url), let code = (r as? HTTPURLResponse)?.statusCode, code == 200 || code == 404 else { return nil }
        let text = ((try? JSONSerialization.jsonObject(with: d)) as? [String: Any])?["syncedLyrics"] as? String ?? ""
        MusicCache.save(lyrics: text, t + "\n" + a)
        return text
    }

    #if DEBUG
    func pretend(cover: NSImage) { art = cover }
    func pretend(lrc: String, at seconds: Double) { lyrics = Lyrics(lrc: lrc); position = seconds; at = Date(); Notch.shared.settle() }
    func pretend(paused: Bool) { playing = !paused; Notch.shared.settle() }
    func pretendWaiting() { clear(); fetching = true; finding = true; Notch.shared.settle() }
    func pretend(_ words: Bool) {
        fetching = false; finding = false
        title = "putthison"; artist = "bunii"; playing = true; length = 109.6; position = 34; at = Date(); app = Self.music
        art = NSImage(size: .init(width: 240, height: 240), flipped: false) { r in NSGradient(colors: [.systemIndigo, .systemPink, .systemOrange])!.draw(in: r, angle: 60); return true }
        // lines about the app, not the song's own words
        lyrics = words ? Lyrics(lrc: "[00:20.00]the words light up\n[00:28.00]one at a time\n[00:33.00]your lyrics show up right here as it plays\n[01:20.00]click one to jump there\n[01:30.00]neat right") : nil
        Notch.shared.settle()
    }
    #endif
}
