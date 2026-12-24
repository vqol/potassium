import Foundation

public enum FileFilter: String, CaseIterable, Sendable {
    case names, contents, folders, documents, images, videos

    public var title: String {
        switch self {
        case .names: "everything"
        case .contents: "inside files"
        default: rawValue
        }
    }
}

/// Turns what you typed into a Spotlight index query, and applies the ignore list.
public enum FileRules {
    public static func spotlight(_ query: String, filter: FileFilter) -> String? {
        let words = query.split(whereSeparator: \.isWhitespace).map { escape(String($0)) }.filter { !$0.isEmpty }
        guard !words.isEmpty else { return nil }
        let names = words.map { "kMDItemFSName == \"*\($0)*\"cd" }.joined(separator: " && ")
        switch filter {
        case .names: return names
        case .contents: return words.map { "kMDItemTextContent == \"\($0)*\"cd" }.joined(separator: " && ")
        case .folders: return names + " && kMDItemContentType == \"public.folder\""
        case .documents: return names + " && (kMDItemContentTypeTree == \"public.composite-content\" || kMDItemContentTypeTree == \"public.text\" || kMDItemContentTypeTree == \"public.spreadsheet\" || kMDItemContentTypeTree == \"public.presentation\")"
        case .images: return names + " && kMDItemContentTypeTree == \"public.image\""
        case .videos: return names + " && kMDItemContentTypeTree == \"public.movie\""
        }
    }

    static func escape(_ s: String) -> String {
        var out = ""
        for c in s where !c.isNewline {
            if c == "\"" || c == "\\" || c == "*" || c == "'" { out.append("\\") }
            out.append(c)
        }
        return out
    }

    public static let defaultIgnored = ["~/Library", "node_modules", ".git", "DerivedData", ".build", "Pods", "venv", "__pycache__"]

    /// An entry with a slash is a folder; anything else is a folder name found anywhere.
    public static func isIgnored(_ path: String, _ ignored: [String], home: String = NSHomeDirectory()) -> Bool {
        for entry in ignored where !entry.isEmpty {
            if entry.contains("/") {
                var full = entry.hasPrefix("~") ? home + entry.dropFirst() : entry
                while full.count > 1, full.hasSuffix("/") { full.removeLast() }
                if path == full || path.hasPrefix(full + "/") { return true }
            } else if path.split(separator: "/").contains(where: { $0 == entry }) {
                return true
            }
        }
        return false
    }

    public static func short(_ path: String, home: String = NSHomeDirectory()) -> String {
        path == home ? "~" : path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
    }

    public static func full(_ path: String, home: String = NSHomeDirectory()) -> String {
        path == "~" ? home : path.hasPrefix("~/") ? home + path.dropFirst(1) : path
    }
}
