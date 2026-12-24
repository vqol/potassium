import Foundation
import Observation

/// One model, and what it can do.
struct AIModel: Equatable, Sendable {
    let id: String
    var name: String
    var sees = false
    var efforts: [String] = []
}

/// Which models your ai offers. Asked for once each time potassium runs, from the ai you picked and nobody else.
@MainActor @Observable final class AIModels {
    static let shared = AIModels()
    private(set) var lists: [Int: [AIModel]] = [:]
    private(set) var looking = false
    @ObservationIgnored private var asked: [Int: String] = [:]

    private var prefs: Prefs { Store.shared.prefs }
    func list(_ p: AIProvider) -> [AIModel] { lists[p.rawValue] ?? [] }

    /// The one that will answer, as far as we can tell.
    var current: AIModel? {
        let p = Asker.shared.provider, all = list(p)
        if prefs.aiModel.isEmpty { return all.first }
        // a name typed by hand may not be on the list
        return all.first { $0.id == prefs.aiModel } ?? Self.guess(prefs.aiModel, p)
    }

    func load(again: Bool = false) async {
        let p = Asker.shared.provider, server = prefs.aiServer
        guard again || lists[p.rawValue] == nil || asked[p.rawValue] != server else { return }
        looking = true
        let got = await Self.fetch(p, server)
        looking = false
        if !got.isEmpty { lists[p.rawValue] = got; asked[p.rawValue] = server }
    }

    /// Why pictures can't be sent right now, or nil when they can.
    var blind: String? {
        let p = Asker.shared.provider
        guard let m = current else { return p == .ollama ? "ollama isn’t running, so no pictures" : "\(p.name) didn’t say if it can see pictures" }
        return m.sees ? nil : "\(m.name) can’t see pictures. pick another model"
    }

    private nonisolated static let five = ["low", "medium", "high", "xhigh", "max"]

    nonisolated static func guess(_ id: String, _ p: AIProvider) -> AIModel {
        let n = id.lowercased()
        switch p {
        case .claudeCode, .anthropic: return AIModel(id: id, name: id, sees: true, efforts: n.contains("haiku-4") ? [] : five)
        case .codex: return AIModel(id: id, name: id, sees: true, efforts: five)
        case .openai:
            let old = n.hasPrefix("gpt-3") || n == "gpt-4" || n.hasPrefix("gpt-4-0") || n.hasPrefix("o1-mini") || n.hasPrefix("o1-preview") || n.hasPrefix("o3-mini")
            let thinks = n.hasPrefix("o") || (n.hasPrefix("gpt-") && (Int(n.dropFirst(4).prefix { $0.isNumber }) ?? 0) >= 5)
            return AIModel(id: id, name: id, sees: !old, efforts: thinks ? ["low", "medium", "high"] : [])
        case .gemini: return AIModel(id: id, name: id, sees: n.contains("gemini"), efforts: n.contains("gemini-1") || n.contains("gemini-2.0") ? [] : ["low", "medium", "high"])
        case .server, .ollama: return AIModel(id: id, name: id, sees: ["vision", "-vl", "llava", "pixtral", "gpt-4o", "claude", "gemini"].contains { n.contains($0) })
        }
    }

