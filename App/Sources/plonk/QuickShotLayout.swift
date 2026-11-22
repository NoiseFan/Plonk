import CoreGraphics

enum QuickShotLayout {
    static let controlInset: CGFloat = 12
    static let selectionToolbarGap: CGFloat = 12

    struct StylePlacement: Equatable {
        let panel: CGRect
        let help: CGRect
        let anchorX: CGFloat
        let above: Bool
    }

    static func stylePanel(size: CGSize, help: CGSize, anchor: CGRect, toolbar: CGRect,
                           avoiding obstacle: CGRect?, area: CGRect) -> StylePlacement {
        let area = area.insetBy(dx: 5, dy: 5)
        let gap: CGFloat = 12
        func fittingX(_ x: CGFloat, width: CGFloat) -> CGFloat {
            x.clamped(to: area.minX...max(area.minX, area.maxX - width))
        }
        let x = (anchor.midX - size.width / 2)
            .clamped(to: toolbar.minX...max(toolbar.minX, toolbar.maxX - size.width))
        let below = CGRect(x: fittingX(x, width: size.width), y: toolbar.maxY + gap,
                           width: size.width, height: size.height)
        let above = below.offsetBy(dx: 0, dy: toolbar.minY - gap - size.height - below.minY)
        let fitsAbove = above.minY >= area.minY && obstacle?.intersects(above) != true
        let needsAbove = below.maxY > area.maxY || obstacle?.intersects(below) == true
        let useAbove = needsAbove && (fitsAbove || (below.maxY > area.maxY && above.minY >= area.minY))
        let panel = useAbove ? above : below
        let helpWidth = min(help.width, area.width)
        let helpBelow = panel.maxY + 3
        let helpAbove = panel.minY - help.height - 3
        let preferredY = useAbove ? helpAbove : helpBelow
        let alternateY = useAbove ? helpBelow : helpAbove
        let helpY = (preferredY >= area.minY && preferredY + help.height <= area.maxY ? preferredY : alternateY)
            .clamped(to: area.minY...max(area.minY, area.maxY - help.height))
        return StylePlacement(panel: panel,
                              help: CGRect(x: fittingX(panel.midX - helpWidth / 2, width: helpWidth),
                                           y: helpY, width: helpWidth, height: help.height),
                              anchorX: anchor.midX.clamped(to: (panel.minX + 16)...(panel.maxX - 16)),
                              above: useAbove)
    }

    static func toolbar(dividers: [Bool], availableWidth: CGFloat) -> (size: CGSize, frames: [CGRect]) {
        let inset: CGFloat = 7
        let padding: CGFloat = 5
        let buttonWidth: CGFloat = availableWidth <= 620 ? 30 : 34
        let buttonHeight: CGFloat = 32
        let gap: CGFloat = 3
        let limit = max(availableWidth - inset, buttonWidth + inset)
        var x = inset
        var y = padding
        var right = inset
        let frames = dividers.map { divider in
            let width: CGFloat = divider ? 9 : buttonWidth
            if x > inset, x + width > limit {
                x = inset
                y += buttonHeight + gap
            }
            let frame = CGRect(x: x, y: y, width: width, height: buttonHeight)
            right = max(right, frame.maxX)
            x = frame.maxX + gap
            return frame
        }
        return (CGSize(width: right + inset, height: y + buttonHeight + padding), frames)
    }

    static func fixed(image: CGSize, toolbar: CGSize, area: CGRect) -> (image: CGRect, toolbar: CGRect) {
        let area = area.insetBy(dx: controlInset, dy: controlInset)
        let bar = bottomToolbar(toolbar, in: area)
        let gap: CGFloat = 12
        let previewHeight = max(1, bar.minY - gap - area.minY)
        let scale = min(1, area.width / image.width, previewHeight / image.height)
        let size = CGSize(width: image.width * scale, height: image.height * scale)
        let top = area.minY + (previewHeight - size.height) / 2
        return (CGRect(x: area.midX - size.width / 2, y: top, width: size.width, height: size.height), bar)
    }

    static func place(dimensions: CGSize, toolbar: CGSize, selection: CGRect, area: CGRect)
        -> (dimensions: CGRect, toolbar: CGRect) {
        let area = area.insetBy(dx: controlInset, dy: controlInset)
        let bar = regionToolbar(toolbar, outside: selection, in: area)
        let x = selection.minX.clamped(to: area.minX...max(area.minX, area.maxX - dimensions.width))
        let y = (selection.minY - 10 - dimensions.height)
            .clamped(to: area.minY...max(area.minY, area.maxY - dimensions.height))
        var label = CGRect(origin: CGPoint(x: x, y: y), size: dimensions)
        if label.intersects(bar) {
            let above = bar.minY - 8 - dimensions.height
            let below = bar.maxY + 8
            label.origin.y = above >= area.minY ? above : min(below, area.maxY - dimensions.height)
        }
        return (label, bar)
    }

    private static func regionToolbar(_ size: CGSize, outside selection: CGRect, in area: CGRect) -> CGRect {
        let gap = selectionToolbarGap
        let lowestY = area.maxY - size.height
        let below = selection.maxY + gap
        if below >= area.minY, below <= lowestY {
            let x = (selection.midX - size.width / 2).clamped(to: area.minX...max(area.minX, area.maxX - size.width))
            return CGRect(origin: CGPoint(x: x, y: below), size: size)
        }

        let left = selection.minX - area.minX
        let right = area.maxX - selection.maxX
        guard max(left, right) >= size.width + gap, lowestY >= area.minY else {
            return bottomToolbar(size, in: area)
        }
        let x = left >= right ? selection.minX - gap - size.width : selection.maxX + gap
        let y = (selection.maxY - size.height).clamped(to: area.minY...lowestY)
        return CGRect(origin: CGPoint(x: x, y: y), size: size)
    }

    private static func bottomToolbar(_ size: CGSize, in area: CGRect) -> CGRect {
        CGRect(origin: CGPoint(x: area.midX - size.width / 2, y: area.maxY - size.height), size: size)
    }
}
