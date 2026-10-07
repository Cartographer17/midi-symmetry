# Validation findings (excerpt for Shiny)

Primary writeup: `analysis/validation/VALIDATION_FINDINGS.md`.
Seed `20260915`. Schema 0.8. This excerpt is the **symmetry-state** story the
app teaches — not the Part 1 popularity / 15-score corpus study.

## The question that changed

Not “how much symmetry does this song have?”

Whether we can infer **which** symmetry/transform is active *locally*, and
detect when music **preserves, weakens, breaks, transforms, or newly
establishes** that symmetry.

`R_s` / `P_s` and generic production `B_t` stay for compatibility and plots
only.

## Occupy vs continuation (local `S_t`)

`S_t` is a split vector:

- **Occupy** (within-window necklace): `S_rotation`, `S_reflection`.
  Regular 4/4 grids saturate both near 1.0 even while the next bar is a
  transposition. Occupation is not “the active transform.”
- **Continuation** (how `W_t` continues `W_{t-1}`): `S_repetition` =
  chroma-material copy (not rhythm copy). `S_transposition` and
  `S_inversion` compare melodic and chroma transformation candidates. The
  raw score keeps the stronger numerical fit; Policy B activates the
  strongest candidate with sufficient source-specific support. Melodic
  support requires alignment length at least 3, confidence at least 0.50,
  and at least two exact matches (`n * confidence`). Chroma support
  requires pitched chroma energy in both windows and at least three
  occupied pitch classes in each.

A high melodic fit with exact-match confidence `< 0.5` is not melodic
support (accidental T/I on unrelated phrases scored ~0.73 with conf 0.25).

Previous-window `Ŵ = W_(t-1)` is the **CORE baseline**. `periodicity_lag` is
**EXPLORATORY**: extra vs previous-window only on true periods (ABAB, mode
lag=2, extra 0.228). AAAA / ostinato / rotation are lag=1 (previous-window
in disguise).

## Soft multi-label

None is allowed (first window, weak irregular). Multiple are allowed
(palindromic ostinato = repetition + necklace occupy + often inversion).
No forced single winner. Dominant g is continuation-first. On real LMD
examples, occupy rotation+reflection is almost always on; transposition and
inversion often co-activate with repetition. Uncertainty is kept.

## Legacy combined transition_type (compatibility)

These words are the legacy compatibility label, not the Step 11 factorized occupy/continuation representation. Not a generic “change” bit:

| type | meaning |
| --- | --- |
| preservation | same g continues |
| weakening | same g, score drop ≥ 0.12 |
| breaking | g → none, no strong replacement |
| transform | g1 → g2 (e.g. AAA → T_k then a new repeat) |
| new_established | none → g |

Temporary break vs regime change uses **material recovery** (pre-break
chroma mode vs returning window) plus persistence ≥ 3. Type-only
`g→none→g` confuses AAABBB (new motif, same g-name) with a glitch.

Synthetics: **23/23** booleans in `_case_checks` on the ten `STATE_CASES`. This is the pre-existing synthetic compatibility/behavior oracle. Several checks inspect legacy `transition_type` words and are disjunctions. It does not validate the full Step 11 factorized occupy/continuation representation. Those fields are covered by Step 11 truth-table and unit tests. This excerpt adds no new perceptual or corpus-level validation claim, and the count is not general musical or perceptual validation.

## `B_g,t = C_g,t · D_g,t`

High `B_g` means an **expected established g was violated**, not that a
section boundary occurred. Linking `B_g` to typed transitions is the
usable object. Using `B_max` / production `B_t` as a chorus detector is a
misuse — mean F1 of production contextual breaking was 0.29 vs random 0.33.

## Classification (KEEP / DROP)

| construct | decision |
| --- | --- |
| Local `S_t` (occupy vs continuation) | **CORE / READY** |
| Previous-window `Ŵ=W_(t-1)` | **CORE / READY** |
| Transform parameters (`k`, axis, lag, offset) | **CORE / READY** |
| Soft multi-label active g | **USEFUL WITH CONDITIONS** |
| Typed transitions A–E | **USEFUL WITH CONDITIONS** |
| `B_g,t` linked to transitions | **USEFUL WITH CONDITIONS** |
| Temporary vs regime (material recovery) | **USEFUL WITH CONDITIONS** |
| State vs generic MIDI change | **USEFUL WITH CONDITIONS** |
| Conditional multi-MIDI of time-local features | **USEFUL WITH CONDITIONS** (repetition) / **EXPLORATORY** (N=4 arrangement stratum) |
| `periodicity_lag` | **EXPLORATORY ONLY** |
| Section-boundary F1 as success | **DROP / COMPAT ONLY** |
| Song-level `R_s` / `P_s` as primary | **DROP / COMPAT ONLY** |
| “How much symmetry does this song have?” | **DROP / COMPAT ONLY** |
| Part 2 NN / embeddings | **DROP** — not justified |

Part 1 production (15 keys, extract schema 0.6) remains usable as a
compat surface. Sequential T/I live beside it (schema 0.8 names) and are
**not** folded into `P_s`.
