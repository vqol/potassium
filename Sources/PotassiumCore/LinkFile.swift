import Foundation

/// Works out if a link is a file to download, from the link alone. Nothing is contacted.
public enum LinkFile {
    static let kinds: Set<String> = ["zip", "dmg", "pkg", "iso", "rar", "7z", "gz", "tgz", "bz2", "xz", "zst", "tar", "xip", "ipsw", "img", "exe", "msi", "deb", "rpm", "appimage", "apk", "jar", "bin", "dat", "cab", "torrent",
        "mp4", "mov", "mkv", "avi", "webm", "m4v", "mp3", "wav", "flac", "aac", "m4a", "ogg", "aiff",
        "pdf", "epub", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "csv", "psd", "ai", "sketch", "blend", "stl", "obj", "fbx", "ttf", "otf", "woff2", "safetensors", "gguf", "onnx", "vsix", "crx", "mcpack", "rbxl"]

    public static func name(_ u: URL) -> String? {
        guard ["http", "https"].contains(u.scheme?.lowercased() ?? ""), u.host()?.isEmpty == false else { return nil }
        // a page about a file, not the file
        let path = u.path(percentEncoded: false)
        if u.host()?.hasSuffix("github.com") == true, path.contains("/blob/") || path.contains("/tree/") { return nil }
        let last = (path as NSString).lastPathComponent
        if kinds.contains((last as NSString).pathExtension.lowercased()) { return safe(last) }
        // download.php?file=thing.zip
        for q in URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems ?? [] where ["file", "filename", "name", "download", "f"].contains(q.name.lowercased()) {
            if let v = q.value, kinds.contains((v as NSString).pathExtension.lowercased()) { return safe((v as NSString).lastPathComponent) }
        }
        return nil
    }

    /// A name that stays inside its folder and isn't hidden, whatever the server sent.
    public static func safe(_ name: String) -> String {
        var s = String(String.UnicodeScalarView(name.unicodeScalars.filter { ![.control, .format, .lineSeparator, .paragraphSeparator].contains($0.properties.generalCategory) }))
        s = s.replacing("/", with: "-").replacing(":", with: "-").trimmingCharacters(in: .whitespaces)
        while s.hasPrefix(".") { s.removeFirst() }
        if s.isEmpty { s = "download" }
        guard s.utf8.count > 200 else { return s }
        let ext = String((s as NSString).pathExtension.prefix(12))
        return String(s.prefix(60)) + (ext.isEmpty ? "" : "." + ext)
    }
}
