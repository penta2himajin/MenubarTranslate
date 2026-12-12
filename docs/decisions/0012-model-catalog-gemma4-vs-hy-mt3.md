# ADR 0012 — Model catalog: Gemma 4 E2B vs Hy-MT3 1.8B

- Status: **Proposed** (run 2 is provisional; the default is unchanged until the
  footprint and human-calibration checks complete)
- Date: 2026-12-12
- Related: ADR 0004 (load only on user intent), ADR 0006 (OS fallback), ADR 0009
  (Gemma 4 E2B default), ADR 0010 (acquisition outside the app)

## Context

MenubarTranslate ships one GGUF checkpoint and prompts it from GGUF metadata. ADR 0009
chose **Gemma 4 E2B** (QAT `q4_0`, Apache 2.0) on measured latency, committed memory,
and quality, and decision 4 deliberately kept a second set of weights out of the
bundle: one Gemma-licensed model anywhere would reinstate the full Gemma Terms
obligation, and a pressure-driven model swap sits close to ADR 0004's prohibition.

Two things changed on 2026-11-24:

- **Hy-MT3 shipped** (`tencent/Hy-MT3-1.8B-GGUF`, `Hy-MT3-1.8B-Q4_K_M.gguf`,
  1,348,432,160 bytes, Apache-2.0 with no additional restrictions in `LICENSE.txt`).
  ADR 0009's Hy-MT2 rejection was also made before the prompt-dialect and decoder fixes
  recorded in ADR 0009's context, and a detokenisation bug found during this evaluation
  (see the 2026-12-12 amendment to ADR 0009) invalidated the first run's transcripts for
  both models. Hy-MT3 is a different checkpoint, and every transcript this ADR relies on
  is post-fix.
- **The engine is already family-generic.** `LlamaEngine` classifies
  `general.architecture`/`general.basename` into `ModelFamily` and selects the Hy-MT
  wire format from the checkpoint's own BOS token or chat template
  (`HunyuanDialect`). Hy-MT3 reports `hunyuan-dense`, BOS
  `<｜hy_begin▁of▁sentence｜>`, and the same `<｜hy_User｜> … <｜hy_Assistant｜>`
  template as Hy-MT2-1.8B, so it resolves to `.hunyuan` / `.hyTurn` with no new
  model-specific branch. A one-sentence smoke test (`ja→en`) returned a clean
  translation on llama.cpp b9878.

This ADR therefore has two separable questions: **is the model interchangeable**
(architecture, licensing, acquisition, memory), and **which model should be the
default** (quality). The first is settled; the second is being measured.

## Decision

This ADR **amends ADR 0009 decision 4 only**: a second checkpoint may be installed by the
user and selected at runtime. It does not ship in the bundle, is not a pressure-driven
fallback, and does not reopen the no-local-fallback rule. The default model remains a
measured decision, and ADR 0009's license reasoning still governs what ships by default.

**1. Model choice is a catalog, not a hardcoded default.** `ModelCatalog` lists each
supported artifact with its pinned repository, revision, SHA-256, size and license.
`ModelCatalog.defaultModel` is the single in-app decision point; the fetch script
mirrors the default id (they are documented as moving together). The app, the resolver
and the engine carry no other Gemma-specific assumption. Gemma 4 E2B and Hy-MT3 1.8B are
both first-class entries.

**2. Dispatch stays metadata-driven.** `ModelFamily.detect` runs once at load and
throws on metadata no dialect understands, rather than falling through to the Gemma
prompt. Hy-MT3 needs no new prompt code: `HunyuanDialect.hyTurn` is its template.

