import AppKit
import Observation
import PotassiumCore
import SwiftUI

@MainActor @Observable final class Loads: NSObject {
    static let shared = Loads()
    enum State: String, Codable { case waiting, going, paused, done, failed }
    struct File: Codable, Identifiable, Equatable {
        let id: String, url: URL
        var name: String, state = State.waiting, got: Int64 = 0, total: Int64 = 0, path = "", why = "", at = Date()
        var part: Double? { state == .done ? 1 : total > 0 ? min(1, Double(got) / Double(total)) : nil }
    }
    /// How fast each file was going at one moment.
    struct Tick { let t: Date; let by: [String: Double]; var all: Double { by.values.reduce(0, +) } }
    struct Offer: Equatable { let url: URL, name: String }

    private(set) var files: [File] = []
    private(set) var ticks: [Tick] = []
    private(set) var offer: Offer?
    /// For the closed notch, which has no need to hear about every little bit that arrives.
    private(set) var percent: Int?
    private(set) var lead: String?
    /// When the last one stopped, so the picture can settle before it rests.
    private(set) var rested = Date.distantPast
    @ObservationIgnored private var tasks: [String: URLSessionDownloadTask] = [:]
    @ObservationIgnored private var kept: [String: Data] = [:]
    @ObservationIgnored private var raw: [String: (got: Int64, total: Int64)] = [:]
    @ObservationIgnored private var last: [String: (got: Int64, at: Date, speed: Double)] = [:]
    @ObservationIgnored private var clock: Timer?
    @ObservationIgnored private var watch: Timer?
    @ObservationIgnored private var seen = 0
    @ObservationIgnored private var away: DispatchWorkItem?
    @ObservationIgnored private var loaded = false
    @ObservationIgnored private let file = Home.folder.appending(path: "downloads.json")
    @ObservationIgnored private lazy var session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.waitsForConnectivity = true
        c.httpMaximumConnectionsPerHost = 4
        return URLSession(configuration: c, delegate: self, delegateQueue: .main)
    }()

    var active: [File] { files.filter { $0.state == .going || $0.state == .waiting } }
    var speed: Double { active.isEmpty ? 0 : ticks.last?.all ?? 0 }
    /// How far along everything still going is.
    var part: Double? { let a = active.filter { $0.total > 0 }; return a.isEmpty ? nil : Double(a.reduce(0) { $0 + $1.got }) / Double(a.reduce(0) { $0 + $1.total }) }
    var left: Double? {
        let a = active
        guard speed > 1000, !a.isEmpty, a.allSatisfy({ $0.total > 0 }) else { return nil }
        return Double(a.reduce(0) { $0 + $1.total - $1.got }) / speed
    }
    func speed(_ id: String) -> Double { ticks.last?.by[id] ?? 0 }

    static let tints: [UInt32] = [0x5AA9FF, 0xB69CFF, 0x5BE0C0, 0xFF9F5A, 0xFF7DB0, 0xF2D35B]
    @ObservationIgnored private var inks: [String: Int] = [:]
    /// The first colour nothing else on the go is using.
    func tint(_ id: String) -> Color {
        if inks[id] == nil {
            let used = Set(files.filter { $0.id != id && $0.state != .done && $0.state != .failed }.compactMap { inks[$0.id] })
            inks[id] = Self.tints.indices.first { !used.contains($0) } ?? inks.count % Self.tints.count
        }
        return Color(hex: Self.tints[inks[id] ?? 0])
    }

    var folder: URL {
        let p = Store.shared.prefs.downloadsFolder
        if Home.testing != nil, p.isEmpty { return Home.folder.appending(path: "got", directoryHint: .isDirectory) }
        return p.isEmpty ? URL.downloadsDirectory : URL(filePath: p, directoryHint: .isDirectory)
    }

    // MARK: watching what you copy

    func load() {
        guard !loaded else { return }
        loaded = true
        files = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode([File].self, from: $0) } ?? []
        // whatever was going when potassium closed has to begin again
        for i in files.indices where files[i].state == .going || files[i].state == .waiting || files[i].state == .paused { files[i].state = .failed; files[i].why = "stopped when potassium closed"; files[i].got = 0 }
    }

    func sync() {
        let p = Store.shared.prefs, on = p.downloads && p.downloadsOffer
        if on, watch == nil {
            seen = NSPasteboard.general.changeCount
            watch = Timer.scheduledTimer(withTimeInterval: 0.8, repeats: true) { _ in MainActor.assumeIsolated { Loads.shared.look() } }
            watch?.tolerance = 0.4
        } else if !on { watch?.invalidate(); watch = nil; dismiss() }
        if !p.downloads { active.forEach { cancel($0.id) } }
    }

    private func look() {
        let board = NSPasteboard.general, n = board.changeCount
        guard n != seen else { return }
        seen = n
        // never makes macos ask you about pasting, and skips anything marked as private
        guard board.accessBehavior == .default || board.accessBehavior == .alwaysAllow, NSWorkspace.shared.frontmostApplication != .current,
              board.types?.contains(where: { $0.rawValue.contains("ConcealedType") || $0.rawValue.contains("TransientType") }) != true else { return }
        Task {
            guard let found = try? await board.detectedPatterns(for: [\.probableWebURL]), !found.isEmpty, board.changeCount == n,
                  let s = board.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines), s.count < 4000 else { return }
            noticed(s)
        }
    }

    func noticed(_ s: String) {
        guard let u = URL(string: s), let name = LinkFile.name(u), !active.contains(where: { $0.url == u }) else { return }
        guard Notch.shared.isUp else { return HUD.show("copied a file link. open potassium to download it") }
        withAnimation(Motion.wing) { offer = Offer(url: u, name: name) }
        Feedback.tap()
        Notch.shared.settle()
        wait(9)
    }
    /// Goes away by itself, unless you're pointing at it.
    func wait(_ s: Double?) {
        away?.cancel()
        guard let s else { return }
        let w = DispatchWorkItem { Loads.shared.dismiss() }
        away = w
        DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: w)
    }
    func dismiss() { away?.cancel(); guard offer != nil else { return }; withAnimation(Motion.wing) { offer = nil }; Notch.shared.settle() }
    func accept() { guard let o = offer else { return }; dismiss(); add(o.url) }

    // MARK: downloading

    @discardableResult func add(_ link: URL) -> Bool {
        load()
        var u = link
        let near = ["localhost", "127.0.0.1"].contains(u.host() ?? "") || u.host()?.hasSuffix(".local") == true
        if u.scheme?.lowercased() == "http", !near, var c = URLComponents(url: u, resolvingAgainstBaseURL: false) { c.scheme = "https"; u = c.url ?? u }
        guard ["https", "http"].contains(u.scheme?.lowercased() ?? ""), u.host() != nil else { return false }
        if active.contains(where: { $0.url == u }) { HUD.show("that’s already downloading"); return true }
        let last = LinkFile.safe((u.path(percentEncoded: false) as NSString).lastPathComponent)
        let f = File(id: UUID().uuidString, url: u, name: LinkFile.name(u) ?? (last == "download" ? u.host() ?? last : last))
        withAnimation(Motion.snap) { files.insert(f, at: 0) }
        start(f.id)
        Feedback.done()
        return true
    }

    private func start(_ id: String, _ resume: Data? = nil) {
        guard let i = files.firstIndex(where: { $0.id == id }) else { return }
        let t = resume.map { session.downloadTask(withResumeData: $0) } ?? session.downloadTask(with: files[i].url)
        t.taskDescription = id
        tasks[id] = t
        if resume == nil { files[i].got = 0; files[i].total = 0 }
        files[i].state = .waiting
        files[i].why = ""
        t.resume()
        if clock == nil {
            // a gap, not a slope, when nothing was going
            if let l = ticks.last, Date().timeIntervalSince(l.t) > 1 { ticks = [] }
            clock = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { _ in MainActor.assumeIsolated { Loads.shared.tick() } }
        }
        changed()
    }

    func pause(_ id: String) {
        guard let t = tasks.removeValue(forKey: id) else { return }
        set(id) { $0.state = .paused }
        Feedback.tap()
        t.cancel { d in DispatchQueue.main.async { MainActor.assumeIsolated { if let d { Loads.shared.kept[id] = d } } } }
        changed()
    }
    func resume(_ id: String) { Feedback.tap(); start(id, kept.removeValue(forKey: id)) }
    func cancel(_ id: String) { tasks.removeValue(forKey: id)?.cancel(); forget(id) }
    /// Takes it off the list. A finished file stays where it is.
    func forget(_ id: String) { kept[id] = nil; raw[id] = nil; last[id] = nil; withAnimation(Motion.snap) { files.removeAll { $0.id == id } }; changed() }
    func clear() { files.filter { $0.state == .done || $0.state == .failed }.forEach { forget($0.id) } }

    func open(_ f: File) { if FileManager.default.fileExists(atPath: f.path) { NSWorkspace.outside?.open(URL(filePath: f.path)) } else { HUD.show("that file has moved", bad: true) } }
    func reveal(_ f: File) { if FileManager.default.fileExists(atPath: f.path) { NSWorkspace.outside?.activateFileViewerSelecting([URL(filePath: f.path)]) } else { HUD.show("that file has moved", bad: true) } }

    private func set(_ id: String, _ edit: (inout File) -> Void) { if let i = files.firstIndex(where: { $0.id == id }) { edit(&files[i]) } }

    private func tick() {
        let now = Date()
        var by: [String: Double] = [:]
        for f in files where f.state == .going || f.state == .waiting {
            guard let r = raw[f.id] else { by[f.id] = 0; continue }
            let was = last[f.id] ?? (r.got, now.addingTimeInterval(-0.25), 0), dt = max(now.timeIntervalSince(was.at), 0.05)
            // smoothed, as data arrives in lumps
            let v = was.speed + (Double(max(0, r.got - was.got)) / dt - was.speed) * 0.35
            last[f.id] = (r.got, now, v)
            by[f.id] = v
            set(f.id) { $0.got = r.got; $0.total = max(r.total, 0); if $0.state == .waiting, r.got > 0 { $0.state = .going } }
        }
        ticks.append(Tick(t: now, by: by))
        ticks.removeAll { now.timeIntervalSince($0.t) > 45 }
        sum()
        if active.isEmpty { clock?.invalidate(); clock = nil; rested = now; changed() }
    }

    private func sum() {
        let p = part.map { Int($0 * 100) }, l = active.first?.id
        if p != percent { percent = p }
        if l != lead { lead = l }
    }

    private func changed() {
        sum()
        if let d = try? JSONEncoder().encode(files.prefix(60).map { $0 }) { try? d.write(to: file, options: .atomic); try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path) }
        Notch.shared.settle()
        Launcher.shared.loadsChanged()
    }

    fileprivate func fail(_ id: String, _ why: String) {
        tasks[id] = nil
        set(id) { $0.state = .failed; $0.why = why }
        Feedback.no()
        changed()
    }

    fileprivate func finished(_ id: String, _ temp: URL, _ r: URLResponse?) {
        guard let f = files.first(where: { $0.id == id }) else { return }
        if let h = r as? HTTPURLResponse, !(200..<300).contains(h.statusCode) { return fail(id, h.statusCode == 404 ? "the file isn’t there any more" : h.statusCode == 401 || h.statusCode == 403 ? "the site wants you to log in first" : "the site said no (\(h.statusCode))") }
        let named = LinkFile.safe(r?.suggestedFilename ?? f.name), web = ["html", "htm"]
        if r?.mimeType == "text/html", !web.contains(f.url.pathExtension.lowercased()) { return fail(id, "that link opens a web page, not a file") }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let base = (named as NSString).deletingPathExtension, ext = (named as NSString).pathExtension
            var to = folder.appending(path: named), n = 2
            while FileManager.default.fileExists(atPath: to.path) { to = folder.appending(path: base + " \(n)" + (ext.isEmpty ? "" : "." + ext)); n += 1 }
            try FileManager.default.moveItem(at: temp, to: to)
            // so macos checks it before it opens, the same as a browser's downloads
            var v = URLResourceValues()
            v.quarantineProperties = [kLSQuarantineAgentNameKey as String: "Potassium", kLSQuarantineTypeKey as String: kLSQuarantineTypeOtherDownload as String, kLSQuarantineDataURLKey as String: f.url]
            do { try to.setResourceValues(v) } catch { try? FileManager.default.removeItem(at: to); return fail(id, "macos couldn’t mark it as a download") }
            tasks[id] = nil
            let size = ((try? FileManager.default.attributesOfItem(atPath: to.path))?[.size] as? NSNumber)?.int64Value ?? f.got
            withAnimation(Motion.snap) { set(id) { $0.state = .done; $0.name = to.lastPathComponent; $0.path = to.path; $0.got = size; $0.total = size; $0.at = Date() } }
            // takes the place of its own progress on the shelf, ready to drag out
            if Notch.shared.isUp, Store.shared.prefs.downloadsNotch { withAnimation(Motion.snap) { Shelf.shared.land(to) } }
            changed()
            Feedback.done()
            if !(LauncherWindow.shared.isOpen && Launcher.shared.mode == .loads) { Pops.say("\(to.lastPathComponent) is here") }
        } catch { fail(id, (error as NSError).code == NSFileWriteOutOfSpaceError ? "there’s no room on this mac" : "couldn’t save it to \(folder.lastPathComponent)") }
    }

    static func size(_ b: Int64) -> String { b.formatted(.byteCount(style: .file)).lowercased() }
    static func rate(_ v: Double) -> (String, String) {
        v >= 1e9 ? (String(format: "%.1f", v / 1e9), "gb/s") : v >= 1e6 ? (String(format: v >= 1e8 ? "%.0f" : "%.1f", v / 1e6), "mb/s") : (String(Int((v / 1000).rounded())), "kb/s")
    }
    static func time(_ s: Double) -> String { s < 60 ? "\(max(1, Int(s.rounded()))) sec" : s < 3600 ? "\(Int((s / 60).rounded())) min" : String(format: "%.1f hours", s / 3600) }
}

