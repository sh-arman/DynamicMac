/// A pause between two looks that news can end early.
@MainActor
public final class Waker {
    private var pause: Task<Void, Never>?
    private var hasNews = false

    public init() {}

    /// Returns after the pause, after `wake`, or when the surrounding task is cancelled.
    public func sleep(for duration: Duration, tolerance: Duration) async {
        defer { (pause, hasNews) = (nil, false) }
        guard !hasNews else { return }
        let pause = Task { _ = try? await Task.sleep(for: duration, tolerance: tolerance) }
        self.pause = pause
        await withTaskCancellationHandler {
            await pause.value
        } onCancel: {
            pause.cancel()
        }
    }

    /// Also counts when nobody sleeps right now: then the next pause ends at once.
    public func wake() {
        hasNews = true
        pause?.cancel()
    }
}
