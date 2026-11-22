import AppKit
import Combine

final class QuickShotCanvas: NSView {
    struct Preview {
        let state: QuickShotWindowPreview
        let frame: CGRect
        let showsToolbar: Bool
    }

    private enum Gesture {
        case create(ShotRegionGesture)
        case adjust(from: CGPoint, original: CGRect, handle: CGPoint)
        case mark
    }

    let bitmap: ShotBitmap
    let annotation: ShotAnnotationState
    let preview: Preview?
    let backdrop: QuickShotBackdrop
    private let safeArea: CGRect
    private var fixed: Bool { preview != nil }
    private let hint: QuickShotHint
    let markup: QuickShotMarkupView
    private var regionHistory = AnnotationHistory()
    var history: AnnotationHistory {
        get { preview?.state.history ?? regionHistory }
        set {
            if let preview { preview.state.history = newValue }
            else { regionHistory = newValue }
        }
    }
    var selection: CGRect?
    var aspectRatio: CGFloat?
    private var gesture: Gesture?
    private var pointerArea: NSTrackingArea?
    lazy var controls = QuickShotControls(fixed: fixed, safeArea: safeArea) { [weak self] in self?.perform($0) }
    private var accentObservation: AnyCancellable?
    private var historyObservation: AnyCancellable?
    var onCancel: (() -> Void)?
    var onSelect: (() -> Void)?
    var onSelectDisplay: (() -> Void)?
    var onSelectWindow: ((CGWindowID, Bool) -> Void)?
    var onRegionGestureChange: (() -> Void)?
    var windowTargetAt: ((CGPoint) -> ShotWindowTargets.Target?)?
    var onOutput: ((QuickShotOutput, ShotCrop) -> Void)?

