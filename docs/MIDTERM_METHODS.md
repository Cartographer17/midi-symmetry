# Methods for the midterm talk

How midi-symmetry turns a MIDI file into a time-local symmetry state. This note matches the code on package **0.8.0**. It is the path to present. Contradictions and proposed edits are in [`AUDIT_REPORT.md`](AUDIT_REPORT.md). File and function names are in [`ALGORITHM_MAP.md`](ALGORITHM_MAP.md). Spoken questions are in [`MIDTERM_QUESTIONS.md`](MIDTERM_QUESTIONS.md).

Nothing in this note is a new definition. Where the code and a clean story disagree, the paragraph says what the function does.

---

## 1. The question

The song-level question “how symmetric is this file?” is still computed, as fifteen numbers, and it is kept so older tables load. The research question is local:

For each time window \(t\), which symmetries are on, and did the music just preserve one, weaken it, drop it, or exchange it for another?

The object is a vector \(S_t\), not a single score and not a chorus detector.

---

## 2. MIDI → notes

`parse_midi` merges the tracks and emits `Note` records in quarter-note beats.

- A `note_on` with velocity 0 is a note-off. Unmatched note-ons are closed at the last tick.
- Time is `tick / ticks_per_beat`. Duration is in the same unit.
- Channel 9 is drums (`is_drum`).
- The bar length is one number, `beats_per_bar = numerator * 4 / denominator`, default 4. Every `time_signature` message overwrites it, so the **last** signature in the merged file wins. The **first** `set_tempo` is kept and later tempos are ignored. A meter change in the middle of the piece does not get its own bar length.
- Weight used as pitch mass is `duration * velocity / 127`.

---

## 3. Representations

Four representations are in play. They are not interchangeable.

**Beat-class histogram** (`beat_class_histogram`). Onsets fold into the bar: `pos = onset % beats_per_bar`, bin `int((pos / bar) * 16)`, weight `velocity/127`. Sixteen bins, truncation at the boundary. Drums are included. In 4/4 a bin is a sixteenth note. In any other meter the bar is still sixteen equal fractions of `beats_per_bar`.

**Pitch-class histogram** (`pitch_class_histogram`). Twelve bins. Drums skipped. Mass is duration × velocity. Order is thrown away.

**Chroma windows** (`chroma_windows`). The span from the first onset to the last offset is cut into \(K\) equal lengths. A non-drum note adds `overlap * velocity/127` into its pitch class. If the whole piece has no pitched overlap, the function falls back to a one-number onset energy per window. That fallback changes the dimension.

**Top-voice contour** (`melody_contour`). At each onset quantized to 1/32 beat, keep the highest non-drum pitch. The code’s name is melody. The quantity is a top voice. Pitch classes of that sequence, in order, are what sequential \(T_k\) and \(I_a\) see (`pitch_class_sequence`).

**Which \(K\).** Form scores (phrase reflection, repetition) choose \(K \in \{4, 6, 8, 9, 12\}\) by `choose_window_count`. The state series defaults to **\(K = 8\)** equal cuts (`analyze_state_series`). Those grids match only when the form rule also picks 8. State windows bucket notes by onset (`notes_by_onset_window`). Chroma uses temporal overlap. A note that starts in window \(t\) and rings into \(t+1\) is in one onset bucket and in two chroma vectors.

---

## 4. Group actions

### Histogram rotation and reflection

After L1 normalization of a non-negative histogram \(h\) of length \(n\):

\[
r_{\mathrm{rot}}(s) = \tfrac12 \sum_p \bigl| h[p] - h[(p+s) \bmod n] \bigr|,
\quad s = 1,\ldots,n-1
\]

\[
r_{\mathrm{ref}}(a) = \tfrac12 \sum_p \bigl| h[p] - h[(a-p) \bmod n] \bigr|,
\quad a = 0,\ldots,n-1
\]

The reported residual is the minimum. The symmetry score is \(1 - r\). Both residuals lie in \([0, 1]\) for a probability histogram. Shift \(s = 0\) is not searched: every histogram matches itself. The reflection search does include the axis through a single occupied bin, and a one-bin histogram then has \(r_{\mathrm{ref}} = 0\).

