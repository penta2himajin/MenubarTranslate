import Testing
@testable import MenubarTranslateCore

/// The Hy-MT sampler chain is ordered data, not incidental call order. HF `generate`
/// applies repetition penalty → temperature → top-k → top-p; reordering changes which
/// tokens survive and therefore the measured output (ADR 0012).
@Suite("Hy-MT sampling chain")
struct SamplingChainTests {

    @Test("model-card order is penalties → temperature → top-k → top-p → distribution")
    func orderMatchesHF() {
        let steps = HyMTSampling.modelCard18B
        #expect(steps.count == 5)

        guard case .penalties(let lastN, let repeatPenalty, let frequency, let presence) = steps[0]
        else {
            Issue.record("step 0 must be repetition penalties")
            return
        }
        #expect(lastN == 64)
        #expect(abs(repeatPenalty - 1.05) < 0.0001)
        #expect(frequency == 0)
        #expect(presence == 0)

        guard case .temperature(let temperature) = steps[1] else {
            Issue.record("step 1 must be temperature")
            return
        }
        #expect(abs(temperature - 0.7) < 0.0001)

        guard case .topK(let topK) = steps[2] else {
            Issue.record("step 2 must be top-k")
            return
        }
        #expect(topK == 20)

        guard case .topP(let topP, let minKeep) = steps[3] else {
            Issue.record("step 3 must be top-p")
            return
        }
        #expect(abs(topP - 0.6) < 0.0001)
        #expect(minKeep == 1)

        guard case .distribution = steps[4] else {
            Issue.record("step 4 must be the distribution sampler")
            return
        }
    }

    @Test("greedy remains the non-Hy-MT default")
    func greedyProfile() {
        #expect(SamplingProfile(env: nil) == .modelCard)
        #expect(SamplingProfile(env: "greedy") == .greedy)
        #expect(SamplingProfile(env: "anything-else") == .modelCard)
    }
}
