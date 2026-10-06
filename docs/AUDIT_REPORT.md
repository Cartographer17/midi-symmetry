# Audit report — midi-symmetry midterm

This report is a reading of the code on `main` (package **0.8.0**). It does not change mathematical definitions, thresholds, schemas, CLI behavior, or committed validation tables.

| Surface | Version in this tree | This PR |
| --- | --- | --- |
| Extract tables (`songs.csv`, `windows.csv`) | **0.6.0** (`EXTRACT_SCHEMA_VERSION` in `schema.py`) | unchanged |
| Analysis JSON (`midi-symmetry file.mid --json`) | **0.8.0** (`SCHEMA_VERSION`) | unchanged |
| Package | **0.8.0** | unchanged |

Nothing under `src/`, `tests/`, `analysis/`, `shiny/`, `SCHEMA.md`, or `README.md` is edited here. Proposed code edits are listed as future PRs in [`PROPOSED_CHANGES.md`](PROPOSED_CHANGES.md). “Would change numbers” means a later implementation of that proposal, not this diff.

How to read each item:

- **What is wrong or unclear now** — from the current functions, not from a hoped-for design.
- **Problem class** — `software` | `mathematical-definition` | `measurement-validity` | `presentation/documentation`.
- **Code that would change** — file and function. Not changed in this PR.
- **Numerical outputs** — whether scores, labels, or committed tables would move.
- **Test that would show the intended behavior** — proposed only. These tests are not added here, because several of them would fail on today’s code.
- **Verbal** — what the owner should be able to say out loud.

Companion teaching notes: [`MIDTERM_METHODS.md`](MIDTERM_METHODS.md), [`ALGORITHM_MAP.md`](ALGORITHM_MAP.md), [`MIDTERM_QUESTIONS.md`](MIDTERM_QUESTIONS.md).

---

## 1. Coherence of \(S_t = (S_{\mathrm{occupy}}, S_{\mathrm{continuation}})\)

**Problem class:** mathematical-definition, with a software split that makes the definition hard to point at.

### What the active state actually is

The prototype the Shiny app and the “23/23” table use is `analyze_state_series` in `symmetry_state.py`. For activation, the five-group vector matches the intended split:

| Block | Groups | Function | What the number is |
| --- | --- | --- | --- |
| Occupy | `rotation`, `reflection` | `_occupy_map` | Within-window beat-class necklace. \(S = 1 - r\), where \(r\) is `circular_rotation_break` / `circular_reflection_break` on a 16-bin histogram (`_window_occupy`). |
| Continuation | `repetition`, `transposition`, `inversion` | `_cont_map` | How window \(t\) continues window \(t-1\) (`_continuation`). Repetition is chroma cosine. Transposition and inversion are gated (`_gated`). |

`STATE_GROUPS` is exactly those five names. `active_groups` is continuation actives, then occupy actives (`dict.fromkeys(tr_act + occ_act)`). `dominant_g` is the continuation winner if any continuation group clears `ACTIVE_MIN`, otherwise the occupy winner.

**Current classifier (use this name in the talk):** `symmetry_state._transition_type`, then the occupy override inside `_build_transitions`. Output field: `transition_type`. Vocabulary: `preservation`, `weakening`, `breaking`, `transform`, `new_established`, `unestablished`. Shiny reads these strings (`shiny/smoke.R` asserts `preservation`). The committed counts in `analysis/validation/VALIDATION_FINDINGS.md` (breaking=7, new_established=32, preservation=58, transform=5, unestablished=2) come from this classifier via `validation/state_prototype.py`.

**Legacy classifier (do not present as the same object):** `states.label_step` and `states.label_windows`, fed by `transform_breaking.evaluate_transform_breaking`. Vocabulary: `preserved`, `weakened`, `broken`, `transformed`, `new_established`, `unestablished`. Wired from `validation/redesign.transform_breaking_tables`. The earlier findings section “Heuristic labels” (dominant counts broken=9, preserved=9, transformed=42, weakened=12) is this system. The report already calls those labels display-only and says they over-call `transformed`.

The words look alike and are not predicates of the same \((C, D)\).

### Where the two systems contradict

1. **Same letter \(B_{g,t}\), two formulas.** See §1.1 below.
2. **Same group name, different geometry.**
   - Current `rotation` / `reflection`: symmetry of one window’s beat-class histogram with itself.
   - Legacy `rotation` / `reflection`: a transform fitted on the rhythm histograms of windows \(t-2\) and \(t-1\), then applied to predict window \(t\) (`transform_breaking._group_step`, axis `"rhythm"`).
   - Current `transposition` / `inversion`: ordered top-voice pitch classes (`align_melodic_transform`), with a chroma-histogram cosine allowed to win if it scores higher (`_continuation`). Identity transposition (\(k=0\)) is zeroed.
   - Legacy `transposition` / `inversion`: cosine of a rotated or reflected **chroma histogram** (`_group_step`, axis `"pitch"`). No ordered melody, no exact-match confidence.
