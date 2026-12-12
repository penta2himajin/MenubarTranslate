import Foundation

/// A GGUF checkpoint the app knows how to fetch and run.
///
/// The catalog exists so the default model is a single, explicit decision rather than a
/// filename baked into the resolver. Both candidates are first-class: switching the
/// default is one line (`ModelCatalog.defaultModel`), and the fetch script mirrors these
/// pins so a user can install either weight set.
///
/// `llama.cpp` classifies the prompt dialect from `general.architecture` and the
/// tokenizer's BOS/chat template at load time (see `ModelFamily` / `HunyuanDialect`), so
/// adding a checkpoint here does not add model-specific branches to the engine.
public struct ModelArtifact: Sendable, Equatable, Identifiable {
    public let id: String
    /// Human-facing label for menus and documentation.
    public let name: String
    /// File name under Application Support/MenubarTranslate/models.
    public let fileName: String
    /// Hugging Face repository (`owner/name`).
    public let repository: String
    /// Pinned revision: the exact bytes the measurements refer to.
    public let revision: String
    /// SHA-256 of the GGUF, verified by the fetch script.
    public let sha256: String
    public let sizeBytes: Int64
    public let license: String

    public init(
        id: String,
        name: String,
        fileName: String,
        repository: String,
        revision: String,
        sha256: String,
        sizeBytes: Int64,
        license: String
    ) {
        self.id = id
        self.name = name
        self.fileName = fileName
        self.repository = repository
        self.revision = revision
        self.sha256 = sha256
        self.sizeBytes = sizeBytes
        self.license = license
    }
}

/// The checkpoints this build supports. `scripts/fetch-model.sh` carries the same pins;
/// if one moves, move both.
public enum ModelCatalog {
    /// ADR 0009's shipping default: Google's QAT `q4_0` build, Apache 2.0.
    public static let gemma4E2B = ModelArtifact(
        id: "gemma4-e2b",
        name: "Gemma 4 E2B (QAT q4_0)",
        fileName: "gemma-4-E2B_q4_0-it.gguf",
        repository: "google/gemma-4-E2B-it-qat-q4_0-gguf",
        revision: "675cff42a74c774d6cb76f76d8eacb49b48c9b93",
        sha256: "fa401b55b07ee70a54c6dae3903c783a6e65064312529ea57175cb5f8dec6634",
        sizeBytes: 3_349_516_256,
        license: "Apache-2.0"
    )

    /// Hy-MT3-1.8B, Tencent's 2026 translation model. Apache 2.0 with no additional
    /// restrictions (LICENSE.txt), so it does not reinstate the Gemma Terms obligation.
    public static let hyMT3_1_8B = ModelArtifact(
        id: "hy-mt3-1.8b",
        name: "Hy-MT3 1.8B (Q4_K_M)",
        fileName: "Hy-MT3-1.8B-Q4_K_M.gguf",
        repository: "tencent/Hy-MT3-1.8B-GGUF",
        revision: "02969629feae5b30a9c084179517a5de188f8862",
        sha256: "bae6e591103654ff43ef0de7d1492f6e6df1f955505f6bb2cc52e86fc399a942",
        sizeBytes: 1_348_432_160,
        license: "Apache-2.0"
    )

    public static let all: [ModelArtifact] = [gemma4E2B, hyMT3_1_8B]

    /// **The default-model decision.** Flip this line to change which checkpoint a fresh
    /// install fetches and which `Use Default Model` returns to. ADR 0012 records the
    /// evidence behind the current choice; the app carries no other Gemma assumption.
    public static let defaultModel: ModelArtifact = gemma4E2B

    public static var defaultFileName: String { defaultModel.fileName }

    public static func model(id: String) -> ModelArtifact? {
        all.first { $0.id == id }
    }

    public static func model(fileName: String) -> ModelArtifact? {
        all.first { $0.fileName == fileName }
    }
}
