import Combine

final class QuickShotWindowPreview {
    let capture: ShotPlacedBitmap
    @Published var history = AnnotationHistory()

    init(capture: ShotPlacedBitmap) {
        self.capture = capture
    }
}
