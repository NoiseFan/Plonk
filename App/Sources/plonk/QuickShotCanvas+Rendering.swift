import AppKit

extension QuickShotCanvas {
    func configureDimensions() {
        let dimensions = controls.dimensions
        dimensions.canvas = self
        dimensions.onResize = { [weak self] value, horizontal in
            guard let self, let selection else { return }
            self.selection = geometry.resize(selection, dimension: CGFloat(value), horizontal: horizontal,
                                             ratio: aspectRatio)
            refresh()
        }
        dimensions.onToggleLock = { [weak self] in
            guard let self, let selection else { return }
            aspectRatio = aspectRatio == nil ? selection.width / selection.height : nil
            refresh()
        }
        dimensions.onSizeChange = { [weak self] in
            guard let self, let selection, !controls.dimensions.isHidden else { return }
            controls.place(over: geometry.viewRect(selection), annotation: annotation)
        }
    }

    func refresh() {
        if preview != nil { return refreshPreview(history) }
        controls.toolbar.update(tool: annotation.tool, history: history)
        let draft = drawingRegion
        let region = if let draft { geometry.selection(from: draft.start, to: draft.end) } else { selection }
        let frame = region.map(geometry.viewRect)
        backdrop.selection = frame
        markup.show(history, clippedTo: draft == nil ? frame : nil)
        controls.showRegion(selection != nil && draft == nil)
        guard draft == nil, let selection, let frame else { return }
        controls.dimensions.update(size: selection.size, locked: aspectRatio != nil)
        controls.place(over: frame, annotation: annotation)
    }

    func refreshPreview(_ history: AnnotationHistory) {
        guard let preview else { return }
        if preview.showsToolbar {
            controls.toolbar.update(tool: annotation.tool, history: history)
            controls.placePreview(over: preview.frame.intersection(bounds), annotation: annotation)
        } else {
            controls.toolbar.isHidden = true
        }
        markup.show(history, clippedTo: markup.bounds)
    }
}