    private nonisolated static func fetch(_ p: AIProvider, _ server: String) async -> [AIModel] {
        func json(_ url: String, _ body: [String: Any]? = nil) async -> [String: Any]? {
            guard let u = URL(string: url) else { return nil }
            var r = URLRequest(url: u, timeoutInterval: 20)
            if let k = Keys.get(p) {
                guard u.scheme == "https" || ["localhost", "127.0.0.1", "::1"].contains(u.host() ?? "") else { return nil }
                if p == .anthropic { r.setValue(k, forHTTPHeaderField: "x-api-key"); r.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version") } else { r.setValue("Bearer " + k, forHTTPHeaderField: "Authorization") }
            } else if p.wantsKey { return nil }
            if let body { r.httpMethod = "POST"; r.httpBody = try? JSONSerialization.data(withJSONObject: body) }
            guard let (d, a) = try? await URLSession.shared.data(for: r), (a as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            return (try? JSONSerialization.jsonObject(with: d)) as? [String: Any]
        }
        let base = p == .server && !server.isEmpty ? server : p.address
        switch p {
        case .claudeCode:
            // its own short names always mean the newest of each
            guard Asker.claude != nil else { return [] }
            return [AIModel(id: "", name: "its default", sees: true, efforts: five)] + ["fable", "opus", "sonnet"].map { AIModel(id: $0, name: $0, sees: true, efforts: five) } + [AIModel(id: "haiku", name: "haiku", sees: true)]
        case .codex:
            guard Asker.codex != nil else { return [] }
            // codex keeps its own list on disk
            let home = URL.homeDirectory.appending(path: ".codex")
            let all = ((try? Data(contentsOf: home.appending(path: "models_cache.json"))).flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any])?["models"] as? [[String: Any]] ?? []
            let models = all.filter { $0["visibility"] as? String == "list" }.compactMap { m -> AIModel? in
                guard let id = m["slug"] as? String else { return nil }
                return AIModel(id: id, name: (m["display_name"] as? String ?? id).lowercased(), sees: (m["input_modalities"] as? [String])?.contains("image") ?? false, efforts: (m["supported_reasoning_levels"] as? [[String: Any]] ?? []).compactMap { $0["effort"] as? String })
            }
            let config = (try? String(contentsOf: home.appending(path: "config.toml"), encoding: .utf8)) ?? ""
            let line = config.components(separatedBy: "\n").prefix { !$0.hasPrefix("[") }.first { $0.hasPrefix("model ") || $0.hasPrefix("model=") }
            let own = line?.components(separatedBy: "\"").dropFirst().first.flatMap { n in models.first { $0.id == n } } ?? models.first
            return [AIModel(id: "", name: "its default", sees: own?.sees ?? true, efforts: own?.efforts ?? five)] + models
        case .anthropic:
            let all = (await json(base + "/models?limit=100")?["data"] as? [[String: Any]] ?? []).compactMap { m -> AIModel? in
                guard let id = m["id"] as? String else { return nil }
                guard let can = m["capabilities"] as? [String: Any] else { return guess(id, p) }
                func yes(_ v: Any?) -> Bool { (v as? [String: Any])?["supported"] as? Bool ?? false }
                let e = can["effort"] as? [String: Any]
                return AIModel(id: id, name: (m["display_name"] as? String ?? id).lowercased(), sees: yes(can["image_input"]), efforts: yes(e) ? five.filter { yes(e?[$0]) } : [])
            }
            // the first is what's used until you pick
            let first = all.first { $0.id == "claude-sonnet-5-6" } ?? all.first { $0.id.contains("sonnet") }
            return (first.map { [$0] } ?? []) + all.filter { $0 != first }
        case .openai:
            let bad = ["audio", "realtime", "tts", "transcribe", "image", "search", "instruct", "embedding", "moderation", "live"]
            let all = await json(base + "/models")?["data"] as? [[String: Any]] ?? []
            return all.sorted { ($0["created"] as? Int ?? 0) > ($1["created"] as? Int ?? 0) }.compactMap { $0["id"] as? String }
                .filter { n in (n.hasPrefix("gpt-") || n.hasPrefix("chatgpt-") || (n.hasPrefix("o") && n.dropFirst().first?.isNumber == true)) && !bad.contains { n.contains($0) } }.map { guess($0, p) }
        case .gemini:
            let bad = ["embedding", "tts", "image", "audio", "live", "robotics", "computer-use"]
            let all = (await json(base + "/models")?["data"] as? [[String: Any]] ?? []).compactMap { ($0["id"] as? String)?.replacing("models/", with: "") }.filter { n in n.hasPrefix("gemini") && !bad.contains { n.contains($0) } }
            let first = all.last { $0.contains("flash") && !$0.contains("lite") && !$0.contains("preview") && !$0.contains("exp") }
            return ((first.map { [$0] } ?? []) + all.filter { $0 != first }.reversed()).map { guess($0, p) }
        case .server:
            return (await json(base + "/models")?["data"] as? [[String: Any]] ?? []).compactMap { m in
                guard let id = m["id"] as? String else { return nil }
                var g = guess(id, p)
                g.name = (m["name"] as? String ?? id).lowercased()
                if let i = (m["architecture"] as? [String: Any])?["input_modalities"] as? [String] { g.sees = i.contains("image") }
                if (m["supported_parameters"] as? [String])?.contains("reasoning") == true { g.efforts = ["low", "medium", "high"] }
                return g
            }
        case .ollama:
            let root = "http://localhost:11434/api"
            var out: [AIModel] = []
            for m in (await json(root + "/tags")?["models"] as? [[String: Any]] ?? []).prefix(40) {
                guard let id = m["name"] as? String else { continue }
                let can = await json(root + "/show", ["model": id])?["capabilities"] as? [String] ?? []
                if can.contains("embedding"), !can.contains("completion") { continue }
                out.append(AIModel(id: id, name: id, sees: can.contains("vision"), efforts: can.contains("thinking") ? ["low", "medium", "high"] : []))
            }
            return out
        }
    }
}
