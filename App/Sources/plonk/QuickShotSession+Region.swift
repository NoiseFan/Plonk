import AppKit

extension QuickShotSession {
    func captureRegions(_ screens: [NSScreen], selectingEntireDisplay: Bool = false) {
        if !selectingEntireDisplay {
            windowTargets = ShotWindowTargets(frontToBack: WindowServer.screenshotWindows().map { window in
                let selectable = window.level == NSWindow.Level.normal.rawValue
                    && window.bounds.width >= WindowServer.minimumSide && window.bounds.height >= WindowServer.minimumSide
                return ShotWindowTargets.Entry(id: window.id, bounds: window.bounds, isSelectable: selectable)
            })
        }
        for screen in screens {
            let process = ScreenshotManager.captureDisplay(screen) { [weak self] image in
                guard let self, isOpen else { return }
                guard let bitmap = ShotBitmap(capture: image, displaySize: screen.frame.size) else {
                    return captureFailed()
                }
                let window = addWindow(for: screen, bitmap: bitmap, fixed: false)
                window.canvas.windowTargetAt = { [weak self, display = window.displayFrame] point in
                    self?.windowTargets.target(at: point, from: display)
                }
                window.canvas.onSelectWindow = { [weak self] id in self?.selectWindow(id, on: screen) }
                guard windows.count == screens.count else { return }
                displayCaptures.removeAll()
                guard !hasSwitchedApps else { return cancelOnAppSwitch() }
                if selectingEntireDisplay { selectEntireDisplay(in: window) }
                present()
            }
            if let process { displayCaptures.append(process) }
        }
    }

    func updateWindowHighlight(at pointer: CGPoint = NSEvent.mouseLocation) {
        let waiting = isWaitingForSelection
        if waiting && windows.contains(where: { $0.canvas.isTrackingPointer }) { return }
        let active = waiting ? window(at: pointer) : nil
        for window in windows {
            guard window === active else {
                window.canvas.highlightWindow(nil)
                continue
            }
            let point = window.canvas.convert(window.convertPoint(fromScreen: pointer), from: nil)
            window.canvas.highlightWindow(windowTargets.highlight(at: point, on: window.displayFrame))
        }
    }

    private func selectWindow(_ id: CGWindowID, on screen: NSScreen) {
        guard isWaitingForSelection else { return }
        if WindowServer.isClosed(id) {
            windowTargets.exclude(id)
            return windowCaptureFailed()
        }
        capturingWindow = id
        updateSelectionFeedback()
        windowCaptureProcess = ScreenshotManager.captureSelectedWindow(id) { [weak self] image in
            guard let self, isOpen, capturingWindow == id else { return }
            windowCaptureProcess = nil
            capturingWindow = nil
            guard let bitmap = ShotBitmap(capture: image) else {
                if WindowServer.isClosed(id) { windowTargets.exclude(id) }
                return windowCaptureFailed()
            }
            HUD.shared.dismiss()
            presentWindowCapture(bitmap, on: screen)
        }
    }

    private func windowCaptureFailed() {
        updateSelectionFeedback()
        HUD.shared.show(.shotWindowCaptureFailed)
    }
}
