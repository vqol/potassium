// raycast's exports are only read on the mac
#if canImport(CryptoKit)
import CommonCrypto
import CryptoKit
import Foundation

/// Reads a settings export (.rayconfig) that you made in Raycast, with the password you chose.
public enum RaycastImport {
    public struct Result: Sendable, Equatable {
        public var links: [(name: String, link: String)] = []
        public var snippets: [(name: String, keyword: String, text: String)] = []
        /// Raycast's own name for the thing, and the short name you gave it.
        public var aliases: [(of: String, alias: String)] = []
        public var isEmpty: Bool { links.isEmpty && snippets.isEmpty && aliases.isEmpty }
        public static func == (a: Result, b: Result) -> Bool { a.links.map(\.link) == b.links.map(\.link) && a.snippets.map(\.text) == b.snippets.map(\.text) && a.aliases.map(\.alias) == b.aliases.map(\.alias) }
    }

    public enum Problem: Error, Equatable { case notAnExport, needsPassword, wrongPassword }

    public static func read(_ file: Data, password: String) throws -> Result {
        let magic = Data("RAYCFG3\n".utf8), d = Data(file)
        guard d.count > magic.count + 4, d.prefix(magic.count) == magic else { throw Problem.notAnExport }
        let n = (0..<4).reduce(0) { $0 | Int(d[magic.count + $1]) << (8 * $1) }
        let start = magic.count + 4 + n
        guard n > 0, n <= 1_048_576, start <= d.count else { throw Problem.notAnExport }
        guard let header = json(gunzip(d[(magic.count + 4)..<start])) as? [String: Any] else { throw Problem.notAnExport }
        var body = d[start...]
        if let e = header["encryption"] as? [String: String] {
            guard !password.isEmpty else { throw Problem.needsPassword }
            guard let salt = hex(e["salt"]), let iv = hex(e["iv"]), body.count > 16 else { throw Problem.notAnExport }
            let key = SymmetricKey(data: scrypt(Array(password.utf8), Array(salt), length: 32))
            do {
                let box = try AES.GCM.SealedBox(nonce: AES.GCM.Nonce(data: iv), ciphertext: body.dropLast(16), tag: body.suffix(16))
                body = try AES.GCM.open(box, using: key)[...]
            } catch { throw Problem.wrongPassword }
        }
        guard let payload = json(gunzip(Data(body))) else { throw Problem.notAnExport }
        return pick(payload)
    }

    // MARK: what's inside

    static func pick(_ payload: Any) -> Result {
        var out = Result()
        func walk(_ v: Any, _ under: String) {
            if let list = v as? [Any] { list.forEach { walk($0, under) }; return }
            guard let o = v as? [String: Any] else { return }
            let s = { (k: String) in o[k] as? String ?? "" }
            if under == "quicklinks", !s("name").isEmpty, !s("link").isEmpty { out.links.append((s("name"), placeholders(s("link")))) }
            else if under == "snippets", !s("text").isEmpty, !(s("title") + s("name")).isEmpty {
                out.snippets.append((s("title").isEmpty ? s("name") : s("title"), s("keyword").isEmpty ? s("alias") : s("keyword"), s("text")))
            } else if !s("alias").isEmpty {
                let of = [s("key"), s("id"), s("extensionId")].filter { !$0.isEmpty }.joined(separator: " ")
                if !of.isEmpty { out.aliases.append((of, s("alias"))) }
            }
            for (k, child) in o { walk(child, k == "quicklinks" || k == "snippets" ? k : under) }
        }
        walk(payload, "")
        return out
    }

