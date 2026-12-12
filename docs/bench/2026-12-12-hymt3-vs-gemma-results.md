# Hy-MT3-1.8B vs Gemma 4 E2B — quality eval results (PROVISIONAL)

Protocol: `2026-12-12-hymt3-vs-gemma-protocol.md` (pre-registered; deviations listed there).
Status: **provisional.** Two decision-rule inputs are still open: the footprint run
(condition 3) and the 30-pair human calibration. ADR 0012's decision stays empty.

## Provenance

- Snapshot: HEAD `0ac3811` + working-tree diff sha256 `3d70904e…b350`, plus two eval
  patches later upstreamed by Pi: HF sampler order and accumulate-then-decode UTF-8.
- Segments: 245 built, 5 excluded (source not Japanese) → **240** (165 EN→JA, 75 JA→EN).
  `segments.jsonl` sha256 `f48c2b84…cd9f`.
- Judge: `claude-opus-5-5` via `claude -p` (no tools, no settings), both A/B orders,
  total $4.32. The two orders agreed on the overall verdict for **83.3%** of segments.
- Artifacts (outputs, raw verdicts, metrics, scripts): `~/.cache/pi-claude/eval-2026-12-12/`.
  Run 1 (decoder bug) is archived unread under `invalid-run1/`.

## Pre-registered result

Overall verdict, wins counted only when both orders agree; sign test, ties excluded.

| Direction | Hy-MT3 | Gemma | tie | p | Critical: Hy-MT3 / Gemma | McNemar p |
|---|---|---|---|---|---|---|
| EN→JA | 80 | 56 | 29 | **0.048** | 25 / 37 | 0.13 |
| JA→EN | 29 | 34 | 12 | 0.61 | 18 / 19 | 1.00 |

As computed, condition 1 (preference) and condition 2 (safety) **hold**: Hy-MT3 is
significantly preferred EN→JA and is not significantly worse JA→EN. The EN→JA margin is
at the threshold. Hy-MT3 decodes with temperature 0.7 under one fixed seed, Gemma is greedy,
and no second seed was run, so the size of the seed-to-seed noise is unknown.

JA→EN naturalness alone favours Gemma (36 vs 22, not a pre-registered test).

## Post-hoc split (not pre-registered)

The protocol added post-release slices because Tencent reports FLORES-200 and WMT results.
Splitting along that line:

| Group | Slices | Overall H/G/tie | p | Naturalness H/G | p |
|---|---|---|---|---|---|
| Public sets | wmt-news, wmt-social, wmt-speech, sub-cue, flores | 82 / 42 / 31 | 0.0004 | 69 / 46 | 0.040 |
| Post-release | arxiv, en-tech, ja-tech | 27 / 48 / 10 | **0.020** | 20 / 41 | **0.010** |

The post-release slices are papers, tech docs and tech blogs, which are the user's main inputs.
On them Gemma is preferred. Two explanations fit and this data cannot separate them:
training-set contamination of the public sets, and a domain effect (the post-release slices
are all technical prose, the public ones are news, social and speech). Either way, the
pre-registered aggregate hides a reversal on the inputs that matter most to the user.

Reference-free CometKiwi rates Hy-MT3 slightly higher on every slice, including the
post-release ones (arxiv 0.754 vs 0.750, en-tech 0.861 vs 0.855, ja-tech 0.824 vs 0.820).
Those gaps are small and run opposite to the judge there.

| Metric (mean) | EN→JA Gemma | EN→JA Hy-MT3 | JA→EN Gemma | JA→EN Hy-MT3 |
|---|---|---|---|---|
| COMET-22 (ref slices) | 0.873 | 0.880 | 0.859 | 0.861 |
| chrF++ (ref slices) | 30.2 | 30.2 | 57.0 | 55.4 |
| CometKiwi (all) | 0.828 | 0.838 | 0.832 | 0.839 |

## Critical errors

Judge-flagged in both orders, plus hand-verified mechanical flags. Of 79 run-2 mechanical flags,
2 survived hand verification: Gemma `wmt-social-011` (number) and `wmt-speech-028` (a
later clause copied into an earlier sentence). Most number flags were spelled-out numbers
in English output. The duplication detector was then rebuilt (see below).
Classes by direction: EN→JA, Hy-MT3 has 10 severe mistranslations and 14 number/term
errors; Gemma has 16 and 15, plus 6 omissions and 3 additions.

## Duplication detector (rebuilt after run 2)

The rebuilt detector measures the longest non-overlapping repeated span in characters for
Japanese and in words for English. It flags an output when that span reaches clause length
(24 characters or 8 words) and the source has no repeat of that length. On run 2 it raises 1
flag (`wmt-speech-028`, real), down from 15. Limits:

- It misses Gemma `wmt-news-020`, a paraphrased repeat that the judge flagged in both orders.
  Only 7 characters of it repeat verbatim, so exact-span matching cannot see it.
- The thresholds were chosen by looking at this same run (largest term repeat 19 characters;
  clause repeats 34–40 characters), so there is some risk of overfitting.
- If the source repeats any clause-length span, the detector suppresses every duplication
  flag on that output.

## Still open

1. Footprint (condition 3): measure Hy-MT3 `phys_footprint` the same way
   `2026-07-27-gguf-residency.md` does, under `jacquard measure`.
2. Human calibration: 30 blind pairs, stratified by slice with a fixed seed, read by the user.
3. Optional sensitivity check: regenerate Hy-MT3 with a second seed and re-judge, to see
   whether the EN→JA p = 0.048 holds.
