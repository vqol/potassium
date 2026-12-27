import Foundation

/// What clipboard history keeps, and what it lets go of.
public enum ClipRules {
    public static let most = 300, mostPictures = 30
    /// Bigger than this isn't kept, so history can't fill the disk.
    public static let biggest = 12_000_000

    /// Newest first. Which ones go: pinned ones never do.
    public static func extra(_ all: [(id: String, pinned: Bool, picture: Bool)]) -> Set<String> {
        var kept = 0, pictures = 0, out: Set<String> = []
        for e in all where !e.pinned {
            if e.picture { pictures += 1 }
            if kept >= most || (e.picture && pictures > mostPictures) { out.insert(e.id) } else { kept += 1 }
        }
        return out
    }
}
