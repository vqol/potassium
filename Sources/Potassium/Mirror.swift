import AppKit
@preconcurrency import AVFoundation
import Observation
import SwiftUI

/// The camera, on only while the little window is open.
@MainActor @Observable final class Mirror: NSObject, NSPopoverDelegate {
    static let shared = Mirror()
    enum State: Equatable { case off, starting, on, denied, none, fake }
    struct Camera: Identifiable, Equatable { let id: String, name: String }
    private(set) var state = State.off
    private(set) var cameras: [Camera] = []
    private(set) var current = ""
    private(set) var since: Date?          // recording since
    private(set) var flash = 0
    private(set) var last: URL?
    private(set) var thumb: NSImage?
    // Stopping the camera needs a moment of the main thread, so if the main thread is waiting for the camera, both wait for ever.
    // So: once it exists, the session and everything joined to it is only touched on `queue`. The preview is made once and kept.
    @ObservationIgnored private let session = AVCaptureSession()
    @ObservationIgnored private(set) lazy var film: AVCaptureVideoPreviewLayer = { let l = AVCaptureVideoPreviewLayer(session: session); l.videoGravity = .resizeAspectFill; return l }()
    @ObservationIgnored private let photo = AVCapturePhotoOutput()
    @ObservationIgnored private let movie = AVCaptureMovieFileOutput()
    @ObservationIgnored private let queue = DispatchQueue(label: "potassium.mirror")
    @ObservationIgnored private var item: NSStatusItem?
    @ObservationIgnored private var pop: NSPopover?
    @ObservationIgnored private var seen: [NSObjectProtocol] = []
    @ObservationIgnored private var closing = false

    var size: CGSize { let w = [260.0, 340, 460][min(max(Store.shared.prefs.mirrorSize, 0), 2)]; return .init(width: w, height: (w * 0.625).rounded()) }
    var folder: URL {
        let p = Store.shared.prefs.mirrorFolder
        return p.isEmpty ? URL.picturesDirectory.appending(path: "potassium", directoryHint: .isDirectory) : URL(filePath: p, directoryHint: .isDirectory)
    }

    // MARK: the menu bar

    func sync() {
        guard Store.shared.prefs.mirror, Home.offScreen == 0 else { pop?.close(); if let item { NSStatusBar.system.removeStatusItem(item) }; item = nil; return }
        guard item == nil else { return }
        let i = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        i.button?.image = NSImage(systemSymbolName: "web.camera", accessibilityDescription: "mirror")
        i.button?.target = self
        i.button?.action = #selector(press)
        i.autosaveName = "mirror"
        item = i
    }

    @objc private func press() { toggle() }
    func toggle() {
        guard let b = item?.button else { return }
        if let pop, pop.isShown { return pop.performClose(nil) }
        let p = NSPopover()
        let host = NSHostingController(rootView: MirrorView(mirror: self).environment(\.colorScheme, .dark).foregroundStyle(Theme.text))
        host.sizingOptions = .preferredContentSize
        p.contentViewController = host
        p.appearance = NSAppearance(named: .darkAqua)
        p.behavior = .transient
        p.animates = !Motion.off
        p.delegate = self
        pop = p
        p.show(relativeTo: b.bounds, of: b, preferredEdge: .minY)
        p.contentViewController?.view.window?.makeKey()
        Feedback.tap()
        open()
    }

    // a stray click shouldn't end a recording
    func popoverShouldClose(_ p: NSPopover) -> Bool { since == nil }
    func popoverDidClose(_ n: Notification) { pop = nil; shut() }

    // MARK: the camera

