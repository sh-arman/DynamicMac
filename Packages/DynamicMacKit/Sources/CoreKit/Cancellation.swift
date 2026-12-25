extension Task where Success == Never, Failure == Never {
    /// Waits for the end of the surrounding task. A long `sleep` would do too, but macOS keeps the timer of a cancelled
    /// sleep until its time is over, so each view that comes and goes would leave one behind.
    public static func waitForCancellation() async {
        let (stream, continuation) = AsyncStream<Never>.makeStream()
        for await _ in stream {}
        continuation.finish()
    }
}