**3. Acquisition stays outside the binary.** `scripts/fetch-model.sh <id>` installs
either artifact into Application Support, verifies the pinned SHA-256, and asks before
downloading. No HTTP client is added to the app (ADR 0010's structural property holds).

**4. A swap is user intent only.** Choosing a model from the gear menu releases the
resident weights and swaps the engine **without loading it**; the next translation
loads it (ADR 0004). Before the swap, the app reads the candidate's GGUF metadata
(`no_alloc`, no weights) and refuses a checkpoint whose family cannot be classified, so
an unsupported file is never persisted and cannot break every later launch. A test
covers the `Critical`-pressure case explicitly: a swap must not become a pressure-driven
load.

**5. The default is provisional.** It remains **Gemma 4 E2B** until the evaluation
below reports. If Hy-MT3 is equal or better on quality at acceptable latency, the
decision flips by editing `ModelCatalog.defaultModel` and the mirrored `DEFAULT_MODEL`
in `scripts/fetch-model.sh`; nothing else in the app or docs assumes Gemma.

## Evaluation protocol

The protocol was pre-registered before any translation was generated:
`docs/bench/2026-12-12-hymt3-vs-gemma-protocol.md`. It fixes the sentence sources,
the judge, the critical-error classes (including Hy-MT2's recorded EN→JA failure mode),
the reference metrics, the human calibration threshold, and a decision rule that
requires a significant preference win in at least one direction and no significant
safety regression in the other.

**Run 1 is invalid.** It was produced before the detokenisation fix in the ADR 0009
amendment; characters split across byte-level tokens were dropped, which manufactured
many apparent errors. The protocol's decision uses regenerated, post-fix transcripts
only.

**Run 2 is provisional** (`docs/bench/2026-12-12-hymt3-vs-gemma-results.md`). The
pre-registered aggregate passes narrowly: EN→JA 80/56, p = 0.048; JA→EN 29/34, p = 0.61
(no significant regression); critical errors 25/37, McNemar p = 0.13. The EN→JA margin
sits at the threshold, Hy-MT3 decodes stochastically under one fixed seed, and no second
seed was run.

A post-hoc split (not pre-registered) reverses on papers, tech docs and tech blogs —
the inputs the protocol was motivated by: 27/48 overall (p = 0.020) and 20/41 on
naturalness (p = 0.010) in Gemma's favour. This data cannot separate a domain effect
from training-set contamination of the public slices; CometKiwi points slightly the
other way on the same slices.

Two decision-rule inputs remain open: the footprint run (condition 3) and the 30-pair
human calibration. **No default change is made and no quality claim is recorded here
until they land.** The decision section stays intentionally empty.

## Consequences

- **Two installable artifacts, one shipped default.** Disk is user-chosen: Gemma 4 E2B
  is 3.12 GiB; Hy-MT3 1.8B `Q4_K_M` is 1.26 GiB. Neither is bundled.
- **License remains Apache 2.0 only.** Hy-MT3's `LICENSE.txt` is Apache-2.0 with no
  additional restrictions, so carrying it beside Gemma 4 E2B does not reinstate the
  Gemma Terms obligation. The bundle still needs Gemma's and llama.cpp's notices for
  the default artifact.
- **Prompts and decoder are fixed by the checkpoint, not by the family.** Hy-MT3 uses
  the upstream card's sampling (temp 0.7 / top-p 0.6 / top-k 20 / repetition penalty
  1.05) under the default `MBT_SAMPLING`; Gemma remains greedy. Any comparison must
  record which decoder produced it — the lesson from ADR 0008.
- **Unknown GGUFs now fail loudly at load.** This is stricter than the old
  fall-through-to-Gemma behaviour and prevents confident nonsense from an
  unclassified checkpoint.
- **`n_ctx` stays 4096.** Hy-MT3's card allows 8192; `MBT_N_CTX` overrides for long
  pastes. This is the same trade ADR 0009 made for Gemma and is not re-litigated here.

## Alternatives considered

- **Keep one hardcoded model.** Rejected: the resolver, UI and fetch path would all
  need model-specific edits to compare candidates, and the user asked for a real
  choice rather than an env-var override.
- **Download inside the app.** Rejected for the same reason as ADR 0010: it puts an
  HTTP client in a binary whose local-only property is structural.
- **Make Hy-MT3 the default before measuring.** Rejected: ADR 0008/0009's history is
  precisely that unmeasured model switches produce quality regressions (and one
  invalid family comparison). The default is one line; there is no need to guess.
- **Auto-swap models on memory pressure.** Rejected: violates ADR 0004's asymmetry.
  Pressure may inform which model the next *user-intent* load uses, never trigger a
  load.