3. **The state row is larger than \(S_t\).** These columns are computed and then ignored by `_occupy_map` / `_cont_map`: `S_ioi_palindrome`, `S_pc_transposition_distribution`, `S_pc_inversion_distribution`, `S_rhythm_repeat`, `S_rotation_step`, `S_reflection_step`, `melody_k0_score`. A reader who treats every `S_*` column as a coordinate of \(S_t\) will mix song-level ideas (IOI palindrome, distributional pitch class) into the active state.
4. **`S_transposition` / `S_inversion` are not the numbers that vote.** `_continuation` stores the raw fit. `_cont_map` votes with `_gated(...)`. On an empty window the raw inversion score is 1.0 (`align_melodic_transform` returns score 1.0 when \(n \le 1\)) and the gated confidence is 0, so inversion is not active. The column and the vote disagree.
5. **The module docstring and `_transition_type` disagree.** The docstring says `new_established` is none→g and `breaking` is g→none with no strong replacement. The function also returns `new_established` when a group is **added** while others remain (`gained and not dropped`), and `breaking` when a group is **lost** while others remain (`dropped and not gained`). Those branches run before the shared-set preservation check. Losing reflection while rotation stays active is labeled `breaking`, not preservation of rotation.
6. **Weakening inspects one group, and only while the set is unchanged.** On a shared active set, the drop is `prior_scores[shared[0]] - current_scores[shared[0]]`. Actives are sorted by score, so `shared[0]` is the highest-scoring **current** member, not the member that fell the most. A runner-up can drop by more than 0.12 and the type stays `preservation`, as long as that runner-up is still ≥ 0.70. If the runner-up instead falls **below** 0.70, it leaves the set, the shared-set branch never runs, and item 5 labels the step `breaking`. Weakening is not “any group got quieter.”
7. **Transform pairs names, it does not match a musical arrow.** `from_g` is `dropped[0]`, `to_g` is `gained[0]`, each in score order. Two simultaneous changes become one pair.
8. **Occupy override is partial.** After continuation is labeled, occupy can replace that label only in two cases (`_build_transitions`):
   - occupy type is `transform` and continuation is `preservation`, `unestablished`, or `breaking`;
   - continuation is `preservation` or `unestablished` and occupy is `transform`, `breaking`, or `new_established`.
   Occupy `preservation` does **not** override continuation `unestablished`. Occupy `weakening` never overrides. Continuation `weakening` and continuation `transform` are sticky except when occupy itself is `transform`.
9. **Dominant group and transition type can name different stories.** On a silence window inside a longer piece (local probe, not a committed table): notes only in windows 0 and 3 of \(K=4\). Windows 1 and 2 have `n_notes=0`, `S_rotation = S_reflection = 1`, `active_groups = "rotation,reflection"`, `dominant_g = rotation`, `ambiguous = True`, and `transition_type = unestablished`. The state row says a symmetry is active. The transition row says nothing is established. Cause: continuation sets are empty (`unestablished`), occupy sets are unchanged (`preservation`), and preservation is not in the override list.

### 1.1 Two products called \(B_{g,t} = C \cdot D\)

**Current product** (the one stored on state rows as `C_g`, `D_g`, `B_g`, and copied onto transitions):

\[
C_{g,t} = s_g(t-1),\qquad D_{g,t} = 1 - s_g(t),\qquad B_{g,t} = \mathrm{clamp}_{[0,1]}(C_{g,t} D_{g,t})
\]

with \(C_{g,0} = 0\). Here \(s_g\) is the **activation** score (`_score_map`: gated for transposition and inversion). This is the loop at the end of `analyze_state_series`. It does not fit a transform and then predict the next window.

**Legacy product** (`transform_breaking._group_step`): \(C\) is how well a necklace transform maps window \(t-2\) onto \(t-1\) (or the window’s self-symmetry if there is no \(t-2\)). The prediction is that transform applied to window \(t-1\). \(D\) is `predicted_distance` (1 − cosine) between window \(t\) and that prediction. Repetition is special: the prediction is the previous window itself, and \(C\) is the cosine of the two priors (or 1.0 if there is only one prior).

**Production scalar** (Part 1, still the CLI / extract baseline): `contextual.contextual_breaking`. \(C_t\) is the mean cosine of prior windows to their mean, and it is 0 until two live priors exist (`MIN_PRIORS_FOR_CONFIDENCE = 2`). \(D_t = 1 - \cos(W_t, \widehat W_t)\) with \(\widehat W_t\) the mean of priors. \(B_t = C_t D_t\). Window rows average the rhythm-histogram series and the chroma series (`windows.build_windows`). This is not per group.

Saying “\(B = C \cdot D\)” without naming which \(C\) and which \(D\) is three different claims.

### What code would change

| Goal | File | Function |
| --- | --- | --- |
| Make one classifier canonical in code, not only in prose | `symmetry_state.py` | `_transition_type`, `_build_transitions` |
| Stop the legacy path from looking like the same API | `states.py` | `label_step`, `label_windows` |
| Stop the legacy path from using the same group names for a different geometry | `transform_breaking.py` | `_group_step`, `evaluate_transform_breaking` |
| Keep diagnostic scores out of the active vector | `symmetry_state.py` | `_occupy_map`, `_cont_map`, the row builder in `analyze_state_series` |

A safe first step is comments plus a test that the two vocabularies are different objects. Deleting or rewiring `label_windows` changes `validation/redesign.py` outputs if `midi-symmetry validate` is re-run. That needs approval (`PROPOSED_CHANGES.md`).

### Would numbers change?

- Documenting the split: no.
- Editing `_transition_type` so that “lost one of two actives” is not `breaking`, or so that occupy preservation overrides continuation silence: **yes**, `transition_type` on synthetic and real timelines would change. The committed 23/23 table is defined on today’s labels.
- Editing either \(B\) formula: **yes**, `B_g` changes. The two formulas should not be “averaged” into one number.

### Test that would show the intended behavior

Proposed, not added:

- `test_current_and_legacy_labels_are_different_predicates` — on one AAAB fixture, collect `symmetry_state` `transition_type` and `states.label_windows` `dominant`. Assert the writeup names both, and do not assert they are equal.
- `test_losing_one_of_two_actives_matches_the_spoken_definition` — if the spoken rule remains “breaking means g→none and nothing else is active,” this fails today whenever a second group stays above `ACTIVE_MIN`.
- `test_empty_window_transition_matches_active_groups` — today’s probe fails this if the assertion is “active occupy groups imply a preservation or new_established label.”

### Verbal

“There is one classifier I will talk about: `analyze_state_series`. Occupy is rotation and reflection of the bar’s onset necklace. Continuation is repetition, transposition, and inversion from the previous window. Five other `S_*` columns are written down and do not vote. An older labeler in `states.py` uses similar English on a different \(C\) and \(D\), and its transposition is a chroma rotation, not the ordered top-voice \(T_k\). I will not treat those words as the same result. Also, the code’s `breaking` is ‘some previously active name fell below 0.70,’ which includes the case where another group is still active. That is narrower than the docstring’s ‘g goes to none.’”

---

## 2. Threshold audit

**Problem class:** mathematical-definition for the unused and unnamed cuts; presentation/documentation for the ones that are real but unfitted.

