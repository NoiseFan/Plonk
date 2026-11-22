import AppKit
import Testing
@testable import plonk

@MainActor
struct QuickShotFixedTests {
    @Test func previewAndToolbarUseTheOriginalWindowFrame() throws {
        let placement = CGRect(x: 42, y: 60, width: 602, height: 402)
        let canvas = try makeCanvas(placement: placement)
        let backdrop = try #require(canvas.subviews.compactMap { $0 as? QuickShotBackdrop }.first)
        let toolbar = try #require(canvas.subviews.compactMap { $0 as? QuickShotToolbar }.first)

        #expect(backdrop.frame == placement)
        #expect(toolbar.frame.minY == placement.maxY + QuickShotLayout.selectionToolbarGap)
        #expect(canvas.bounds.contains(toolbar.frame))
    }

    @Test func fixedCanvasHidesTheCropControls() throws {
        let canvas = try makeCanvas()
        let controls = try #require(canvas.subviews.compactMap { $0 as? QuickShotDimensions }.first)
        let toolbar = try #require(canvas.subviews.compactMap { $0 as? QuickShotToolbar }.first)

        #expect(controls.isHidden)
        #expect(!toolbar.isHidden)
        #expect(!toolbar.subviews.compactMap { $0 as? QuickShotButton }.contains {
            $0.accessibilityLabel() == String(localized: .shotSelectionMove)
        })
    }

    @Test func confirmedPreviewMakesQuickActionsVisible() throws {
        let canvas = try makeCanvas()
        let toolbar = try #require(canvas.subviews.compactMap { $0 as? QuickShotToolbar }.first)
        toolbar.isHidden = true

        canvas.refresh()

        #expect(!toolbar.isHidden)
    }

    @Test func markedOutputKeepsTheCapturePixels() throws {
        let canvas = try makeCanvas()
        let toolbar = try #require(canvas.subviews.compactMap { $0 as? QuickShotToolbar }.first)
        let pen = try #require(toolbar.subviews.compactMap { $0 as? QuickShotButton }.first {
            $0.accessibilityLabel() == String(localized: Annotation.Kind.pen.title)
        })
        let backdrop = try #require(canvas.subviews.compactMap { $0 as? QuickShotBackdrop }.first)
        pen.performClick(nil)
        try drawMark(in: canvas, imageFrame: backdrop.frame)
        var output: ShotCrop?
        canvas.onOutput = { _, crop in output = crop }

        canvas.handle(.save)

        let crop = try #require(output)
        #expect(crop.history.annotations.count == 1)
        let rendered = try #require(crop.rendered())
        let data = try #require(ScreenshotManager.pngData(from: rendered))
        let png = try #require(NSBitmapImageRep(data: data))
        #expect(png.pixelsWide == 1204)
        #expect(png.pixelsHigh == 804)
    }

    @Test func canvasDrawsWithTheCaptureStyle() throws {
        let annotation = ShotAnnotationState(defaults: .init())
        annotation.styles.rectangle = .init(width: 5, color: .green)
        let canvas = try makeCanvas(annotation: annotation)
        let toolbar = try #require(canvas.subviews.compactMap { $0 as? QuickShotToolbar }.first)
        let rectangle = try #require(toolbar.subviews.compactMap { $0 as? QuickShotButton }.first {
            $0.accessibilityLabel() == String(localized: Annotation.Kind.rectangle.title)
        })
        let backdrop = try #require(canvas.subviews.compactMap { $0 as? QuickShotBackdrop }.first)
        rectangle.performClick(nil)
        try drawMark(in: canvas, imageFrame: backdrop.frame)
        var output: ShotCrop?
        canvas.onOutput = { _, crop in output = crop }

        canvas.handle(.save)

        let mark = try #require(output?.history.annotations.first)
        #expect(mark.kind == .rectangle)
        #expect(mark.colorIndex == AnnotationColor.green.index)
        #expect(abs(mark.width * 1204 - 5) < 0.0001)
    }

    @Test func previewCanvasesShareOneAnnotationHistory() throws {
        let annotation = ShotAnnotationState(defaults: .init())
        annotation.tool = .pen
        let first = try makeCanvas(annotation: annotation)
        let preview = try #require(first.preview)
        let secondPlacement = QuickShotCanvas.Preview(state: preview.state, frame: preview.frame, showsToolbar: false)
        let second = QuickShotCanvas(bitmap: first.bitmap, size: first.bounds.size, safeArea: first.bounds,
                                     preview: secondPlacement, annotation: annotation)
        try drawMark(in: second, imageFrame: secondPlacement.frame)

        #expect(first.history.annotations.count == 1)
    }

    private func makeCanvas(annotation: ShotAnnotationState? = nil,
                            placement: CGRect = CGRect(x: 42, y: 60, width: 602, height: 402)) throws -> QuickShotCanvas {
        _ = NSApplication.shared
        let context = try #require(CGContext(
            data: nil, width: 1204, height: 804, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let bitmap = ShotBitmap(image: try #require(context.makeImage()), displaySize: CGSize(width: 602, height: 402))
        let frame = CGRect(x: 0, y: 0, width: 900, height: 650)
        let state = QuickShotWindowPreview(capture: ShotPlacedBitmap(bitmap: bitmap, frame: placement))
        let preview = QuickShotCanvas.Preview(state: state, frame: placement, showsToolbar: true)
        return QuickShotCanvas(bitmap: bitmap, size: frame.size, safeArea: frame, preview: preview, annotation: annotation)
    }

    private func drawMark(in canvas: QuickShotCanvas, imageFrame: CGRect) throws {
        let window = NSWindow(contentRect: canvas.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = canvas
        let points: [(NSEvent.EventType, CGPoint)] = [
            (.leftMouseDown, CGPoint(x: imageFrame.minX + 20, y: imageFrame.midY)),
            (.leftMouseUp, CGPoint(x: imageFrame.maxX - 20, y: imageFrame.midY))
        ]
        for (type, point) in points {
            let event = try #require(NSEvent.mouseEvent(
                with: type, location: canvas.convert(point, to: nil), modifierFlags: [],
                timestamp: 0, windowNumber: window.windowNumber, context: nil,
                eventNumber: 0, clickCount: 1, pressure: 1))
            if type == .leftMouseDown {
                canvas.mouseDown(with: event)
            } else {
                canvas.mouseUp(with: event)
            }
        }
    }
}
