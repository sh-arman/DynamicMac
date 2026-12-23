import ClipboardKit
import Observation
import PersistenceKit

/// Reads the text in saved images, one at a time, so it can be searched.
public final class RecognitionQueue {
    private let clipboard: ClipboardService
    private let settings: CaptureSettings
    private var isWorking = false

    public init(clipboard: ClipboardService, settings: CaptureSettings) {
        self.clipboard = clipboard
        self.settings = settings
    }

    /// Keeps going for as long as the app runs.
    public func start() {
        withObservationTracking {
            _ = clipboard.revision
            _ = settings.recognizesText
        } onChange: { [weak self] in
            Task { @MainActor in self?.start() }
        }
        guard !isWorking, settings.recognizesText else { return }
        isWorking = true
        Task {
            await work()
            isWorking = false
        }
    }

    private func work() async {
        while settings.recognizesText, let id = try? await clipboard.store.pendingRecognition().first {
            let data = try? await clipboard.store.representations(of: id).first?.data
            let text: String? =
                if let data { try? await TextRecognizer.text(in: data, language: settings.language) } else { nil }
            await clipboard.setRecognizedText(text, id)
            // If saving the result failed, stop instead of reading the same image again and again.
            if clipboard.problem != nil { return }
        }
    }
}
