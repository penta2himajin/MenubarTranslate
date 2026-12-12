import Testing
@testable import MenubarTranslateCore

/// GGUF metadata → prompt dialect. These are the values the real checkpoints report;
/// keeping them as fixtures means a family rename or a new transcription cannot silently
/// fall through to the Gemma prompt (ADR 0012).
@Suite("ModelFamily — GGUF metadata dispatch")
struct ModelFamilyTests {

    @Test("Hy-MT3 Q4_K_M metadata classifies as hunyuan")
    func hyMT3IsHunyuan() throws {
        let metadata = ModelMetadata(
            architecture: "hunyuan-dense",
            name: "Hy-MT3",
            chatTemplate: "<｜hy_begin▁of▁sentence｜><｜hy_User｜>{{ message['content'] }}<｜hy_Assistant｜>"
        )
        #expect(try ModelFamily.detect(metadata) == .hunyuan)
    }

    @Test("Hy-MT3 classification survives an architecture rename via its name")
    func hyMT3NameSignal() throws {
        let metadata = ModelMetadata(architecture: "future-arch", name: "Hy MT3 1.8B 1118", chatTemplate: nil)
        #expect(try ModelFamily.detect(metadata) == .hunyuan)
    }

    @Test("Gemma 4 is selected by architecture prefix or its own template")
    func gemma4() throws {
        let byArch = ModelMetadata(architecture: "gemma4", name: "gemma-4-E2B", chatTemplate: nil)
        #expect(try ModelFamily.detect(byArch) == .gemma4)

        let byTemplate = ModelMetadata(
            architecture: "custom", name: "custom", chatTemplate: "<|turn>user\n{{ message['content'] }}<turn|>")
        #expect(try ModelFamily.detect(byTemplate) == .gemma4)
    }

    @Test("Gemma 3 is the fallback for gemma architectures and templates")
    func gemma3() throws {
        let byArch = ModelMetadata(architecture: "gemma3", name: "translategemma", chatTemplate: nil)
        #expect(try ModelFamily.detect(byArch) == .gemma)

        let byTemplate = ModelMetadata(
            architecture: "custom", name: "custom", chatTemplate: "<start_of_turn>user\n{{ message['content'] }}<end_of_turn>")
        #expect(try ModelFamily.detect(byTemplate) == .gemma)
    }

    @Test("MiLMMT is recognised by name before its Gemma 3 architecture")
    func milmmt() throws {
        let metadata = ModelMetadata(architecture: "gemma3", name: "MiLMMT-46-4B", chatTemplate: nil)
        #expect(try ModelFamily.detect(metadata) == .milmmt)
    }

    @Test("a known architecture outranks a teacher-shaped display name")
    func architectureOutranksName() throws {
        // A Gemma distillation named after its teacher must stay on the Gemma prompt.
        let distill = ModelMetadata(
            architecture: "gemma3",
            name: "gemma-3-1b-hymt-distill",
            chatTemplate: nil
        )
        #expect(try ModelFamily.detect(distill) == .gemma)

        let hunyuan = ModelMetadata(
            architecture: "hunyuan-dense",
            name: "gemma-hymt-finetune",
            chatTemplate: nil
        )
        #expect(try ModelFamily.detect(hunyuan) == .hunyuan)
    }

    @Test("MiLMMT's name exception requires its template-less shape")
    func milmmtRequiresNoTemplate() throws {
        let withTemplate = ModelMetadata(
            architecture: "gemma3",
            name: "MiLMMT-46-4B",
            chatTemplate: "<start_of_turn>user\n{{ message['content'] }}<end_of_turn>"
        )
        #expect(try ModelFamily.detect(withTemplate) == .gemma)
    }

    @Test("unknown metadata throws instead of falling through to the Gemma prompt")
    func unknownThrows() {
        let metadata = ModelMetadata(architecture: "mystery", name: "mystery", chatTemplate: nil)
        #expect(throws: ModelFamilyError.self) {
            try ModelFamily.detect(metadata)
        }
    }
}

@Suite("HunyuanDialect — BOS and chat-template signals")
struct HunyuanDialectTests {

    @Test("Hy-MT3 BOS alone selects the fullwidth turn markers")
    func hyMT3BOS() {
        #expect(HunyuanDialect(bosToken: "<｜hy_begin▁of▁sentence｜>") == .hyTurn)
    }

    @Test("a checkpoint with a renamed BOS is still recognised from its chat template")
    func chatTemplateSignal() {
        let template = "{% for m in messages %}<｜hy_User｜>{{ m['content'] }}<｜hy_Assistant｜>{% endfor %}"
        #expect(HunyuanDialect(bosToken: "renamed-bos", chatTemplate: template) == .hyTurn)
    }

    @Test("neither signal keeps the legacy Hy-MT2-7B format")
    func legacyFallback() {
        #expect(HunyuanDialect(bosToken: "<|startoftext|>", chatTemplate: nil) == .startOfText)
    }
}
