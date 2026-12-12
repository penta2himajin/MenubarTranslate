import Foundation

/// GGUF path for the shipping app (ADR 0010) plus the optional Choose Model… override
/// (ADR 0012).
///
/// Resolution order: `MBT_LLAMA_GGUF` → an existing custom preference → Application
/// Support → repo-relative (development `swift run` only). A custom preference whose
/// file has disappeared falls through without being cleared, so unplugging an external
/// drive does not silently forget the user's choice.
///
/// Lives in core rather than the app target so the resolution order is testable and the
/// settings UI (a separate module) can display the active filename.
public enum ModelPath {
    /// The default checkpoint, from the catalog. Changing the default is a catalog edit,
    /// not a resolver change.
    public static var fileName: String { ModelCatalog.defaultFileName }

    public static var applicationSupportDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("MenubarTranslate/models", isDirectory: true)
    }

    public static var applicationSupportFile: URL {
        applicationSupportDirectory.appendingPathComponent(fileName, isDirectory: false)
    }

    /// Location of a specific catalog artifact under Application Support.
    public static func applicationSupportFile(for model: ModelArtifact) -> URL {
        applicationSupportDirectory.appendingPathComponent(model.fileName, isDirectory: false)
    }

    public static func llamaGGUF(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        defaults: UserDefaults = .standard,
        fileExists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) },
        isPackagedApp: Bool = Bundle.main.bundleIdentifier
            == "io.github.penta2himajin.MenubarTranslate",
        ignoreCustomPreference: Bool = false
    ) -> String {
        resolve(
            environment: environment,
            defaults: defaults,
            fileExists: fileExists,
            applicationSupportFile: applicationSupportFile.path,
            isPackagedApp: isPackagedApp,
            repoRelative: "models/weights/\(fileName)",
            ignoreCustomPreference: ignoreCustomPreference
        )
    }

    public static func resolve(
        environment: [String: String],
        defaults: UserDefaults,
        fileExists: (String) -> Bool,
        applicationSupportFile: String,
        isPackagedApp: Bool,
        repoRelative: String,
        ignoreCustomPreference: Bool = false
    ) -> String {
        if let env = environment["MBT_LLAMA_GGUF"], !env.isEmpty {
            return env
        }
        if !ignoreCustomPreference,
           let custom = ModelPreference.customPath(defaults),
           fileExists(custom) {
            return custom
        }
        if fileExists(applicationSupportFile) {
            return applicationSupportFile
        }
        if isPackagedApp {
            return applicationSupportFile
        }
        return repoRelative
    }

    /// Basename of the path currently resolved, for the settings menu.
    public static func displayName(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        defaults: UserDefaults = .standard
    ) -> String {
        URL(fileURLWithPath: llamaGGUF(environment: environment, defaults: defaults))
            .lastPathComponent
    }
}
