# Proposed sequence of small changes

Audit: [`AUDIT_REPORT.md`](AUDIT_REPORT.md). This file is the reviewable queue. **None of these steps is done in the midterm-docs PR** except step 0.

Rules for every later PR:

- One idea, small enough to read in a sitting.
- Say in the PR body whether numbers, labels, or schemas move.
- Do not regenerate `analysis/validation/` unless the PR is explicitly a revalidation and the owner has approved it.
- Extract schema stays **0.6.0** and analysis JSON stays **0.8.0** until a PR says it is bumping them. No step below is allowed to bump them silently.
- Do not replace `mathutil` residuals, `align_melodic_transform`, or `statsutil` with a library in the same PR that moves files.

Labels: **safe** = docs, tests, or a move that is required to leave scores and labels identical. **NEED APPROVAL** = active groups, transition labels, \(B\), song-level scores, CLI output, or a schema can change.

---

## 0. Audit and midterm notes — **safe** (this PR)

Add `docs/AUDIT_REPORT.md`, this file, `docs/MIDTERM_METHODS.md`, `docs/ALGORITHM_MAP.md`, `docs/MIDTERM_QUESTIONS.md`.

- Numbers / labels / schemas: unchanged.
- Test: existing `pytest`. No new behavioral test, because the proposed empty-window tests would fail on purpose.

---

## 1. Lock the current contract in tests — **safe**

Add tests that **describe today’s behavior**, with comments that say “current, not the scientific target.”

- `ACTIVE_MIN`, `WEAK_DROP`, `AMBIGUITY_GAP`, `RECOVERY_HORIZON`, `PERSISTENCE_MIN` equal the values in the audit table. `BROKEN_MAX` equals 0.45 **and** is unread (step 2’s assertion can live here).
- `_gated(0.73, 0.25) == 0.73 * 0.25` and `_gated(0.73, 0.5) == 0.73`.
- On the ten `STATE_CASES`, `transition_type` strings stay in the current vocabulary.
- A one-line comment points at the empty-window disagreement so nobody “fixes” it inside this PR.

Files: `tests/test_symmetry_state.py` only.

- Numbers: unchanged.
- Why first: later diffs become visible.

---

## 2. Record that `BROKEN_MAX` is dead — **safe**

Test-only (can be the same PR as step 1): fail if `symmetry_state.py` loads `BROKEN_MAX` anywhere except the assignment.

Do **not** delete the constant and do **not** pass it into `_transition_type`. Deleting a name the findings markdown lists, or starting to use it, is a definition change (**NEED APPROVAL**, and it is not scheduled below until the owner picks a meaning).

- Numbers: unchanged.

---

## 3. Relocate group actions without rewriting them — **safe if equality holds**

New `src/midi_symmetry/group_actions.py` with the current bodies of `transform_breaking._rotate`, `_reflect`, `_best_rotation`, `_best_reflection`, `_energy`, `_ready`.

`transform_breaking.py` imports those and keeps the old private names as aliases, so `symmetry_state.py` can switch imports in the same PR or the next one.

Forbidden in this PR: changing the shift loop (it starts at 1), the cosine, or the L1 clip.

Test: on a fixed list of histograms, `(shift, similarity)` matches the pre-move function. On the ten synthetics, state rows and `evaluate_transform_breaking` rows match a snapshot taken at the start of the PR.

- Numbers: unchanged if that test passes. If it fails, revert; do not retune.
- Rollback: this is the PR that makes step 4 a small import edit.

---

## 4. Point `symmetry_state` off `validation.predictors` — **safe if equality holds**

Move `periodicity_lag_detail` and the helpers it calls (`predict_periodicity_lag`’s lag choice, energy/ready) to `midi_symmetry/predict.py` or next to group actions. `validation/predictors.py` re-exports them so `state_prototype.periodicity_analysis` stays put.

`symmetry_state.analyze_state_series` imports the new module. AST test: `symmetry_state.py` does not import `midi_symmetry.validation`.

Equality test: lag columns and `transition_type` on the ten synthetics unchanged.