    private func open() {
        closing = false
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: start()
        case .notDetermined:
            state = .starting
            AVCaptureDevice.requestAccess(for: .video) { ok in DispatchQueue.main.async { MainActor.assumeIsolated { ok ? Mirror.shared.start() : Mirror.shared.refuse() } } }
        default: refuse()
        }
    }
    private func refuse() { state = .denied }

    private func start() {
        // asking for permission can close the little window, and then the camera stays off
        guard pop?.isShown == true else { state = .off; return }
        if seen.isEmpty {
            for n in [AVCaptureDevice.wasConnectedNotification, AVCaptureDevice.wasDisconnectedNotification] {
                seen.append(NotificationCenter.default.addObserver(forName: n, object: nil, queue: .main) { _ in MainActor.assumeIsolated { if Mirror.shared.pop != nil { Mirror.shared.use() } } })
            }
        }
        use()
    }

    /// Sets the camera, and the microphone if a video wants one.
    func use() {
        guard since == nil else { return }
        let all = AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera, .external, .continuityCamera], mediaType: .video, position: .unspecified).devices
        cameras = all.map { Camera(id: $0.uniqueID, name: $0.localizedName.lowercased()) }
        let p = Store.shared.prefs
        guard let cam = all.first(where: { $0.uniqueID == p.mirrorCamera }) ?? AVCaptureDevice.systemPreferredCamera ?? all.first else { state = .none; stop(); return }
        current = cam.uniqueID
        if state != .on { state = .starting }
        let sound = p.mirrorVideo && p.mirrorSound && AVCaptureDevice.authorizationStatus(for: .audio) == .authorized, flip = p.mirrorFlip
        let s = session, photo = photo, movie = movie, film = film
        queue.async {
            s.beginConfiguration()
            s.inputs.forEach(s.removeInput)
            if let i = try? AVCaptureDeviceInput(device: cam), s.canAddInput(i) { s.addInput(i) }
            if sound, let m = AVCaptureDevice.default(for: .audio), let i = try? AVCaptureDeviceInput(device: m), s.canAddInput(i) { s.addInput(i) }
            for o in [photo, movie] as [AVCaptureOutput] {
                if !s.outputs.contains(o), s.canAddOutput(o) { s.addOutput(o) }
                if let c = o.connection(with: .video), c.isVideoMirroringSupported { c.automaticallyAdjustsVideoMirroring = false; c.isVideoMirrored = flip }
            }
            if let c = film.connection, c.isVideoMirroringSupported { c.automaticallyAdjustsVideoMirroring = false; c.isVideoMirrored = flip }
            s.commitConfiguration()
            if !s.isRunning { s.startRunning() }
            let ok = s.isRunning && !s.inputs.isEmpty
            DispatchQueue.main.async { MainActor.assumeIsolated { let m = Mirror.shared; if m.pop == nil { m.stop() } else { withAnimation(Motion.snap) { m.state = ok ? .on : .none } } } }
        }
    }

    private func stop() { let s = session; queue.async { if s.isRunning { s.stopRunning() }; s.inputs.forEach(s.removeInput) } }
    private func shut() {
        if since != nil { closing = true; finish() } else { stop() }
        state = .off
    }
    func quit() { if since != nil { finish() }; stop() }
    private func finish() { let m = movie; queue.async { if m.isRecording { m.stopRecording() } } }

    func change(_ edit: (inout Prefs) -> Void) { Store.shared.change(edit); Feedback.tap(); if state == .on || state == .starting { use() } }

    func sound(_ on: Bool) {
        guard on, AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined else {
            if on, AVCaptureDevice.authorizationStatus(for: .audio) != .authorized { return HUD.show("allow the microphone in system settings first", bad: true) }
            return change { $0.mirrorSound = on }
        }
        AVCaptureDevice.requestAccess(for: .audio) { ok in DispatchQueue.main.async { MainActor.assumeIsolated { if ok { Mirror.shared.change { $0.mirrorSound = true } } } } }
    }

    // MARK: taking one

    private func place(_ ext: String) -> URL? {
        do { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) } catch { HUD.show("can’t save to \(folder.lastPathComponent)", bad: true); return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH.mm.ss"
        let base = "mirror " + f.string(from: Date())
        var u = folder.appending(path: base + "." + ext), n = 2
        while FileManager.default.fileExists(atPath: u.path) { u = folder.appending(path: "\(base) \(n).\(ext)"); n += 1 }
        return u
    }

    func shoot() {
        guard state == .on else { return Feedback.no() }
        if !Store.shared.prefs.mirrorVideo {
            flash += 1
            Feedback.done()
            let o = photo
            queue.async {
                guard let c = o.connection(with: .video), c.isActive else { return DispatchQueue.main.async { MainActor.assumeIsolated { HUD.show("couldn’t take that photo", bad: true) } } }
                o.capturePhoto(with: AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg]), delegate: self)
            }
        } else if since != nil { finish() }
        else if let u = place("mov") {
            since = Date()
            Feedback.done()
            let o = movie
            queue.async {
                guard let c = o.connection(with: .video), c.isActive, !o.isRecording else { return DispatchQueue.main.async { MainActor.assumeIsolated { Mirror.shared.since = nil; HUD.show("couldn’t start recording", bad: true) } } }
                o.startRecording(to: u, recordingDelegate: self)
            }
        }
    }

    private func saved(_ u: URL, _ i: NSImage?) { withAnimation(Motion.snap) { last = u; thumb = i }; Pops.say("saved to \(folder.lastPathComponent)") }

    func pickFolder() {
        let o = NSOpenPanel()
        o.canChooseFiles = false
        o.canChooseDirectories = true
        o.canCreateDirectories = true
        o.prompt = "save here"
        NSApp.activate(ignoringOtherApps: true)
        if o.runModal() == .OK, let u = o.url { Store.shared.change { $0.mirrorFolder = u.path } }
    }

    /// For looking at it without a camera.
    func pretend(_ video: Bool) { state = .fake; cameras = [.init(id: "a", name: "macbook air camera"), .init(id: "b", name: "studio display camera")]; current = "a"; since = video ? Date() : nil }
}

