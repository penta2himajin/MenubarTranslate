import Testing
@testable import MenubarTranslateCore

/// Choose Model… swaps the primary engine on user intent. Per ADR 0004 it must release
/// the current weights and must never load the replacement until the next `translate`.
@Suite("Model swap — user-intent engine replacement")
@MainActor
struct ModelSwapTests {

    private func makeRuntime(
        engine: FakeEngine,
        clock: ManualClock,
        pressure: FakePressureSource
    ) -> AppRuntime {
        AppRuntime(
            engine: engine,
            preset: .conservative8GB,
            clock: clock,
            pressureSource: pressure
        )
    }

    @Test("replacement evicts the old engine and does not load the new one")
    func replaceDoesNotLoad() async throws {
        let clock = ManualClock()
        let pressure = FakePressureSource()
        let first = FakeEngine()
        let second = FakeEngine(transform: { text, _ in "[second] \(text)" })
        let runtime = makeRuntime(engine: first, clock: clock, pressure: pressure)

        _ = try await runtime.translate("a", .jaToEn)
        #expect(first.isLoaded)

        await runtime.replacePrimaryEngine(second)

        #expect(first.calls.contains(.evict))
        #expect(!first.isLoaded)
        #expect(second.calls.isEmpty, "a model swap must not load weights (ADR 0004)")
        #expect(runtime.snapshot.phase == .unloaded)

        let out = try await runtime.translate("b", .jaToEn)
        #expect(out == "[second] b")
        #expect(second.calls.contains(.load))
        #expect(second.isLoaded)
    }

    @Test("replacement under Critical pressure still does not auto-load")
    func replaceUnderCritical() async throws {
        let clock = ManualClock()
        let pressure = FakePressureSource()
        let first = FakeEngine()
        let second = FakeEngine(transform: { text, _ in "[second] \(text)" })
        let runtime = makeRuntime(engine: first, clock: clock, pressure: pressure)

        _ = try await runtime.translate("a", .jaToEn)
        pressure.emit(.critical)
        // The pressure path only requests eviction; the runtime's tick drains the effect.
        await runtime.tick()
        #expect(runtime.snapshot.phase == .unloaded)

        await runtime.replacePrimaryEngine(second)

        #expect(second.calls.isEmpty)
        #expect(runtime.snapshot.phase == .unloaded)
        #expect(runtime.snapshot.pressure == .critical)
    }

    @Test("replacing an already-unloaded engine still drops old weights and stays unloaded")
    func replaceWhileUnloaded() async throws {
        let clock = ManualClock()
        let pressure = FakePressureSource()
        let first = FakeEngine()
        let second = FakeEngine()
        let runtime = makeRuntime(engine: first, clock: clock, pressure: pressure)

        await runtime.replacePrimaryEngine(second)

        #expect(first.calls == [.evict])
        #expect(second.calls.isEmpty)
        #expect(runtime.snapshot.phase == .unloaded)
    }
}
