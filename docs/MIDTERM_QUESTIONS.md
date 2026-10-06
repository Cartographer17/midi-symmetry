# Questions the midterm is likely to draw

Answers match the code in package 0.8.0. Each answer is something you can say, then a place to point if they ask for the function. Longer narrative: [`MIDTERM_METHODS.md`](MIDTERM_METHODS.md). Do not upgrade these answers in the room.

---

## Group action

**What group is acting, and on what?**

Two different sets.

On a histogram, the cyclic group rotates bins, and reflections are the dihedral flips \(I_a(p) = (a - p) \bmod n\). For pitch, \(n = 12\). For rhythm, \(n = 16\) beat classes inside one bar. The score is one minus the best L1 residual, and rotation does not get to pick the identity.

On an ordered top-voice line, \(T_k(x) = x + k \pmod{12}\) and \(I_a(x) = a - x \pmod{12}\) act note by note. The score is one minus the mean circular distance, divided by 6. That is a group action on the sequence, scored by how close \(y\) is to \(T(x)\), not by whether the multiset is invariant.

Repetition is not an element of either group. It is “this window’s chroma matches the previous window’s chroma.”

Point at: `mathutil.circular_rotation_break`, `pitch.align_melodic_transform`.

---

## Mod 12

**Why mod 12, and what does that forget?**

Pitch class is `note.pitch % 12`. Octave and register drop out of every histogram and out of sequential \(T\)/\(I\). The contour retrograde still uses raw MIDI pitch, so register survives there and only there.

Mod 12 is why a C major triad and the same triad an octave up are the same histogram mass, and why \(T_{12}\) does not exist as a separate transposition: \(k\) runs through \(0,\ldots,11\).

\(k = 0\) is the identity. On purpose, it is not called a transposition. At song level the sequential search throws \(k = 0\) away after scoring it. In a state window, if the best ordered alignment is \(k = 0\), the transposition score is set to 0 rather than the second-best \(k\).

Point at: `Note.pitch_class`, `pitch._align_transform`, `symmetry_state._continuation`.

---

## L1 versus cosine

**Why are there two similarities?**

They answer different questions.

The necklace residual is an L1 distance between a histogram and a rotated or reflected copy, halved so it sits in \([0, 1]\) after L1 normalization. It is “how much mass would have to move.” A single occupied bin has reflection residual 0 and rotation residual 1.

Cosine is “do these two window vectors point the same way.” It is the form scores, the production contextual distance, the legacy predictive distance, and the chroma half of continuation. It is not invariant to the same things as L1: a peaked histogram and a flat one can have a middling cosine even when an L1 necklace score is extreme.

Ordered \(T\)/\(I\) uses neither. It uses circular distance on pitch classes.

If someone says “you should pick one,” the answer is that collapsing them would mix a within-window symmetry with a between-window similarity. The audit’s complaint is that both already hide under the same group names in two modules, not that both exist.

Point at: `mathutil.circular_rotation_break`, `mathutil.cosine_similarity`, `pitch._align_transform`.

---

## 16 bins

**Why sixteen, and what does the binning do?**

`BEAT_CLASS_BINS = 16` is a fixed choice, not a fitted resolution. The index is `int((onset % bar) / bar * 16)`, so the cut is truncation, not the nearest bin. In 4/4 each bin is one sixteenth note. In 3/4 the bar is still split into sixteen equal pieces of that bar, which are not sixteenth notes.

An onset just below a boundary falls in the earlier bin. The sensitivity sweep tries 8, 12, 16, 24, and 32 bins and does not change production.

Sixteen is enough to see a quarter-note grid as a 4-periodic necklace (bins 0, 4, 8, 12), which is why a steady grid scores high on rotation. It is coarse enough to glue swing or grace notes into the same bin.

Point at: `rhythm.beat_class_histogram`.

---

## Distributional versus sequential

**A high transposition score means the motive moved by a fifth. Yes?**

No. Not for the fifteen-metric key.

