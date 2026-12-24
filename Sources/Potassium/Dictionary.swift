import AppKit
import AVFoundation
import CoreServices
import Observation
import PotassiumCore
import SwiftUI

/// Meanings, in the launcher. The Mac's own dictionary first; the web only when you ask it to.
@MainActor @Observable final class Meaning {
    static let shared = Meaning()
    private(set) var found: Definition?
    private(set) var word = ""
    private(set) var guesses: [String] = []
    private(set) var looking = false
    private(set) var online = false
    private(set) var problem = ""
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var voice: AVSpeechSynthesizer?

    func look(_ text: String) {
        let w = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))
        guard w != word else { return }
        task?.cancel()
        word = w
        looking = false
        online = false
        problem = ""
        guesses = []
        let s = w as NSString
        found = w.isEmpty ? nil : (DCSCopyTextDefinition(nil, s, CFRange(location: 0, length: s.length))?.takeRetainedValue() as String?).flatMap { Definition(mac: $0, word: w) }
        if found == nil, w.count > 2 { guesses = Array((NSSpellChecker.shared.guesses(forWordRange: NSRange(location: 0, length: s.length), in: w, language: nil, inSpellDocumentWithTag: 0) ?? []).prefix(4)) }
    }

    func lookOnline() {
        let w = word
        var ok = CharacterSet.urlPathAllowed
        ok.remove(charactersIn: "/")
        guard !w.isEmpty, !looking, let p = w.lowercased().addingPercentEncoding(withAllowedCharacters: ok), let u = URL(string: "https://api.dictionaryapi.dev/api/v2/entries/en/" + p) else { return }
        looking = true
        problem = ""
        task = Task {
            var r = URLRequest(url: u, timeoutInterval: 20)
            r.setValue("Potassium", forHTTPHeaderField: "User-Agent")
            let reply = try? await URLSession(configuration: .ephemeral).data(for: r)
            guard !Task.isCancelled, word == w else { return }
            looking = false
            if let reply, reply.0.count < 2_000_000, let d = Definition(online: reply.0) { found = d; online = true } else { problem = reply == nil ? "couldn’t reach the online dictionary" : "not in the online dictionary either" }
            Launcher.shared.rebuild()
        }
    }

    func speak() {
        let v = voice ?? AVSpeechSynthesizer()
        voice = v
        v.stopSpeaking(at: .immediate)
        v.speak(AVSpeechUtterance(string: found?.word ?? word))
    }

    /// The rows you can move through, in the order they're drawn.
    var senses: [(id: String, sense: Definition.Sense)] { (found?.parts ?? []).enumerated().flatMap { p, part in part.senses.enumerated().map { ("sense:\(p).\($0)", $1) } } }
}

