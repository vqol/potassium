import AppKit
import Observation
import SwiftUI
import UniformTypeIdentifiers

/// Your notes, each its own file on this Mac. Saved as you type.
@MainActor @Observable final class Notes: NSObject, NSWindowDelegate {
    static let shared = Notes()
    struct Row: Identifiable, Codable, Equatable { let id: String; var title: String; var text: String; var at: Date }
    private(set) var rows: [Row] = []
    private(set) var open: String?
    var browsing = false { didSet { if browsing { search = "" } } }
    var search = ""
    private(set) var words = 0
    private(set) var letters = 0
    private(set) var unsaved = false
    private(set) var failed = false
    @ObservationIgnored let editor = NoteText.make()
    @ObservationIgnored private var window: NotePanel?
    @ObservationIgnored private var saving: DispatchWorkItem?
    @ObservationIgnored private var loaded = false
    @ObservationIgnored private let folder = Home.folder.appending(path: "notes", directoryHint: .isDirectory)
    private var list: URL { folder.appending(path: "list.json") }
    private func file(_ id: String) -> URL { folder.appending(path: id + ".rtfd", directoryHint: .isDirectory) }

    var shown: [Row] {
        let q = search.lowercased().trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? rows : rows.filter { $0.text.lowercased().contains(q) }
    }