`pitch_transpositional_symmetry` is the best non-zero rotation of the duration×velocity pitch-class histogram. The schema 0.8 name is `pitch_class_transposition_distribution_similarity`. Same stored number. A whole-tone soup scores high. A shuffled line with the same histogram scores high. A single pitch class scores 0, because no non-zero rotation matches a spike.

The ordered object is `melodic_transposition_symmetry` (and the inversion twin). It needs the top-voice order. The sequential checks say: exact sequence high, shuffle stays high on the distributional alias and drops on the sequential score. Those sequential numbers are not inside \(R_s\) or \(P_s\).

In the **state**, continuation transposition is allowed to be either the ordered alignment or a chroma-histogram rotation, whichever scores higher, and then it is confidence-gated. So even \(S_{\mathrm{transposition}}\) is not “always the ordered \(T_k\).” If you are asked which one fired, read `source_transposition` on the **state** row (`"melody"` means top voice, `"chroma"` means the histogram). The transition row stores \(k\), not that source flag.

Point at: `schema.PITCH_CANONICAL`, `pitch.melodic_transform_score`, `symmetry_state._continuation`.

---

## Active definition

**When is a symmetry “active”?**

Separately inside occupy (rotation, reflection) and inside continuation (repetition, transposition, inversion), every score at or above 0.70 is active. Zero actives is allowed. More than one is allowed. The dominant name prefers continuation: if any continuation group is on, it wins the dominant label even if occupy is also on.

“Active” uses the gated score for transposition and inversion. The column `S_inversion` can read 1.0 on a tiny alignment while `conf_inversion` is 0. The column is the raw fit. The vote is the gated one.

IOI palindrome, distributional pitch class, and between-window rhythm rotation are stored and do not vote.

Point at: `symmetry_state._soft_actives`, `_occupy_map`, `_cont_map`.

---

## Threshold origin

**Where do 0.70, 0.12, 0.45, 0.10, the horizon, and the persistence cut come from?**

They are documented defaults in `symmetry_state.py`. The comment says they are not fitted to labels. Nothing in the validation suite estimates them.

What each live cut does:

- 0.70 — on the active list.
- 0.12 — only if the active set is unchanged, and only for the loudest current name. A second name can drop by more than 0.12 and the type is still preservation, if it stays ≥ 0.70. If that second name crosses below 0.70, the set changed and the type is breaking, not weakening.
- 0.10 — margin below which a runner-up (itself at least 0.65) marks the window ambiguous.
- Horizon 2 — how far a break looks ahead for the same group name.
- Persistence 3 — how long a dominant name must last before a regime flag.

**0.45 (`BROKEN_MAX`) is not in that list of behaviors.** It is assigned and never read. Breaking is “left the 0.70 set,” not “fell through 0.45.” There is a different 0.45 inside the legacy labeler `states.label_step`, which is another classifier. Do not merge them in an answer.

The exact-match gate at 1/2 is a third heuristic, a literal inside `_gated`, not one of the six named constants.

The event cut 0.5 for metric 15 is older still. The README calls it a hypothesis checked on the bundled fixtures.

If they ask “what if you move 0.70,” the honest answer is: labels will move, the synthetic oracle was not used to choose it, and a sweep is proposed and not yet the production rule.

---

## \(C\), \(D\), and the product

**What do \(C\) and \(D\) mean?**

Say which product. There are three.

1. **Production \(B_t\)** (extract, baseline). \(C_t\) is how tightly earlier windows cluster around their mean. It is 0 until two live priors exist. \(D_t\) is one minus the cosine between the current window and that mean. \(B_t = C_t D_t\). No pattern yet ⇒ no breaking event, even if the window is messy.

2. **Current \(B_{g,t}\)** on the state row. \(C_{g,t}\) is group \(g\)’s activation score on the previous window. \(D_{g,t}\) is one minus the score now. Product, clipped to \([0, 1]\). High means “this group was on and now it isn’t,” in the score sense. It is not a boundary label.

3. **Legacy \(B_{g,t}\)** in `transform_breaking.py`. \(C\) is the fit of a transform from \(t-2\) to \(t-1\). \(D\) is the cosine distance from window \(t\) to the transformed previous window. Same letters, different prediction.