    init(bitmap: ShotBitmap, size: CGSize, safeArea: CGRect, preview: Preview? = nil, model: AppModel = AppModel(),
         annotation: ShotAnnotationState? = nil) {
        self.bitmap = bitmap
        self.annotation = annotation ?? ShotAnnotationState(defaults: model.config.shotAnnotationStyles)
        self.safeArea = safeArea
        self.preview = preview
        let frame = CGRect(origin: .zero, size: size)
        backdrop = QuickShotBackdrop(image: bitmap.image, frame: frame, fixed: preview != nil)
        hint = QuickShotHint(in: safeArea)
        markup = QuickShotMarkupView(frame: frame)
        super.init(frame: frame)
        if let preview {
            selection = CGRect(origin: .zero, size: bitmap.size)
            backdrop.frame = preview.frame
            markup.frame = preview.frame
            historyObservation = preview.state.$history.dropFirst().sink { [weak self] history in
                self?.refreshPreview(history)
            }
        }
        addSubview(backdrop)
        addSubview(markup)
        if !fixed { addSubview(hint) }
        controls.views.forEach { addSubview($0) }
        accentObservation = model.$config.map(\.appearance).removeDuplicates().sink { [weak self] appearance in
            self?.controls.toolbar.accent = appearance.accent
        }
        configureDimensions()
        refresh()
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    var geometry: ShotSelection { ShotSelection(pixels: bitmap.size, view: bounds.size) }

    var drawingRegion: ShotRegionGesture? {
        guard case .create(let region) = gesture, region.isDragging else { return nil }
        return region
    }

    var hasSelection: Bool { selection != nil }
    var isTrackingPointer: Bool { gesture != nil }
    var isWaitingForSelection: Bool { !fixed && !hasSelection && drawingRegion == nil }

    func showHint(_ visible: Bool) { hint.isHidden = !visible }
    func highlightWindows(hover: CGRect?, selected: [CGRect], extending: Bool) {
        backdrop.windowHighlight = hover
        backdrop.chosenWindows = selected
        backdrop.extendingWindowSelection = extending
    }

    private func target(at point: CGPoint) -> ShotWindowTargets.Target? {
        if let windowTargetAt { return windowTargetAt(point) }
        return bounds.contains(point) ? .desktop : nil
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let pointerArea { removeTrackingArea(pointerArea) }
        let area = NSTrackingArea(rect: .zero, options: [.activeInActiveApp, .inVisibleRect, .mouseMoved, .mouseEnteredAndExited],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        pointerArea = area
    }

    override func mouseEntered(with event: NSEvent) { mouseMoved(with: event) }

    override func mouseMoved(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard !controls.contains(point) else { return }
        if fixed {
            (annotation.tool != nil && backdrop.frame.contains(point) ? NSCursor.crosshair : .arrow).set()
            return
        }
        guard let selection else { return NSCursor.crosshair.set() }
        let handle = geometry.handle(at: point, of: selection)
        if handle != .zero {
            QuickShotResizeCursor.forHandle(handle).set()
        } else {
            let moving = annotation.tool == nil && geometry.viewRect(selection).contains(point)
            (moving ? NSCursor.openHand : .crosshair).set()
        }
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard !controls.contains(point) else { return }
        if let window {
            if !window.isKeyWindow { window.makeKey() }
            window.makeFirstResponder(self)
        }
        if fixed {
            if backdrop.frame.contains(point) { beginMark(at: point) }
            return
        }
        if let selection {
            let handle = geometry.handle(at: point, of: selection)
            if handle != .zero || geometry.viewRect(selection).contains(point) {
                if handle == .zero, annotation.tool != nil {
                    beginMark(at: point)
                    return
                }
                gesture = .adjust(from: geometry.pixelPoint(point), original: selection, handle: handle)
                if handle == .zero { NSCursor.closedHand.set() }
                return
            }
        }
        guard let target = target(at: point) else { return }
        gesture = .create(ShotRegionGesture(start: point, target: target))
    }

    private func beginMark(at point: CGPoint) {
        let start = ImageFit.unitPoint(point, in: backdrop.frame)
        guard annotation.beginMark(in: &history, at: start, pixelWidth: bitmap.size.width) else { return }
        gesture = .mark
    }

    override func mouseDragged(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        switch gesture {
        case .create(var region):
            let wasDragging = region.isDragging
            region.update(to: point)
            gesture = .create(region)
            if region.isDragging != wasDragging { onRegionGestureChange?() }
            guard region.isDragging else { return }
        case .adjust(let start, let original, let handle):
            let current = geometry.pixelPoint(point)
            let delta = CGPoint(x: current.x - start.x, y: current.y - start.y)
            selection = handle == .zero ? geometry.move(original, by: delta)
                : geometry.resize(original, handle: handle, by: delta, ratio: aspectRatio)
        case .mark:
            history.drag(to: ImageFit.unitPoint(point, in: backdrop.frame))
        case nil:
            return
        }
        refresh()
    }

    override func mouseUp(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        switch gesture {
        case .create(var region):
            gesture = nil
            switch region.finish(at: point, target: target(at: point)) {
            case .region:
                if let rect = geometry.selection(from: region.start, to: region.end) {
                    confirmSelection(rect)
                } else {
                    onRegionGestureChange?()
                }
            case .window(let id): onSelectWindow?(id, event.modifierFlags.contains(.shift))
            case .display:
                if event.modifierFlags.contains(.shift) { onRegionGestureChange?() }
                else { onSelectDisplay?() }
            case .waiting: onRegionGestureChange?()
            }
        case .mark:
            history.end(at: ImageFit.unitPoint(point, in: backdrop.frame))
        case .adjust:
            mouseDragged(with: event)
        case nil:
            return
        }
        gesture = nil
        refresh()
        mouseMoved(with: event)
    }

    func handle(_ command: ShotKeyCommand) {
        switch command {
        case .cancel: perform(.cancel)
        case .copy: perform(.output(.copy))
        case .save: perform(.output(.save))
        case .undo: perform(.undo)
        case .redo: perform(.redo)
        case .selectDisplay: onSelectDisplay?()
        }
    }

    func selectEntireDisplay() {
        guard isWaitingForSelection else { return }
        confirmSelection(CGRect(origin: .zero, size: bitmap.size))
        refresh()
    }

    private func confirmSelection(_ rect: CGRect) {
        resetSelectionEditing()
        selection = rect
        onSelect?()
    }

    func clearSelection() {
        guard !fixed, selection != nil else { return }
        gesture = nil
        selection = nil
        resetSelectionEditing()
        refresh()
    }

    private func resetSelectionEditing() {
        aspectRatio = nil
        history = AnnotationHistory()
        annotation.tool = nil
    }

    func selectDimension(at point: CGPoint) -> Bool {
        controls.dimensions.selectField(at: point)
    }

    func handlesStyleClick(at windowPoint: CGPoint) -> Bool {
        controls.handlesStyleClick(at: convert(windowPoint, from: nil))
    }

    private func perform(_ action: QuickShotToolbar.Action) {
        window?.makeFirstResponder(self)
        switch action {
        case .tool(let choice): annotation.tool = annotation.tool == choice ? nil : choice
        case .undo: history.undo()
        case .redo: history.redo()
        case .cancel:
            onCancel?()
            return
        case .output(let action):
            guard let selection, gesture == nil else { return }
            guard let crop = ShotCrop(bitmap: bitmap, rect: selection, history: history) else {
                HUD.shared.show(.shotEditorRenderFailed)
                return
            }
            onOutput?(action, crop)
            return
        }
        refresh()
    }
}
