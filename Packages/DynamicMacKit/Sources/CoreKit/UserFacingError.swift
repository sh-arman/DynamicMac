/// An error the interface can show without knowing which module produced it.
public protocol UserFacingError: Error, Sendable {
    var message: String { get }
    var recovery: String { get }
}
