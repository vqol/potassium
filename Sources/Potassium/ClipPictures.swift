import AppKit
import CryptoKit
import ImageIO
import PotassiumCore
import UniformTypeIdentifiers

/// Pictures in clipboard history: a png each, and a small one for the list. Only on this Mac.
enum ClipPictures {
    private static let folder = Home.folder.appending(path: "clips", directoryHint: .isDirectory)
    static func file(_ name: String) -> URL { folder.appending(path: name + ".png") }
    private static func small(_ name: String) -> URL { folder.appending(path: name + "-small.png") }
    static func thumb(_ name: String) -> NSImage? { NSImage(contentsOf: small(name)) }

    /// Saves it, and gives back its name and size. The same picture always gets the same name. Slow for a big one.
    nonisolated static func keep(_ data: Data) -> (name: String, width: Int, height: Int)? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let full = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        let isPNG = CGImageSourceGetType(source) as String? == UTType.png.identifier
        guard let png = isPNG ? data : encode(full), png.count <= ClipRules.biggest,
              let little = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 96] as CFDictionary),
              let thumb = encode(little) else { return nil }
        let name = SHA256.hash(data: png).prefix(16).map { String(format: "%02x", $0) }.joined()
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            for (d, u) in [(png, file(name)), (thumb, small(name))] {
                try d.write(to: u, options: .atomic)
                try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: u.path)
            }
        } catch { return nil }
        return (name, full.width, full.height)
    }

    nonisolated private static func encode(_ i: CGImage) -> Data? {
        let out = NSMutableData()
        guard let to = CGImageDestinationCreateWithData(out, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(to, i, nil)
        return CGImageDestinationFinalize(to) ? out as Data : nil
    }

    static func remove(_ name: String) { for u in [file(name), small(name)] { try? FileManager.default.removeItem(at: u) } }
    static func removeAll() { try? FileManager.default.removeItem(at: folder) }
}
