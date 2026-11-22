import AppKit

final class QuickShotBackdrop: NSView {
    static let accent = NSColor(srgbRed: 0, green: 119 / 255, blue: 246 / 255, alpha: 1)
    private let image: CGImage
    private let fixed: Bool
    var selection: CGRect? { didSet { needsDisplay = true } }
    var windowHighlight: CGRect? { didSet { if windowHighlight != oldValue { needsDisplay = true } } }
    var chosenWindows: [CGRect] = [] { didSet { if chosenWindows != oldValue { needsDisplay = true } } }
    var extendingWindowSelection = false { didSet { if extendingWindowSelection != oldValue { needsDisplay = true } } }

    init(image: CGImage, frame: CGRect, fixed: Bool) {
        self.image = image
        self.fixed = fixed
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }
    override var isOpaque: Bool { !fixed }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.saveGState()
        context.translateBy(x: 0, y: bounds.height)
        context.scaleBy(x: 1, y: -1)
        context.draw(image, in: bounds)
        context.restoreGState()

        if fixed {
            drawOutline(bounds.insetBy(dx: 1, dy: 1), isSelection: false)
        } else if let selection {
            drawShade(excluding: [selection], in: context)
            drawOutline(selection, isSelection: true)
        } else {
            let hover = windowHighlight.flatMap { chosenWindows.contains($0) ? nil : $0 }
            drawShade(excluding: chosenWindows + (hover.map { [$0] } ?? []), in: context)
            chosenWindows.forEach { drawOutline($0, isSelection: false) }
            if let hover { drawOutline(hover, isSelection: false, dashed: extendingWindowSelection) }
        }
    }

    private func drawShade(excluding openings: [CGRect], in context: CGContext) {
        if openings.count <= 1 {
            let shade = NSBezierPath(rect: bounds)
            if let opening = openings.first { shade.appendRect(opening) }
            shade.windingRule = .evenOdd
            NSColor.black.withAlphaComponent(0.6).setFill()
            shade.fill()
            return
        }
        context.saveGState()
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        context.setFillColor(NSColor.black.withAlphaComponent(0.6).cgColor)
        context.fill(bounds)
        context.setBlendMode(.clear)
        openings.forEach { context.fill($0) }
        context.endTransparencyLayer()
        context.restoreGState()
    }

    private func drawOutline(_ frame: CGRect, isSelection: Bool, dashed: Bool = false) {
        Self.accent.setStroke()
        let outline = NSBezierPath(rect: frame)
        outline.lineWidth = isSelection ? 1 : 2
        if dashed { outline.setLineDash([5, 4], count: 2, phase: 0) }
        outline.stroke()

        guard isSelection else { return }
        let corners = NSBezierPath()
        let dx = min(ShotSelection.handleLength, frame.width / 2)
        let dy = min(ShotSelection.handleLength, frame.height / 2)
        for (x, directionX) in [(frame.minX, 1.0), (frame.maxX, -1.0)] {
            for (y, directionY) in [(frame.minY, 1.0), (frame.maxY, -1.0)] {
                corners.move(to: CGPoint(x: x, y: y + dy * directionY))
                corners.line(to: CGPoint(x: x, y: y))
                corners.line(to: CGPoint(x: x + dx * directionX, y: y))
            }
        }
        corners.lineWidth = 4
        corners.stroke()
    }
}
