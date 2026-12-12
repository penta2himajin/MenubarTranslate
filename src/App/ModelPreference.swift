import Foundation

/// Persisted override for the primary GGUF path (Choose Model…, ADR 0012).
///
/// Unset means use the ADR 0010 Application Support / repo-relative default. Stored in
/// `UserDefaults` rather than beside the weights so it survives model re-fetches.
public enum ModelPreference {
    public static let key = "customLlamaGGUFPath"

    public static func customPath(_ defaults: UserDefaults = .standard) -> String? {
        guard let path = defaults.string(forKey: key), !path.isEmpty else { return nil }
        return path
    }

    public static func hasCustomPath(_ defaults: UserDefaults = .standard) -> Bool {
        customPath(defaults) != nil
    }

    public static func setCustomPath(_ path: String?, defaults: UserDefaults = .standard) {
        if let path, !path.isEmpty {
            defaults.set(path, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }

    public static func clear(_ defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: key)
    }
}
