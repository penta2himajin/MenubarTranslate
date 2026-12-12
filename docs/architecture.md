# Architecture

Engineering overview for MenubarTranslate. English-only per `docs/i18n-policy.md`.
This document is the narrative; the binding decisions live in `docs/decisions/`.

## Goal and constraints

A local-only macOS menu bar app translating JA↔EN on Apple Silicon. No translation
traffic leaves the device. A loopback HTTP server (ADR 0011) lets Immersive Translate
and OpenAI-compatible clients (e.g. KISS Translator) call the same `AppRuntime` path;
it is not an outbound client. Primary target: **8 GB unified memory**; 16 GB+ supported
with more permissive residency.

## Inference core

The **default checkpoint** is Gemma 4 E2B, GGUF `q4_0` from Google's QAT build
(~3.35 GB disk), on a llama.cpp / Metal runtime (ADR 0009). The model is Dense, which
shapes the whole memory strategy.

Model choice is a **catalog**, not a filename baked into the resolver (ADR 0012).
`ModelCatalog` pins each supported GGUF (repository, revision, SHA-256, size, license)
and `ModelCatalog.defaultModel` is the single line that picks the default.
`LlamaEngine` classifies `general.architecture` / `general.basename` into a
`ModelFamily` once at load, selects the wire format from the checkpoint's own BOS token
or chat template (`HunyuanDialect`), and refuses metadata it cannot classify rather than
falling through to the Gemma prompt. Hy-MT3 1.8B (`Q4_K_M`, Apache 2.0) is the second
catalog entry; whether it becomes the default is an open measurement (ADR 0012).
The same mechanism covers Gemma 3 / TranslateGemma and MiLMMT without engine branches.

Weights are mapped file-backed, so what the OS charges against the process is
not the weights but the KV cache: 174.9 MB of `phys_footprint` at `n_ctx = 1024`,
alongside ~3.1 GB of clean, reclaimable pages
(`docs/bench/2026-07-27-gguf-residency.md`).

## Memory strategy

Because the model is Dense, per-token weight streaming is bandwidth-bound and is not
used (ADR 0002). Instead the process stays alive and only **weights** are evicted and
reloaded — *weight-level residency* — amortising Metal/runtime init. A cold reload of
~3.35 GB is ~0.55 s.

Residency is managed by live signals, not by installed-RAM buckets (ADR 0003): RAM
tier only sets an initial preset; actual eviction is driven by **idle timeout ∨
memory pressure** (`DISPATCH_SOURCE_TYPE_MEMORYPRESSURE`). 8 GB evicts by default;
16 GB persistent residency is opt-in.

## Why it does not thrash

The key property (ADR 0004): **eviction reacts to pressure/timeout, loading reacts to
user intent only.** Nothing auto-reloads under pressure, so the evict↔load loop cannot
form. Double hysteresis (a residency floor + `warn` debounce) absorbs transients;
`critical` overrides the floor and evicts immediately; speculative prewarm carries a
short TTL and auto-unloads.

## State model

Two orthogonal domains (ADR 0005), a `level × state` matrix rather than one linear
chain:

- **Weight lifecycle**: `Unloaded → Loading → Ready → Inferring → Evicting`.
- **Pressure**: `Normal / Warn / Critical` — `Warn` debounced, `Critical` immediate.

## Degradation path

Under `Critical` + user intent (ADR 0006): lean-load (no vision tower, minimal
context) + evict-after-use, plus a **capability-gated** fallback to Apple's on-device
Translation framework. The gate requires: API present ∧ ja↔en supported ∧ OS model
already downloaded (download done ahead of time while `Normal`).

## App layer

