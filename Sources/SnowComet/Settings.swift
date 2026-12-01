import Foundation

enum SnowAmount: String, CaseIterable {
    case light, medium, heavy

    var flakeCount: Int {
        switch self {
        case .light:  return 90
        case .medium: return 170
        case .heavy:  return 280
        }
    }

    var label: String {
        switch self {
        case .light:  return "Light"
        case .medium: return "Medium"
        case .heavy:  return "Heavy"
        }
    }
}

/// Shared, persisted configuration. Drawing code reads this live every frame;
/// `.snowSettingsChanged` is posted when flake counts may need a rebuild.
final class Settings {
    static let shared = Settings()

    private let defaults = UserDefaults.standard

    var amount: SnowAmount {
        get { SnowAmount(rawValue: defaults.string(forKey: "amount") ?? "medium") ?? .medium }
        set { defaults.set(newValue.rawValue, forKey: "amount") }
    }

    var lights: Bool {
        get { defaults.object(forKey: "lights") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "lights") }
    }

    var comets: Bool {
        get { defaults.object(forKey: "comets") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "comets") }
    }

    var decor: Bool {  // drifts, trees, snowmen
        get { defaults.object(forKey: "decor") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "decor") }
    }

    var paused: Bool {
        get { defaults.bool(forKey: "paused") }
        set { defaults.set(newValue, forKey: "paused") }
    }

    private init() {}
}