All of the named symmetry-state cuts are **heuristics**. The comment above them says “Documented, unfitted.” None is estimated from a labeled corpus. Do not describe them as fitted.

| Name | Value | Meaning in code | Where it is read | Used? | Fitted or heuristic |
| --- | --- | --- | --- | --- | --- |
| `ACTIVE_MIN` | 0.70 | A group is active when its activation score ≥ 0.70 (`_soft_actives`). Also imported by `validation/state_prototype._case_checks` for the rotation-then-reflection check. | `symmetry_state._soft_actives`; `state_prototype.py` | **Yes** | Heuristic |
| `WEAK_DROP` | 0.12 | If the active set is unchanged, the top shared group’s score drop ≥ 0.12 ⇒ `weakening`, else `preservation`. | `_transition_type` | **Yes**, on that one comparison | Heuristic |
| `BROKEN_MAX` | 0.45 | Assigned in `symmetry_state.py`. The only occurrence in that file is the assignment. Not read by `_transition_type`, `_soft_actives`, or \(B\). | nowhere in control flow | **Dead** | Heuristic that was never wired. Breaking is active-set membership at 0.70, not “score ≤ 0.45.” |
| `AMBIGUITY_GAP` | 0.10 | If the leader’s margin over second place is < 0.10 **and** second place ≥ `ACTIVE_MIN - 0.05`, set the ambiguous flag and `competitor_g`. | `_soft_actives` | **Yes**, as one of two ambiguity rules | Heuristic |
| `RECOVERY_HORIZON` | 2 | After a `breaking` row, look 1 and 2 windows ahead for `from_g` inside later `active_groups`. | `_build_transitions` | **Yes** | Heuristic |
| `PERSISTENCE_MIN` | 3 | `regime` is true when the current `dominant_g` continues for ≥ 3 windows and this row was not type-recovered. `regime_change` also requires the type to be `transform`, `new_established`, or `breaking`, and material recovery to be false. | `_build_transitions` | **Yes** | Heuristic |

### Confidence gates and unnamed cuts (also real)

| Cut | Value | Where | What it does |
| --- | --- | --- | --- |
| Exact-match gate inside `_gated` | **0.50**, literal, not a named constant | `_gated`, called only for transposition and inversion | If confidence is `None`, return the score. If confidence ≥ 0.5, return the score. If confidence < 0.5, return score × confidence. Repetition, rotation, and reflection are **not** gated. |
| Competitor floor | `ACTIVE_MIN - 0.05` = **0.65**, not a named constant | `_soft_actives` | A runner-up can be a “competitor” without itself being active. |
| Second ambiguity rule | `len(tr_act) > 1` | row builder in `analyze_state_series` | Two continuation actives force `ambiguous = True` even when the gap is large. This does not consult `AMBIGUITY_GAP`. |
| Legacy `label_step` cuts | 0.05, 0.25, 0.55, 0.20, 0.45, and 0.40 for “other group is alive” | `states.label_step`, `label_windows` | Separate system. The 0.45 here is a live cut for **legacy** `broken` / `transformed`. It is not `BROKEN_MAX`. |
| `MAJOR_EVENT_THRESHOLD` | 0.5 | `events.py` | Contiguous runs of local breaking ≥ 0.5. Part 1 metric 15. README calls it a labeled hypothesis checked on the bundled fixtures. Not part of \(S_t\). |
| `MIN_PRIORS_FOR_CONFIDENCE` | 2 | `contextual.pattern_confidence` | Production \(C_t = 0\) until two live prior windows exist. |
| Lag “mostly repetition” | 0.5 | `state_prototype.periodicity_analysis` | A reporting cut on fraction of lag=1, not an activation threshold. |
| High-generic overlap | empirical 70th percentile of `previous_window_error` inside one run | `state_vs_generic_change` | Not a library constant. |

`tests/test_symmetry_state.py` locks `ACTIVE_MIN == 0.70` and locks `label_step`’s legacy behavior in `tests/test_transform_breaking.py`. Nothing locks `WEAK_DROP`, `BROKEN_MAX`, `AMBIGUITY_GAP`, `RECOVERY_HORIZON`, `PERSISTENCE_MIN`, or the 0.50 gate. The findings markdown repeats the six names, including the dead one, so a reader will assume `BROKEN_MAX` participates.

### What code would change

Centralizing **without changing values** would touch:

- `symmetry_state.py` — the six assignments, `_gated`, `_soft_actives`
- `states.py` — `label_step` literals
- a new module such as `midi_symmetry/thresholds.py` that only holds the current numbers and a table of “who reads this”
- `validation/report.py` — the sentence that lists `BROKEN_MAX` as if it were used (prose only; regenerating `VALIDATION_FINDINGS.md` needs approval)

Wiring `BROKEN_MAX` into `_transition_type`, or changing 0.70 / 0.12 / 0.50, **changes labels**. That is a later, explicit approval. This audit does not invent a use for `BROKEN_MAX`.

### Would numbers change?

- Moving the same floats into one module: **no**, if every call site reads the same value.
- Using `BROKEN_MAX`, deleting it, or “fixing” the 0.65 floor: **yes** for labels; \(B\) moves only if activation scores change.
- A sensitivity sweep that writes a **new** file and does not call `upsert_state_findings`: **no** change to committed numbers. Folding the sweep into `midi-symmetry validate` rewrites `analysis/validation/VALIDATION_FINDINGS.md`. That is a CLI-output change and needs approval.

### Test that would show the intended behavior

- `test_broken_max_is_unreferenced` — AST or source check that `BROKEN_MAX` is not loaded except at its definition. Documents the dead constant instead of pretending it is a breaking rule.
- `test_named_thresholds_match_talk_card` — assert the six values and `_gated`’s 0.50, so a later edit cannot drift silently.
- `test_weakening_fires_when_drop_exceeds_weak_drop` — a hand-built score series passed through `_transition_type` (not an all-or-nothing MIDI fixture). The committed synthetics have `n_weakening = 0` on every case; they do not demonstrate this branch.

### Verbal

