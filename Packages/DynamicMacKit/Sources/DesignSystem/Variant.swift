#if MEASURE
    import Foundation

    /// Leaves out one part of the island at a time, to find what the movement costs. Removed after the experiment.
    public nonisolated enum Variant {
        private static let on = Set(
            (ProcessInfo.processInfo.environment["VARIANT"] ?? "").split(separator: ",").map(String.init))
        public static func has(_ name: String) -> Bool { on.contains(name) }
    }
#else
    public nonisolated enum Variant {
        public static func has(_ name: String) -> Bool { false }
    }
#endif
