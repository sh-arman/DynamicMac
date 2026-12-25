/// How often things that look again and again should do so.
public enum Pace: Int, Comparable, Sendable {
    /// Plugged in, and someone is there.
    case full
    /// On battery, or nobody has touched the Mac for a while. Everything looks the same and is a little later.
    case easy
    /// Low-power mode.
    case saving

    public static func < (one: Pace, other: Pace) -> Bool { one.rawValue < other.rawValue }

    public init(isSaving: Bool, isOnBattery: Bool, isUnattended: Bool) {
        self = isSaving ? .saving : isOnBattery || isUnattended ? .easy : .full
    }

    public func pick<Value>(_ full: Value, easy: Value, saving: Value) -> Value {
        switch self {
        case .full: full
        case .easy: easy
        case .saving: saving
        }
    }
}
