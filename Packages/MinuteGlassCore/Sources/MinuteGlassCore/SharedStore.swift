import Foundation

public enum SharedStore {
    public static let appGroupIdentifier = "group.com.bigsby.MinuteGlass"
    public static let configurationKey = "countdownConfiguration"
    public static let focusSessionKey = "focusSession"
    public static let anchorsKey = "timeAnchors"
    public static let intentionKey = "focusIntention"
    public static let historyKey = "dailyHistory"

    public static func defaults() -> UserDefaults {
        UserDefaults(suiteName: appGroupIdentifier) ?? .standard
    }

    public static func load<Value: Decodable>(_ type: Value.Type, key: String, defaults: UserDefaults = defaults()) -> Value? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    public static func save<Value: Encodable>(_ value: Value?, key: String, defaults: UserDefaults = defaults()) {
        guard let value, let data = try? JSONEncoder().encode(value) else {
            defaults.removeObject(forKey: key)
            return
        }
        defaults.set(data, forKey: key)
    }
}