extension Loads: URLSessionDownloadDelegate {
    nonisolated func urlSession(_ s: URLSession, downloadTask t: URLSessionDownloadTask, didWriteData: Int64, totalBytesWritten got: Int64, totalBytesExpectedToWrite total: Int64) {
        MainActor.assumeIsolated { if let id = t.taskDescription { raw[id] = (got, total) } }
    }
    nonisolated func urlSession(_ s: URLSession, downloadTask t: URLSessionDownloadTask, didResumeAtOffset at: Int64, expectedTotalBytes total: Int64) {
        MainActor.assumeIsolated { if let id = t.taskDescription { raw[id] = (at, total); last[id] = (at, Date(), 0) } }
    }
    nonisolated func urlSession(_ s: URLSession, downloadTask t: URLSessionDownloadTask, didFinishDownloadingTo temp: URL) {
        MainActor.assumeIsolated { if let id = t.taskDescription { finished(id, temp, t.response) } }
    }
    nonisolated func urlSession(_ s: URLSession, task t: URLSessionTask, didCompleteWithError e: Error?) {
        guard let e = e as NSError? else { return }
        MainActor.assumeIsolated {
            guard let id = t.taskDescription, tasks[id] === t else { return }       // paused or cancelled by you
            if let d = e.userInfo[NSURLSessionDownloadTaskResumeData] as? Data { kept[id] = d }
            fail(id, e.code == NSURLErrorAppTransportSecurityRequiresSecureConnection || e.code == NSURLErrorSecureConnectionFailed ? "the site has no secure link" : e.code == NSURLErrorCannotFindHost ? "that site can’t be found" : "the connection dropped")
        }
    }
}