On 12 pitch classes, \(s\) is a distributional transposition \(T_s\) and \(a\) is a distributional inversion \(I_a(p) = (a-p) \bmod 12\). On 16 beat classes, the same formulas are rhythmic rotation and rhythmic reflection. Same algebra, different necklace.

### Ordered top-voice \(T_k\) and \(I_a\)

Let \(x\) and \(y\) be pitch-class sequences and \(n = \min(|x|, |y|)\). For each candidate parameter \(p \in \{0,\ldots,11\}\):

\[
\hat y_i =
\begin{cases}
(x_i + p) \bmod 12 & \text{transpose} \\
(p - x_i) \bmod 12 & \text{invert}
\end{cases}
\qquad
d_i = \min\bigl(|\hat y_i - y_i| \bmod 12,\; 12 - \text{that}\bigr)
\]

\[
\mathrm{score} = 1 - \frac{\mathrm{mean}(d)}{6},
\qquad
\mathrm{confidence} = \frac{\#\{i : d_i = 0\}}{n}
\]

Distance 0 → score 1. Distance 6 (a tritone off on every note) → score 0. This is not the histogram L1 residual and not a cosine.

If \(n \le 1\), the function returns score 1 and confidence 0. That score is a vacuous placeholder. The continuation layer multiplies transposition and inversion by confidence when confidence is below 1/2, so the placeholder does not by itself turn a group on. See the audit before calling a short window “perfect inversion.”

**Identity.** A repeated line is \(k = 0\). Song-level `melodic_transposition_symmetry` scores alignments and then **discards** any winner with \(k = 0\), so the published sequential score is the best non-zero \(k\) on a long enough piece (at least four contour notes, alignment at least half the length). Window-level continuation does something stricter and different: it takes the single best \(k\), and if that \(k\) is 0 the sequential transposition score is set to **0** instead of the runner-up. A near-repeat will not be reported as a weak transposition of some other interval.

### Repetition is not a pitch-class group element

Repetition means “the material comes back,” not “some \(k\) in \(\mathbb{Z}_{12}\).” At song level it is the best of half-versus-half chroma, first-third versus last-third, and the best positive lag, all cosine. In the state, \(S_{\mathrm{repetition}}\) is the cosine of the L1-normalized chroma of window \(t-1\) with window \(t\). Rhythm-copy cosine is stored as `S_rhythm_repeat` and does not vote. That split matters: a transposed phrase can have the same rhythm and a different chroma.

### Between-window cosine of a rotated histogram

`_best_rotation` / `_best_reflection` search the same geometric maps but score them with **cosine of the L1-normalized vectors**, not with \(r_{\mathrm{rot}}\). Rotation again skips shift 0. Those fits are how legacy breaking predicts the next window, and how continuation considers a chroma transposition. They are not the occupy scores. Occupy uses \(1 - r\) inside the window.

---

## 5. Where similarity is L1 and where it is cosine

| Question | Similarity |
| --- | --- |
| Is this beat-class or pitch-class necklace symmetric under a turn or a flip? | L1 residual above, score \(1-r\) |
| Do two chroma windows, or a window and a prediction, point the same way? | cosine, usually after L1 normalization and after clipping negative cosine to 0 |
| Does the ordered top voice match \(T_k\) or \(I_a\)? | mean circular pitch-class distance, scaled by 6 |
| Is the IOI list a palindrome? | mean absolute deviation from the reversed list, divided by the mean IOI, clipped to \([0,1]\) |
| Is the MIDI-pitch contour a retrograde or a retrograde inversion? | L1 on the pitch sequence (scale 12 semitones), or mean deviation of pairwise sums from their mean, over 12 |

Cosine of two zero vectors is defined as 1 in `cosine_similarity`. Call sites that care about silence usually check energy first and return 0 (`symmetry_state._sim`) or a special distance (`predicted_distance`: silence after a real prediction has distance 1). Do not assume every cosine in the repo treats silence the same way.

---

## 6. Song-level surface (compatibility)

`analyze_notes` still returns fifteen numbers.

Symmetry, higher means more of the named thing, all in \([0,1]\):

1. Rhythmic rotation — \(1 - \min_{s \neq 0} r_{\mathrm{rot}}\) on 16 beat classes.
2. Rhythmic reflection — \(1 - \min_a r_{\mathrm{ref}}\) on the same histogram.
3. `pitch_transpositional_symmetry` — distributional \(T_k\) on the pitch-class histogram. Canonical schema-0.8 name: `pitch_class_transposition_distribution_similarity`. Same number.
4. `pitch_inversion_symmetry` — distributional \(I_a\). Canonical name: `pitch_class_inversion_distribution_similarity`.
5. Temporal phrase reflection — mean cosine of chroma window \(i\) with window \(K-1-i\).
6. Repetition / self-similarity — max of AA, ABA, and best lag.
7. Overall rhythm \(R_s\) — equal-weight mean of (1), (2), and the IOI palindrome. Weights are the three fractions \(1/3\) in `weights.py`.
8. Overall pitch \(P_s\) — equal-weight mean of (3), (4), and sequential **contour** symmetry \(1 - \min(\mathrm{retrograde}, \mathrm{RI})\). Ordered \(T_k\) / \(I_a\) are **not** in this mean.

Breaking, higher means more breaking: (9) \(1-R_s\), (10) \(1-P_s\), (11) the mean of those two. Local series for (12)–(15): each window’s \(\tfrac12 \mathrm{internal} + \tfrac12 (1 - \text{partner cosine})\), where internal is the mean of pitch-class inversion residual and beat-class reflection residual, and the partner is the better of the palindrome pair and the half-cycle pair. Average, max, population variance (so the variance sits in \([0, 0.25]\)), and the count of contiguous runs at or above **0.5**. An empty window contributes internal break 0. An empty file is defined to be symmetry 1, breaking 0, events 0.

\(z = (R_s, P_s, 1-R_s, 1-P_s)\) is a plot coordinate. It drops no component on its own; \(R_s\) and \(P_s\) already averaged them with equal weights. On the committed diagnosis, \(R_s\) still correlates about 0.91 with the IOI palindrome, so the equal weights do not produce an equal influence.

Extract tables that Shiny and the batch CLI already depend on stay schema **0.6**. The JSON analysis document is schema **0.8**: same fifteen keys, plus the canonical distributional names and the sequential scores.

---

## 7. Local state \(S_t\)

`analyze_state_series` walks \(K\) windows (default 8). It returns no rows if the file has fewer than two notes.

For each window the **activation** vector is five scores:

\[
S_t^{\mathrm{occupy}} = (S_{\mathrm{rotation}}, S_{\mathrm{reflection}})
\]

\[
S_t^{\mathrm{continuation}} = (S_{\mathrm{repetition}}, S_{\mathrm{transposition}}, S_{\mathrm{inversion}})
\]

Occupy is the within-window necklace score \(1-r\) from §4. Continuation compares window \(t\) with window \(t-1\):

- Repetition: chroma cosine. No confidence gate.
- Transposition: the better of (ordered top-voice \(T_k\), if the winning \(k\) is not 0) and (cosine of the best non-zero chroma rotation). The code labels the first source `"melody"`. That means the top-voice path.
- Inversion: the better of ordered \(I_a\) and chroma reflection cosine.

**Gate.** For transposition and inversion only, if exact-match confidence \(c < 1/2\), the value that votes is \(\mathrm{score} \times c\). If \(c \ge 1/2\), the score votes unchanged. When the chroma path wins, the code sets confidence equal to that cosine, so a chroma fit below 1/2 is squared. The findings record why the gate exists: unrelated phrases can show a sequential fit near 0.73 with exact-match confidence 0.25. Ungated, that would look active. Gated, \(0.73 \times 0.25 = 0.1825\), which is below 0.70.

The row also stores IOI palindrome, both distributional pitch-class scores, rhythm-repeat cosine, between-window rhythm rotation and reflection, and the raw \(k=0\) melody score. **Those do not enter the five-vector.** Say that explicitly if a plot shows every column.

Window 0 has no predecessor. Continuation scores are 0. Occupy can still be active.

---

## 8. Active groups

`_soft_actives` sorts a block’s scores and keeps every group at or above **`ACTIVE_MIN = 0.70`**. None is allowed. Several are allowed. There is no forced single winner.

`active_groups` on the row is the continuation actives followed by the occupy actives.

`dominant_g` is the best continuation group if any continuation group is active, otherwise the best occupy group, otherwise `none`.

`ambiguous` is true when the block that supplied the dominant group has a runner-up within **`AMBIGUITY_GAP = 0.10`** and that runner-up is at least **0.65** (`ACTIVE_MIN - 0.05`), **or** when two or more continuation groups are active (the second clause ignores the gap).

These cuts are written down as defaults. They are not estimated from labeled music. `BROKEN_MAX = 0.45` is a name in the same block of constants and is not read. Do not say “breaking means the score fell through 0.45.”

A 4/4 grid often occupies both rotation and reflection near 1. The findings say to treat that as saturation unless one of them is distinctive. The code does not yet down-weight “both high on a grid.” It will mark both active.

---

## 9. Three different products \(C \cdot D\)

Use the right one for the sentence you are saying.

**Production baseline \(B_t\)** (`contextual_breaking`), still what extract windows call contextual breaking. Prediction = mean of all earlier windows. Confidence = mean cosine of those windows to that mean, and it is **0 until two live priors exist**. Distance = \(1 - \cos(W_t, \widehat W_t)\), with silence-after-a-pattern defined as distance 1 and “nothing predicted” defined as distance 0. \(B_t = C_t D_t\). Irregular-from-the-start stays quiet because \(C\) never rises. This is why a uniformly irregular piece is not a string of breaking events. It is also why the failed ordering in the findings can happen: max \(B\) is not “how messy.”

**Current per-group \(B_{g,t}\)** on the state row:

\[
C_{g,t} = s_g(t-1), \quad D_{g,t} = 1 - s_g(t), \quad B_{g,t} = \mathrm{clamp}(C_{g,t} D_{g,t})
\]

\(s_g\) is the activation score (gated for \(T\) and \(I\)). \(C_{g,0} = 0\). High \(B_g\) means “this group’s score was high last window and is low now.” It does not mean a section boundary. `B_max` is the largest of the five. The tests check \(B = C \cdot D\) exactly.

**Legacy per-group product** (`transform_breaking._group_step`). \(C\) is the fit of a transform from window \(t-2\) to window \(t-1\). The prediction is that transform applied to window \(t-1\). \(D\) is cosine distance to the prediction. Rhythm vectors feed rotation and reflection; chroma vectors feed repetition, transposition, and inversion, and those last two are **histogram** maps. `states.label_windows` turns that \((C, D)\) into `preserved` / `weakened` / `broken` / `transformed` with cuts 0.55 / 0.20 / 0.45. That labeler is the legacy classifier. Its nouns are not the state row’s `preservation` / `weakening` / `breaking` / `transform`.

The talk uses the current product and the current type names.

---

## 10. Typed transitions

`_transition_type` compares the previous active **set** with the current one. The continuation sets are compared first. Occupy can replace the label only in the cases listed in the audit (a transform of the necklace, or a break / new occupy state while continuation was preservation or unestablished). Occupy preservation does not overwrite a continuation `unestablished`. That is why a silent window can list `rotation,reflection` as active and still be typed `unestablished`.

On whatever sets are passed in, the order of decisions is:

| Condition | Type |
| --- | --- |
| Both sets empty | `unestablished` |
| Previous empty, current not | `new_established` (none → first current name) |
| Previous not, current empty | `breaking` (first previous name → none) |
| Some names lost and some gained | `transform` (first lost name → first gained name, in score order) |
| Some names gained, none lost | `new_established` (first previous name → first new name). The set did not start from empty. |
| Some names lost, none gained | `breaking` (first lost name → none). Other names may still be active. |
| Same names | `weakening` if the highest-scoring current name fell by ≥ **0.12** from its own previous score, else `preservation` |

The docstring’s clean story (preservation g→g, weakening = same g with a drop, breaking = g→none, transform = g1→g2, new = none→g) is the right thing to **say as the intent**. Three extra behaviors are worth saying if asked. Adding a second active name is coded as `new_established`. Losing one of two active names is coded as `breaking`, including when the lost name is the one that crossed below 0.70 and the other name is fine. And on an unchanged set, only the loudest current name is checked for the 0.12 drop: a quieter name can fall by more than that and the type is still `preservation`, provided it stays on the active list.

`from_g` / `to_g` on a transform are one pair, the first dropped name and the first gained name, not a matched musical arrow between specific motives.

**Recovery and regime**, after the type is chosen:

- If the type is `breaking`, look ahead **`RECOVERY_HORIZON = 2`** windows for `from_g` in later `active_groups`. That sets `recovered` and `recovery_time`.
- `material_recovered` also requires the chroma argmax of the later window to equal the chroma argmax of the window before the break. Same group name is not the same motive. AAABBB is repetition, then something else, then repetition again; material recovery is what stops that from looking like a one-bar glitch.
- `state_persistence` counts how far `dominant_g` continues. `regime` wants persistence ≥ **3** and no type-recovery. `regime_change` also wants the type to be transform, new_established, or breaking, and not material recovery.
- `temporary_break` is the material-recovery flag.

Weakening is real code and almost absent from the synthetic counts (zero weakening rows on all ten committed fixtures). The fixtures jump. Do not claim the 0.12 cut was shown to separate “a bit worse” from “still the same” on those pieces.

Parameters stored next to the type: transposition \(k\), inversion axis, within-window rotation offset and reflection axis, between-window rotation step, periodicity lag and its confidence and error. The findings treat the parameters as part of the result. A score without \(k\) or an axis is not the claim.

---

## 11. What validation is allowed to mean

Seed for the validation suite: **20260915**. Sample seed for the earlier LMD extract: **20260914**. They are different on purpose.

Four piles, and they stay separate in the talk:

1. **Construct inequalities** on hand-built scores. Eighteen song-level orderings, **17 passed**. The failure is `event_max_gt_irregular_ctx`: max contextual \(B\) is 0.551 on regular-then-break and 0.580 on irregular. Six sequential checks (exact transpose high, shuffle hurts the sequence and not the histogram, exact inversion above broken inversion) are a different list and are the right citation for “order matters.”
2. **State oracle.** Ten synthetic pieces, **23/23** booleans in `_case_checks`. This says the prototype emits an expected word often enough on those pieces. Several checks are disjunctions. Weakening is not among the required words. Passing is necessary for the prototype and is not a claim about the Lakh MIDI Dataset, about popular music, or about the fifteen song-level metrics.
3. **Reliability.** Same MSD track, more than one MIDI, on a cached slice of 16 songs / 58 files, tar-order limited. ICC near 1 on the “comparable arrangement” stratum comes with \(N = 4\) songs. Report \(N\) every time.
4. **Sensitivity.** Bar scales 1/2/4/8, bin counts, drum modes, melody-versus-all-voices. These measure fragility. They do not retune the 16-bin production histogram.

Perturbations: **396/672** series are strictly monotone, and **39** move the wrong way by more than 0.02. Histogram symmetries rise when added notes make the necklace more even. That is a property of \(r_{\mathrm{rot}}\), not a bug in the residual.

Boundary F1 against verse/chorus labels is an external check. It is classified as something not to optimize. High \(B_g\) is “the group we thought was on has a low score now.”

---

## 12. What Shiny is doing

The app reads tables under `analysis/validation` (copied into `shiny/data`). It teaches occupy versus continuation, the soft active set, the typed transitions, and \(B_{g,t} = C \cdot D\) in the **current** sense. Legacy popularity tabs are still there and are labeled as corpus exploration, not as the state result. The app does not download LMD. `shiny/smoke.R` checks that AAAA after warmup is a repetition story and that a \(T_k\) sequence is not the same story.

---

## 13. Heuristic versus estimated

| Quantity | Status |
| --- | --- |
| 0.70, 0.12, 0.10, horizon 2, persistence 3, gate 0.50, event cut 0.5, “two priors before \(C\)” | Heuristic constants |
| `BROKEN_MAX` 0.45 | Unused heuristic |
| Equal \(1/3\) weights in \(R_s\) and \(P_s\) | Declared recipe, not a fitted loading |
| Pearson / Spearman / Fisher-\(z\) p / BH on the LMD sample | Estimated on that sample. They are not thresholds. |
| ICC | Estimated on the multi-MIDI slice that was actually scored |
| Which group is active on a new file | Produced by the heuristic cuts above |

If a question is “did you learn this threshold,” the answer is no.
