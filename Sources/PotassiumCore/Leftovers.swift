import Foundation

/// Finds what an app left in your library. Only looks, never changes anything.
public enum Leftovers {
    public struct Found: Equatable, Sendable {
        public let url: URL
        public let place: String
        /// Named exactly after the app's own id, so it can't be anyone else's.
        public let sure: Bool
    }
    public static let places = ["Application Support", "Caches", "Preferences", "Logs", "Containers", "Group Containers", "Saved Application State", "HTTPStorages", "WebKit", "LaunchAgents", "Application Scripts", "Cookies"]

    public static func isProtected(id: String, path: String, own: String) -> Bool {
        id.isEmpty || id.lowercased().hasPrefix("com.apple.") || id == own || path.hasPrefix("/System/") || !path.hasSuffix(".app")
    }

    public static func find(id: String, name: String, others: Set<String>, library: URL) -> [Found] {
        let id = id.lowercased(), name = name.lowercased(), rest = others.map { $0.lowercased() }.filter { $0 != id }
        guard id.split(separator: ".").count > 1 else { return [] }
        var out: [Found] = []
        for place in places {
            let dir = library.appending(path: place, directoryHint: .isDirectory)
            for u in (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [] {
                if let sure = match(u.lastPathComponent.lowercased(), id, name, rest) { out.append(Found(url: u, place: place, sure: sure && place != "Group Containers")) }
            }
        }
        return out.sorted { $0.sure != $1.sure ? $0.sure : $0.url.path < $1.url.path }
    }

    static func match(_ file: String, _ id: String, _ name: String, _ others: [String]) -> Bool? {
        func within(_ key: String) -> Bool { file == key || file.hasPrefix(key + ".") }
        // com.maker.app.helper belongs to com.maker.app, unless that's an app of its own
        if within(id) { return others.contains { $0.count > id.count && within($0) } ? nil : true }
        if others.contains(where: within) { return nil }
        if file.hasSuffix("." + id) || file.contains("." + id + ".") { return false }
        // a shared name isn't proof
        return name.count > 2 && (file == name || file == name + ".log") ? false : nil
    }
}