// MARK: the picture

/// A river of data: one band for each file, as wide as it's fast, with bubbles going along with it.
struct LoadRiver: View {
    let m: Metrics
    private var loads: Loads { .shared }
    private static let behind = 0.4, span = 26.0
    private final class Eye { var top = 0.0, last = Date.distantPast, run = 0.0, speed = 0.0 }
    @State private var eye = Eye()
    @State private var still = true

    var body: some View {
        let on = !loads.active.isEmpty
        TimelineView(.animation(minimumInterval: Motion.off ? 0.25 : nil, paused: still && !on)) { t in
            ZStack(alignment: .topLeading) {
                river(t.date)
                numbers.padding(.horizontal, 16 * m.s).padding(.top, 12 * m.s)
            }
        }
        .frame(height: 150 * m.s)
        .background(Theme.over(0.035), in: .rect(cornerRadius: 16 * m.s, style: .continuous))
        .clipShape(.rect(cornerRadius: 16 * m.s, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16 * m.s, style: .continuous).strokeBorder(Theme.over(0.07)))
        .task(id: on) { still = false; if !on { try? await Task.sleep(for: .seconds(4)); if !Task.isCancelled { still = true } } }
    }

    private var numbers: some View {
        let a = loads.active, r = Loads.rate(loads.speed), done = loads.files.filter { $0.state == .done }.count
        return HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 1) {
                if a.isEmpty {
                    Text(done == 0 ? "nothing downloading" : "all done").font(.system(size: 22 * m.s, weight: .semibold))
                    Text(done == 0 ? "copy a link to a file, or paste one above" : "\(done) \(done == 1 ? "file" : "files") on the list").font(.system(size: 12 * m.s, weight: .medium)).foregroundStyle(Theme.dim)
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 5 * m.s) {
                        Text(r.0).font(.system(size: 32 * m.s, weight: .semibold)).monospacedDigit().contentTransition(.numericText(value: loads.speed))
                        Text(r.1).font(.system(size: 13 * m.s, weight: .medium)).foregroundStyle(Theme.dim)
                    }
                    .animation(Motion.snap, value: r.0)
                    Text("\(a.count) \(a.count == 1 ? "file" : "files")" + (loads.left.map { "  ·  \(Loads.time($0)) left" } ?? "")).font(.system(size: 12 * m.s, weight: .medium)).monospacedDigit().foregroundStyle(Theme.dim)
                }
            }
            .shadow(color: .black.opacity(0.5), radius: 6)
            Spacer()
            if let p = loads.part, !a.isEmpty {
                Circle().stroke(Theme.over(0.12), lineWidth: 4 * m.s)
                    .overlay(Circle().trim(from: 0, to: p).stroke(.white, style: .init(lineWidth: 4 * m.s, lineCap: .round)).rotationEffect(.degrees(-90)).animation(Motion.off ? nil : .linear(duration: 0.25), value: p))
                    .overlay(Text("\(Int(p * 100))").font(.system(size: 13 * m.s, weight: .semibold)).monospacedDigit())
                    .frame(width: 42 * m.s, height: 42 * m.s)
            }
        }
    }

    private func river(_ now: Date) -> some View {
        Canvas { c, size in
            let ticks = loads.ticks, at = now.addingTimeInterval(Motion.off ? 0 : -Self.behind), w = size.width - 26 * m.s, floor = size.height
            let dt = min(max(now.timeIntervalSince(eye.last), 0), 0.1)
            eye.last = now
            let peak = ticks.filter { now.timeIntervalSince($0.t) < Self.span }.map(\.all).max() ?? 0, want = max(peak * 1.7, 60_000)
            eye.top = eye.top == 0 || Motion.off ? want : eye.top + (want - eye.top) * (1 - exp(-dt * 3.5))
            let speed = loads.speed
            eye.speed += (speed - eye.speed) * (1 - exp(-dt * 3))
            // busier water runs quicker
            eye.run += dt * (0.25 + min(eye.speed / max(eye.top, 1), 1) * 1.5)
            func x(_ t: Date) -> CGFloat { w * (1 - at.timeIntervalSince(t) / Self.span) }
            let calm = Motion.off, top = eye.top, run = eye.run
            func y(_ v: Double, _ px: CGFloat) -> CGFloat { floor - 5 - (floor - 14 * m.s) * min(v / top, 1) - (calm ? 0 : sin(Double(px) * 0.022 + run * 3) * 2.4 + sin(Double(px) * 0.009 - run * 2) * 2) }

            // between two readings, so the front of it glides
            var pts = ticks.filter { $0.t <= at && at.timeIntervalSince($0.t) < Self.span + 1 }.map { (x($0.t), $0.by) }
            if let i = ticks.firstIndex(where: { $0.t > at }), i > 0 {
                let a = ticks[i - 1], b = ticks[i], f = at.timeIntervalSince(a.t) / max(b.t.timeIntervalSince(a.t), 0.001)
                pts.append((w, Dictionary(uniqueKeysWithValues: Set(a.by.keys).union(b.by.keys).map { k in (k, (a.by[k] ?? 0) + ((b.by[k] ?? 0) - (a.by[k] ?? 0)) * f) })))
            }
            var order: [String] = []
            for p in pts { for k in p.1.keys.sorted() where !order.contains(k) { order.append(k) } }

            if pts.count < 2 {
                // calm water while nothing's happening
                var line = Path()
                for i in 0...60 { let px = size.width * Double(i) / 60, py = floor - 22 * m.s - (Motion.off ? 0 : sin(Double(i) * 0.24 + eye.run * 4) * 3); i == 0 ? line.move(to: .init(x: px, y: py)) : line.addLine(to: .init(x: px, y: py)) }
                var under = line
                under.addLine(to: .init(x: size.width, y: floor)); under.addLine(to: .init(x: 0, y: floor)); under.closeSubpath()
                c.fill(under, with: .color(Theme.over(0.035)))
                c.stroke(line, with: .color(Theme.over(0.14)), lineWidth: 1.5)
                return
            }
            var base = pts.map { _ in 0.0 }
            for id in order {
                let tint = loads.tint(id), top = zip(base, pts).map { $0 + ($1.1[id] ?? 0) }
                func edge(_ v: [Double]) -> [CGPoint] { zip(v, pts).map { CGPoint(x: $1.0, y: y($0, $1.0)) } }
                func curve(_ p: [CGPoint], _ path: inout Path) { for i in 1..<p.count { let a = p[i - 1], b = p[i], mid = (a.x + b.x) / 2; path.addCurve(to: b, control1: .init(x: mid, y: a.y), control2: .init(x: mid, y: b.y)) } }
                let up = edge(top), low = edge(base)
                var line = Path()
                line.move(to: up[0]); curve(up, &line)
                var band = line
                let back = Array((base.allSatisfy { $0 == 0 } ? low.map { CGPoint(x: $0.x, y: floor) } : low).reversed())
                band.addLine(to: back[0]); curve(back, &band); band.closeSubpath()
                c.fill(band, with: .linearGradient(Gradient(colors: [tint.opacity(0.55), tint.opacity(0.1)]), startPoint: .init(x: 0, y: up.map(\.y).min() ?? 0), endPoint: .init(x: 0, y: floor)))
                c.drawLayer { g in g.addFilter(.shadow(color: tint.opacity(0.75), radius: 6)); g.stroke(line, with: .color(tint), style: .init(lineWidth: 2 * m.s, lineCap: .round, lineJoin: .round)) }
                // bubbles, more of them the faster it goes
                if !Motion.off {
                    let now = pts.last?.1[id] ?? 0, many = now > 500 ? 5 + Int(14 * min(now / eye.top, 1)) : 0
                    for b in 0..<many {
                        let s = Double(b) * 0.618 + Double(abs(id.hashValue % 97)) / 97, f = (s + eye.run * (0.10 + 0.05 * sin(s * 40))).truncatingRemainder(dividingBy: 1), px = w * f
                        guard let i = pts.lastIndex(where: { $0.0 <= px }) else { continue }
                        let a = y(base[i], px), z = y(top[i], px), py = a + (z - a) * (0.15 + 0.7 * abs(sin(s * 7 + eye.run))), r = (0.8 + 1.5 * abs(sin(s * 91))) * m.s
                        c.fill(Path(ellipseIn: .init(x: px - r, y: py - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.5 * sin(f * .pi))))
                    }
                }
                base = top
            }
            if speed > 0, let l = pts.last {
                let p = CGPoint(x: l.0, y: y(base[base.count - 1], l.0)), beat = Motion.off ? 0.5 : (sin(now.timeIntervalSinceReferenceDate * 5) + 1) / 2, r = (6 + 4 * beat) * m.s, d = 3.2 * m.s
                c.fill(Path(ellipseIn: .init(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.22)))
                c.fill(Path(ellipseIn: .init(x: p.x - d, y: p.y - d, width: d * 2, height: d * 2)), with: .color(.white))
            }
        }
        .accessibilityHidden(true)
    }
}

