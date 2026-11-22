import AppKit

@MainActor
final class QuickShotSession: NSObject {
    private let previousApp: NSRunningApplication?
    private let model: AppModel
    private let folder: () -> String
    private let annotation: ShotAnnotationState
    private let onEditor: (NSImage, AnnotationHistory, ShotAnnotationState) -> Void
    private let onFinish: (Bool, String?) -> Void
    private var onClose: (() -> Void)?
    var windows: [QuickShotWindow] = []
    var displayCaptures: [Process] = []
    var windowTargets = ShotWindowTargets(frontToBack: [])
    var capturingWindow: CGWindowID?
    var windowCaptureProcess: Process?
    private var inputMonitor: Any?
    private var pickerMonitor: Any?
    private var picker: Process?
    private var pickLocation: CGPoint?

    init(previousApp: NSRunningApplication?, model: AppModel, folder: @escaping () -> String,
         onClose: @escaping () -> Void,
         onEditor: @escaping (NSImage, AnnotationHistory, ShotAnnotationState) -> Void,
         onFinish: @escaping (Bool, String?) -> Void) {
        self.previousApp = previousApp
        self.model = model
        annotation = ShotAnnotationState(defaults: model.config.shotAnnotationStyles)
        self.folder = folder
        self.onClose = onClose
        self.onEditor = onEditor
        self.onFinish = onFinish
    }

