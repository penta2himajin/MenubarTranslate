# Architecture Decision Records

Settled engineering judgements for MenubarTranslate. English-only per
`docs/i18n-policy.md`. Format: Context → Decision → Consequences → Alternatives.

| ADR | Title | Status |
|---|---|---|
| 0001 | Model selection: TranslateGemma-4B (GGUF Q4_K_M) | Superseded by 0008 |
| 0002 | Memory strategy: no per-token weight streaming | Accepted |
| 0003 | Residency and eviction policy | Accepted |
| 0004 | Thrash avoidance: asymmetric evict/load + hysteresis | Accepted |
| 0005 | Pressure as an orthogonal state-machine domain | Accepted |
| 0006 | Critical-pressure degradation and OS fallback | Accepted |
| 0007 | Toolchain: Swift + SwiftUI, native, via SwiftPM | Accepted |
| 0008 | Runtime selection: TranslateGemma-4B on MLX 4-bit (measured) | Superseded by 0009 |
| 0009 | Model selection: Gemma 4 E2B, GGUF only, no local fallback | Accepted (amended: MLX claim; Hy-MT2 Apache 2.0; decision 4 by 0012; detokenisation) |
| 0010 | Distribution: unsigned release via Homebrew, model fetched by script | Accepted |
| 0011 | Loopback HTTP for browser extensions (Immersive + OpenAI facade) | Accepted |
| 0012 | Model catalog: Gemma 4 E2B vs Hy-MT3 1.8B | Proposed (run 2 provisional; footprint + human calibration open) |

Several decisions depend on measurements that are **not yet done on real hardware**;
those are tracked in `docs/validation.md` and may reopen the relevant ADR.