    /// Raycast writes {argument name="x"} or {Query} where typed text goes.
    static func placeholders(_ link: String) -> String {
        link.replacing(/\{(argument|[Qq]uery|selection)[^}]*\}/, with: "{query}")
    }

    // MARK: bytes

    private static func json(_ d: Data?) -> Any? { d.flatMap { try? JSONSerialization.jsonObject(with: $0) } }

    private static func hex(_ s: String?) -> Data? {
        guard let s, s.count % 2 == 0 else { return nil }
        var out = Data(), i = s.startIndex
        while i < s.endIndex {
            let j = s.index(i, offsetBy: 2)
            guard let b = UInt8(s[i..<j], radix: 16) else { return nil }
            out.append(b)
            i = j
        }
        return out
    }

    static func gunzip(_ d: Data) -> Data? {
        let b = [UInt8](d)
        guard b.count > 18, b[0] == 0x1f, b[1] == 0x8b, b[2] == 8 else { return nil }
        var i = 10
        if b[3] & 4 != 0 { i += 2 + Int(b[i]) + Int(b[i + 1]) << 8 }
        for flag: UInt8 in [8, 16] where b[3] & flag != 0 { while i < b.count, b[i] != 0 { i += 1 }; i += 1 }
        if b[3] & 2 != 0 { i += 2 }
        guard i < b.count - 8 else { return nil }
        return try? (Data(b[i..<(b.count - 8)]) as NSData).decompressed(using: .zlib) as Data
    }

    /// scrypt with the settings Node uses by default (N 16384, r 8, p 1), which is what Raycast uses.
    static func scrypt(_ password: [UInt8], _ salt: [UInt8], length: Int, n: Int = 16384, r: Int = 8) -> [UInt8] {
        func pbkdf2(_ salt: [UInt8], _ count: Int) -> [UInt8] {
            var out = [UInt8](repeating: 0, count: count)
            password.withUnsafeBufferPointer { p in
                _ = p.withMemoryRebound(to: CChar.self) { CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), $0.baseAddress, password.count, salt, salt.count, CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), 1, &out, count) }
            }
            return out
        }
        let words = 32 * r
        var x = [UInt32](repeating: 0, count: words)
        let first = pbkdf2(salt, 128 * r)
        for i in 0..<words { x[i] = (0..<4).reduce(0) { $0 | UInt32(first[i * 4 + $1]) << (8 * $1) } }
        var v = [UInt32](repeating: 0, count: words * n), y = x
        func salsa(_ b: inout [UInt32]) {
            var w = b
            func q(_ a: Int, _ c: Int, _ d: Int, _ s: Int) { let t = w[c] &+ w[d]; w[a] ^= t << s | t >> (32 - s) }
            for _ in 0..<4 {
                q(4, 0, 12, 7); q(8, 4, 0, 9); q(12, 8, 4, 13); q(0, 12, 8, 18); q(9, 5, 1, 7); q(13, 9, 5, 9); q(1, 13, 9, 13); q(5, 1, 13, 18)
                q(14, 10, 6, 7); q(2, 14, 10, 9); q(6, 2, 14, 13); q(10, 6, 2, 18); q(3, 15, 11, 7); q(7, 3, 15, 9); q(11, 7, 3, 13); q(15, 11, 7, 18)
                q(1, 0, 3, 7); q(2, 1, 0, 9); q(3, 2, 1, 13); q(0, 3, 2, 18); q(6, 5, 4, 7); q(7, 6, 5, 9); q(4, 7, 6, 13); q(5, 4, 7, 18)
                q(11, 10, 9, 7); q(8, 11, 10, 9); q(9, 8, 11, 13); q(10, 9, 8, 18); q(12, 15, 14, 7); q(13, 12, 15, 9); q(14, 13, 12, 13); q(15, 14, 13, 18)
            }
            for i in 0..<16 { b[i] &+= w[i] }
        }
        func mix() {
            var t = Array(x[(words - 16)...])
            for i in 0..<(2 * r) {
                for k in 0..<16 { t[k] ^= x[i * 16 + k] }
                salsa(&t)
                let at = (i / 2 + (i & 1) * r) * 16
                y.replaceSubrange(at..<(at + 16), with: t)
            }
            x = y
        }
        for i in 0..<n { v.replaceSubrange((i * words)..<((i + 1) * words), with: x); mix() }
        for _ in 0..<n {
            let j = Int(x[words - 16]) & (n - 1)
            for k in 0..<words { x[k] ^= v[j * words + k] }
            mix()
        }
        return pbkdf2(x.flatMap { w in (0..<4).map { UInt8(truncatingIfNeeded: w >> (8 * $0)) } }, length)
    }
}
#endif
