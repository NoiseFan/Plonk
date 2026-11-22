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
                let window = addWindow(for: screen, bitmap: bitmap)
                window.canvas.windowTargetAt = { [weak self, display = window.displayFrame] point in
                    self?.windowTargets.target(at: point, from: display)
                }
                window.canvas.onSelectWindow = { [weak self] id, shiftHeld in
                    self?.selectWindow(id, shiftHeld: shiftHeld, on: screen)
                }
                guard windows.count == screens.count else { return }
                displayCaptures.removeAll()
                guard !hasSwitchedApps else { return cancelOnAppSwitch() }
                if selectingEntireDisplay { selectEntireDisplay(in: window) }
                present()
            }
            if let process { displayCaptures.append(process) }
        }
    }

    func updateWindowHighlight(at pointer: CGPoint = NSEvent.mouseLocation,
                               extending: Bool = NSEvent.modifierFlags.contains(.shift)) {
        let waiting = isWaitingForSelection
        if waiting && windows.contains(where: { $0.canvas.isTrackingPointer }) { return }
        let active = waiting ? window(at: pointer) : nil
        for window in windows {
            let selected = waiting ? windowTargets.highlights(for: windowSelection.ids, on: window.displayFrame) : []
            var hover: CGRect?
            if window === active {
                let point = window.canvas.convert(window.convertPoint(fromScreen: pointer), from: nil)
                hover = windowTargets.highlight(at: point, on: window.displayFrame)
            }
            window.canvas.highlightWindows(hover: hover, selected: selected, extending: extending)
        }
    }

    func regionGestureChanged() {
        finishWindowSelectionIfReady(shiftHeld: NSEvent.modifierFlags.contains(.shift))
        updateSelectionFeedback()
    }

    func finishWindowSelectionIfReady(shiftHeld: Bool) {
        guard !shiftHeld, !windowSelection.ids.isEmpty, isWaitingForSelection,
              !windows.contains(where: { $0.canvas.isTrackingPointer }) else { return }
        captureWindows(windowSelection.take(), on: ScreenIdentity.screen(at: NSEvent.mouseLocation))
    }

    private func selectWindow(_ id: CGWindowID, shiftHeld: Bool, on screen: NSScreen) {
        guard isWaitingForSelection else { return }
        if shiftHeld {
            windowSelection.toggle(id)
            updateWindowHighlight(extending: true)
        } else {
            captureWindows(windowSelection.take().union([id]), on: screen)
        }
    }

    private func captureWindows(_ ids: Set<CGWindowID>, on screen: NSScreen?) {
        let targets = windowTargets.selected(ids)
        guard !targets.isEmpty else { return updateSelectionFeedback() }
        let batch = ShotWindowCaptureBatch(entries: targets)
        windowCapture = batch
        updateSelectionFeedback()
        batch.start { [weak self, weak batch] result in
            guard let self, isOpen, windowCapture === batch else { return }
            windowCapture = nil
            switch result {
            case .captured(let image):
                HUD.shared.dismiss()
                presentWindowCapture(image, controlsOn: screen?.frame)
            case .failed(let closed):
                if let closed { windowTargets.exclude(closed) }
                updateSelectionFeedback()
                HUD.shared.show(.shotWindowCaptureFailed)
            }
        }
    }

    func preparePickedWindow(_ image: NSImage, from candidates: [WindowServer.Window], at point: CGPoint) {
        guard let bitmap = ShotBitmap(capture: image), let screen = ScreenIdentity.screen(at: point) else {
            return captureFailed()
        }
        let location = CGSpace.flip(point)
        let target = candidates.first { $0.bounds.contains(location) }?.bounds
        let preferred = screen.frame
        let fallback = CGSpace.flip(screen.visibleFrame)
        DispatchQueue.global(qos: .userInitiated).async {
            let placed = ShotPlacedBitmap.single(bitmap, windowBounds: target, fallback: fallback)
            DispatchQueue.main.async { [weak self] in
                guard let self, isOpen else { return }
                guard let placed else { return captureFailed() }
                presentWindowCapture(placed, controlsOn: preferred)
            }
        }
    }

    private func presentWindowCapture(_ image: ShotPlacedBitmap, controlsOn preferred: CGRect?) {
        let screens = NSScreen.screens.filter { CGSpace.flip($0.frame).intersects(image.frame) }
        let controls = screens.first { $0.frame == preferred } ?? screens.first
        guard let controls else { return captureFailed() }
        let previousWindows = windows
        windows.removeAll()
        let preview = QuickShotWindowPreview(capture: image)
        for screen in screens {
            addWindow(for: screen, bitmap: image.bitmap, preview: preview, showsToolbar: screen.frame == controls.frame)
        }
        present(focusing: windows.first { $0.canvas.preview?.showsToolbar == true })
        previousWindows.forEach { $0.orderOut(nil) }
    }
}