- Numbers: unchanged if equality passes.
- Do not “improve” lag while moving it. Lag remains exploratory.

---

## 5. Name the unnamed cuts, same floats — **safe**

Add `midi_symmetry/thresholds.py` that **re-exports** the current values:

| Name | Value | Note in the module docstring |
| --- | --- | --- |
| `ACTIVE_MIN` | 0.70 | used |
| `WEAK_DROP` | 0.12 | used |
| `BROKEN_MAX` | 0.45 | **unread** |
| `AMBIGUITY_GAP` | 0.10 | used |
| `RECOVERY_HORIZON` | 2 | used |
| `PERSISTENCE_MIN` | 3 | used |
| `CONFIDENCE_GATE` | 0.50 | today’s literal in `_gated` |
| `AMBIGUITY_FLOOR` | 0.65 | today’s `ACTIVE_MIN - 0.05` |
| legacy `label_step` cuts | 0.05, 0.25, 0.20, 0.40, 0.45, 0.55 | used only by `states.label_step` |

`symmetry_state.py` and `states.py` read these names. A test asserts each float.

- Numbers: unchanged.
- This is not a license to wire `BROKEN_MAX`.

---

## 6. Wording: melody → top-voice contour — **safe**

README, `SCHEMA.md` prose (not the version numbers), and docstrings of `notes.melody_contour`, `pitch.pitch_class_sequence`, `pitch.align_melodic_transform`.

Say “top-voice contour (highest pitch at each quantized onset).” Do not rename the function. Do not rename the JSON field `source_transposition` value `"melody"`.

- Numbers / CLI keys / schemas: unchanged.

---

## 7. CI: pytest, optional Shiny smoke — **safe**

Add `.github/workflows/tests.yml`:

- Required job: Python 3.12, `pip install -e ".[dev]"`, `pytest`.
- Optional job: `Rscript shiny/smoke.R` when R is present; skip, don’t fail the Python job, when it is not.
- No black, ruff, or isort.

- Numbers: unchanged.

---

## 8. Stdlib vs SciPy equivalence tests — **safe**

`tests/test_statsutil_equivalence.py`, skipped without SciPy/statsmodels. Spec is the table in audit §5. Do not edit `statsutil.py`. Do not add the libraries to the default `dev` extra if that would force them into CI; keep them optional.

- Numbers: unchanged.
- A later swap that changes Fisher-\(z\) p-values or FDR is **NEED APPROVAL** and is not given a step number until the equivalence file is green and the owner accepts new popularity tables.

---

## 9. Threshold-sensitivity sweep as a new artifact — **safe only if it stays off the committed report**

New script or `python -m` entry that reruns the ten state synthetics across a grid of `ACTIVE_MIN`, `WEAK_DROP`, `CONFIDENCE_GATE`, `AMBIGUITY_GAP`, `RECOVERY_HORIZON`, `PERSISTENCE_MIN`. One row notes that `BROKEN_MAX` is not a parameter of the classifier.

Write `analysis/validation/threshold_sweep.csv` **only if** the owner wants that path committed. Default for the first version: write under a local `--out` and gitignore nothing new until the file is reviewed. Do not call `upsert_state_findings`. Do not add a flag to `midi-symmetry validate` in this step (that changes CLI help and the findings file).

- Scores and labels of the default constants: unchanged.
- CLI of `validate`: unchanged.
- If someone later wants the sweep inside `validate`: **NEED APPROVAL**.

---

## 10. Support separate from the symmetry score — **NEED APPROVAL**

State layer only (`symmetry_state._window_occupy`, `_soft_actives`, `_cont_map`).

- Store support (`n_notes`, `n_pitched`, alignment `n`, confidence) beside the score. Much of this is already on the row; the change is the **rule**.
- Do not activate rotation/reflection on an empty bucket.
- Do not activate reflection on a single onset just because the necklace residual is 0.
- Leave `rhythm_score`, `pitch_score`, `window_rhythm_symmetry`, and `window_pitch_symmetry` on the vacuous-1 convention so extract schema 0.6 and the 15-metric CLI stay put.