extension Mirror: AVCapturePhotoCaptureDelegate, AVCaptureFileOutputRecordingDelegate {
    nonisolated func photoOutput(_ o: AVCapturePhotoOutput, didFinishProcessingPhoto p: AVCapturePhoto, error: Error?) {
        let d = error == nil ? p.fileDataRepresentation() : nil
        DispatchQueue.main.async { MainActor.assumeIsolated {
            let m = Mirror.shared
            guard let d, let u = m.place("jpg"), (try? d.write(to: u, options: .atomic)) != nil else { return HUD.show("couldn’t save that photo", bad: true) }
            m.saved(u, NSImage(data: d))
        } }
    }
    nonisolated func fileOutput(_ o: AVCaptureFileOutput, didFinishRecordingTo u: URL, from c: [AVCaptureConnection], error: Error?) {
        let ok = error == nil || (error as NSError?)?.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool == true
        DispatchQueue.main.async { MainActor.assumeIsolated {
            let m = Mirror.shared
            m.since = nil
            if m.closing { m.closing = false; if m.pop == nil { m.stop() } }
            ok ? m.saved(u, NSWorkspace.shared.icon(forFile: u.path)) : HUD.show("couldn’t save that video", bad: true)
        } }
    }
}

/// Only borrows the preview. It never lets go of the camera itself.
private struct Lens: NSViewRepresentable {
    final class V: NSView {
        override init(frame: NSRect) { super.init(frame: frame); wantsLayer = true; layer?.addSublayer(Mirror.shared.film) }
        required init?(coder: NSCoder) { nil }
        override func layout() { super.layout(); CATransaction.begin(); CATransaction.setDisableActions(true); Mirror.shared.film.frame = bounds; CATransaction.commit() }
    }
    func makeNSView(context: Context) -> V { V() }
    func updateNSView(_ v: V, context: Context) {}
}

struct MirrorView: View {
    let mirror: Mirror
    @State private var white = 0.0
    private var p: Prefs { Store.shared.prefs }

    var body: some View {
        VStack(spacing: 10) {
            picture.frame(width: mirror.size.width, height: mirror.size.height).clipShape(.rect(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.over(0.1)))
            controls
        }
        .padding(12).background(Theme.window)
        .onChange(of: mirror.flash) { white = 1; withAnimation(.easeOut(duration: 0.45)) { white = 0 } }
    }

