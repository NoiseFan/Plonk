import AppKit

final class QuickShotHint: NSView {
    init(in safeArea: CGRect) {
        let keys: [LocalizedStringResource] = [.shotSelectDisplayHint, .shotSelectMultipleWindowsHint]
        let stack = NSStackView(views: keys.map { key in
            let label = NSTextField(labelWithString: String(localized: key))
            label.font = .systemFont(ofSize: 14, weight: .semibold)
            label.textColor = .white
            return label
        })
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 4
        stack.edgeInsets = NSEdgeInsets(top: 8, left: 12, bottom: 8, right: 12)
        let size = stack.fittingSize
        stack.frame = CGRect(origin: .zero, size: size)
        let margin = QuickShotLayout.controlInset
        // The flipped canvas puts its bottom edge at maxY.
        let origin = CGPoint(x: safeArea.maxX - margin - size.width, y: safeArea.maxY - margin - size.height)
        super.init(frame: CGRect(origin: origin, size: size))
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.withAlphaComponent(0.86).cgColor
        layer?.cornerRadius = 7
        addSubview(stack)
        isHidden = true
    }

    required init?(coder: NSCoder) { nil }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
