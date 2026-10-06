# Repetition continuation support analysis

## Decision

The active `repetition` state should mean **pitch/chroma continuation** between
adjacent windows. The current score already has that meaning:

- `S_repetition = rep_c`, the cosine similarity of the two chroma-window
  vectors;
- `S_rhythm_repeat = rep_r`, the cosine similarity of the two rhythm
  histograms, is stored separately and does **not** vote as active repetition.

Consequently, active repetition needs pitched support in both windows.
Drums-only windows must not activate pitch/chroma repetition. Rhythmic copying
remains visible through `S_rhythm_repeat`.

This note proposes support predicates only. It does not change either score,
the active set, or production behavior.

## Current edge condition

`chroma_windows()` normally returns 12-dimensional duration×velocity-weighted
pitched chroma. If there is no pitched chroma anywhere in the analyzed span,
however, it returns one-dimensional drum onset-energy windows. Two nonzero
one-dimensional windows have cosine similarity 1.0, so a drums-only pattern can
currently produce `S_repetition = 1.0` and activate the pitch/chroma-named
repetition state.

This fallback is useful for form analysis but is not pitched evidence. Support
must be computed from pitched notes, not inferred from vector dimension or
nonzero `chroma` energy alone.

For each window \(W\), distinguish:

- \(E_p(W)\): positive pitched contribution to its 12-D chroma;
- \(N_p(W)\): pitched note attacks whose onsets fall in the window;
- \(U_p(W)\): distinct pitched onset times in the window.

Using onset attacks for \(N_p,U_p\) matters because a sustained note may
contribute chroma energy to a later window without constituting a repeated
attack.

No candidate below requires multiple distinct pitch classes. A repeated
single-pitch ostinato can be valid repetition.

## Candidate predicates

All predicates apply to both the prior and current window and remain conjuncts
with the unchanged score threshold.

### Rule A — minimal pitched presence

\[
E_p(W_{t-1})>0\quad\land\quad E_p(W_t)>0.
\]

This admits one-note→one-note continuation, a repeated one-onset chord, and a
sustained note crossing the boundary. It is the permissive sensitivity rule:
it establishes that the score came from pitched chroma, but supplies little
evidence that a pattern repeated.

### Rule B — repeated pitched-event evidence (recommended candidate)

\[
E_p(W_{t-1}),E_p(W_t)>0
\quad\land\quad
N_p(W_{t-1}),N_p(W_t)\ge2.
\]

At least two pitched note attacks must occur in each window. Distinct-onset
minimum remains \(U_p\ge1\), so either of these is supported:

- a repeated one-onset dyad or chord, because chroma repetition is allowed to
  describe harmonic material;
- a repeated single-pitch ostinato over two or more onsets, because repeated
  pitch class does not mean insufficient evidence.

Rule B treats simultaneous distinct pitched note events as evidence for a
chroma-distribution continuation, so a repeated dyad/chord may qualify even
with one onset. This is intentional because `S_repetition` measures
pitch/chroma material similarity rather than temporal recurrence.

This rejects sparse one-note→one-note continuation and a single sustained note
spanning both windows. A one-onset single pitch does not satisfy Rule B, while
a single-pitch ostinato with two or more attacks does. Rule B does not require
two or three pitch classes.

Rule B is a candidate default, not a validated count threshold. Polyphonic
notes at one onset and successive attacks are two different evidence shapes;
the sensitivity alternatives keep that decision visible.

### Rule C — cross-onset repetition evidence

\[
E_p(W_{t-1}),E_p(W_t)>0
\quad\land\quad
U_p(W_{t-1}),U_p(W_t)\ge3.
\]

This requires repetition to be supported across at least three pitched onset
times in each window. It admits a repeated single-note ostinato across several
onsets but rejects a one-onset chord regardless of its note count. It is the
strict temporal sensitivity rule and may suppress legitimate short harmonic
repetitions.

## Edge-case comparison

“Supported” below is eligibility only; `S_repetition` must still clear
`ACTIVE_MIN`.

| Adjacent-window case | Rule A | Rule B | Rule C | Interpretation |
| --- | --- | --- | --- | --- |
| One-onset single pitch in each | supported | unsupported | unsupported | Sparse one-note→one-note is too little evidence for B/C. |
| Same one-onset dyad/chord in each | supported | supported | unsupported | B accepts harmonic repetition; C requires temporal recurrence. |
| Same single pitch at 3 onsets in each | supported | supported | supported | No distinct-PC minimum; a one-pitch ostinato is legitimate. |
| Same multi-note motif over 3+ onsets | supported | supported | supported | Normal positive case. |
| One sustained pitched note overlaps both, with no new attack in current | supported | unsupported | unsupported | A sees pitched energy; B/C distinguish continuation of a note from repeated attacks. |
| Drums only, repeated onset energy | unsupported | unsupported | unsupported | May score `S_repetition=1.0` today, but has no pitched support. |
| Pitched prior, drums-only current | unsupported | unsupported | unsupported | Pitch/chroma repetition is not supported in both windows. |

## Numerical consequences if implemented later

The predicates leave `S_repetition`, `S_rhythm_repeat`, chroma vectors, and
rhythm vectors unchanged. They only change repetition eligibility and
therefore may change continuation active sets, dominant/ambiguity fields,
factorized transition descriptions, and any legacy combined transition label.

- Rule A removes drums-only activation but preserves sparse and sustained-note
  cases.
- Rule B additionally removes windows with fewer than two pitched attacks.
- Rule C additionally rejects chord-only repetition and requires three
  distinct pitched onset times.

Exact count changes require a later Step 10 implementation and sensitivity
report. They must not be inferred from the current dense synthetic pass.

## Recommendation

Carry **Rule B** as the candidate repetition-support default:

> positive pitched chroma contribution in both windows, with at least two
> pitched note attacks in each window.

Keep Rule A (minimal pitched presence) and Rule C (three-onset temporal
evidence) as explicit sensitivity alternatives. Preserve `S_repetition` as the
pitch/chroma score and `S_rhythm_repeat` as a separate rhythmic diagnostic; do
not allow drum onset-energy fallback to satisfy pitched repetition support.
