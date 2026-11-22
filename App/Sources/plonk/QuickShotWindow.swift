import AppKit

final class QuickShotWindow: NSWindow {
    let canvas: QuickShotCanvas
    let displayFrame: CGRect
    private var interactingWithStyle = false

    init(screen: NSScreen, bitmap: ShotBitmap, preview: QuickShotWindowPreview? = nil, showsToolbar: Bool = true,
         model: AppModel, annotation: ShotAnnotationState) {
        let frame = screen.frame
        let display = CGSpace.flip(frame)
        displayFrame = display
        let visible = screen.visibleFrame
        let safeArea = CGRect(x: visible.minX - frame.minX, y: frame.maxY - visible.maxY,
                              width: visible.width, height: visible.height)
        let placement = preview.map {
            QuickShotCanvas.Preview(state: $0, frame: $0.capture.frame.offsetBy(dx: -display.minX, dy: -display.minY),
                                    showsToolbar: showsToolbar)
        }
        canvas = QuickShotCanvas(bitmap: bitmap, size: frame.size, safeArea: safeArea, preview: placement,
                                 model: model, annotation: annotation)
        super.init(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        setFrame(frame, display: false)
        if preview != nil {
            isOpaque = false
            backgroundColor = .clear
            hasShadow = false
        }
        isReleasedWhenClosed = false
        level = .screenSaver
        acceptsMouseMovedEvents = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        contentView = canvas
        initialFirstResponder = canvas
    }

    override var canBecomeKey: Bool { true }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown, attachedSheet == nil {
            interactingWithStyle = canvas.handlesStyleClick(at: event.locationInWindow)
            if !interactingWithStyle, canvas.selectDimension(at: event.locationInWindow) { return }
        }
        super.sendEvent(event)
        if event.type == .leftMouseUp, interactingWithStyle {
            interactingWithStyle = false
            makeFirstResponder(canvas)
        }
    }

    func shortcut(for event: NSEvent) -> ShotKeyCommand? {
        guard isKeyWindow, (event.window == nil || event.window === self),
              attachedSheet == nil, firstResponder === canvas else { return nil }
        return ShotKeyCommand(keyCode: Int(event.keyCode), flags: event.modifierFlags, repeating: event.isARepeat)
    }
}
