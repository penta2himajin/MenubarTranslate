import Foundation
import Testing
import MTEngineLlama
@testable import MenubarTranslateCore

private func present(_ path: String) -> Bool {
    FileManager.default.fileExists(atPath: path)
}

private let vendorPresent = present("vendor/llama.xcframework")
private let hyMT3Path = ProcessInfo.processInfo.environment["MBT_LLAMA_HYMT3_GGUF"]
    ?? "models/weights/Hy-MT3-1.8B-Q4_K_M.gguf"
private let gemma4Path = ProcessInfo.processInfo.environment["MBT_LLAMA_GEMMA4_GGUF"]
    ?? "models/weights/gemma-4-E2B_q4_0-it.gguf"

/// Choose Model… must reject an unclassifiable checkpoint before it is persisted.
/// These tests read GGUF metadata only, so they never allocate weights.
@Suite("LlamaModelInspector")
struct LlamaModelInspectorTests {

    @Test(
        "Hy-MT3 metadata classifies as hunyuan without loading weights",
        .enabled(if: vendorPresent && present(hyMT3Path))
    )
    func hyMT3() throws {
        #expect(try LlamaModelInspector.family(at: hyMT3Path) == .hunyuan)
    }

    @Test(
        "Gemma 4 metadata classifies as gemma4",
        .enabled(if: vendorPresent && present(gemma4Path))
    )
    func gemma4() throws {
        #expect(try LlamaModelInspector.family(at: gemma4Path) == .gemma4)
    }

    @Test("a non-GGUF file is rejected before it can be persisted")
    func nonGGUF() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("not-a-model-\(UUID().uuidString).gguf")
        FileManager.default.createFile(atPath: url.path, contents: Data("not a gguf".utf8))
        defer { try? FileManager.default.removeItem(at: url) }

        #expect(throws: (any Error).self) {
            try LlamaModelInspector.family(at: url.path)
        }
    }

    @Test("a missing file is rejected")
    func missingFile() {
        #expect(throws: (any Error).self) {
            try LlamaModelInspector.family(at: "/nonexistent-\(UUID().uuidString).gguf")
        }
    }
}