The sentence to defend is (2), and only after you have said (1) is the baseline the CLI still ships. High \(B\) with low \(C\) cannot happen, because of the product. That is the point of writing \(C\) and \(D\) separately instead of only their product: a quiet \(B\) might be “we never had a pattern” or “the pattern held.”

Point at: `contextual.contextual_breaking`, the \(C,D,B\) loop in `analyze_state_series`, `transform_breaking._group_step`.

---

## Why not one global score

**You already have \(R_s\) and \(P_s\). Why a vector?**

A single mean hides the thing the project is trying to name.

\(R_s\) is an equal-weight mean of beat-class rotation, beat-class reflection, and the IOI palindrome. On the committed diagnosis it correlates about 0.91 with the IOI term and about 0.54 with the mean of the two necklace terms. The weights are equal; the influence is not. \(P_s\) averages a distributional transposition, a distributional inversion, and a contour palindrome, and it leaves ordered \(T_k\) out. A sequence of transposed phrases can sit near the top of the occupy scores (the bar grid did not change) while continuation is transposition rather than repetition. One song-level number cannot say which of those happened, or when.

\(z = (R_s, P_s, 1-R_s, 1-P_s)\) is kept for old plots. The findings class song-level “how much symmetry” as drop-as-primary, keep-as-compat.

Point at: `weights.py`, findings section on \(R_s\) versus IOI.

---

## What 23/23 establishes

**You passed 23 out of 23. So the method works?**

It establishes that `run_state_synthetics` produced 23 true booleans on ten short synthetic pieces. I counted the same 23 locally from `_case_checks`. The pieces are grid-aligned and full of notes.

Read the booleans before quoting them. AAAB only requires a breaking **or** a transform. The transient piece can pass because any preservation exists. The rotation-to-reflection check only requires a high rotation score in the first half and a high reflection score in the second half, not a clean transition type. Every fixture also checks that a window with all confidences under 0.4 is not given a dominant group. Weakening is not required, and the committed counts show zero weakening rows on all ten pieces.

23/23 does not establish that the fifteen song-level metrics are valid, that thresholds are optimal, that real MIDI behaves like the toys, or that a silent bar is handled. It is a unit oracle for the prototype.

---

## Validation failures

**What failed, and did you leave it in?**

Yes. The committed writeup is `analysis/validation/VALIDATION_FINDINGS.md`.

- Construct orderings: **17/18**. The miss is max contextual \(B\): regular-then-break 0.551, irregular 0.580. A groove that breaks did not outscore a piece that was irregular throughout, on that particular maximum.
- Perturbations: **396/672** series strictly monotone; **39** series move the wrong way by more than 0.02. Adding pitches often **increases** distributional transposition, because the histogram becomes more symmetric. That is the measure, not a crashed test.
- Targeted hits: all five aimed-at groups dropped, and four of those edits raised some other score (accidental symmetry).
- \(R_s\) is IOI-heavy (about 0.91).
- Multi-MIDI: rotational ICC about 0.25 on the slice that was scored (16 songs, 58 MIDIs, a tar-order fragment, not LMD). The near-perfect ICCs are the comparable-arrangement stratum, \(N = 4\).
- `periodicity_lag` beats the previous window on ABAB (mode lag 2, extra about 0.23 at \(K=8\), pitch) and is lag 1 on AAAA. It stays exploratory.
- Legacy display labels over-call `transformed`. That labeler is not the state classifier.

Also say the failure the 23 checks do not see: an empty window inside a piece currently gets occupy scores of 1 and an active rotation and reflection, while the transition type stays `unestablished`. That is written up in the audit. It is not fixed in this tree, because fixing it changes labels.

---

## Silence

**What is a rest?**

Three different answers, and they are all in the code.