/// One file, filling up like a glass.
struct LoadRow: View {
    let id: String, on: Bool, m: Metrics
    private var loads: Loads { .shared }

    var body: some View {
        if let f = loads.files.first(where: { $0.id == id }) {
            let live = f.state == .going || f.state == .waiting, tint = loads.tint(id), flat = Motion.off || f.state != .going
            HStack(spacing: 11 * m.s) {
                Image(nsImage: NSWorkspace.shared.icon(for: .init(filenameExtension: (f.name as NSString).pathExtension) ?? .data)).resizable().frame(width: 28 * m.s, height: 28 * m.s)
                VStack(alignment: .leading, spacing: 2 * m.s) {
                    Text(f.name).font(.system(size: 13 * m.s, weight: .medium)).lineLimit(1).truncationMode(.middle)
                    Text(line(f)).font(.system(size: 11 * m.s, weight: .medium)).monospacedDigit().foregroundStyle(f.state == .failed ? Theme.danger : Theme.dim).lineLimit(1)
                }
                Spacer(minLength: 8)
                if live || f.state == .paused, let p = f.part { Text("\(Int(p * 100))%").font(.system(size: 13 * m.s, weight: .semibold)).monospacedDigit() }
                if live { small(.off, "pause") { loads.pause(id) } } else if f.state == .paused { small(.play, "carry on") { loads.resume(id) } }
                else if f.state == .failed { small(.restart, "try again") { loads.resume(id) } } else { small(.folder, "show in finder") { loads.reveal(f) } }
                small(.close, live ? "cancel" : "remove from the list") { live ? loads.cancel(id) : loads.forget(id) }
            }
            .padding(.leading, 11 * m.s).padding(.trailing, 7 * m.s).frame(height: 50 * m.s)
            .background {
                if f.state != .done, f.state != .failed {
                    TimelineView(.animation(minimumInterval: nil, paused: f.state != .going || Motion.off)) { t in
                        Canvas { c, size in
                            let edge = size.width * (f.part ?? 0), s = t.date.timeIntervalSinceReferenceDate
                            guard edge > 1 else { return }
                            // the front sloshes
                            var p = Path()
                            p.move(to: .zero)
                            for i in 0...12 { let y = size.height * Double(i) / 12; p.addLine(to: .init(x: edge + (flat ? 0 : sin(Double(i) * 0.6 + s * 4) * 3 + sin(Double(i) * 0.25 - s * 2.6) * 2), y: y)) }
                            p.addLine(to: .init(x: 0, y: size.height)); p.closeSubpath()
                            c.fill(p, with: .linearGradient(Gradient(colors: [tint.opacity(0.10), tint.opacity(f.state == .paused ? 0.14 : 0.34)]), startPoint: .zero, endPoint: .init(x: edge, y: 0)))
                        }
                        // glides between the numbers it gets
                        .animation(nil, value: f.got)
                    }
                }
            }
            .background(on ? Theme.over(0.09) : Theme.over(0.03)).clipShape(.rect(cornerRadius: 12 * m.s, style: .continuous))
            .padding(.vertical, 2 * m.s).contentShape(.rect)
            .accessibilityElement(children: .contain).accessibilityLabel(f.name).accessibilityValue(line(f))
        }
    }

