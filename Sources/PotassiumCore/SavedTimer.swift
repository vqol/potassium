import Foundation

/// A timer as it's kept on disk, so quitting or restarting doesn't lose it.
public struct SavedTimer: Codable, Equatable, Sendable {
    public var id: UUID, label: String, end: Date, length: Double
    public init(id: UUID, label: String, end: Date, length: Double) { self.id = id; self.label = label; self.end = end; self.length = length }

    /// The ones still going, and the ones that ran out while nobody was counting.
    public static func sort(_ all: [SavedTimer], now: Date) -> (running: [SavedTimer], missed: [SavedTimer]) {
        (all.filter { $0.end > now }, all.filter { $0.end <= now }.sorted { $0.end < $1.end })
    }
}