The core stays SwiftUI-free. `AppRuntime` is the public facade (translate, tick,
snapshot/onChange, `replacePrimaryEngine`), `AppViewModel` (@Observable, Observation
only) sits on top for binding, and the `MenubarTranslateApp` target (`app/`, macOS 15)
owns everything OS-facing: the `MenuBarExtra` shell, a 1 s tick loop driving idle-timeout,
and the Translation-framework wiring — `LanguageAvailability` probes feed the ADR 0006
capability gate, and live `TranslationSession`s are handed to the core through
`OSTranslationEngine`'s closure seams. The shipping runtime is llama.cpp/GGUF
(ADR 0009); MLX is retained for development and quantization experiments, not as a
shipping path.

The gear menu exposes **Installed Models**, **Choose Model…** and **Use Default Model**
(ADR 0012). A choice is user intent: the runtime evicts the resident weights and swaps
the engine **without loading it**; the next translation loads the new checkpoint. That
preserves ADR 0004's asymmetry — no pressure or timeout path can trigger a load.

## Known upstream issues

**llama.cpp b9878 aborts at process teardown.** A `ggml-metal` static destructor
trips `GGML_ASSERT([rsets->data count] == 0)` (`ggml-metal-device.m:622`) after a
successful run, turning a clean exit into signal 6 / exit code 134. It fires after
all work has completed, so results are unaffected — but it corrupts the exit status,
which matters for scripting and CI.

Both entry points therefore end with `_exit(0)` rather than `exit(0)`, skipping
`atexit` handlers and static destructors (`mbt/main.swift`, and the Quit / restart
buttons in `app/MenubarTranslateApp.swift`). This is safe because all output goes
through unbuffered `FileHandle` writes, so there is nothing to flush.

`swift test` has no such escape hatch: the assert fires in the test harness after
the suite reports, so a fully green run can still surface as `exited with unexpected
signal code 6`. **Read the `Test run with N tests ... passed` line, not the process
exit status.** Re-check this when the pin in `scripts/build-llama-xcframework.sh`
moves; the workarounds can go once upstream fixes the destructor.

**Hy-MT3 loads with a noisy b9878 warning flood.** The Hy-MT3 tokenizer marks hundreds of
`<｜hy_place▁holder▁no▁N｜>` control tokens, and b9878 prints one `control token … is not
marked as EOG` line per token plus `special_eos_id is not in special_eog_ids` during
load. The EOG list still contains the real EOS (120020) and decoding stops there, so the
output is unaffected; the cost is several hundred stderr lines on every load. Filter
them if the log noise becomes a problem — do not treat the warning as a decode failure.

**`default.metallib` is required by MLX and resolved from the working directory.**
The tracked `default.metallib` at the repo root holds MLX's Metal kernels. Without
it, anything on the MLX path dies with `MLX error: Failed to load the default
metallib` (mlx-swift `stream.cpp:115`) — `mbt --engine mlx` and the MLX tests alike.

**This no longer blocks packaging.** ADR 0009 makes llama.cpp/GGUF the only
shipping runtime, and the app target dropped its `MTEngineMLX` dependency, so the
shipped bundle does not link mlx-swift and never looks for this file. What remains
is a development-tooling constraint:

- mlx-swift looks the library up relative to the **current working directory**, so
  the MLX path only works when the process is launched from the repo root. It is
  why `swift test` passes; running the same binary from anywhere else fails. This
  now affects only `mbt --engine mlx` and the MLX tests.
- Nothing in the repo produces the file. It is a committed 3.8 MB binary with no
  recorded origin, and `scripts/build-llama-xcframework.sh` neither builds nor
  installs it (that script covers llama.cpp only — ggml embeds its own Metal
  library and does *not* use this file).

Do not delete it as an untracked-looking build artifact; the llama.cpp path keeps
working without it, so a llama-only smoke test will not catch the breakage.

## Open questions

Several choices rest on measurements not yet done on real hardware. See
`docs/validation.md`; results there may reopen ADR 0001, 0006 or 0012.

The implementation language and toolchain are **settled**: native Swift + SwiftUI via
SwiftPM (ADR 0007).
