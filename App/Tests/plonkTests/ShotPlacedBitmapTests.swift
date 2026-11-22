import AppKit
import Testing
@testable import plonk

struct ShotPlacedBitmapTests {
    @Test func singleWindowImageAlignsItsContentAndIncludesAsymmetricShadowPadding() throws {
        let window = CGRect(x: -140, y: 70, width: 80, height: 60)
        let context = try bitmapContext(width: 200, height: 160)
        context.clear(CGRect(x: 0, y: 0, width: 200, height: 160))
        context.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 20, y: 28, width: 160, height: 120))
        let pixels = try #require(context.makeImage())
        let source = ShotBitmap(image: pixels, displaySize: CGSize(width: 100, height: 80))
        let placed = try #require(ShotPlacedBitmap.single(source, windowBounds: window, fallback: window))

        #expect(placed.frame == CGRect(x: -150, y: 64, width: 100, height: 80))
    }

    @Test func multiWindowImageUsesTheUnionAtTheHighestCaptureScale() throws {
        let composite = try composite()

        #expect(composite.frame == CGRect(x: -10, y: 0, width: 30, height: 30))
        #expect(composite.bitmap.size == CGSize(width: 60, height: 60))
    }

    @Test func frontWindowDrawsOverTheBackWindow() throws {
        let composite = try composite()
        let overlap = try color(in: composite, x: 30, y: 30)

        #expect(overlap.redComponent > 0.99)
        #expect(overlap.blueComponent < 0.01)
    }

    @Test func gapsBetweenSelectedWindowsExportAsOpaqueWhite() throws {
        let composite = try composite()
        let crop = try #require(ShotCrop(bitmap: composite.bitmap, rect: CGRect(origin: .zero, size: composite.bitmap.size),
                                         history: AnnotationHistory()))
        let data = try #require(ScreenshotManager.pngData(from: crop.image))
        let png = try #require(NSBitmapImageRep(data: data))
        var gap = [Int](repeating: 0, count: png.samplesPerPixel)
        png.getPixel(&gap, atX: 50, y: 10)
        if !png.hasAlpha { gap.append(255) }

        #expect(gap == [255, 255, 255, 255])
    }

    private func composite() throws -> ShotPlacedBitmap {
        let back = try layer(frame: CGRect(x: -10, y: 0, width: 20, height: 20), scale: 1,
                             color: CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1))
        let front = try layer(frame: CGRect(x: 0, y: 10, width: 20, height: 20), scale: 2,
                              color: CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
        return try #require(ShotPlacedBitmap.composite([back, front]))
    }

    private func layer(frame: CGRect, scale: Int, color: CGColor) throws -> ShotPlacedBitmap {
        let context = try bitmapContext(width: Int(frame.width) * scale, height: Int(frame.height) * scale)
        context.setFillColor(color)
        context.fill(CGRect(x: 0, y: 0, width: context.width, height: context.height))
        let image = try #require(context.makeImage())
        return ShotPlacedBitmap(bitmap: ShotBitmap(image: image, displaySize: frame.size), frame: frame)
    }

    private func bitmapContext(width: Int, height: Int) throws -> CGContext {
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        return try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    }

    private func color(in placed: ShotPlacedBitmap, x: Int, y: Int) throws -> NSColor {
        let rep = NSBitmapImageRep(cgImage: placed.bitmap.image)
        return try #require(rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
    }
}
