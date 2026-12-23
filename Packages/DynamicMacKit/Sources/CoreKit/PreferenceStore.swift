import Foundation
import Observation

/// Settings of one feature. Each coding key is the name of its value in the user defaults.
public protocol Preferences: Codable, Equatable {
    associatedtype CodingKeys: CodingKey & CaseIterable

    /// The values of a new installation.
    init()
}

/// Loads settings, and saves each change at once.
@MainActor @Observable @dynamicMemberLookup
public final class PreferenceStore<Values: Preferences> {
    public var values: Values { didSet { save(changedFrom: oldValue) } }

    @ObservationIgnored private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
        values = Self.load(from: defaults)
    }

    public subscript<Value>(dynamicMember path: WritableKeyPath<Values, Value>) -> Value {
        get { values[keyPath: path] }
        set {
            // SwiftUI can write back the value it just read, which would redraw forever.
            var changed = values
            changed[keyPath: path] = newValue
            if changed != values { values = changed }
        }
    }

    public func reset() { values = Values() }

    /// A saved value that no longer makes sense is ignored, without losing the others.
    private static func load(from defaults: UserDefaults) -> Values {
        var result = Values()
        var list = encoded(result)
        for key in Values.CodingKeys.allCases.map(\.stringValue) {
            guard let saved = defaults.object(forKey: key) else { continue }
            var candidate = list
            candidate[key] = saved
            guard PropertyListSerialization.propertyList(candidate, isValidFor: .binary),
                let data = try? PropertyListSerialization.data(
                    fromPropertyList: candidate, format: .binary, options: 0),
                let values = try? PropertyListDecoder().decode(Values.self, from: data)
            else { continue }
            (result, list) = (values, candidate)
        }
        return result
    }

    private func save(changedFrom old: Values) {
        let (old, new) = (Self.encoded(old), Self.encoded(values))
        for key in Values.CodingKeys.allCases.map(\.stringValue) where old[key] as? NSObject != new[key] as? NSObject {
            if let value = new[key] { defaults.set(value, forKey: key) } else { defaults.removeObject(forKey: key) }
        }
    }

    private static func encoded(_ values: Values) -> [String: Any] {
        guard let data = try? PropertyListEncoder().encode(values) else { return [:] }
        return (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any] ?? [:]
    }
}