“Six names are written at the top of `symmetry_state.py`. Five are used. `BROKEN_MAX = 0.45` is not read. A group turns on at 0.70. If the set of names stays the same, a drop of 0.12 on the loudest shared name is called weakening. Breaking is ‘fell off the 0.70 list,’ not ‘fell through 0.45.’ Transposition and inversion are multiplied by their exact-match rate when that rate is under one half. That one-half is a literal in `_gated`, not one of the six names. None of these cuts was fit to labels. The validation fixtures are so clean that weakening never occurs, so I cannot claim the 0.12 cut has been shown to work.”

---

## 3. Empty and near-empty windows

**Problem class:** measurement-validity. The software is doing what the song-level convention asked; that convention is the wrong activation rule.

### What the code does

Song-level empty axes are **vacuously symmetric**. `rhythm_score` and `pitch_score` return symmetry 1 and breaking 0 when there are no notes (pitch: no non-drum notes). `form_score` returns repetition and palindrome 1 when there are fewer than 2 notes. `analyze_notes([])` therefore reports overall rhythm 1, overall pitch 1, repetition 1, and 0 major events. The README states this on purpose.

`analyze_state_series` returns **no rows** when `len(notes) < 2`. A one-note file is perfect-ish at song level (rotation 0, reflection 1, distributional transposition 0, distributional inversion 1) and absent from the state series.

Inside a piece long enough to analyze, an empty **bucket** is different. `_window_occupy` sets rotation, reflection, IOI palindrome, and both distributional pitch-class scores to **1.0** when `notes` is empty. `_soft_actives` then turns rotation and reflection on, because 1.0 ≥ 0.70. They tie, so the window is `ambiguous` and, if continuation is empty, `dominant_g` is `rotation`. The transition type stays `unestablished` (§1). So silence is scored as perfect occupy symmetry and as an active state, and the transition layer refuses to call it preservation.

Related empty policies that are easy to conflate:

| Situation | Function | Result |
| --- | --- | --- |
| Both cosine inputs have norm 0 | `mathutil.cosine_similarity` | **1.0** |
| Either rhythm/chroma vector has no energy | `symmetry_state._sim` | **0.0** (repetition of silence is 0, not 1) |
| Ordered sequences with \(n \le 1\) | `pitch._align_transform` | score **1.0**, confidence **0.0** |
| That inversion score, gated | `_gated(1.0, 0.0)` | **0.0** (does not activate) |
| No predicted pattern | `contextual.predicted_distance` | \(D = 0\) |
| Silent current window after a live prediction | `predicted_distance` | \(D = 1\) |
| Drum-only notes | `pitch_score` | pitch symmetries **1.0** (no pitched notes). Beat-class scores are real, because drums are in the rhythm histogram. Distributional 1.0 is stored on the state row and does **not** enter `_occupy_map`. |

One note in a window: the 16-bin histogram is a single spike. Reflection through that spike has residual 0, so `S_reflection = 1` and would activate. Rotation’s best non-zero shift has residual 1, so `S_rotation = 0`. IOI palindrome has fewer than two intervals, so its break is 0 and `S_ioi_palindrome = 1`, but IOI is not an active group. This is the necklace math, not evidence that a one-note window is a rhythmic palindrome in the musical sense.

A local three-onset pattern at beats 0, 0.25, and 1 scored about `S_rotation = 0.33`, `S_reflection = 0.67` (under 0.70). Sparse is not automatically active. Silence and one note are the sharp cases.

**Proposal (do not implement in this PR):** keep a symmetry score in \([0,1]\) and store a separate **support** record: `n_notes`, `n_pitched`, histogram energy, alignment length `n`, exact-match confidence. Activation requires the score **and** support. Empty bucket: symmetry may stay at the vacuous 1.0 for the song-level convention, support 0, active set empty. One note: report reflection residual 0 as math, and do not activate reflection on support 1. The threshold on support would be a new definition and needs approval.

### What code would change

- `symmetry_state._window_occupy` — stop using “no notes ⇒ 1” as an activation input, or have `_soft_actives` require support.
- `symmetry_state._soft_actives` / `_cont_map` — the gate.
- `pitch._align_transform` — the \(n \le 1\) score of 1.0 is what makes raw `S_inversion` look perfect; gating already blocks activation. Changing the raw score would change `S_inversion` on short windows even if labels stayed put.
- `windows.window_rhythm_symmetry` and `window_pitch_symmetry` — same vacuous 1.0 for empty buckets on the extract path. Changing them changes `windows.csv` (schema 0.6 columns). **Out of scope** unless a schema version is explicitly bumped. The proposal should be state-layer only.

### Would numbers change?

**Yes** for state `active_groups`, `dominant_g`, `ambiguous`, `transition_type`, and any \(B_g\) that uses the activation score of a vacuous 1.0. Song-level 15 metrics and extract CSVs stay put if `rhythm_score` / `pitch_score` / `window_*_symmetry` are left alone.

### Test that would show the intended behavior

Proposed only, four cases, same `beats_per_bar=4`, \(K=4\) or \(K=8\):

| Case | Construction | Intended assertion |
| --- | --- | --- |
| Silence | Notes in the first and last windows only, empty buckets between | Support 0; active set empty; symmetry column may still show the vacuous 1.0 **if** it is labeled as a score rather than as evidence. Fails today (rotation and reflection activate). |
| One note | A window whose bucket is a single onset | `S_reflection` may be 1.0; reflection is not active. Fails today if that window is analyzed inside a longer file. |
| Sparse | Three onsets, not a necklace | Scores stay in the report; activation only if support and score both clear the (future) rule. Today’s 0.67 reflection does not activate, so this case may already pass a “not active” assertion. |
| Normal | `synth_preservation_aaaa` after warmup | Repetition still active. This guards the proposal against turning the threshold into “never activate.” |

### Verbal

“A symmetry score of 1 means two different things. For an empty file, the 15-metric surface says ‘no evidence of breaking,’ and that is a documented convention. For a silent bar in the middle of a piece, the same 1 is currently allowed to turn rotation and reflection on. A single click is a perfect reflection of a 16-bin necklace, because the mirror can sit on that click, and it is not evidence of a palindromic rhythm. I want the score and the support stored separately. I have not changed that yet, because it would change who is called active.”

