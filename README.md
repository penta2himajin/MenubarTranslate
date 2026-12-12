# MenubarTranslate

[日本語](./README.ja.md)

A **local-only** macOS menu bar translation app. Japanese ↔ English, running
entirely on-device on Apple Silicon — no translation traffic leaves your machine.

## Status

Working. The residency/translation core, both inference engines (llama.cpp GGUF
and MLX), the `mbt` console tool and the SwiftUI menu-bar app are implemented and
covered by the test suite.

```bash
swift build
swift test
swift run mbt --dir ja-en "こんにちは"          # console
swift run MenubarTranslateApp                  # menu-bar app
```

Fetch a model (outside the app, ADR 0010) and, for `--engine llama`, build the
xcframework once:

```bash
./scripts/build-llama-xcframework.sh           # pins llama.cpp b9878
./scripts/fetch-model.sh                       # default: Gemma 4 E2B
./scripts/fetch-model.sh hy-mt3-1.8b           # Hy-MT3 1.8B (Q4_K_M)
```

In the gear menu, **Installed Models** lists the fetched checkpoints;
**Choose Model…** accepts any local `.gguf`. A choice is user intent: it releases the
current weights and loads the new model on the next translation. The default stays
Gemma 4 E2B until ADR 0012's remaining checks (footprint, human calibration) complete.

The menu-bar app can listen on **loopback** `http://127.0.0.1:18787/` (override
`MBT_HTTP_PORT`). Turn on **HTTP Loopback** in the gear menu.

- [Immersive Translate](https://immersivetranslate.com/en/docs/services/custom/)
  Custom API: point at `http://127.0.0.1:18787/` (Beta → Custom API).
- [KISS Translator](https://github.com/fishjar/kiss-translator) / other OpenAI
  clients: use the **OpenAI** or **Ollama** provider with
  `http://127.0.0.1:18787/v1/chat/completions` (and model list
  `http://127.0.0.1:18787/v1/models`). API key can be any non-empty string.
  Pairs are ja / en / zh only. See ADR 0011.

The real engines need local weights. `MBT_LLAMA_GGUF` / `MBT_MLX_DIR` override the
resolved paths; otherwise the app reads
`~/Library/Application Support/MenubarTranslate/models/` and, during development,
falls back to `models/weights/`. Without weights `--engine fake` still exercises the
whole residency path, and the weight-gated tests skip rather than fail.

## Design at a glance

- **Models**: a catalog, not a hardcoded filename (ADR 0012). **Gemma 4 E2B**
  (QAT `q4_0`, ~3.35 GB disk, Apache 2.0) is the default per ADR 0009. **Hy-MT3 1.8B**
  (`Q4_K_M`, ~1.35 GB, Apache 2.0) is the second entry and is selectable now; whether
  it becomes the default is an open measurement (`docs/validation.md` §5). Both run on
  llama.cpp / Metal; MLX stays a development path (`--engine mlx`).
- **Prompt dialects are model metadata, not branches**: `LlamaEngine` reads
  `general.architecture` and the checkpoint's BOS token / chat template and refuses
  families it cannot classify.
- **Memory target**: 8 GB unified memory first; 16 GB+ gets more permissive residency.
- **Residency**: the process stays alive; only model weights are evicted and reloaded
  ("weight-level residency"), amortising Metal/runtime init. Cold reload ≈ 0.5 s.
- **Eviction**: driven by idle timeout ∨ memory pressure. 8 GB evicts by default;
  16 GB residency is opt-in.
- **No thrash**: eviction reacts to pressure/timeout, loading reacts only to user
  intent — the asymmetry removes evict↔load oscillation, backed by double hysteresis.
- **Under `Critical` pressure**: lean-load + evict-after-use, plus a capability-gated
  fallback to Apple's on-device Translation framework.

Full record: `docs/architecture.md`, the ADRs in `docs/decisions/`, and open
measurement tasks in `docs/validation.md`.

## Conventions

This repo follows the `penta2himajin/templates` conventions: SSOT in `AGENTS.md`
(`CLAUDE.md` is a symlink), ADRs in `docs/decisions/`, issue-based session handoff
(`docs/handoff-protocol.md`), and English-only engineering docs (`docs/i18n-policy.md`).

## License

MIT. See `LICENSE`.