struct MeaningView: View {
    let model: Launcher, m: Metrics
    private var d: Meaning { .shared }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let f = d.found { entry(f) } else { nothing }
                }
                .padding(.horizontal, 14 * m.s).padding(.bottom, 60 * m.s).frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.never)
            .onChange(of: model.selected) { _, i in if i == 0 { proxy.scrollTo("top", anchor: .top) } else if let id = model.current?.id { proxy.scrollTo(id, anchor: .center) } }
        }
    }

    @ViewBuilder private func entry(_ f: Definition) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 11 * m.s) {
            Text(f.word).font(.system(size: 28 * m.s, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.6)
            if !f.say.isEmpty { Text(f.say).font(.system(size: 14 * m.s)).foregroundStyle(Theme.dim).lineLimit(1) }
            Button { Feedback.tap(); d.speak() } label: { Icon(.sound, 15 * m.s).foregroundStyle(Theme.dim).frame(width: 28 * m.s, height: 28 * m.s).contentShape(.rect) }.buttonStyle(Hover(radius: 8)).help("say it  ⌘S").accessibilityLabel("say it")
            Spacer(minLength: 0)
            if d.online || d.looking || !d.problem.isEmpty { Text(d.looking ? "looking online…" : d.online ? "dictionaryapi.dev" : d.problem).font(.system(size: 11 * m.s, weight: .medium)).foregroundStyle(Theme.faint) }
        }
        .padding(.leading, 10 * m.s).padding(.bottom, 4 * m.s).id("top")
        ForEach(f.parts.indices, id: \.self) { p in
            if !f.parts[p].kind.isEmpty { Text(f.parts[p].kind).font(.system(size: 12 * m.s, weight: .semibold)).foregroundStyle(Theme.dim).padding(.leading, 10 * m.s).padding(.top, 12 * m.s).padding(.bottom, 4 * m.s) }
            let numbers = f.parts[p].senses.reduce(into: [Int]()) { $0.append(($0.last ?? 0) + ($1.minor ? 0 : 1)) }
            ForEach(f.parts[p].senses.indices, id: \.self) { i in sense(f.parts[p].senses[i], numbers[i], "sense:\(p).\(i)") }
        }
        if !f.origin.isEmpty {
            Text("origin").font(.system(size: 12 * m.s, weight: .semibold)).foregroundStyle(Theme.dim).padding(.leading, 10 * m.s).padding(.top, 14 * m.s).padding(.bottom, 4 * m.s)
            Text(f.origin).font(.system(size: 13 * m.s)).foregroundStyle(Theme.dim).padding(.horizontal, 10 * m.s).textSelection(.enabled)
        }
    }

    private func sense(_ s: Definition.Sense, _ n: Int, _ id: String) -> some View {
        let on = model.current?.id == id
        return HStack(alignment: .firstTextBaseline, spacing: 10 * m.s) {
            Text(s.minor ? "·" : "\(n)").font(.system(size: 12 * m.s, weight: .semibold)).monospacedDigit().foregroundStyle(Theme.faint).frame(width: 16 * m.s, alignment: .trailing)
            VStack(alignment: .leading, spacing: 3 * m.s) {
                Text(s.text).font(.system(size: 14 * m.s, weight: .medium))
                ForEach(s.examples, id: \.self) { Text("“\($0)”").font(.system(size: 12.5 * m.s)).foregroundStyle(Theme.dim) }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10 * m.s).padding(.vertical, 7 * m.s).background(on ? Theme.over(0.1) : .clear, in: .rect(cornerRadius: 10 * m.s, style: .continuous)).contentShape(.rect)
        .onTapGesture { if let i = model.rows.firstIndex(where: { $0.id == id }) { model.click(i) } }
        .onContinuousHover { if case .active = $0, model.mouseMoved(), let i = model.rows.firstIndex(where: { $0.id == id }) { model.select(i) } }
        .accessibilityElement(children: .combine).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton).id(id)
    }

    @ViewBuilder private var nothing: some View {
        if d.looking { BoneLines(widths: [0.3, 0.8, 0.7, 0.5], height: 13, gap: 12).padding(10 * m.s) }
        else if !d.word.isEmpty {
            VStack(alignment: .leading, spacing: 10 * m.s) {
                Text(d.problem.isEmpty ? "“\(d.word)” isn’t in your mac’s dictionary" : d.problem).font(.system(size: 14 * m.s, weight: .medium)).foregroundStyle(Theme.dim).padding(.leading, 10 * m.s).padding(.top, 8 * m.s)
                ForEach(Array(model.rows.enumerated()), id: \.element.id) { i, r in
                    HStack(spacing: 11 * m.s) { if case .glyph(let g) = r.picture { Tile(glyph: g, size: 22 * m.s) }; Text(r.title); Text(r.sub).foregroundStyle(Theme.dim) }
                        .font(.system(size: 14 * m.s, weight: .medium)).padding(.horizontal, 10 * m.s).frame(maxWidth: .infinity, alignment: .leading).frame(height: 38 * m.s)
                        .background(i == model.selected ? Theme.over(0.1) : .clear, in: .rect(cornerRadius: 10 * m.s, style: .continuous)).contentShape(.rect).onTapGesture { model.click(i) }
                }
            }
        }
    }
}