---

## 4. Architecture

**Problem class:** software.

### What is wrong

`symmetry_state.py` imports a private helper from the validation package:

```text
from midi_symmetry.validation.predictors import periodicity_lag_detail
```

`periodicity_lag_detail` is research math (best lag by mean cosine among priors, plus error against the previous window). It lives under `validation/` next to synthetic fixtures and report writers. The dependency arrow runs model → validation. Validation then imports the model (`state_prototype` → `analyze_state_series`), so the two packages are coupled.

The same file also calls private functions `_best_rotation`, `_best_reflection`, `_energy`, and `_ready` from `transform_breaking.py`. Those are group actions, not breaking scores. Copies of `_energy` / `_ready` / `_rotate` / `_reflect` also exist in `contextual.py` and `validation/predictors.py`.

Intended direction, matching how the packages already mostly layer:

```text
core (notes, mathutil, pitch, rhythm, form, group actions)
  → model (symmetry_state, transform_breaking, states, contextual, analyze, windows)
    → validation (synthetics, predictors’ evaluation harness, reports)
      → Shiny (reads CSVs and markdown; it does not import Python)
```

Shiny is already downstream: `shiny/smoke.R` loads tables. It should stay that way.

`periodicity_lag` is classified **EXPLORATORY ONLY** in the findings. Having the state row always call it is fine as a stored diagnostic. The import path is the defect, not the existence of the column.

### What code would change (proposal only)

- New `src/midi_symmetry/group_actions.py` (or `transforms.py`): `rotate`, `reflect`, `best_rotation`, `best_reflection`, energy, L1-ready. Move the bodies that are now private in `transform_breaking.py`. Re-export the old private names so call sites behave identically.
- Move `periodicity_lag_detail` (and the small predict helpers it needs) to a core or model module, e.g. `midi_symmetry/predict.py`. Leave `validation/predictors.py` as a wrapper that imports it, so `state_prototype.periodicity_analysis` does not have to be rewritten in the same step.
- `symmetry_state.py` would import group actions and the lag helper from those modules, not from `validation` and not from `_private` names.

Do not replace the residuals with a library. The math is the object under study.

### Would numbers change?

**No**, if the move is a pure relocation checked by equality on the existing synthetic state rows (`S_*`, `conf_*`, `B_*`, `transition_type`, lag columns). Any “cleanup” of ties, identity \(k\), or cosine clipping would change numbers and is not part of this proposal.

### Test that would show the intended behavior

- `test_symmetry_state_does_not_import_validation` — import graph or AST.
- `test_group_actions_match_transform_breaking_helpers` — same `(shift, cosine)` pairs.
- `test_state_rows_unchanged_on_ten_synthetics` — compare to a fixture frozen in the move PR, not by editing `analysis/validation/` in place.

### Verbal

“The state calculator currently reaches into the validation package for the lag diagnostic, and into private functions of the breaking module for rotations. That is an import mistake. The lag number itself is exploratory. I would move the functions without rewriting them, and I would check that every synthetic state row is unchanged before I called the move done.”

---

## 5. `statsutil.py` versus SciPy / statsmodels

**Problem class:** software, with a measurement-validity constraint on p-values.

### What is there now

`statsutil.py` is stdlib only. It is the correlation engine for popularity and for studies A–I, and it is reused inside validation.

| Function | Implementation | Callers |
| --- | --- | --- |
| `pearson_r` | `statistics.correlation` on finite pairs; `None` if \(n<3\) or either side is constant | `popularity.py`, `studies.py`, `validation/{reliability,run,tables,state_prototype,redesign}.py` |
| `spearman_rho` | average ranks for ties, then Pearson | same, except `run.py` (Pearson only) |
| `fisher_z_pvalue` | two-sided normal tail of Fisher \(z\), \(n \ge 4\), \(|r|\) clipped to 0.999999 | `popularity.py`, `studies.py` |
| `ols_slope` | slope \(= r\, s_y/s_x\), intercept from means, \(r^2 = r^2\). No standard error | `popularity.py`, `studies.py` |
| `partial_correlation` | Pearson formula \(r_{xy\cdot z}\) | `popularity.py` |
| `bonferroni` | \(p \times m\), clipped to 1, `None` preserved | `popularity.py` |
| `benjamini_hochberg` | step-up BH as implemented in that function | `popularity.py`, `studies.py` |

There is no SciPy or statsmodels dependency (`pyproject.toml`: runtime `mido`; extra `analysis` is matplotlib and numpy).

### What is wrong or unclear

Nothing here is “broken” in the sense of a wrong import. The risk is a silent swap. SciPy’s `pearsonr` p-value is a *t* tail, not Fisher \(z\). Replacing `fisher_z_pvalue` with `pearsonr`’s p-value would move every FDR call in `analysis/popularity/` and `analysis/studies/`. Those committed tables are part of the result the talk may be asked about. The OLS helper has no p-value; statsmodels would add columns the CSV schema does not have.

### Proposal: equivalence tests before any swap

A later PR may add an optional extra (`scipy`, `statsmodels`) and tests only. It must not change `statsutil.py`’s return values.

| Ours | Compare to | Pass rule |
| --- | --- | --- |
| `pearson_r` | `scipy.stats.pearsonr` **statistic only** | absolute difference under \(10^{-12}\) on the fixtures in `tests/test_statsutil.py`, plus a tie-free and a with-NaN pair |
| `spearman_rho` | `scipy.stats.spearmanr` statistic, default tie handling | same |
| `fisher_z_pvalue` | a local Fisher-\(z\) implementation, **not** `pearsonr.pvalue` | same formula; document the numerical gap versus the *t* p-value on one row so the gap is visible |
| `ols_slope` | `numpy.polyfit` degree 1, or statsmodels OLS with the default non-robust covariance **ignored** | intercept, slope, \(r^2\) only |
| `partial_correlation` | the same three-Pearson formula in numpy | not a different definition (no rank-partial, no regression residual variant) |
| `benjamini_hochberg` | `statsmodels.stats.multitest.multipletests(..., method="fdr_bh")` | equal on the test vector including a `None` |
| `bonferroni` | `multipletests(..., method="bonferroni")` | equal |