    func begin(_ mode: CaptureMode, screen: NSScreen?) {
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return captureFailed() }
        NotificationCenter.default.addObserver(
            self, selector: #selector(cancel), name: NSApplication.didChangeScreenParametersNotification, object: NSApp
        )
        if mode != .window {
            NSWorkspace.shared.notificationCenter.addObserver(
                self, selector: #selector(frontmostAppChanged), name: NSWorkspace.didActivateApplicationNotification,
                object: nil
            )
        }
        // Give the window server a turn after ordering Plonk's windows out.
        DispatchQueue.main.async { [weak self] in
            guard let self, onClose != nil else { return }
            switch mode {
            case .region: captureRegions(screens)
            case .window: pickWindow()
            case .screen:
                guard let screen else { return captureFailed() }
                captureRegions([screen], selectingEntireDisplay: true)
            }
        }
    }

    private func pickWindow() {
        pickerMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            self?.pickLocation = event.cgEvent.map { CGSpace.flip($0.location) } ?? NSEvent.mouseLocation
        }
        picker = ScreenshotManager.pickWindow { [weak self] result in
            guard let self, onClose != nil else { return }
            stopPicker()
            switch result {
            case .captured(let image):
                let screen = ScreenIdentity.screen(at: pickLocation ?? NSEvent.mouseLocation)
                guard let screen, let bitmap = ShotBitmap(capture: image) else { return captureFailed() }
                presentWindowCapture(bitmap, on: screen)
            case .noImage where CGPreflightScreenCaptureAccess():
                cancel()
            default:
                captureFailed()
            }
        }
    }

    private func stopPicker() {
        if let pickerMonitor { NSEvent.removeMonitor(pickerMonitor) }
        pickerMonitor = nil
        if let picker, picker.isRunning { picker.terminate() }
        picker = nil
    }

    func presentWindowCapture(_ bitmap: ShotBitmap, on screen: NSScreen) {
        let previousWindows = windows
        windows.removeAll()
        addWindow(for: screen, bitmap: bitmap, fixed: true)
        present()
        previousWindows.forEach { $0.orderOut(nil) }
    }

    @discardableResult
    func addWindow(for screen: NSScreen, bitmap: ShotBitmap, fixed: Bool) -> QuickShotWindow {
        let window = QuickShotWindow(screen: screen, bitmap: bitmap, fixed: fixed, model: model,
                                     annotation: annotation)
        window.canvas.onCancel = { [weak self] in self?.cancel() }
        window.canvas.onSelect = { [weak self, weak window] in
            guard let self else { return }
            windows.filter { $0 !== window }.forEach { $0.canvas.clearSelection() }
            updateSelectionFeedback()
        }
        window.canvas.onRegionGestureChange = { [weak self] in self?.updateSelectionFeedback() }
        window.canvas.onSelectDisplay = { [weak self, weak window] in
            guard let window else { return }
            self?.selectEntireDisplay(in: window)
        }
        window.canvas.onOutput = { [weak self, weak window] action, crop in
            guard let self, let window, onClose != nil else { return }
            perform(action, crop: crop, in: window)
        }
        windows.append(window)
        return window
    }

    var isOpen: Bool { onClose != nil }

    var isWaitingForSelection: Bool {
        capturingWindow == nil && windows.allSatisfy { $0.canvas.isWaitingForSelection }
    }

    func updateSelectionFeedback() {
        let visible = isWaitingForSelection
        windows.forEach { $0.canvas.showHint(visible) }
        updateWindowHighlight()
    }

    func selectEntireDisplay(in window: QuickShotWindow) {
        guard isWaitingForSelection, windows.contains(where: { $0 === window }) else { return }
        window.canvas.selectEntireDisplay()
        if window.isVisible { focus(window) }
        windows.filter { $0 !== window }.forEach { $0.orderOut(nil) }
        windows = [window]
    }

    func present() {
        if inputMonitor == nil {
            NSWorkspace.shared.notificationCenter.removeObserver(self)
            NotificationCenter.default.addObserver(
                self, selector: #selector(cancelOnAppSwitch), name: NSApplication.didResignActiveNotification,
                object: NSApp
            )
            inputMonitor = NSEvent.addLocalMonitorForEvents(
                matching: [.keyDown, .mouseMoved, .mouseEntered, .mouseExited, .leftMouseDown, .leftMouseDragged, .leftMouseUp]
            ) { [weak self] event in
                guard let self else { return event }
                return handleInput(event)
            }
        }
        updateSelectionFeedback()
        windows.forEach { $0.orderFrontRegardless() }
        NSApp.activate(ignoringOtherApps: true)
        if let target = window(at: NSEvent.mouseLocation) ?? windows.first { focus(target) }
    }

    func window(at point: CGPoint) -> QuickShotWindow? {
        windows.first { $0.frame.contains(point) }
    }

    private func focus(_ window: QuickShotWindow) {
        window.makeKey()
        window.makeFirstResponder(window.canvas)
    }

    private func handleInput(_ event: NSEvent) -> NSEvent? {
        switch event.type {
        case .keyDown:
            return handleShortcut(event) ? nil : event
        case .leftMouseDown, .leftMouseDragged, .leftMouseUp:
            if capturingWindow != nil { return nil }
            if event.type == .leftMouseDown, let window = event.window {
                updateWindowHighlight(at: window.convertPoint(toScreen: event.locationInWindow))
            }
        case .mouseMoved, .mouseEntered, .mouseExited:
            updateWindowHighlight()
        default:
            break
        }
        return event
    }

    private func handleShortcut(_ event: NSEvent) -> Bool {
        guard let keyWindow = windows.first(where: \.isKeyWindow), let command = keyWindow.shortcut(for: event) else {
            return false
        }
        if command == .selectDisplay {
            if NSEvent.pressedMouseButtons & 1 == 0, let target = window(at: NSEvent.mouseLocation) {
                selectEntireDisplay(in: target)
            }
        } else if command == .cancel {
            keyWindow.canvas.handle(command)
        } else if capturingWindow == nil, !keyWindow.canvas.isTrackingPointer {
            let target = windows.first { $0.canvas.hasSelection } ?? keyWindow
            target.canvas.handle(command)
        }
        return true
    }

    func captureFailed() {
        cancel()
        HUD.shared.show(.shotCaptureFailed)
    }

    private func perform(_ action: QuickShotOutput, crop: ShotCrop, in window: QuickShotWindow) {
        switch action {
        case .editor:
            close(restoreFocus: false)
            onEditor(crop.image, crop.history, annotation)
        case .copy:
            guard let image = render(crop) else { return }
            guard ScreenshotManager.copyToClipboard(image) else {
                HUD.shared.show(.shotCopyFailed)
                return
            }
            close(restoreFocus: true)
            onFinish(true, nil)
        case .save:
            save(crop, to: .folder(folder()))
        case .saveAs:
            guard window.attachedSheet == nil else { return }
            let panel = ShotSavePanel.make(in: folder())
            panel.beginSheetModal(for: window) { [weak self] response in
                guard let self, onClose != nil, response == .OK, let url = panel.url else { return }
                save(crop, to: .path(url.path))
            }
        }
    }

    private func render(_ crop: ShotCrop) -> NSImage? {
        let image = crop.rendered()
        if image == nil { HUD.shared.show(.shotEditorRenderFailed) }
        return image
    }

    private func save(_ crop: ShotCrop, to destination: ScreenshotManager.Destination) {
        guard let image = render(crop) else { return }
        guard let path = ScreenshotManager.save(image, to: destination) else {
            HUD.shared.show(.shotEditorWriteFailed)
            return
        }
        close(restoreFocus: true)
        onFinish(false, path)
    }

    @objc private func cancel() {
        close(restoreFocus: true)
    }

    var hasSwitchedApps: Bool {
        guard let frontmost = NSWorkspace.shared.frontmostApplication, let previousApp else { return false }
        return frontmost.processIdentifier != previousApp.processIdentifier
    }

    @objc private func frontmostAppChanged() {
        if hasSwitchedApps { cancelOnAppSwitch() }
    }

    @objc func cancelOnAppSwitch() {
        close(restoreFocus: false)
    }

    private func close(restoreFocus: Bool) {
        guard let onClose else { return }
        let shouldRestore = restoreFocus && NSApp.isActive
        self.onClose = nil
        stopPicker()
        if let windowCaptureProcess, windowCaptureProcess.isRunning { windowCaptureProcess.terminate() }
        windowCaptureProcess = nil
        displayCaptures.filter(\.isRunning).forEach { $0.terminate() }
        displayCaptures.removeAll()
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        if let inputMonitor { NSEvent.removeMonitor(inputMonitor) }
        inputMonitor = nil
        for window in windows {
            if let sheet = window.attachedSheet { window.endSheet(sheet, returnCode: .cancel) }
            window.orderOut(nil)
        }
        windows.removeAll()
        onClose()
        if shouldRestore, let previousApp,
           previousApp.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            previousApp.activate()
        }
    }
}
