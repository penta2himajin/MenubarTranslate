import Foundation
import Testing
@testable import MenubarTranslateCore

/// Model-path and persisted-override behaviour for Choose Model… (ADR 0012).
/// Resolution is tested through the injected helper so no test touches the user's real
/// Application Support directory or defaults.
@Suite("ModelPath — resolution order")
struct ModelPathTests {

    private let support = "/tmp/mbt-support/gemma-4-E2B_q4_0-it.gguf"
    private let custom = "/tmp/mbt-custom/Hy-MT3-1.8B-Q4_K_M.gguf"
    private let repo = "models/weights/gemma-4-E2B_q4_0-it.gguf"

    private func defaults() -> UserDefaults {
        let suite = "ModelPathTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    private func resolve(
        environment: [String: String] = [:],
        defaults: UserDefaults,
        existing: Set<String>,
        isPackagedApp: Bool = false,
        ignoreCustomPreference: Bool = false
    ) -> String {
        ModelPath.resolve(
            environment: environment,
            defaults: defaults,
            fileExists: { existing.contains($0) },
            applicationSupportFile: support,
            isPackagedApp: isPackagedApp,
            repoRelative: repo,
            ignoreCustomPreference: ignoreCustomPreference
        )
    }

    @Test("environment override wins over every persisted and default location")
    func environmentWins() {
        let d = defaults()
        ModelPreference.setCustomPath(custom, defaults: d)
        let env = ["MBT_LLAMA_GGUF": "/tmp/env/model.gguf"]
        #expect(resolve(environment: env, defaults: d, existing: [support, custom]) == "/tmp/env/model.gguf")
    }

    @Test("an existing custom preference is used before Application Support")
    func customPreference() {
        let d = defaults()
        ModelPreference.setCustomPath(custom, defaults: d)
        #expect(resolve(defaults: d, existing: [support, custom]) == custom)
    }

    @Test("a missing custom file falls through without clearing the preference")
    func missingCustomFallsThrough() {
        let d = defaults()
        ModelPreference.setCustomPath(custom, defaults: d)
        #expect(resolve(defaults: d, existing: [support]) == support)
        #expect(ModelPreference.customPath(d) == custom)
    }

    @Test("packaged app points at Application Support even before the file is fetched")
    func packagedApp() {
        let d = defaults()
        #expect(resolve(defaults: d, existing: [], isPackagedApp: true) == support)
    }

    @Test("development lookup falls back to the repo-relative default")
    func developmentDefault() {
        let d = defaults()
        #expect(resolve(defaults: d, existing: []) == repo)
    }

    @Test("Use Default Model ignores the custom preference")
    func ignoreCustomPreference() {
        let d = defaults()
        ModelPreference.setCustomPath(custom, defaults: d)
        #expect(resolve(defaults: d, existing: [support, custom], ignoreCustomPreference: true) == support)
    }

    @Test("displayName is the basename of the resolved path")
    func displayName() throws {
        let d = defaults()
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Hy-MT3-1.8B-Q4_K_M-\(UUID().uuidString).gguf")
        FileManager.default.createFile(atPath: url.path, contents: Data())
        defer { try? FileManager.default.removeItem(at: url) }

        ModelPreference.setCustomPath(url.path, defaults: d)
        #expect(ModelPath.displayName(environment: [:], defaults: d) == url.lastPathComponent)
    }
}

@Suite("ModelPreference — persistence")
struct ModelPreferenceTests {

    private func defaults() -> UserDefaults {
        let suite = "ModelPreferenceTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    @Test("set, read and clear round-trip")
    func roundTrip() {
        let d = defaults()
        #expect(ModelPreference.customPath(d) == nil)
        #expect(!ModelPreference.hasCustomPath(d))

        ModelPreference.setCustomPath("/tmp/Hy-MT3.gguf", defaults: d)
        #expect(ModelPreference.customPath(d) == "/tmp/Hy-MT3.gguf")
        #expect(ModelPreference.hasCustomPath(d))

        ModelPreference.clear(d)
        #expect(ModelPreference.customPath(d) == nil)
    }

    @Test("empty and nil both clear the preference")
    func emptyClears() {
        let d = defaults()
        ModelPreference.setCustomPath("/tmp/model.gguf", defaults: d)
        ModelPreference.setCustomPath("", defaults: d)
        #expect(ModelPreference.customPath(d) == nil)

        ModelPreference.setCustomPath("/tmp/model.gguf", defaults: d)
        ModelPreference.setCustomPath(nil, defaults: d)
        #expect(ModelPreference.customPath(d) == nil)
    }
}
