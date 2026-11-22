import AppKit
import Testing
@testable import plonk

@MainActor
struct QuickShotRegionTests {
    @Test func shortcutHintUsesTheBottomLeftOfTheSafeArea() {
        _ = NSApplication.shared
        let safeArea = CGRect(x: 24, y: 30, width: 960, height: 640)
        let hint = QuickShotHint(in: safeArea)
        let inset = QuickShotLayout.controlInset

        #expect(hint.frame.minX == safeArea.minX + inset)
        #expect(hint.frame.maxY == safeArea.maxY - inset)
    }

    @Test func confirmingARegionShowsQuickActionsImmediately() throws {
        let (canvas, window) = try makeRegionCanvas()
        let toolbar = try #require(canvas.subviews.compactMap { $0 as? QuickShotToolbar }.first)
        #expect(toolbar.isHidden)
        let start = CGPoint(x: 100, y: 100)
        let end = CGPoint(x: 280, y: 260)

        canvas.mouseDown(with: try mouse(.leftMouseDown, at: start, in: canvas, window: window))
        canvas.mouseUp(with: try mouse(.leftMouseUp, at: end, in: canvas, window: window))

        #expect(!toolbar.isHidden)
        #expect(canvas.bounds.contains(toolbar.frame))
    }

    @Test func exactDimensionsAreUsedByTheSavedRetinaCrop() throws {
        let (canvas, window) = try makeRegionCanvas()
        let start = try mouse(.leftMouseDown, at: CGPoint(x: 100, y: 100), in: canvas, window: window)
        let end = try mouse(.leftMouseUp, at: CGPoint(x: 280, y: 260), in: canvas, window: window)
        canvas.mouseDown(with: start)
        canvas.mouseUp(with: end)
        let controls = try #require(canvas.subviews.compactMap { $0 as? QuickShotDimensions }.first)
        #expect(canvas.selectDimension(at: controls.convert(CGPoint(x: 27, y: 14), to: nil)))
        try input("800", command: #selector(NSResponder.insertTab(_:)), in: window)
        try input("600", command: #selector(NSResponder.insertNewline(_:)), in: window)

        var output: ShotCrop?
        canvas.onOutput = { _, crop in output = crop }
        canvas.handle(.save)
        let rendered = try #require(output?.rendered())
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).png")
        defer { try? FileManager.default.removeItem(at: file) }
        let path = try #require(ScreenshotManager.save(rendered, to: .path(file.path)))
        let png = try #require(NSBitmapImageRep(data: Data(contentsOf: URL(fileURLWithPath: path))))
        #expect(png.pixelsWide == 800)
        #expect(png.pixelsHigh == 600)
    }

    @Test func clickingAWindowRequestsCaptureWithItsID() throws {
        let (canvas, window) = try makeRegionCanvas()
        canvas.windowTargetAt = { _ in .window(37) }
        var windowID: CGWindowID?
        canvas.onSelectWindow = { id, _ in windowID = id }
        let point = CGPoint(x: 100, y: 100)

        canvas.mouseDown(with: try mouse(.leftMouseDown, at: point, in: canvas, window: window))
        canvas.mouseUp(with: try mouse(.leftMouseUp, at: point, in: canvas, window: window))

        #expect(windowID == 37)
        #expect(!canvas.hasSelection)
    }

    @Test func shiftClickPassesTheMultiWindowModifier() throws {
        let (canvas, window) = try makeRegionCanvas()
        canvas.windowTargetAt = { _ in .window(37) }
        var addingWindow = false
        canvas.onSelectWindow = { _, shiftHeld in addingWindow = shiftHeld }
        let point = CGPoint(x: 100, y: 100)

        canvas.mouseDown(with: try mouse(.leftMouseDown, at: point, in: canvas, window: window, flags: .shift))
        canvas.mouseUp(with: try mouse(.leftMouseUp, at: point, in: canvas, window: window, flags: .shift))

        #expect(addingWindow)
    }

    @Test func draggingFromAWindowCreatesACropFromTheDisplayBitmap() throws {
        let (canvas, window) = try makeRegionCanvas()
        canvas.windowTargetAt = { _ in .window(37) }
        var output: ShotCrop?
        canvas.onOutput = { _, crop in output = crop }
        let start = CGPoint(x: 100, y: 100)
        let end = CGPoint(x: 115, y: 125)

        canvas.mouseDown(with: try mouse(.leftMouseDown, at: start, in: canvas, window: window))
        canvas.mouseDragged(with: try mouse(.leftMouseDragged, at: end, in: canvas, window: window))
        canvas.mouseUp(with: try mouse(.leftMouseUp, at: end, in: canvas, window: window))
        canvas.handle(.copy)

        #expect(ShotBitmap(capture: output?.image)?.size == CGSize(width: 30, height: 50))
    }

    private func makeRegionCanvas() throws -> (QuickShotCanvas, NSWindow) {
        _ = NSApplication.shared
        let context = try #require(CGContext(
            data: nil, width: 1600, height: 1000, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let bitmap = ShotBitmap(image: try #require(context.makeImage()), displaySize: CGSize(width: 800, height: 500))
        let frame = CGRect(origin: .zero, size: bitmap.displaySize)
        let canvas = QuickShotCanvas(bitmap: bitmap, size: frame.size, safeArea: frame)
        let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = canvas
        return (canvas, window)
    }

    private func mouse(_ type: NSEvent.EventType, at point: CGPoint, in view: NSView, window: NSWindow,
                       flags: NSEvent.ModifierFlags = []) throws -> NSEvent {
        try #require(NSEvent.mouseEvent(with: type, location: view.convert(point, to: nil), modifierFlags: flags,
                                         timestamp: 0, windowNumber: window.windowNumber, context: nil,
                                         eventNumber: 0, clickCount: 1, pressure: 1))
    }

    private func input(_ text: String, command: Selector, in window: NSWindow) throws {
        let editor = try #require(window.firstResponder as? NSTextView)
        editor.insertText(text, replacementRange: editor.selectedRange())
        editor.doCommand(by: command)
    }
}
