import CoreGraphics

struct ShotRegionGesture {
    enum Outcome: Equatable {
        case region
        case window(CGWindowID)
        case display
        case waiting
    }

    private static let windowDragThreshold: CGFloat = 4

    let start: CGPoint
    private let startTarget: ShotWindowTargets.Target
    private(set) var end: CGPoint
    private(set) var isDragging = false

    init(start: CGPoint, target: ShotWindowTargets.Target) {
        self.start = start
        startTarget = target
        end = start
    }

    mutating func update(to point: CGPoint) {
        end = point
        guard !isDragging else { return }
        if startTarget == .desktop {
            isDragging = end != start
        } else {
            isDragging = hypot(end.x - start.x, end.y - start.y) >= Self.windowDragThreshold
        }
    }

    mutating func finish(at point: CGPoint, target: ShotWindowTargets.Target?) -> Outcome {
        update(to: point)
        if isDragging { return .region }
        guard startTarget == target else { return .waiting }
        switch startTarget {
        case .window(let id): return .window(id)
        case .desktop: return .display
        case .blocked: return .waiting
        }
    }
}