If any cell fails, the swap does not happen. A swap that changes published p-values is **NEED APPROVAL** and would rewrite committed correlation tables. This audit does not do that.

### Would numbers change?

Equivalence tests: **no**. Replacing the helpers: **yes** for p-values and FDR, possibly for BH edge cases, even when \(r\) matches.

### Test that would show the intended behavior

`tests/test_statsutil_equivalence.py`, skipped when SciPy is not installed, so the default `pytest` job stays stdlib. The existing `tests/test_statsutil.py` stays the spec for the stdlib functions.

### Verbal

“Correlations are a small stdlib module, not SciPy. Pearson’s \(r\) should match SciPy’s \(r\). The p-value is Fisher \(z\), and SciPy’s p-value is a different test. I will not swap them to ‘use a real library’ without an equivalence table, because the popularity writeup’s FDR numbers come from this function.”

---

## 6. Presentation-proof transform outline

**Problem class:** presentation/documentation. The code already distinguishes several of these; the names do not.

Teach these as different maps. Full narrative: [`MIDTERM_METHODS.md`](MIDTERM_METHODS.md). Lookup: [`ALGORITHM_MAP.md`](ALGORITHM_MAP.md).

| Symbol | Object | Domain | Identity | Implementation |
| --- | --- | --- | --- | --- |
| \(T_k\) distributional | Rotate a histogram | 12 pitch classes, or 16 beat classes | \(k=0\) is excluded inside `circular_rotation_break` (search starts at shift 1) | `mathutil.circular_rotation_break`. Pitch wrapper: `pitch.pitch_transposition_break`. Rhythm wrapper: `rhythm.beat_class_rotation_break`. |
| \(I_a\) distributional | Reflect a histogram, \(I_a(p)=(a-p)\bmod n\) | same | every axis \(a\) is tried, including the one that fixes a single spike | `mathutil.circular_reflection_break` |
| Cyclic rhythm rotation / reflection | The same two residuals on the **beat-class** necklace | 16 bins of one bar, bar length = `beats_per_bar` | rotation skips shift 0 | `rhythm.py` plus `_window_occupy` |
| Repetition | Not a pitch-class group element. Continuation: cosine of L1-normalized chroma. Song-level: max of half-vs-half, ABA, and best positive lag | form windows or consecutive state windows | “do the same material again” | `symmetry_state._continuation` (`S_repetition`); `form.repetition_similarity`, `ternary_similarity`, `best_lag_similarity` |
| Ordered melodic \(T_k\) / \(I_a\) | \(y_i \approx x_i+k\) or \(y_i \approx a-x_i\) on the **top-voice** pitch-class sequence | \(\mathbb{Z}_{12}\), order kept | Song-level search (`_best_self_alignment`) discards \(k=0\) after scoring it. Window continuation (`_continuation`) keeps the winning \(k\), and if that winner is 0 the transposition **score is set to 0** rather than falling through to the next-best \(k\). Those are not the same rule. | `pitch.align_melodic_transform` → `_align_transform`. Score \(1 - \bar d / 6\), confidence = fraction of exact pitch classes. |
| Distributional aliases | Old Part 1 names | histogram | — | `pitch_transpositional_symmetry` **is** `pitch_class_transposition_distribution_similarity`. `pitch_inversion_symmetry` **is** `pitch_class_inversion_distribution_similarity`. Schema 0.8. They are not `melodic_transposition_symmetry` / `melodic_inversion_symmetry`. |
| Sequential names | Ordered top voice | sequence | not in \(R_s\) or \(P_s\) (`weights.py`) | `melodic_transform_score` |
| Between-window cosine rotation | Best shift of one histogram onto the next, similarity = cosine, not L1 | rhythm or chroma, length 12 or 16 | `_best_rotation` starts at shift 1 | `transform_breaking._best_rotation`. Stored as `S_rotation_step` / chroma candidate for transposition. **Does not vote** as occupy-rotation. |

Code still says `melody_contour` and `source_transposition == "melody"`. In the talk, say **top-voice contour**: highest MIDI pitch at each onset quantized to 1/32 beat (`notes.melody_contour`). Inner voices are only in the pitch-class histogram.

### What code would change

A later docs-only pass can add `docs/TRANSFORMS.md` by lifting this table. Renaming `melody_contour` is an API change (**NEED APPROVAL**). Docstrings and README wording are safe.

### Would numbers change?

Documentation: **no**. Renaming the function: **no** numerically, but it is an API edit and stays out of the safe list until callers are listed.

### Test that would show the intended behavior

Already present, and worth pointing at rather than replacing: `tests/test_pitch_sequence.py` and `validation/redesign.pitch_sequence_checks` (exact sequence high, shuffle stays high on the distributional alias and drops on the sequential score). A future talk-test can assert `pitch_transpositional_symmetry == pitch_class_transposition_distribution_similarity` on `analyze_notes` output. That equality is already the schema contract.

### Verbal

“\(T_k\) is ‘add \(k\) mod 12.’ I use it in two places: spinning a histogram, and walking an ordered top line. The histogram spin does not care about order, so a shuffled line can still look transposed. The ordered one dies when you shuffle. \(k=0\) is a repeat, not a transposition. Reflection \(I_a(p)=a-p\) is the same story: histogram versus ordered line. Rhythmic rotation is the histogram spin on 16 bins of the bar, not a pitch transposition.”

---

## 7. Validity: keep the failures visible

**Problem class:** measurement-validity and presentation/documentation.

### What is wrong or unclear

The pipeline is honest in `VALIDATION_FINDINGS.md` and easy to mis-quote. The number people will remember is **23/23**. That number is `validation/state_prototype._case_checks`: 23 booleans on 10 synthetic builders, all `passed` when this tree’s `run_state_synthetics()` is executed (confirmed locally for this audit; the committed writeup records the same fraction). It is not a validation of music.

What those 23 checks actually require (so the talk cannot inflate them):