    func load() {
        guard !loaded else { return }
        loaded = true
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let known = (try? Data(contentsOf: list)).flatMap { try? JSONDecoder().decode([Row].self, from: $0) } ?? []
        // the files are what counts; the list is only there to be quick
        for u in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [] where u.pathExtension == "rtfd" {
            let id = u.deletingPathExtension().lastPathComponent
            if let k = known.first(where: { $0.id == id }) { rows.append(k); continue }
            guard let s = try? NSAttributedString(url: u, options: [.documentType: NSAttributedString.DocumentType.rtfd], documentAttributes: nil) else { continue }
            rows.append(Self.row(id, s.string, (try? u.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date()))
        }
        rows.sort { $0.at > $1.at }
    }

    private static func row(_ id: String, _ text: String, _ at: Date) -> Row {
        let plain = text.replacing("\u{FFFC}", with: ""), first = plain.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.first { !$0.isEmpty }
        return Row(id: id, title: String((first ?? "a picture").prefix(80)), text: String(plain.prefix(4000)), at: at)
    }

    // MARK: the window

    func show(_ id: String? = nil, new: Bool = false) {
        load()
        let w = window ?? make()
        browsing = false
        if new { pick(nil) } else if let id { pick(id) } else if open == nil, editor.string.isEmpty { pick(rows.first?.id) }
        if Home.offScreen > 0 { w.setFrameOrigin(.init(x: 200, y: -Home.offScreen)); w.orderFrontRegardless(); w.makeFirstResponder(editor); return }
        w.orderFrontRegardless()
        w.makeKey()
        w.makeFirstResponder(editor)
    }
    func toggle() { if window?.isVisible == true, window?.isKeyWindow == true { close() } else { show() } }
    func close() { window?.close() }

    private func make() -> NotePanel {
        let w = NotePanel(contentRect: .init(x: 0, y: 0, width: 440, height: 520), styleMask: [.titled, .closable, .resizable, .fullSizeContentView, .nonactivatingPanel], backing: .buffered, defer: false)
        w.title = "notes"
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        w.standardWindowButton(.miniaturizeButton)?.isHidden = true
        w.standardWindowButton(.zoomButton)?.isHidden = true
        w.isReleasedWhenClosed = false
        w.hidesOnDeactivate = false
        w.isMovableByWindowBackground = false
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        w.minSize = .init(width: 320, height: 260)
        w.appearance = NSAppearance(named: .darkAqua)
        w.backgroundColor = .clear
        w.isOpaque = false
        w.animationBehavior = .utilityWindow
        let host = NSHostingView(rootView: NoteWindow(notes: self).environment(\.colorScheme, .dark).foregroundStyle(Theme.text).ignoresSafeArea())
        host.sizingOptions = []
        w.contentView = host
        w.delegate = self
        w.center()
        if Home.offScreen == 0 { w.setFrameAutosaveName("notes") }
        window = w
        pin()
        editor.changed = { [weak self] in self?.edited() }
        return w
    }

    /// On top of other apps, or like any other window.
    func pin() { window?.level = Store.shared.prefs.notesPin ? .floating : .normal }

    func windowWillClose(_ n: Notification) { save(); browsing = false }

    // MARK: notes

    func pick(_ id: String?) {
        if unsaved { save() }
        browsing = false
        failed = false
        open = nil
        var s = NSAttributedString()
        if let id {
            guard let read = try? NSAttributedString(url: file(id), options: [.documentType: NSAttributedString.DocumentType.rtfd], documentAttributes: nil) else { return HUD.show("couldn’t open that note", bad: true) }
            s = read
            open = id
        }
        editor.fill(s)
        count()
        window?.makeFirstResponder(editor)
    }

    private func edited() {
        unsaved = true
        count()
        saving?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.save() }
        saving = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: w)
    }

    private func count() {
        let t = editor.string
        letters = t.count
        words = 0
        t.enumerateSubstrings(in: t.startIndex..., options: [.byWords, .substringNotRequired]) { _, _, _, _ in self.words += 1 }
    }

    func save() {
        saving?.cancel()
        guard unsaved, let store = editor.textStorage else { return }
        let empty = store.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if empty, open == nil { unsaved = false; return }
        let id = open ?? UUID().uuidString.lowercased()
        do {
            let w = try store.fileWrapper(from: .init(location: 0, length: store.length), documentAttributes: [.documentType: NSAttributedString.DocumentType.rtfd])
            try w.write(to: file(id), options: .atomic, originalContentsURL: nil)
            unsaved = false
            failed = false
            open = id
            rows.removeAll { $0.id == id }
            rows.insert(Self.row(id, empty ? "empty note" : store.string, Date()), at: 0)
            keep()
        } catch {
            // it stays in the window, and the next letter tries again
            if !failed { HUD.show("couldn’t save this note", bad: true) }
            failed = true
        }
    }

    private func keep() {
        if let d = try? JSONEncoder().encode(rows) { try? d.write(to: list, options: .atomic); try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: list.path) }
    }

    /// Goes to the bin, so it can come back.
    func delete(_ id: String) {
        if id == open { saving?.cancel(); unsaved = false }
        do { try FileManager.default.trashItem(at: file(id), resultingItemURL: nil) } catch { return HUD.show("couldn’t move that to the bin", bad: true) }
        rows.removeAll { $0.id == id }
        keep()
        Feedback.done()
        if id == open { let stay = browsing; pick(rows.first?.id); browsing = stay }
    }

    func copyAll() { Clip.copy(editor.string.replacing("\u{FFFC}", with: "")); HUD.show("copied") }

    func addPicture() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.image]
        p.allowsMultipleSelection = true
        p.level = .modalPanel
        NSApp.activate(ignoringOtherApps: true)
        if p.runModal() == .OK { for u in p.urls { if let d = try? Data(contentsOf: u) { editor.add(picture: d, named: u.lastPathComponent) } } }
        window?.makeKeyAndOrderFront(nil)
    }

    func key(_ e: NSEvent) -> Bool {
        let mods = e.modifierFlags.intersection([.command, .option, .control, .shift])
        if e.keyCode == 53 { if browsing { browsing = false; window?.makeFirstResponder(editor) } else { close() }; return true }
        guard mods == .command || mods == [.command, .shift] else { return false }
        switch (e.charactersIgnoringModifiers?.lowercased(), mods) {
        case ("n", .command): pick(nil)
        case ("p", .command), ("o", .command): browsing.toggle(); if !browsing { window?.makeFirstResponder(editor) }
        case ("w", .command): close()
        case ("b", .command): editor.style(.boldFontMask)
        case ("i", .command): editor.style(.italicFontMask)
        case ("u", .command): editor.underline(nil); editor.didChangeText()
        case ("t", [.command, .shift]): editor.line(.check)
        case ("l", [.command, .shift]): editor.line(.bullet)
        case ("h", [.command, .shift]): editor.line(.heading)
        case ("c", .command): return NSApp.sendAction(#selector(NSText.copy(_:)), to: nil, from: nil)
        case ("x", .command): return NSApp.sendAction(#selector(NSText.cut(_:)), to: nil, from: nil)
        case ("v", .command): return NSApp.sendAction(#selector(NSText.paste(_:)), to: nil, from: nil)
        case ("a", .command): return NSApp.sendAction(#selector(NSText.selectAll(_:)), to: nil, from: nil)
        case ("z", .command): editor.undoManager?.undo()
        case ("z", [.command, .shift]): editor.undoManager?.redo()
        default: return false
        }
        return true
    }
}

/// Takes the keyboard without pulling you out of the app you're in.
final class NotePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override func constrainFrameRect(_ r: NSRect, to s: NSScreen?) -> NSRect { Home.offScreen > 0 ? r : super.constrainFrameRect(r, to: s) }
    override func performKeyEquivalent(with e: NSEvent) -> Bool { Notes.shared.key(e) || super.performKeyEquivalent(with: e) }
    override func cancelOperation(_ sender: Any?) { if Notes.shared.browsing { Notes.shared.browsing = false } else { close() } }
}

// MARK: writing

/// A picture that never gets wider than the note.
private final class PictureCell: NSTextAttachmentCell {
    override nonisolated func cellFrame(for c: NSTextContainer, proposedLineFragment l: NSRect, glyphPosition: NSPoint, characterIndex: Int) -> NSRect {
        let s = image?.size ?? .init(width: 1, height: 1), wide = max(40, min(s.width, c.size.width - 2 * c.lineFragmentPadding - 2))
        return NSRect(x: 0, y: 0, width: wide, height: (s.height * wide / max(s.width, 1)).rounded())
    }
    override nonisolated func draw(withFrame f: NSRect, in v: NSView?) {
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(roundedRect: f, xRadius: 9, yRadius: 9).addClip()
        image?.draw(in: f, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high.rawValue])
        NSGraphicsContext.restoreGraphicsState()
    }
    override nonisolated func draw(withFrame f: NSRect, in v: NSView?, characterIndex: Int, layoutManager: NSLayoutManager) { draw(withFrame: f, in: v) }
}

final class NoteText: NSTextView {
    enum Kind { case heading, bullet, check }
    var changed: () -> Void = {}
    private var inside = false
    private static let ours = NSPasteboard.PasteboardType("com.vqol.potassium.note")
    private static let ink = NSColor(Theme.text), pale = NSColor(Theme.faint)
    private static let title = NSFont.systemFont(ofSize: 22, weight: .bold), plain = NSFont.systemFont(ofSize: 14.5)

    static func make() -> NoteText {
        // the older text system, as it's the one that lets a picture pick its own size
        let store = NSTextStorage(), layout = NSLayoutManager(), box = NSTextContainer(size: .init(width: 400, height: CGFloat.greatestFiniteMagnitude))
        store.addLayoutManager(layout)
        layout.addTextContainer(box)
        box.widthTracksTextView = true
        let t = NoteText(frame: .init(x: 0, y: 0, width: 400, height: 300), textContainer: box)
        t.isRichText = true
        t.allowsUndo = true
        t.drawsBackground = false
        t.isVerticallyResizable = true
        t.autoresizingMask = [.width]
        t.minSize = .init(width: 0, height: 100)
        t.maxSize = .init(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        t.textContainerInset = .init(width: 15, height: 8)
        t.isAutomaticLinkDetectionEnabled = true
        t.isAutomaticQuoteSubstitutionEnabled = false
        t.isAutomaticDashSubstitutionEnabled = false
        t.isContinuousSpellCheckingEnabled = true
        t.usesFontPanel = false
        t.usesFindBar = true
        t.insertionPointColor = ink
        t.linkTextAttributes = [.foregroundColor: NSColor(Color(hex: 0x5AA9FF)), .cursor: NSCursor.pointingHand]
        t.setAccessibilityLabel("note")
        return t
    }

    private static func look(_ f: NSFont) -> [NSAttributedString.Key: Any] {
        let p = NSMutableParagraphStyle()
        p.lineSpacing = 4
        p.paragraphSpacing = f.pointSize > 18 ? 6 : 2
        return [.font: f, .foregroundColor: ink, .paragraphStyle: p]
    }

    func fill(_ s: NSAttributedString) {
        guard let store = textStorage else { return }
        store.setAttributedString(s)
        let all = NSRange(location: 0, length: store.length)
        store.removeAttribute(.backgroundColor, range: all)
        store.addAttribute(.foregroundColor, value: Self.ink, range: all)
        store.enumerateAttribute(.strikethroughStyle, in: all) { v, r, _ in if v != nil { store.addAttribute(.foregroundColor, value: Self.pale, range: r) } }
        // a file can't name the system font, so it comes back as another one
        store.enumerateAttribute(.font, in: all) { v, r, _ in
            guard let f = v as? NSFont else { return store.addAttribute(.font, value: Self.plain, range: r) }
            let t = f.fontDescriptor.symbolicTraits, size: CGFloat = f.pointSize > 18 ? 22 : 14.5
            var new = NSFont.systemFont(ofSize: size, weight: t.contains(.bold) ? .bold : .regular)
            if t.contains(.italic) { new = NSFontManager.shared.convert(new, toHaveTrait: .italicFontMask) }
            store.addAttribute(.font, value: new, range: r)
        }
        store.enumerateAttribute(.attachment, in: all) { v, _, _ in if let a = v as? NSTextAttachment { Self.dress(a) } }
        undoManager?.removeAllActions(withTarget: store)
        breakUndoCoalescing()
        undoManager?.removeAllActions()
        setSelectedRange(.init(location: store.length, length: 0))
        // the first line of a new note is its title
        typingAttributes = store.length == 0 ? Self.look(Self.title) : Self.look((store.attribute(.font, at: store.length - 1, effectiveRange: nil) as? NSFont) ?? Self.plain)
        scrollToBeginningOfDocument(nil)
        needsDisplay = true
    }

    private static func dress(_ a: NSTextAttachment) {
        guard let d = a.fileWrapper?.regularFileContents ?? a.contents, let i = NSImage(data: d) else { return }
        let c = PictureCell(imageCell: i)
        a.attachmentCell = c
    }

    func add(picture data: Data, named name: String = "picture.png") {
        guard let i = NSImage(data: data), i.isValid, i.size.width > 0 else { return Feedback.no() }
        let w = FileWrapper(regularFileWithContents: data), ext = (name as NSString).pathExtension
        w.preferredFilename = "picture-\(UUID().uuidString.prefix(8)).\(ext.isEmpty ? "png" : ext)"
        let a = NSTextAttachment(fileWrapper: w)
        Self.dress(a)
        let s = NSMutableAttributedString(attributedString: NSAttributedString(attachment: a))
        s.addAttributes(Self.look(Self.plain), range: .init(location: 0, length: s.length))
        let at = selectedRange(), before = at.location > 0 && (string as NSString).character(at: at.location - 1) != 10
        if before { s.insert(NSAttributedString(string: "\n", attributes: Self.look(Self.plain)), at: 0) }
        s.append(NSAttributedString(string: "\n", attributes: Self.look(Self.plain)))
        guard shouldChangeText(in: at, replacementString: s.string) else { return }
        textStorage?.replaceCharacters(in: at, with: s)
        didChangeText()
        setSelectedRange(.init(location: at.location + s.length, length: 0))
        typingAttributes = Self.look(Self.plain)
        scrollRangeToVisible(selectedRange())
    }

    override func didChangeText() { super.didChangeText(); changed(); needsDisplay = true }

    override func draw(_ r: NSRect) {
        super.draw(r)
        if string.isEmpty { ("start writing…" as NSString).draw(at: .init(x: textContainerInset.width + 5, y: textContainerInset.height), withAttributes: [.font: Self.title, .foregroundColor: Self.pale.withAlphaComponent(0.6)]) }
    }

    // MARK: pasting and dropping

    /// Words come in looking like the rest of your note, pictures come in as pictures.
    override func readSelection(from b: NSPasteboard, type: NSPasteboard.PasteboardType) -> Bool {
        if inside || b.types?.contains(Self.ours) == true {
            let ok = super.readSelection(from: b, type: type)
            textStorage?.enumerateAttribute(.attachment, in: .init(location: 0, length: textStorage?.length ?? 0)) { v, _, _ in if let a = v as? NSTextAttachment, !(a.attachmentCell is PictureCell) { Self.dress(a) } }
            return ok
        }
        let files = (b.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? [])
        if !files.isEmpty {
            for u in files {
                if UTType(filenameExtension: u.pathExtension)?.conforms(to: .image) == true, let d = try? Data(contentsOf: u) { add(picture: d, named: u.lastPathComponent) }
                else { insertText(u.path, replacementRange: selectedRange()) }
            }
            return true
        }
        if let s = b.string(forType: .string), !s.isEmpty { insertText(s, replacementRange: selectedRange()); return true }
        if let d = b.data(forType: .png) { add(picture: d); return true }
        if let d = b.data(forType: .tiff), let p = NSBitmapImageRep(data: d)?.representation(using: .png, properties: [:]) { add(picture: p); return true }
        return false
    }
    override var readablePasteboardTypes: [NSPasteboard.PasteboardType] { super.readablePasteboardTypes + [.png, .tiff, .fileURL] }
    override var acceptableDragTypes: [NSPasteboard.PasteboardType] { super.acceptableDragTypes + [.png, .tiff, .fileURL] }
    override func paste(_ sender: Any?) { let b = NSPasteboard.general; if let t = preferredPasteboardType(from: b.types ?? [], restrictedToTypesFrom: readablePasteboardTypes) { _ = readSelection(from: b, type: t) } else { Feedback.no() } }
    override func copy(_ sender: Any?) { super.copy(sender); if selectedRange().length > 0 { NSPasteboard.general.addTypes([Self.ours], owner: nil); NSPasteboard.general.setData(Data([1]), forType: Self.ours) } }
    override func cut(_ sender: Any?) { copy(sender); delete(sender) }
    override func performDragOperation(_ s: NSDraggingInfo) -> Bool { inside = s.draggingSource as? NSView === self; defer { inside = false }; return super.performDragOperation(s) }

    // MARK: lists, headings and boxes to tick

    private func lineRange(_ at: Int) -> NSRange { (string as NSString).lineRange(for: .init(location: min(at, (string as NSString).length), length: 0)) }

    private func swap(_ r: NSRange, _ to: String, _ f: NSFont? = nil) {
        guard shouldChangeText(in: r, replacementString: to) else { return }
        textStorage?.replaceCharacters(in: r, with: NSAttributedString(string: to, attributes: Self.look(f ?? Self.plain)))
        didChangeText()
    }

    override func insertText(_ s: Any, replacementRange: NSRange) {
        let typed = (s as? NSAttributedString)?.string ?? s as? String ?? ""
        if typed == " ", selectedRange().length == 0 {
            let at = selectedRange().location, l = lineRange(at), head = (string as NSString).substring(with: .init(location: l.location, length: at - l.location))
            let r = NSRange(location: l.location, length: head.utf16.count)
            switch head {
            case "#", "##": swap(r, ""); mark(l.location, Self.title); return
            case "-", "*": swap(r, "•  "); typingAttributes = Self.look(Self.plain); return
            case "[]", "[ ]", "-[]": swap(r, "☐  "); typingAttributes = Self.look(Self.plain); return
            default: break
            }
        }
        super.insertText(s, replacementRange: replacementRange)
        if typed == "*" { bold() }
    }

    /// Turns the line at a place into this size.
    private func mark(_ at: Int, _ f: NSFont) {
        let l = lineRange(at)
        if l.length > 0, shouldChangeText(in: l, replacementString: nil) { textStorage?.addAttributes(Self.look(f), range: l); didChangeText() }
        typingAttributes = Self.look(f)
        needsDisplay = true
    }

    /// **like this**
    private func bold() {
        let at = selectedRange().location, l = lineRange(at), s = (string as NSString).substring(with: .init(location: l.location, length: at - l.location)) as NSString
        guard s.hasSuffix("**"), s.length > 4 else { return }
        let open = s.range(of: "**", options: .backwards, range: .init(location: 0, length: s.length - 2))
        guard open.location != NSNotFound, s.length - 2 - open.location - 2 > 0 else { return }
        let middle = s.substring(with: .init(location: open.location + 2, length: s.length - open.location - 4)), size = (typingAttributes[.font] as? NSFont)?.pointSize ?? 14.5
        swap(.init(location: l.location + open.location, length: s.length - open.location), middle, .systemFont(ofSize: size, weight: .bold))
        typingAttributes = Self.look(size > 18 ? Self.title : Self.plain)
    }

    override func insertNewline(_ sender: Any?) {
        let at = selectedRange().location, l = lineRange(at), line = (string as NSString).substring(with: l).trimmingCharacters(in: .newlines)
        for sign in ["•  ", "☐  ", "☑  "] where line.hasPrefix(sign) {
            // return on an empty one ends the list
            if line == sign { swap(.init(location: l.location, length: sign.utf16.count), ""); return typingAttributes = Self.look(Self.plain) }
            super.insertNewline(sender)
            typingAttributes = Self.look(Self.plain)
            return super.insertText(sign == "☑  " ? "☐  " : sign, replacementRange: selectedRange())
        }
        super.insertNewline(sender)
        typingAttributes = Self.look(Self.plain)
    }

    func line(_ k: Kind) {
        let l = lineRange(selectedRange().location), text = (string as NSString).substring(with: l), sign = k == .check ? "☐  " : "•  "
        Feedback.tap()
        if k == .heading {
            let big = l.length > 0 ? ((textStorage?.attribute(.font, at: l.location, effectiveRange: nil) as? NSFont)?.pointSize ?? 0) > 18 : ((typingAttributes[.font] as? NSFont)?.pointSize ?? 0) > 18
            return mark(l.location, big ? Self.plain : Self.title)
        }
        let had = ["•  ", "☐  ", "☑  "].first { text.hasPrefix($0) }, was = selectedRange().location
        swap(.init(location: l.location, length: had?.utf16.count ?? 0), had == sign ? "" : sign)
        setSelectedRange(.init(location: max(l.location, was + (had == sign ? -3 : had == nil ? 3 : 0)), length: 0))
        typingAttributes = Self.look(Self.plain)
    }

    func style(_ t: NSFontTraitMask) {
        let r = selectedRange(), m = NSFontManager.shared, key: NSFontDescriptor.SymbolicTraits = t == .italicFontMask ? .italic : .bold
        func turn(_ f: NSFont, _ on: Bool) -> NSFont { on ? m.convert(f, toHaveTrait: t) : m.convert(f, toNotHaveTrait: t) }
        let now = (r.length > 0 ? textStorage?.attribute(.font, at: r.location, effectiveRange: nil) : typingAttributes[.font]) as? NSFont ?? Self.plain
        let on = !now.fontDescriptor.symbolicTraits.contains(key)
        Feedback.tap()
        if r.length == 0 { typingAttributes[.font] = turn(now, on); return }
        guard shouldChangeText(in: r, replacementString: nil) else { return }
        textStorage?.enumerateAttribute(.font, in: r) { v, p, _ in textStorage?.addAttribute(.font, value: turn(v as? NSFont ?? Self.plain, on), range: p) }
        didChangeText()
    }

    override func mouseDown(with e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil), at = characterIndexForInsertion(at: p), l = lineRange(at)
        if l.length > 0, let m = layoutManager, let c = textContainer {
            let sign = (string as NSString).substring(with: .init(location: l.location, length: 1))
            if sign == "☐" || sign == "☑" {
                let g = m.glyphRange(forCharacterRange: .init(location: l.location, length: 1), actualCharacterRange: nil)
                if m.boundingRect(forGlyphRange: g, in: c).offsetBy(dx: textContainerOrigin.x, dy: textContainerOrigin.y).insetBy(dx: -5, dy: -3).contains(p) { return tick(l, sign == "☐") }
            }
        }
        super.mouseDown(with: e)
    }

    func tick(_ l: NSRange, _ done: Bool) {
        guard let store = textStorage, shouldChangeText(in: l, replacementString: nil) else { return }
        store.replaceCharacters(in: .init(location: l.location, length: 1), with: done ? "☑" : "☐")
        let rest = NSRange(location: l.location + 3, length: max(0, l.length - 3))
        if done { store.addAttributes([.strikethroughStyle: 1, .foregroundColor: Self.pale], range: rest) }
        else { store.removeAttribute(.strikethroughStyle, range: rest); store.addAttribute(.foregroundColor, value: Self.ink, range: rest) }
        didChangeText()
        done ? Feedback.done() : Feedback.tap()
    }
}

// MARK: around it

private struct Paper: NSViewRepresentable {
    let text: NoteText
    func makeNSView(context: Context) -> NSScrollView {
        let s = NSScrollView()
        s.drawsBackground = false
        s.hasVerticalScroller = true
        s.scrollerStyle = .overlay
        s.autohidesScrollers = true
        s.documentView = text
        return s
    }
    func updateNSView(_ v: NSScrollView, context: Context) {}
}

private struct Frost: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView { let v = NSVisualEffectView(); v.material = .hudWindow; v.blendingMode = .behindWindow; v.state = .active; return v }
    func updateNSView(_ v: NSVisualEffectView, context: Context) {}
}