    private func line(_ f: Loads.File) -> String {
        switch f.state {
        case .waiting: "waiting for \(f.url.host() ?? "the site")…"
        case .going: { let r = Loads.rate(loads.speed(f.id)); return "\(Loads.size(f.got))\(f.total > 0 ? " of " + Loads.size(f.total) : "")  ·  \(r.0) \(r.1)" }()
        case .paused: "paused at \(Loads.size(f.got))"
        case .done: "\(Loads.size(f.total))  ·  \(f.url.host() ?? "")"
        case .failed: f.why
        }
    }

    private func small(_ g: Glyph, _ name: String, _ act: @escaping () -> Void) -> some View { SmallButton(glyph: g, name: name, m: m, act: act) }
}

/// Under the notch, when you copy a link to a file.
struct NotchOffer: View {
    let offer: Loads.Offer
    static let height = 92.0
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 9) {
                Image(nsImage: NSWorkspace.shared.icon(for: .init(filenameExtension: (offer.name as NSString).pathExtension) ?? .data)).resizable().frame(width: 26, height: 26)
                VStack(alignment: .leading, spacing: 1) {
                    Text(offer.name).font(.system(size: 13, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                    Text("from \(offer.url.host() ?? "")").font(.system(size: 11)).foregroundStyle(Theme.dim).lineLimit(1).truncationMode(.head)
                }
            }
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                Pill("not now") { Loads.shared.dismiss() }
                Pill("download", strong: true) { Loads.shared.accept() }
            }
        }
        .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 12).frame(height: Self.height)
        .onHover { Loads.shared.wait($0 ? nil : 4) }
    }
}
