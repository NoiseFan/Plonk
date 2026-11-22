import AppKit

struct QuickShotControls {
    let dimensions = QuickShotDimensions()
    let toolbar: QuickShotToolbar
    private let stylePanel = QuickShotStylePanel()
    private let safeArea: CGRect

    init(fixed: Bool, safeArea: CGRect, perform: @escaping (QuickShotToolbar.Action) -> Void) {
        toolbar = QuickShotToolbar(fixed: fixed, perform: perform)
        self.safeArea = safeArea
        dimensions.isHidden = fixed
    }

    var views: [NSView] { [dimensions, toolbar, stylePanel] }

    func contains(_ point: CGPoint) -> Bool {
        (!toolbar.isHidden && toolbar.frame.contains(point)) ||
            (!dimensions.isHidden && dimensions.frame.contains(point)) || handlesStyleClick(at: point)
    }

    func handlesStyleClick(at point: CGPoint) -> Bool { stylePanel.contains(point) }

    func showRegion(_ visible: Bool) {
        toolbar.isHidden = !visible
        dimensions.isHidden = !visible
        if !visible { stylePanel.dismiss() }
    }

    func place(over selection: CGRect, annotation: ShotAnnotationState) {
        let position = QuickShotLayout.place(dimensions: dimensions.frame.size, toolbar: fittedToolbarSize(),
                                            selection: selection, area: safeArea)
        dimensions.frame = position.dimensions
        toolbar.frame = position.toolbar
        placeStylePanel(annotation)
    }

    func showPreview(over selection: CGRect?, annotation: ShotAnnotationState) {
        toolbar.isHidden = selection == nil
        guard let selection else { return stylePanel.dismiss() }
        let position = QuickShotLayout.place(dimensions: .zero, toolbar: fittedToolbarSize(),
                                            selection: selection, area: safeArea)
        toolbar.frame = position.toolbar
        placeStylePanel(annotation)
    }

    private func fittedToolbarSize() -> CGSize {
        toolbar.fittedSize(availableWidth: safeArea.width - 2 * QuickShotLayout.controlInset)
    }

    private func placeStylePanel(_ annotation: ShotAnnotationState) {
        guard !toolbar.isHidden, let tool = annotation.tool, let anchor = toolbar.anchor(for: tool) else {
            return stylePanel.dismiss()
        }
        stylePanel.show(tool, annotation: annotation, anchor: anchor, toolbar: toolbar.frame,
                        avoiding: dimensions.isHidden ? nil : dimensions.frame, area: safeArea)
    }
}