| Fixture | Checks beyond the universal one |
| --- | --- |
| `preservation_aaaa` | after window index ≥ 2, at least half the rows are `preservation`; the word `repetition` appears in `current_actives` |
| `break_aaab` | some row is `breaking` **or** `transform` |
| `new_irregular_then_aaaa` | some `new_established` |
| `transform_sequence` | the word `transposition` appears somewhere; at least two distinct types |
| `transform_then_repeat` | some `transform` **or** `new_established` |
| `invert_sequence` | the word `inversion` appears somewhere |
| `rotation_to_reflection` | some early window has `S_rotation ≥ 0.70` and some late window has `S_reflection ≥ 0.70` (not “the transition type is transform”) |
| `transient_break` | material recovery **or** `temporary_break` **or** any `preservation` |
| `permanent_regime` | some `regime_change` **or** any `breaking`; and breaking rows are not all `material_recovered` (vacuously true if there is no breaking) |
| `ambiguous_multi` | some later window has `n_active ≠ 1` **or** `ambiguous` |
| every fixture | `no_forced_label_when_weak`: if every `conf_*` is < 0.4, `dominant_g` is `none` |

`n_weakening` is 0 on all ten committed summary rows. The weakening branch is untested by this oracle. Several checks pass on an **or**. `transient_break` can pass because preservation exists, which preservation fixtures also have.

### Failures that stay on the slide

Do not delete these from the spoken account. They are already in `analysis/validation/VALIDATION_FINDINGS.md`.

1. **Synthetic ordering 17/18.** The failed check is `event_max_gt_irregular_ctx`: `contextual_breaking_max` on `regular_then_break` is 0.551, on `irregular` is 0.580. The irregular piece’s max contextual \(B\) is higher. That matches the definition (no established pattern ⇒ \(C\) stays small, but the irregular case still outscored the “break” case on the max). It is a validity miss for the sentence “contextual \(B\) peaks when a groove breaks,” and it is reported as such.
2. **Perturbations are not monotone.** Strictly monotonic source × perturbation × metric series: **396/672**. Series whose net change goes the wrong way by more than 0.02: **39**. Adding or changing pitches often **raises** `pitch_transpositional_symmetry` (a histogram can become more necklace-like). Contextual \(B\) falling after an edit is expected when \(C\) was the thing that fell.
3. **Targeted destruction 5/5, with accidental rises.** Destroying reflection raised distributional transposition by about 0.111 on that fixture. Recorded, not cleaned up.
4. **\(R_s\) tracks the IOI palindrome.** Pearson about **0.907** with `ioi_palindrome_symmetry`, and about **0.537** with the mean of rotation and reflection only. \(R_s\) is an equal-weight mean of three parts and behaves like an IOI score.
5. **Multi-MIDI reliability is arrangement-sensitive.** On the cached L-prefix slice (16 songs, 58 MIDIs, not a sample of LMD): rotational ICC about 0.25, \(P_s\) about 0.33. `comparable_arrangement` reaches ICC near 1 with **4 songs / 4 pairs**. That stratum is not a song-trait result.
6. **Legacy labels over-call `transformed`** (42 of the display-only dominant labels on that 8-window mix).
7. **`periodicity_lag` is usually lag 1.** The committed pitch, \(K=8\) table: AAAA fraction lag=1 is 1.0; ABAB mode lag is 2 with extra-versus-previous about 0.228. The findings class this predictor as exploratory.
8. **Section-boundary F1 is not the objective.** Classified DROP / COMPAT ONLY. Do not quote a boundary F1 as success.
9. **Empty-window activation** (§3) is a further validity hole the committed 23 checks do not cover. The fixtures are full of notes.

### Separate the categories

When this is presented, keep four piles separate. They answer different questions.

| Pile | Question | Where it lives now | What a pass means |
| --- | --- | --- | --- |
| Construct checks | Does this named score move when the named musical object moves? | `synthetic.ordering_checks` (17/18), `redesign.pitch_sequence_checks` (6 sequential checks) | One inequality on one fixture |
| State oracle | Does the prototype emit the expected **word** on a toy piece? | `state_prototype._case_checks` (23/23) | Often an `or` of words |
| Reliability | Do two MIDIs of one track agree more than two tracks? | ICC tables, every stratum’s \(N\) | Not “the metric is true” |
| Sensitivity | Do bin count, window scale, drums, and polyphony move the number? | `validation/sensitivity.py` | Production still uses 16 bins and form’s \(K\); the sweep does not retune them |

**Threshold-sensitivity proposal (do not run it into the committed report in this PR):** for each of `ACTIVE_MIN`, `WEAK_DROP`, the 0.50 gate, `AMBIGUITY_GAP`, `RECOVERY_HORIZON`, and `PERSISTENCE_MIN`, rerun the 10 state synthetics on a small grid around the current value. Write a new CSV. Do not edit `BROKEN_MAX` into the classifier during the sweep; a column “`BROKEN_MAX` unused” is the honest row. Do not overwrite `VALIDATION_FINDINGS.md`. The question is which labels flip, not which setting maximizes 23/23.

### What code would change

- `validation/state_prototype.py` — only if oracles are tightened. That can turn 23/23 into a failure. **NEED APPROVAL**, and it must not be done by weakening checks until they pass.
- `validation/sensitivity.py` or a new `validation/threshold_sweep.py` — new artifact.
- `validation/report.py` — section headings that keep the four piles apart. Regenerating the committed markdown needs approval even when scores are identical, because the file is a result.

### Would numbers change?

A new sweep file: **no** committed numbers. Tightening oracles: the pass count can change; the scores change only if someone also retunes thresholds. This PR does neither.

### Test that would show the intended behavior

- Keep `test_synthetic_check_table_records_failures` as the pattern: a failed ordering is data, not an exception (`ordering_checks` already says a failed check is a validity finding).
- Proposed: `test_state_oracle_does_not_claim_weakening` — assert the ten summaries can be read, and do not assert `n_weakening > 0`. Prevents a future edit from “fixing” the talk by requiring a type the fixtures never produce.
- Proposed sweep test: on the frozen grid, `ACTIVE_MIN=0.70` reproduces today’s types for `preservation_aaaa`. Neighboring values are recorded, not asserted to be equal.

