#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation
import Testing
@testable import PotassiumCore

// an odd size, below a menu bar, so rounding shows
private let s = CGRect(x: 0, y: 33, width: 1513, height: 949)
private let w = CGRect(x: 100, y: 100, width: 800, height: 600)
private func at(_ p: Spot) -> CGRect { p.frame(in: s, window: w) }

@Test func neighboursMeetAndFillTheScreen() {
    #expect(at(.fill) == s)
    #expect(at(.left).maxX == at(.right).minX && at(.right).maxX == s.maxX)
    #expect(at(.top).maxY == at(.bottom).minY && at(.bottom).maxY == s.maxY && at(.top).minY == s.minY)
    #expect(at(.leftThird).maxX == at(.middleThird).minX && at(.middleThird).maxX == at(.rightThird).minX && at(.rightThird).maxX == s.maxX)
    #expect(at(.topLeft).union(at(.bottomRight)) == s && at(.topRight).union(at(.bottomLeft)) == s)
    for p in Spot.allCases { #expect(s.contains(at(p)), "\(p)") }
}

@Test func centringKeepsTheSizeWhenItFits() {
    #expect(at(.centre).size == w.size)
    #expect(Spot.centre.frame(in: s, window: CGRect(x: 0, y: 0, width: 4000, height: 3000)).size == s.size)
}

@Test func screens() {
    let left = CGRect(x: -1920, y: 0, width: 1920, height: 1080), all = [s, left]
    #expect(Spot.screen(of: w, in: all) == 0)
    #expect(Spot.screen(of: CGRect(x: -900, y: 100, width: 1000, height: 500), in: all) == 1)
    #expect(Spot.screen(of: CGRect(x: -5000, y: 0, width: 100, height: 100), in: all) == 1)
    #expect(Spot.screen(of: w, in: []) == nil)
    #expect(Spot.carry(at(.fill), from: s, to: left) == left)
    #expect(Spot.carry(at(.bottomRight), from: s, to: left).maxX == left.maxX)
    #expect(left.contains(Spot.carry(CGRect(x: 1400, y: 900, width: 800, height: 600), from: s, to: left)))
}

/// Phrases point at these.
@Test func spotNames() { for n in ["left", "right", "fill", "centre"] { #expect(Spot.allCases.contains { String(describing: $0).lowercased() == n }) } }
