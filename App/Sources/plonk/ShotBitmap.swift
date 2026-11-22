import AppKit

struct ShotBitmap {
    let image: CGImage
    let displaySize: CGSize
    var size: CGSize { CGSize(width: image.width, height: image.height) }

    init(image: CGImage, displaySize: CGSize) {
        self.image = image
        self.displaySize = displaySize
    }

    init?(capture: NSImage?, displaySize: CGSize? = nil) {
        guard let capture, let image = capture.representations.compactMap({ $0 as? NSBitmapImageRep })
            .max(by: { $0.pixelsWide < $1.pixelsWide })?.cgImage else { return nil }
        self.init(image: image, displaySize: displaySize ?? capture.size)
    }

    func crop(_ rect: CGRect) -> NSImage? {
        guard let cropped = image.cropping(to: rect) else { return nil }
        let pointSize = CGSize(width: CGFloat(cropped.width) / size.width * displaySize.width,
                               height: CGFloat(cropped.height) / size.height * displaySize.height)
        return Self.makeImage(cropped, pointSize: pointSize)
    }

    func compositedOnWhite() -> NSImage? {
        guard let sRGB = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: image.width, height: image.height,
                                      bitsPerComponent: 8, bytesPerRow: 0, space: sRGB,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        let rect = CGRect(origin: .zero, size: size)
        context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
        context.fill(rect)
        context.interpolationQuality = .none
        context.draw(image, in: rect)
        guard let opaque = context.makeImage() else { return nil }
        return Self.makeImage(opaque, pointSize: displaySize)
    }

    private static func makeImage(_ image: CGImage, pointSize: CGSize) -> NSImage {
        let rep = NSBitmapImageRep(cgImage: image)
        rep.size = pointSize
        let result = NSImage(size: pointSize)
        result.addRepresentation(rep)
        return result
    }
}
