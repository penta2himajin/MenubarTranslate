import Foundation
import Testing
@testable import MTEngineLlama

private func present(_ path: String) -> Bool {
    FileManager.default.fileExists(atPath: path)
}

private let vendorPresent = present("vendor/llama.xcframework")
private let hyMT3Path = ProcessInfo.processInfo.environment["MBT_LLAMA_HYMT3_GGUF"]
    ?? "models/weights/Hy-MT3-1.8B-Q4_K_M.gguf"
private let gemma4Path = ProcessInfo.processInfo.environment["MBT_LLAMA_GEMMA4_GGUF"]
    ?? "models/weights/gemma-4-E2B_q4_0-it.gguf"

/// Regression for the shipping bug where a byte-level BPE token can carry only part of
/// a multi-byte UTF-8 scalar. Per-token `String(bytes:encoding:)` returns nil for those
/// pieces and silently drops the character (マルチモーダル → マルチモル, のぞみ → ノミ).
/// The helper must accumulate raw bytes and decode once.
@Suite("UTF-8 detokenisation", .serialized)
struct Utf8DetokenizeTests {

    private func roundTrip(_ engine: LlamaEngine, _ text: String) async throws {
        try await engine.load()
        let tokens = try engine.tokenizeForTesting(text)
        let decoded = try engine.detokenizeForTesting(tokens)
        await engine.evict()
        #expect(decoded == text, "round-trip lost characters: \(decoded)")
    }

    @Test(
        "Hy-MT3 kanji-heavy text round-trips through detokenize",
        .enabled(if: vendorPresent && present(hyMT3Path))
    )
    func hyMT3RoundTrip() async throws {
        let engine = LlamaEngine(modelPath: hyMT3Path)
        try await roundTrip(
            engine,
            "大丈夫ですか？漢字テスト。マルチモーダル、自動エンコーダ、幾何学的、ニューロン、コーディング、拡張、堅牢、順位表。"
        )
    }

    @Test(
        "Gemma 4 kanji-heavy text round-trips through detokenize",
        .enabled(if: vendorPresent && present(gemma4Path))
    )
    func gemma4RoundTrip() async throws {
        let engine = LlamaEngine(modelPath: gemma4Path)
        try await roundTrip(engine, "東京都渋谷区。高橋さんは明日、大阪へ行きます。")
    }
}