struct NoteWindow: View {
    @Bindable var notes: Notes
    @FocusState private var looking: Bool

    var body: some View {
        VStack(spacing: 0) {
            top.frame(height: 44)
            ZStack(alignment: .top) {
                Paper(text: notes.editor).opacity(notes.browsing ? 0 : 1).allowsHitTesting(!notes.browsing)
                if notes.browsing { browse.transition(.opacity.combined(with: .offset(y: -8))) }
            }
            .frame(maxHeight: .infinity)
            if !notes.browsing { bottom.frame(height: 42) }
        }
        .background { ZStack { Frost(); Theme.window.opacity(0.72) } }
        .animation(Motion.snap, value: notes.browsing)
    }

    private var top: some View {
        HStack(spacing: 2) {
            Color.clear.frame(width: 36)
            tool(.layers, "all notes  ⌘P", on: notes.browsing) { notes.browsing.toggle() }
            Text(notes.browsing ? "\(notes.rows.count) \(notes.rows.count == 1 ? "note" : "notes")" : notes.rows.first { $0.id == notes.open }?.title ?? "new note")
                .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Theme.dim).lineLimit(1).truncationMode(.tail).frame(maxWidth: .infinity).allowsHitTesting(false)
            let pinned = Store.shared.prefs.notesPin
            tool(.star, pinned ? "stays on top" : "keep on top", on: pinned) { Store.shared.change { $0.notesPin.toggle() }; notes.pin() }
            tool(.plus, "new note  ⌘N") { notes.pick(nil) }
        }
        .padding(.leading, 6).padding(.trailing, 8)
    }

    private var bottom: some View {
        HStack(spacing: 2) {
            tool(.text, "heading  ⇧⌘H") { notes.editor.line(.heading) }
            Button { notes.editor.style(.boldFontMask) } label: { Text("B").font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.dim).frame(width: 28, height: 28).contentShape(.rect) }.buttonStyle(Hover(radius: 8)).help("bold  ⌘B").accessibilityLabel("bold")
            tool(.menu, "list  ⇧⌘L") { notes.editor.line(.bullet) }
            tool(.tick, "to do  ⇧⌘T") { notes.editor.line(.check) }
            tool(.image, "add a picture") { notes.addPicture() }
            Spacer(minLength: 8)
            Text(notes.failed ? "not saved" : "\(notes.words) \(notes.words == 1 ? "word" : "words")").font(.system(size: 11, weight: .medium)).monospacedDigit().foregroundStyle(notes.failed ? Theme.danger : Theme.faint).help("\(notes.letters) characters")
            tool(.copy, "copy the whole note") { notes.copyAll() }
        }
        .padding(.horizontal, 9)
    }

    private var browse: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Icon(.search, 13).foregroundStyle(Theme.faint)
                TextField("search your notes…", text: $notes.search).textFieldStyle(.plain).font(.system(size: 13.5)).focused($looking).onSubmit { if let f = notes.shown.first { notes.pick(f.id) } }
            }
            .padding(.horizontal, 11).frame(height: 34).background(Theme.over(0.06), in: .rect(cornerRadius: 10, style: .continuous)).padding(.horizontal, 12)
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(notes.shown) { r in NoteRow(row: r, on: r.id == notes.open, open: { Feedback.tap(); notes.pick(r.id) }, delete: { notes.delete(r.id) }) }
                    if notes.shown.isEmpty { Text(notes.rows.isEmpty ? "no notes yet" : "nothing found").font(.system(size: 13)).foregroundStyle(Theme.faint).padding(.top, 30) }
                }
                .padding(.horizontal, 12).padding(.bottom, 12)
            }
        }
        .onAppear { looking = true }
    }

    private func tool(_ g: Glyph, _ name: String, on: Bool = false, _ act: @escaping () -> Void) -> some View {
        Button { Feedback.tap(); act() } label: { Icon(g, 15).foregroundStyle(on ? Theme.text : Theme.dim).frame(width: 28, height: 28).background(on ? Theme.over(0.12) : .clear, in: .rect(cornerRadius: 8)).contentShape(.rect) }
            .buttonStyle(Hover(radius: 8)).help(name).accessibilityLabel(name)
    }
}

private struct NoteRow: View {
    let row: Notes.Row, on: Bool, open: () -> Void, delete: () -> Void
    @State private var over = false
    var body: some View {
        let rest = row.text.split(whereSeparator: \.isNewline).dropFirst().joined(separator: " ").prefix(120)
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Text(row.title).font(.system(size: 13, weight: .semibold))
                Text((row.at.formatted(.relative(presentation: .named)) + (rest.isEmpty ? "" : "  ·  " + rest)).lowercased()).font(.system(size: 11.5)).foregroundStyle(Theme.faint)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            if over { Button(action: delete) { Icon(.trash, 14).foregroundStyle(Theme.dim).frame(width: 26, height: 26).contentShape(.rect) }.buttonStyle(Hover(radius: 7)).help("move to the bin").accessibilityLabel("delete \(row.title)") }
        }
        .padding(.horizontal, 11).frame(height: 50).background(Theme.over(on ? 0.1 : over ? 0.055 : 0), in: .rect(cornerRadius: 10, style: .continuous)).contentShape(.rect)
        .onTapGesture(perform: open).onHover { over = $0 }
        .accessibilityElement(children: .contain).accessibilityAction(named: "open", open)
    }
}
