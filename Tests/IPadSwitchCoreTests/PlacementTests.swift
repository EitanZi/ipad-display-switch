import CoreGraphics
import Testing
@testable import IPadSwitchCore

// Real numbers from the author's setup: LG 4K main (2304x1296 points), Sidecar 1149x802.
private let main = CGRect(x: 0, y: 0, width: 2304, height: 1296)
private let ipad = CGSize(width: 1149, height: 802)

@Test func leftIsFlushAndVerticallyCentered() {
    #expect(Placement.left.origin(main: main, side: ipad) == CGPoint(x: -1149, y: 247))
}

@Test func rightIsFlushAndVerticallyCentered() {
    #expect(Placement.right.origin(main: main, side: ipad) == CGPoint(x: 2304, y: 247))
}

@Test func belowIsFlushAndHorizontallyCentered() {
    #expect(Placement.below.origin(main: main, side: ipad) == CGPoint(x: 578, y: 1296)) // 577.5 rounds up
}

@Test func placementDetectsCurrentArrangement() {
    // macOS placed it at (555, 1296) on its own: that counts as "below".
    #expect(Placement(current: CGRect(x: 555, y: 1296, width: 1149, height: 802), main: main) == .below)
    #expect(Placement(current: CGRect(x: -1149, y: 0, width: 1149, height: 802), main: main) == .left)
    #expect(Placement(current: CGRect(x: 2304, y: 500, width: 1149, height: 802), main: main) == .right)
}

private let sidecar = CGRect(x: 578, y: 1296, width: 1149, height: 802)

@Test func smallWindowIsCenteredBelowMenuBar() {
    #expect(fitWindow(CGSize(width: 600, height: 400), in: sidecar) == CGRect(x: 853, y: 1517, width: 600, height: 400))
}

@Test func bigWindowShrinksToFitTheIPad() {
    let f = fitWindow(CGSize(width: 2000, height: 1200), in: sidecar)
    #expect(f == CGRect(x: 598, y: 1346, width: 1109, height: 742))
    #expect(sidecar.contains(f))
}
