/// The outcome of a translation: the output plus the residency transition trace produced
/// while serving it (so `mbt -v` and tests can observe the lifecycle). Named to avoid
/// colliding with the model-generated `TranslationResult` (request/output/backend).
struct TranslationOutcome: Sendable, Equatable {
    let text: String
    let trace: [ResidencyEvent]
}

struct TranslationBatchOutcome: Sendable, Equatable {
    let texts: [String]
    let trace: [ResidencyEvent]
}

/// Orchestrates an async `TranslationEngine` against the synchronous `ResidencyManager`.
///
/// A `translate(_:_:)` call **is** the user intent (ADR 0004): it is the only thing that
/// drives a load. The service performs the async engine effects and reports each step back
/// to the policy core, then drains any eviction the policy requested (evict-after-use under
/// `critical`, ADR 0006; or a standing idle/pressure eviction). Warm reuse within the floor
/// finds the weights `ready` and skips the load.
///
/// Note: this coordinator is confined to a single execution context (its caller). The real
/// menu-bar runtime wires the timer `tick()` and the dispatch pressure callback onto that
/// same context; that adapter ships with the engine/UI milestone.
@MainActor
final class TranslationService {
    private var engine: TranslationEngine
    private let residency: ResidencyManager
    private let networkGuard: NetworkGuard

    /// Set by the policy core when it decides to release weights; drained asynchronously.
    private var evictionPending = false
    /// Append-only transition log; a per-call slice becomes `TranslationOutcome.trace`.
    private var events: [ResidencyEvent] = []
    private var translateTail: Task<Void, Never> = Task {}

    init(
        engine: TranslationEngine,
        residency: ResidencyManager,
        networkGuard: NetworkGuard = NetworkGuard()
    ) {
        self.engine = engine
        self.residency = residency
        self.networkGuard = networkGuard
        residency.onEvent = { [weak self] event in self?.events.append(event) }
        residency.onEvict = { [weak self] in self?.evictionPending = true }
    }

    /// Swap the primary engine after draining in-flight work and releasing resident
    /// weights (Choose Model…, ADR 0012). Does not load the new engine — the next
    /// translate is user intent (ADR 0004).
    func replaceEngine(_ newEngine: TranslationEngine) async {
        let previous = translateTail
        let work = Task { @MainActor in
            await previous.value
            self.residency.requestUserRelease()
            await self.drainEviction()
            // If the policy had nothing to release (already unloaded), still drop any
            // weights the old engine holds outside the lifecycle's knowledge.
            await self.engine.evict()
            self.engine = newEngine
        }
        translateTail = Task { await work.value }
        await work.value
    }

    /// Translate `text` in `direction`. Loads on demand (user intent), infers, records use,
    /// and drains any policy-requested eviction before returning. Never touches the network.
    func translate(_ text: String, _ direction: Direction) async throws -> TranslationOutcome {
        try await translate(text, pair: direction.pair)
    }

    func translate(_ text: String, pair: LanguagePair) async throws -> TranslationOutcome {
        let previous = translateTail
        let work = Task { @MainActor in
            await previous.value
            return try await self.performTranslate(text, pair: pair)
        }
        translateTail = Task { _ = try? await work.value }
        return try await work.value
    }

    func translateMany(_ items: [(String, LanguagePair)]) async throws -> TranslationBatchOutcome {
        let previous = translateTail
        let work = Task { @MainActor in
            await previous.value
            return try await self.performTranslateMany(items)
        }
        translateTail = Task { _ = try? await work.value }
        return try await work.value
    }

    private func performTranslate(_ text: String, pair: LanguagePair) async throws -> TranslationOutcome {
        let batch = try await performTranslateMany([(text, pair)])
        return TranslationOutcome(text: batch.texts[0], trace: batch.trace)
    }

    private func performTranslateMany(_ items: [(String, LanguagePair)]) async throws -> TranslationBatchOutcome {
        if items.isEmpty { return TranslationBatchOutcome(texts: [], trace: []) }
        let start = events.count

        if residency.needsLoad {
            try residency.beginLoad()
            do {
                try await engine.load()
            } catch {
                try? residency.failLoad()
                throw error
            }
            try residency.completeLoad()
        }

        try residency.beginInference()
        let texts = try await engine.translateMany(items)
        try residency.endInference()

        await drainEviction()

        return TranslationBatchOutcome(texts: texts, trace: Array(events[start...]))
    }

    /// Advance time-based residency conditions and perform any resulting eviction. The
    /// real runtime calls this from a repeating timer; never loads.
    func tick() async {
        residency.tick()
        await drainEviction()
    }

    /// Perform every eviction the policy has requested. Each drains `ready`→`evicting`→
    /// `unloaded`, releasing weights via the engine while keeping runtime init alive.
    private func drainEviction() async {
        while evictionPending {
            evictionPending = false
            await engine.evict()
            residency.completeEviction()
        }
    }
}
