/// Which extensions share a line on the launcher. A line holds one, or two halves. Kept as "claude" or "claude+weather".
public struct HomeLayout: Equatable, Sendable {
    public private(set) var rows: [[String]]

    public init(_ saved: [String]) {
        var seen = Set<String>()
        rows = saved.map { $0.split(separator: "+").map(String.init).filter { seen.insert($0).inserted } }.filter { !$0.isEmpty }
            .flatMap { r in stride(from: 0, to: r.count, by: 2).map { Array(r[$0..<min($0 + 2, r.count)]) } }
    }
    public var saved: [String] { rows.map { $0.joined(separator: "+") } }
    public var all: [String] { rows.flatMap { $0 } }

    public mutating func remove(_ id: String) { rows = rows.map { $0.filter { $0 != id } }.filter { !$0.isEmpty } }
    public mutating func add(_ id: String) { if !all.contains(id) { rows.append([id]) } }
    public func keeping(_ ok: (String) -> Bool) -> HomeLayout { HomeLayout(rows.map { $0.filter(ok).joined(separator: "+") }) }

    /// Where a card lands. `x` is 0 to 1 across, `y` counts lines down, both measured without the card you're holding.
    public func dropping(_ id: String, x: Double, y: Double) -> HomeLayout {
        var out = self
        out.remove(id)
        guard !out.rows.isEmpty, y >= 0 else { out.rows.insert([id], at: 0); return out }
        let r = Int(min(y, 1000)), f = y - Double(r)
        guard r < out.rows.count else { out.rows.append([id]); return out }
        // the middle of a line shares it, its edges make a new line
        if out.rows[r].count == 1, f > 0.22, f < 0.78 { out.rows[r].insert(id, at: x < 0.5 ? 0 : 1) }
        else { out.rows.insert([id], at: f < 0.5 ? r : r + 1) }
        return out
    }
}
