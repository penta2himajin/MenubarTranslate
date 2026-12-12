import Foundation

/// Which prompt convention a local GGUF checkpoint speaks.
///
/// Lives in core rather than the llama engine because the classification is a pure
/// function of metadata: architecture, display name, and the optional chat template.
/// Both the engine and the tests can therefore agree on it without loading weights.
///
/// `LlamaEngine` used to fall through to `.gemma` for anything it did not recognise.
/// That silently sent the wrong prompt to an unknown model and produced plausible-
/// looking garbage — the same failure class ADR 0008 root-caused. Detection now
/// throws instead, naming the metadata it could not classify.
public enum ModelFamily: String, Sendable, Equatable {
    /// Gemma 3 / TranslateGemma: `<start_of_turn>` … `<end_of_turn>`.
    case gemma
    /// Gemma 4: `<|turn>role` … `<turn|>`.
    case gemma4
    /// Hy-MT family (Hy-MT1.5, Hy-MT2, Hy-MT3, …). The wire format is selected by
    /// `HunyuanDialect` from the checkpoint's own BOS token / chat template.
    case hunyuan
    /// MiLMMT-46: no chat template, raw `Translate this from …`.
    case milmmt
}

/// The subset of GGUF metadata used to pick a prompt dialect.
public struct ModelMetadata: Sendable, Equatable {
    /// `general.architecture` (e.g. `gemma4`, `hunyuan_v1_dense`).
    public let architecture: String
    /// `general.basename`, else `general.name`.
    public let name: String
    /// `tokenizer.chat_template`, when the checkpoint carries one.
    public let chatTemplate: String?

    public init(architecture: String, name: String, chatTemplate: String?) {
        self.architecture = architecture
        self.name = name
        self.chatTemplate = chatTemplate
    }
}

/// Raised when a GGUF reports metadata no shipped family understands.
///
/// Deliberately thrown at load time: better to refuse than to translate confidently
/// with a prompt the model was never trained on.
public enum ModelFamilyError: Error, Equatable, LocalizedError {
    case unrecognized(architecture: String, name: String)

    public var errorDescription: String? {
        switch self {
        case .unrecognized(let architecture, let name):
            return "unsupported model family (general.architecture=\(architecture.isEmpty ? "?" : architecture), "
                + "general.name=\(name.isEmpty ? "?" : name)); "
                + "supported families are gemma, gemma4, hunyuan (Hy-MT1.5/2/3) and milmmt. "
                + "Add a prompt dialect in PromptBuilder before using this checkpoint."
        }
    }
}

extension ModelFamily {
    /// Classify a checkpoint from its GGUF metadata.
    ///
    /// Known architectures decide before names. A distillation named after its teacher
    /// (e.g. `gemma-3-1b-hymt-distill`) is still a Gemma checkpoint, and classifying it
    /// as Hunyuan would feed it the wrong wire format without any error. The name is a
    /// fallback only for architectures we do not recognise; MiLMMT's name exception is
    /// narrowed to the shape it actually has (Gemma 3, no chat template).
    public static func detect(_ metadata: ModelMetadata) throws -> ModelFamily {
        let arch = metadata.architecture.lowercased()
        let name = metadata.name.lowercased()
        let template = metadata.chatTemplate?.lowercased() ?? ""

        // MiLMMT is a Gemma 3 fine-tune that reports architecture "gemma3" but ships no
        // chat template and is prompted raw. The name is the only signal, and requiring
        // an empty template keeps a template-bearing Gemma derivative out of this case.
        if name.contains("milmmt"), template.isEmpty { return .milmmt }

        // Known architectures win over display names.
        if arch.contains("hunyuan") { return .hunyuan }
        if arch.hasPrefix("gemma4") { return .gemma4 }
        if arch.hasPrefix("gemma") {
            return template.contains("<|turn>") ? .gemma4 : .gemma
        }

        // Unknown architecture: names and then templates are the remaining signals.
        // Compact the name first because GGUF basenames vary ("Hy-MT3" vs "Hy MT3 1.8B").
        let compactName = name.filter { $0.isLetter || $0.isNumber }
        if compactName.contains("hymt") { return .hunyuan }
        if template.contains("hy_user") || template.contains("hy_begin") { return .hunyuan }
        if template.contains("<|turn>") { return .gemma4 }
        if template.contains("<start_of_turn>") { return .gemma }

        throw ModelFamilyError.unrecognized(
            architecture: metadata.architecture,
            name: metadata.name
        )
    }
}
