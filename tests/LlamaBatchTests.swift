import Foundation
import Testing
import MTEngineLlama
@testable import MenubarTranslateCore

private func present(_ path: String) -> Bool {
    FileManager.default.fileExists(atPath: path)
}

private let vendorPresent = present("vendor/llama.xcframework")
private let ggufPath =
    ProcessInfo.processInfo.environment["MBT_LLAMA_GGUF"]
        ?? "models/weights/gemma-4-E2B_q4_0-it.gguf"

@Suite("LlamaEngine multi-sequence batch")
struct LlamaBatchTests {
    @Test(
        "translateMany of four long inputs is faster than four serial translates",
        .enabled(if: vendorPresent && present(ggufPath))
    )
    func batchFasterThanSerial() async throws {
        // Long, mutually different inputs: with short UI labels the shared
        // instruction prefix dominates and serial prefix-caching wins, so batching
        // is not the regime under test here.
        let snippets = [2, 3, 4, 6].map { i in
            Array(repeating: BenchSentences.japanese[i], count: 8).joined(separator: "。")
        }
        let engine = LlamaEngine(modelPath: ggufPath)
        try await engine.load()

        // Warm both paths first: the first inference in a process pays Metal pipeline
        // compilation, and serial calls reuse the shared instruction prefix. Measuring
        // either path cold makes the comparison about cache state, not batching.
        _ = try await engine.translate(snippets[0], .jaToEn)
        _ = try await engine.translateMany(snippets.map { ($0, .jaToEn) })

        func serial() async throws -> Int {
            let start = ContinuousClock.now
            for text in snippets {
                _ = try await engine.translate(text, .jaToEn)
            }
            return (ContinuousClock.now - start).milliseconds
        }

        func batch() async throws -> Int {
            let start = ContinuousClock.now
            _ = try await engine.translateMany(snippets.map { ($0, .jaToEn) })
            return (ContinuousClock.now - start).milliseconds
        }

        // Best-of-three on each path. Single samples on this machine are bimodal
        // (short inputs once measured 175 ms serial vs 192 ms batch, and 922/664 ms
        // cold), so one pair proves nothing either way. Batching is only expected to
        // win once the inputs are long enough that the shared instruction prefix —
        // which serial calls reuse from KV — no longer dominates the work.
        var serialSamples: [Int] = []
        var batchSamples: [Int] = []
        for _ in 0..<3 {
            serialSamples.append(try await serial())
            batchSamples.append(try await batch())
        }
        let serialMS = serialSamples.min() ?? 0
        let batchMS = batchSamples.min() ?? 0

        let serialOut = try await engine.translateMany(snippets.map { ($0, .jaToEn) })
        FileHandle.standardError.write(
            Data("llama batch n=\(snippets.count) serial=\(serialSamples) parallel=\(batchSamples) ms\n".utf8)
        )
        #expect(serialOut.count == snippets.count)
        #expect(serialOut.allSatisfy { !$0.isEmpty })
        // Measured 2026-12-12 on this checkout (b9878, Gemma 4 E2B): serial min
        // 3199 ms, batch min 2440 ms. Re-measured over 3 pairs to absorb the
        // bimodal single-sample behaviour above.
        #expect(batchMS < serialMS)
    }
}

private extension Duration {
    var milliseconds: Int {
        let c = components
        return Int(c.seconds * 1000) + Int(c.attoseconds / 1_000_000_000_000_000)
    }
}