- An empty **file** on the fifteen-metric surface is symmetry 1, breaking 0, events 0. That is a stated convention: no evidence of breaking.
- A file with fewer than two notes produces **no state rows**.
- An empty **window inside** a longer file takes the occupy branch “no notes ⇒ every occupy score is 1,” which passes 0.70, so rotation and reflection become active. Continuation repetition stays 0 because empty chroma has no energy. The transition stays `unestablished`, because occupy preservation is not allowed to override that. Dominant group still says `rotation` when the two 1.0s tie in dict order.

A one-note window is a perfect reflection of a spike and a perfect failure of rotation. Song-level, one note: rotation 0, reflection 1, distributional transposition 0, distributional inversion 1, and no state series.

The proposal, not the behavior: store the score and store support (`n_notes`, alignment length, confidence). Do not activate on support 0. That proposal would change labels, so it is waiting on approval.

Point at: `rhythm_score` empty dict, `symmetry_state._window_occupy`, `analyze_state_series` (`len(notes) < 2`).

---

## Polyphony

**Whose line is this?**

Histograms keep everybody. The beat-class histogram uses every note, drums included. The pitch-class histogram uses every non-drum note, weighted by duration and velocity. Chords make the histogram more even and can raise distributional symmetry without anyone “transposing a motive.”

The ordered transform sees one pitch per quantized onset: the highest non-drum note, quantization 1/32 beat. That is a top-voice heuristic. Inner voices are invisible to \(k\) and to the inversion axis. Two lines moving in contrary motion do not become an inversion score unless the top voice itself matches \(I_a\).

The code still says melody. In the talk, say top voice, and say what was dropped.

Point at: `notes.melody_contour`, `pitch.pitch_class_histogram`.

---

## Meter changes

**What if the piece changes time signature?**

`parse_midi` keeps a single numerator and denominator. Each time-signature message overwrites them. The value you get is the **last** one in the merged track. Tempo is the opposite rule: the **first** `set_tempo` sticks.

Every onset is then folded with that one `beats_per_bar`. There is no per-bar meter. Equal-time windows do not follow barlines either; they cut the span from the first onset to the last offset into \(K\) equal pieces. A 7/8 bridge in an otherwise 4/4 file is not given 7/8 bins.

State \(K\) defaults to 8. Form \(K\) is chosen from \(\{4,6,8,9,12\}\). They are not the same grid unless the duration happens to select 8.

Point at: `notes.parse_midi`, `form.choose_window_count`, `symmetry_state.analyze_state_series`.

---

## Heuristic versus estimated

**Which numbers did you estimate?**

Estimated, on the samples that were actually run: Pearson and Spearman correlations, Fisher-\(z\) p-values, Benjamini–Hochberg q-values, OLS slopes, and ICCs. The popularity sample is 2481 tracks from a stratified draw (seed 20260914), not the population of LMD. The validation multi-MIDI slice is 16 songs. Those estimates are not the activation rule.

Heuristic, and not fit to labels: 0.70, 0.12, the unused 0.45, 0.10, horizon 2, persistence 3, the 1/2 confidence gate, the 0.5 event cut, “two priors before confidence,” and the equal \(1/3\) weights.

The stdlib correlation code is the thing those estimated tables used. It is not SciPy. SciPy’s Pearson p-value is a different test from Fisher \(z\). I am not swapping them without an equivalence check, because the published q-values would move.

Point at: `symmetry_state` constants, `statsutil.fisher_z_pvalue`, `SCHEMA.md` for what was deliberately not renamed out of the fifteen keys.

---

## Short follow-ups

**Is \(B\) a section detector?** No. Boundary F1 is an external check and is marked drop-as-objective. \(B_g\) is “expected group, observed score.”

**Can several symmetries be on?** Yes. A palindromic ostinato often has repetition and both necklace scores, and inversion of a palindrome can come along. The row keeps the competitor instead of deleting it.

**What does the Shiny app add?** It does not rescore. It shows the state tables and keeps the old popularity tabs visibly separate.

**Did this documentation PR change any scores?** No. Schemas are still extract 0.6 and analysis 0.8. Thresholds are the same constants. The proposed edits that would move labels are listed as needing approval in [`PROPOSED_CHANGES.md`](PROPOSED_CHANGES.md).
