import PotassiumCore
import SwiftUI

extension Lyrics {
    /// Words land a touch before the voice, as the eye needs a head start.
    static let lead = 0.14

    /// The stretches of a song, in its own time, when something on the lyrics moves.
    static func busy(_ c: [Chunk]) -> [ClosedRange<Double>] {
        var out: [ClosedRange<Double>] = []
        for k in c {
            // see Roll.place and ChunkText for where these come from
            let glide = max(0.12, min(0.62, k.end - k.at)), from = k.at - 0.22 - lead
            out.append(from...(from + glide + 0.04))
            for w in k.words { let a = w.at - 0.04 - lead; out.append(a...(a + 0.12)) }
        }
        out.sort { $0.lowerBound < $1.lowerBound }
        return out.reduce(into: []) { r, x in
            if let l = r.last, x.lowerBound <= l.upperBound { r[r.count - 1] = l.lowerBound...max(l.upperBound, x.upperBound) } else { r.append(x) }
        }
    }
}

/// The few words being sung now, each lighting up as it comes.
struct ChunkText: View {
    let chunk: Lyrics.Chunk, time: Double, size: Double
    var body: some View {
        // one Text, so it wraps, shrinks and lines up like any other
        chunk.words.enumerated().reduce(Text("")) { line, w in
            let lit = min(1, max(0, (time - w.element.at + 0.04) / 0.08))
            return Text("\(line)\(Text(w.offset == 0 ? w.element.text : " " + w.element.text).foregroundStyle(.white.opacity(0.36 + 0.64 * lit)))")
        }
        .font(.system(size: size, weight: .bold)).lineLimit(1).minimumScaleFactor(0.55)
    }
}

/// When to draw the lyrics. Where they are comes straight from the song's clock, so the
/// movement can be as soft as it likes without the words ever falling behind.
private struct Beats: TimelineSchedule {
    let times: [ClosedRange<Double>], start: Date, on: Bool

    func entries(from first: Date, mode: Mode) -> AnyIterator<Date> {
        var next: Date? = first, n = 0
        return AnyIterator {
            guard let now = next else { return nil }
            let at = now.timeIntervalSince(start) + 1.0 / 60
            while n < times.count, times[n].upperBound < at { n += 1 }
            // sixty times a second while something moves, then nothing at all until the next word
            next = !on || n >= times.count ? nil : start.addingTimeInterval(max(at, times[n].lowerBound))
            return now
        }
    }
}

/// Lyrics gliding past, drawn only while a word is lighting up or a line is on its way.
private struct Roll: View {
    let chunks: [Lyrics.Chunk], size: Double, row: Double, around: Int, clicks: Bool

    var body: some View {
        let song = NowPlaying.shared
        TimelineView(Beats(times: Lyrics.busy(chunks), start: Date().addingTimeInterval(-song.elapsed()), on: song.playing)) { t in
            let now = song.elapsed(t.date) + Lyrics.lead, at = Self.place(chunks, now), mid = Int(at.rounded(.down))
            ZStack(alignment: .leading) {
                ForEach(max(0, mid - around - 1)...max(0, mid + around + 2), id: \.self) { n in
                    if chunks.indices.contains(n) { line(n, at, now) }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .clipped()
    }

    private func line(_ n: Int, _ at: Double, _ now: Double) -> some View {
        let far = abs(Double(n) - at)
        let seen: Double = around == 0 ? 1 - far * 1.6 : 1 - max(0, far - 1) * 0.45
        // what's been sung fades back, so the line you're on stands out
        let sung = around == 0 ? 1 : 1 - 0.62 * min(1, max(0, at - Double(n)))
        return ChunkText(chunk: chunks[n], time: now, size: size)
            .frame(maxWidth: .infinity, alignment: .leading).frame(height: row).contentShape(.rect)
            .onTapGesture { if clicks { Feedback.tap(); NowPlaying.shared.jump(to: chunks[n].at) } }
            .opacity(max(0, seen) * sung)
            .offset(y: (Double(n) - at) * row)
            .accessibilityAddTraits(clicks ? .isButton : [])
    }

    /// Which piece is in the middle, with everything between two pieces eased at both ends.
    static func place(_ c: [Lyrics.Chunk], _ now: Double) -> Double {
        // sets off a little early, so it's settling as the first word lands
        let t = now + 0.22
        guard let i = c.lastIndex(where: { $0.at <= t }) else { return 0 }
        if i == 0 || Motion.off { return Double(i) }
        // quick lines get quick moves, always finished before the next one starts
        let x = min(1, (t - c[i].at) / max(0.12, min(0.62, c[i].end - c[i].at)))
        return Double(i) - 1 + x * x * x * (x * (x * 6 - 15) + 10)
    }
}

/// One piece at a time, for beside the closed notch.
struct WordLine: View {
    let limit: Int, size: Double
    var body: some View {
        let song = NowPlaying.shared
        Roll(chunks: song.lyrics?.chunks(limit: limit, length: song.length) ?? [], size: size, row: size * 1.7, around: 0, clicks: false)
    }
}

/// The piece being sung with its neighbours above and below. Click one to go there.
struct Words: View {
    let limit: Int, size: Double, around: Int
    private var song: NowPlaying { .shared }

    var body: some View {
        if let l = song.lyrics, !l.lines.isEmpty {
            Roll(chunks: l.chunks(limit: limit, length: song.length), size: size, row: size * 1.5, around: around, clicks: true)
                .mask { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.16), .init(color: .black, location: 0.84), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) }
        } else if song.finding || (song.title.isEmpty && song.fetching) {
            BoneLines(widths: Array([0.55, 0.85, 0.7, 0.9, 0.5].prefix(around * 2 + 1)), height: size * 0.8, gap: size).frame(maxHeight: .infinity)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text(song.title.isEmpty ? "play something" : "no lyrics for this one").font(.system(size: 14, weight: .semibold))
                Text("the song name and artist go to lrclib.net to find them.").font(.system(size: 11.5)).foregroundStyle(Theme.faint)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }
}
