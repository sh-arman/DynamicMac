import os

/// One logger per module. Never log clipboard content, file names or URLs.
public enum Log {
    public static let app = Logger(subsystem: subsystem, category: "app")
    public static let persistence = Logger(subsystem: subsystem, category: "persistence")
    public static let platform = Logger(subsystem: subsystem, category: "platform")

    private static let subsystem = "io.github.sh-arman.DynamicMac"
}