    @ViewBuilder private var picture: some View {
        ZStack {
            Color.black
            switch mirror.state {
            case .on: Lens().transition(.opacity)
            case .fake: LinearGradient(colors: [Color(hex: 0x33475B), Color(hex: 0x6B5B73)], startPoint: .top, endPoint: .bottom)
            case .starting, .off: ProgressView().controlSize(.small)
            case .none: Text("no camera found").font(.system(size: 13)).foregroundStyle(Theme.dim)
            case .denied:
                VStack(spacing: 10) {
                    Text("macos is keeping the camera off").font(.system(size: 13)).foregroundStyle(Theme.dim)
                    Pill("open settings") { NSWorkspace.outside?.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera")!) }
                }
            }
            Color.white.opacity(white).allowsHitTesting(false)
        }
        .overlay(alignment: .topLeading) {
            if let s = mirror.since {
                HStack(spacing: 6) { Circle().fill(Theme.danger).frame(width: 7, height: 7); Text(s, style: .timer).monospacedDigit() }
                    .font(.system(size: 11.5, weight: .semibold)).padding(.horizontal, 9).frame(height: 24).background(.black.opacity(0.55), in: .capsule).padding(9)
            }
        }
    }

    private var controls: some View {
        HStack(spacing: 0) {
            HStack(spacing: 2) {
                Menu {
                    Picker("camera", selection: Binding(get: { mirror.current }, set: { v in mirror.change { $0.mirrorCamera = v } })) { ForEach(mirror.cameras) { Text($0.name).tag($0.id) } }.pickerStyle(.inline)
                    Divider()
                    Toggle("flip like a mirror", isOn: Binding(get: { p.mirrorFlip }, set: { v in mirror.change { $0.mirrorFlip = v } }))
                    Toggle("sound in videos", isOn: Binding(get: { p.mirrorSound }, set: { mirror.sound($0) }))
                    Picker("size", selection: Binding(get: { p.mirrorSize }, set: { v in Store.shared.change { $0.mirrorSize = v } })) { Text("small").tag(0); Text("medium").tag(1); Text("large").tag(2) }
                    Divider()
                    Button("save to “\(mirror.folder.lastPathComponent)”…") { mirror.pickFolder() }
                } label: { Icon(.gear, 15).foregroundStyle(Theme.dim).frame(width: 30, height: 30).contentShape(.rect) }
                    .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize().accessibilityLabel("mirror options")
                if let u = mirror.last {
                    Button { NSWorkspace.outside?.activateFileViewerSelecting([u]) } label: { Image(nsImage: mirror.thumb ?? NSImage()).resizable().scaledToFill().frame(width: 28, height: 28).clipShape(.rect(cornerRadius: 7)) }.buttonStyle(.plain).help("show the last one").accessibilityLabel("show the last one")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button { mirror.shoot() } label: {
                ZStack {
                    Circle().strokeBorder(.white, lineWidth: 2.5).frame(width: 40, height: 40)
                    RoundedRectangle(cornerRadius: mirror.since == nil ? 15 : 5, style: .continuous).fill(p.mirrorVideo ? Theme.danger : .white).frame(width: mirror.since == nil ? 30 : 17, height: mirror.since == nil ? 30 : 17)
                }
                .contentShape(.circle)
            }
            .buttonStyle(.plain).keyboardShortcut(.space, modifiers: []).animation(Motion.snap, value: mirror.since).accessibilityLabel(!p.mirrorVideo ? "take a photo" : mirror.since == nil ? "start recording" : "stop recording")
            HStack(spacing: 2) { kind("camera.fill", "photo", false); kind("video.fill", "video", true) }
                .padding(2).background(Theme.over(0.07), in: .capsule).disabled(mirror.since != nil).frame(maxWidth: .infinity, alignment: .trailing)
        }
        .frame(width: mirror.size.width)
    }

    private func kind(_ s: String, _ name: String, _ video: Bool) -> some View {
        Button { withAnimation(Motion.snap) { mirror.change { $0.mirrorVideo = video } } } label: {
            Image(systemName: s).font(.system(size: 11.5)).foregroundStyle(p.mirrorVideo == video ? Theme.text : Theme.faint).frame(width: 32, height: 24).background(p.mirrorVideo == video ? Theme.over(0.16) : .clear, in: .capsule).contentShape(.capsule)
        }
        .buttonStyle(.plain).help(name).accessibilityLabel(name)
    }
}