### Verbal

“23/23 means twenty-three booleans on ten short, grid-aligned synthetics all returned true. Several of those booleans are ors. Weakening is never one of the types those pieces produce. Separately, one of eighteen song-level orderings fails: an irregular piece outscores a groove-then-break on max contextual \(B\). Perturbations are monotone in 396 of 672 series. I am not going to say the measurement is validated on music.”

---

## 8. Input assumptions

**Problem class:** presentation/documentation, plus measurement-validity where the assumption is easy to miss.

These are facts about `notes.parse_midi`, `rhythm.beat_class_histogram`, `form.chroma_windows`, and `form.notes_by_onset_window`. Later docs should say **top-voice contour** wherever the code says melody and the quantity is `melody_contour`. This PR does that in `docs/` only.

| Assumption | What the code actually does | If you need a different thing |
| --- | --- | --- |
| Top voice | `melody_contour`: among non-drum notes, the highest pitch at each onset quantized by `round(onset * 32) / 32` (default). That sequence, mod 12, is the ordered \(T\)/\(I\) input. | Inner voices never enter `align_melodic_transform`. They do enter the duration×velocity pitch-class histogram. |
| Drums | Channel 9. Counted in beat-class histograms and IOI. Skipped in `pitch_class_histogram` and in the contour. In `chroma_windows`, drums are skipped while any pitched overlap exists; if **every** chroma window is empty, the function returns a **1-dimensional** onset-energy vector instead of 12-D chroma. | A drum-only file changes the shape of “chroma.” State continuation then cosines those 1-D vectors. |
| 16 bins | `BEAT_CLASS_BINS = 16`. Index `int((onset % bar) / bar * 16)` — truncation, not nearest bin. In 4/4 each bin is a sixteenth. In 3/4 the bar is still cut into 16 equal parts, not into sixteenth notes. | `validation/constants.QUANTIZATION_BINS` tries 8, 12, 16, 24, 32 in the sensitivity sweep. Production does not switch. |
| Equal-time windows | State: \(K\) equal cuts of `[min onset, max offset]`, default \(K=8\) (`analyze_state_series`). Notes are bucketed by **onset**. Chroma uses **overlap** of the note interval with the window. Form metrics 5–6 use a **different** \(K \in \{4,6,8,9,12\}\) from `choose_window_count`. | State windows are not the form windows, and neither is bar-aligned or phrase-aligned. A long final note stretches the grid. |
| `beats_per_bar` | `numerator * 4 / denominator`. Default 4. `parse_midi` overwrites the time signature on every `time_signature` message and keeps the **last** one in the merged track. Tempo is the **first** `set_tempo` only. | Mid-piece meter changes are not applied bar by bar. One scalar folds every onset. |
| Polyphony | Histograms keep all non-drum notes (pitch) or all notes (rhythm). Contour keeps one pitch per quantized onset. | “Melody” in the README limitation list is this heuristic. |
| Vacuous empty | Covered in §3. | Support vs score is proposed, not implemented. |

### What code would change

README and module docstrings: wording only (safe). `parse_midi` meter tracking, bin count, or contour rule: **NEED APPROVAL**, numbers move. The chroma drum fallback in `form.chroma_windows` is a behavior change if altered; it can also change vector length and therefore cosine. Leave it until a proposal says which files are drum-only.

### Would numbers change?

Wording: **no**. Any of the parsers or bin counts: **yes**.

### Test that would show the intended behavior

- Proposed docs test is unnecessary. Proposed behavior tests, later: two time signatures in one MIDI yield a single `beats_per_bar` equal to the last signature (locks the current assumption so a “fix” is visible); a pitched-plus-drum file’s contour equals the contour of the pitched notes alone.

### Verbal

“I take the highest note at each onset as the line I transpose, and I call that a top voice, not a transcribed melody. Drums are rhythm only. The bar is sixteen bins, cut by truncation. Windows are equal slices of the whole span, and the state uses eight of them by default, which is not always the \(K\) of the form score. If the MIDI changes meter, I still fold every onset with one bar length, the last time signature in the file.”

---

## 9. CI proposal

**Problem class:** software. There is no `.github/workflows` directory. Tests are `pytest` (`pyproject.toml` `testpaths = ["tests"]`, `pythonpath = ["src"]`). Shiny has `shiny/smoke.R` (loads tables, checks state columns and that AAAA repetition and sequence transposition differ after warmup). It needs R and the packages in `shiny/install.R`.

### Proposal (not added in this PR)

One workflow, two jobs, no formatter gate:

1. **pytest** on push and pull request: Python 3.12, `pip install -e ".[dev]"`, `pytest`. This is the required job.
2. **shiny smoke**, only if Rscript is installed: `Rscript shiny/install.R` then `Rscript shiny/smoke.R`. If the runner has no R, skip the job rather than failing the Python job. Do not add black, ruff, or isort as required checks in that first workflow.

No large reformat. A formatter PR would touch every module and make the math diffs unreadable. Keep it out.

### Would numbers change?

**No.**

### Test that would show the intended behavior

The workflow’s green `pytest` is the test. Locally, `pytest` is the same command the job would run.

### Verbal

“CI should run the test suite we already have. An optional R smoke checks that the app’s tables still contain the state columns. I am not reformatting the research code to satisfy a linter.”

---

## Cross-cutting: what this PR refuses to do

- No edit to `ACTIVE_MIN`, `WEAK_DROP`, `BROKEN_MAX`, `AMBIGUITY_GAP`, `RECOVERY_HORIZON`, `PERSISTENCE_MIN`, `_gated`’s 0.50, `MAJOR_EVENT_THRESHOLD`, or `MIN_PRIORS_FOR_CONFIDENCE`.
- No edit to extract schema 0.6 or analysis schema 0.8.
- No regeneration of `analysis/validation/`.
- No SciPy swap, no deletion of `label_windows`, no change to empty-window scores.

The ordered follow-up list is [`PROPOSED_CHANGES.md`](PROPOSED_CHANGES.md).
