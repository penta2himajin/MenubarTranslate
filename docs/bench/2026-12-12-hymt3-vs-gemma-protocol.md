# Hy-MT3-1.8B vs Gemma 4 E2B — quality eval protocol (pre-registered)

Written **before** any translation was generated. The decision rule below is fixed;
results go in a separate report and may not move it.

## Question

Should the default model switch from Gemma 4 E2B (`gemma-4-E2B_q4_0-it.gguf`, ADR 0009)
to Hy-MT3-1.8B (`Hy-MT3-1.8B-Q4_K_M.gguf`, apache-2.0, released 2026-11-24)?
The user's criterion is naturalness on their real inputs: web articles, papers,
technical docs, blogs, and video subtitles.

## Systems under test

Both run through the shipping path (`mbt --engine llama`, llama.cpp b9878) from a
frozen snapshot of the working tree (HEAD `0ac3811` + diff sha256 recorded in the report).

- Gemma 4 E2B: production prompt, greedy decoding.
- Hy-MT3-1.8B: model-card prompt (English instruction, `hy_User`/`hy_Assistant` turn),
  README-recommended sampling for 1.8B: repetition_penalty 1.05 → temperature 0.7 →
  top_k 20 → top_p 0.6 (HF order), fixed seed `0xCAFE`.

### Deviation: run 1 discarded (decoder bug)

Run 1's mechanical checks showed Hy-MT3 EN→JA output with characters missing
(マルチモル for マルチモーダル, 何学的 for 幾何学的). Cause: `LlamaEngine` decoded each
output token to `String` on its own and dropped pieces that are partial UTF-8 sequences,
so any character whose bytes span several byte-level BPE tokens vanished. This is a
pipeline bug, not model behaviour, and it penalises the tokenizer that splits kanji
more often (Hunyuan). The snapshot was patched to accumulate bytes across tokens and
decode once; both models were regenerated (run 2). No judge verdict or metric from
run 1 was read before the discard (8 of 50 judge batches had completed; they are archived
unread). The test set and decision rule are unchanged.

## Test set

Units match real usage: paragraph-sized chunks for prose (Immersive Translate sends
paragraphs over the loopback, ADR 0011); short lines for subtitles.

| Direction | Slice | Source | Reference | n (target) |
|---|---|---|---|---|
| EN→JA | news / web article | WMT24++ `news` | yes | 30 |
| EN→JA | blog / social | WMT24++ `social` (good sources only) | yes | 30 |
| EN→JA | subtitles | WMT24++ `speech` | yes | 30 |
| EN→JA | papers | arXiv abstracts submitted after 2026-11-24 | no | 25 |
| EN→JA | tech docs / blogs | engineering-blog posts after 2026-11-24 | no | 25 |
| JA→EN | web article | FLORES+ devtest `jpn_Jpan`→`eng_Latn` | yes | 40 |
| JA→EN | tech news / blogs | Japanese tech articles after 2026-11-24 | no | 40 |

Post-release slices exist to limit contamination: Tencent reports FLORES-200 and WMT
results, so public sets may favour Hy-MT3. Known gap: no Japanese-source subtitles.

## Measurements

1. **Pairwise judge (primary).** Per segment, the judge sees the source and two
   anonymised translations and picks the better one on (a) accuracy and (b)
   naturalness of the target language, or "tie". Every pair is judged in both A/B
   orders. A segment counts as a win only if both orders agree; otherwise it is a tie.
   Judge: `claude -p` (model ID recorded), fixed rubric, batches of ≤10.
   The judge also gives an **overall** verdict; the sign test in the decision rule
   uses the overall verdict. Accuracy and naturalness are reported per slice.
   (Clarification added after generation started, before any output was read.)
   The reference translation is not shown to the judge, so a reference's own style
   cannot pull the verdict.
2. **Critical errors (per segment, per system).** Any of: omission of a clause or
   sentence; added content not in the source; wrong output language or script
   (CJK Han-only/Chinese, Cyrillic, etc. in Japanese output); duplicated clause;
   changed number, unit, citation (`[12]`), URL, inline code, or identifier.
   Flagged by mechanical checks plus the judge; mechanical flags are hand-verified.
3. **Reference metrics (secondary).** chrF++ and COMET-22 (`Unbabel/wmt22-comet-da`)
   on referenced slices; CometKiwi (`Unbabel/wmt22-cometkiwi-da`) on all slices.
   Reported, not decisive.
4. **Human calibration.** 30 pairs, blind and order-randomised, read by the user.
   If the user agrees with the judge on fewer than 60% of non-tie pairs, the judge
   result is not trusted and the decision falls back to the user's reading.

## Decision rule

Hy-MT3 becomes the default **iff all hold**:

1. **Preference.** Per direction, two-sided sign test on judge wins (ties excluded),
   α = 0.05. Hy-MT3 is significantly better in at least one direction **and** not
   significantly worse in the other.
2. **Safety.** Hy-MT3's critical-error count is not significantly higher than
   Gemma's in either direction (exact McNemar on paired per-segment flags, α = 0.05).
3. **Footprint.** It loads and translates within the 8 GB target (Hy-MT3 GGUF 1.35 GB
   vs Gemma 3.35 GB; confirmed by an actual run, not by file size).

If (1) holds but (2) fails, Hy-MT3 is not the default; the report says which error
class drives it. If neither model is significantly preferred, Gemma stays (switching
cost without measured gain). Latency is out of scope here; it is measured
separately under `jacquard measure` if Hy-MT3 qualifies.

### Deviation: 5 JA→EN segments excluded (source not Japanese)

The `ja-tech` slice was scraped from Japanese blog pages, which embed English posts from X
and bare URLs as `<p>` elements. Five such segments (`ja-tech-007/018/019/036/037`) entered
the JA→EN set. They were found by the omission check (length ratio ≈ 0.43, i.e. output ≈
source) and excluded by a source-only rule decided without reading any verdict: a JA→EN
source needs ≥ 3 kana and ≥ 30% Japanese characters; an EN→JA source needs no Japanese
characters. Only these five fail it. `ja-tech` is therefore n = 35.
