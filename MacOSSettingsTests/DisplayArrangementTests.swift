import CoreGraphics
import Testing
@testable import MacOSSettings

/// Snapping and origin math behind dragging displays in Displays › Arrangement (no display is reconfigured here).
struct DisplayArrangementTests {
    let laptop = CGRect(x: 0, y: 0, width: 1512, height: 982)

    private func overlaps(_ a: CGRect, _ b: CGRect) -> Bool {
        let overlap = a.intersection(b)
        return !overlap.isNull && overlap.width > 0.5 && overlap.height > 0.5
    }

    @Test func gapClosesToTheNearestEdge() {
        let dropped = CGRect(x: 1700, y: 300, width: 2560, height: 1440)
        let snapped = DisplayArrangement.snap(dropped, against: [laptop], alignThreshold: 10)
        #expect(snapped.minX == laptop.maxX)
        #expect(snapped.minY == 300)
    }

    @Test func overlapIsPushedOutside() {
        let dropped = CGRect(x: 1000, y: 100, width: 2560, height: 1440)
        let snapped = DisplayArrangement.snap(dropped, against: [laptop], alignThreshold: 10)
        #expect(!overlaps(snapped, laptop))
        #expect(snapped.minX == laptop.maxX)
    }

    @Test func nearlyAlignedEdgesSnapTogether() {
        let dropped = CGRect(x: -2600, y: 6, width: 2560, height: 1440)
        let snapped = DisplayArrangement.snap(dropped, against: [laptop], alignThreshold: 10)
        #expect(snapped.maxX == laptop.minX)
        #expect(snapped.minY == laptop.minY)
    }

    @Test func farAwayDisplayStillSharesAnEdge() {
        let dropped = CGRect(x: 1600, y: 5000, width: 1920, height: 1080)
        let snapped = DisplayArrangement.snap(dropped, against: [laptop], alignThreshold: 10)
        let touchesSide = snapped.minX == laptop.maxX || snapped.maxX == laptop.minX
        let touchesTopOrBottom = snapped.minY == laptop.maxY || snapped.maxY == laptop.minY
        #expect(touchesSide || touchesTopOrBottom)
        #expect(!overlaps(snapped, laptop))
        let sharedVertical = min(snapped.maxY, laptop.maxY) - max(snapped.minY, laptop.minY)
        let sharedHorizontal = min(snapped.maxX, laptop.maxX) - max(snapped.minX, laptop.minX)
        #expect(max(sharedVertical, sharedHorizontal) >= DisplayArrangement.minimumSharedEdge)
    }

    @Test func dropBetweenTwoDisplaysAvoidsBoth() {
        let right = CGRect(x: 1512, y: 0, width: 1920, height: 1080)
        let dropped = CGRect(x: 1400, y: 200, width: 1280, height: 800)
        let snapped = DisplayArrangement.snap(dropped, against: [laptop, right], alignThreshold: 10)
        #expect(!overlaps(snapped, laptop))
        #expect(!overlaps(snapped, right))
    }

    @Test func newMainDisplayMovesToTheOrigin() {
        let frames = ["laptop": laptop, "dell": CGRect(x: -2560, y: -200, width: 2560, height: 1440)]
        let origins = DisplayArrangement.origins(frames, main: "dell")
        #expect(origins["dell"] == .zero)
        #expect(origins["laptop"] == CGPoint(x: 2560, y: 200))
    }
}