This **will** change `active_groups`, `dominant_g`, `transition_type`, and `B_g` on pieces with rests. The 23 synthetic checks may still pass (those fixtures are dense) or may flip; run them and show the diff. Do not weaken the oracle to keep 23/23.

Tests: the four cases in audit §3 (silence, one note, sparse, normal AAAA).

- Schemas 0.6 and 0.8: unchanged if the state CSV is treated as a validation artifact. If new columns are added to a file Shiny already loads, say so in the PR; do not rename existing columns.

---

## 11. Make transition types match the spoken definitions — **NEED APPROVAL**

Only after step 10 is decided, because both change labels.

Pick one spoken rule and implement that rule, in `symmetry_state._transition_type` and the override in `_build_transitions`:

- `breaking` means the continuation or occupy set goes from nonempty to empty (true g→none), **or** the owner explicitly keeps “lost one name while others remain” and the docstring is what changes.
- `new_established` means none→g, **or** the owner keeps “added a name” and the talk uses that meaning.
- Decide whether an empty window with vacuous occupy scores can emit `preservation`. Today it emits `unestablished` while `active_groups` is nonempty (audit §1).

Show a before/after table of `transition_type` on the ten synthetics and on the three committed real-MIDI timelines. Update the findings text only with approval, in a follow-up that re-runs validation.

Legacy `states.label_step` stays. Do not delete it here. A comment at the top of `states.py`: “Legacy display labels for `transform_breaking` rows. Not `symmetry_state.transition_type`.”

- Labels: **yes**, they change wherever the set-logic or the override changes.
- Song-level 15 metrics: no, if this PR does not touch `analyze.py`.

---

## 12. Split the validation writeup into four piles — **NEED APPROVAL** (prose of a committed result)

Edit `validation/report.py` so the generated findings keep construct checks, the state oracle, reliability, and sensitivity in separate sections, and so 23/23 is described with the oracle’s actual ors (audit §7).

Regenerating `analysis/validation/VALIDATION_FINDINGS.md` changes a committed result even when every score is equal. Do it only with approval, and show the diff is prose.

- Scores: unchanged if the generator is not also retuned.
- Do not add a sentence that the suite validates general music.

---

## Explicitly not scheduled

| Idea | Why it waits |
| --- | --- |
| Use or delete `BROKEN_MAX` | No agreed meaning. Using it changes who is `breaking`. |
| Replace `statsutil` with SciPy | Step 8 must be green, then a separate approval for new p-values. |
| Rename `melody_contour` | API. Wording is step 6. |
| Change 16 bins, \(K\), or meter tracking | Changes every rhythm score. Needs its own approval and a sensitivity table. |
| Collapse the two \(B_{g,t}\) formulas into one | They are different definitions (audit §1.1). |
| Put sequential \(T\)/\(I\) into \(R_s\) or \(P_s\) | Changes schema-facing scores. `weights.py` documents that they are outside the mean. |
| Formatter sweep | Makes the math diffs unreadable. |
| Part 2 model | Findings already mark it DROP. |

---

## Pocket card

| Step | Approval | Moves numbers or labels? |
| --- | --- | --- |
| 0 docs (this PR) | safe | no |
| 1 lock tests | safe | no |
| 2 dead `BROKEN_MAX` test | safe | no |
| 3 `group_actions.py` | safe if equal | no if tests pass |
| 4 drop validation import | safe if equal | no if tests pass |
| 5 name the same floats | safe | no |
| 6 top-voice wording | safe | no |
| 7 CI | safe | no |
| 8 SciPy equivalence tests | safe | no |
| 9 sweep file | safe if off `validate` | no default labels |
| 10 support vs score | **NEED APPROVAL** | **yes**, state labels and \(B_g\) |
| 11 spoken transition rules | **NEED APPROVAL** | **yes**, `transition_type` |
| 12 findings prose | **NEED APPROVAL** | committed markdown, not scores |
