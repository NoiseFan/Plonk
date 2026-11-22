import AppKit

@MainActor
final class ShotWindowCaptureBatch {
    enum Outcome {
        case captured(ShotPlacedBitmap)
        case failed(closedWindow: CGWindowID?)
    }

    private let entries: [ShotWindowTargets.Entry]
    private var completion: ((Outcome) -> Void)?
    private var process: Process?
    private var layers: [ShotPlacedBitmap] = []

    init(entries: [ShotWindowTargets.Entry]) {
        self.entries = entries
    }

    func start(completion: @escaping (Outcome) -> Void) {
        self.completion = completion
        captureNext()
    }

    func cancel() {
        completion = nil
        if let process, process.isRunning { process.terminate() }
        process = nil
    }

    private func captureNext() {
        guard completion != nil else { return }
        guard layers.count < entries.count else { return compose() }
        let entry = entries[layers.count]
        if WindowServer.isClosed(entry.id) { return finish(.failed(closedWindow: entry.id)) }
        process = ScreenshotManager.captureWindow(entry.id, includingShadow: entries.count == 1) { [weak self] image in
            guard let self, completion != nil else { return }
            process = nil
            guard let bitmap = ShotBitmap(capture: image) else {
                return finish(.failed(closedWindow: WindowServer.isClosed(entry.id) ? entry.id : nil))
            }
            layers.append(ShotPlacedBitmap(bitmap: bitmap, frame: entry.bounds))
            captureNext()
        }
    }

    private func compose() {
        let layers = layers
        DispatchQueue.global(qos: .userInitiated).async {
            let result = if layers.count == 1, let layer = layers.first {
                ShotPlacedBitmap.single(layer.bitmap, windowBounds: layer.frame, fallback: layer.frame)
            } else {
                ShotPlacedBitmap.composite(layers)
            }
            DispatchQueue.main.async { [weak self] in
                self?.finish(result.map(Outcome.captured) ?? .failed(closedWindow: nil))
            }
        }
    }

    private func finish(_ result: Outcome) {
        let callback = completion
        completion = nil
        callback?(result)
    }
}
