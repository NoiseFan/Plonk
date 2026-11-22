import CoreGraphics
import Testing
@testable import plonk

struct ShotRegionGestureTests {
    @Test func threePointMovementWithinTheSameWindowConfirmsIt() {
        var gesture = ShotRegionGesture(start: .zero, target: .window(1))
        let result = gesture.finish(at: CGPoint(x: 1.8, y: 2.4), target: .window(1))
        #expect(result == .window(1))
    }

    @Test func fourPointDiagonalMovementCreatesARegion() {
        var gesture = ShotRegionGesture(start: .zero, target: .window(1))
        let result = gesture.finish(at: CGPoint(x: 2.4, y: 3.2), target: .window(1))
        #expect(result == .region)
    }

    @Test func returningWithinTheThresholdKeepsTheRegionDrag() {
        let start = CGPoint(x: 20, y: 30)
        let release = CGPoint(x: 21, y: 32)
        var gesture = ShotRegionGesture(start: start, target: .window(1))
        gesture.update(to: CGPoint(x: 23, y: 34))
        let result = gesture.finish(at: release, target: .window(1))
        #expect(result == .region)
        #expect(gesture.start == start)
        #expect(gesture.end == release)
    }

    @Test func releasingOverADifferentWindowReturnsToWaiting() {
        var gesture = ShotRegionGesture(start: .zero, target: .window(1))
        let result = gesture.finish(at: CGPoint(x: 1, y: 1), target: .window(2))
        #expect(result == .waiting)
    }

    @Test func releasingOverTheDesktopDoesNotConfirmThePressedWindow() {
        var gesture = ShotRegionGesture(start: .zero, target: .window(1))
        let result = gesture.finish(at: CGPoint(x: 1, y: 1), target: .desktop)
        #expect(result == .waiting)
    }

    @Test func unselectableWindowClickReturnsToWaiting() {
        var gesture = ShotRegionGesture(start: .zero, target: .blocked)
        let result = gesture.finish(at: .zero, target: .blocked)
        #expect(result == .waiting)
    }

    @Test func draggingFromAnUnselectableWindowUsesTheSameThreshold() {
        var gesture = ShotRegionGesture(start: .zero, target: .blocked)
        gesture.update(to: CGPoint(x: 1.8, y: 2.4))
        #expect(!gesture.isDragging)
        let result = gesture.finish(at: CGPoint(x: 2.4, y: 3.2), target: .blocked)
        #expect(result == .region)
    }

    @Test func exposedDesktopClickConfirmsTheDisplay() {
        var gesture = ShotRegionGesture(start: .zero, target: .desktop)
        let result = gesture.finish(at: .zero, target: .desktop)
        #expect(result == .display)
    }

    @Test func draggingOnTheDesktopDoesNotRequireTheWindowThreshold() {
        var gesture = ShotRegionGesture(start: .zero, target: .desktop)
        let result = gesture.finish(at: CGPoint(x: 1, y: 1), target: .desktop)
        #expect(result == .region)
    }
}
