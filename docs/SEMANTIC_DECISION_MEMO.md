# Semantic decision memo: local symmetry state

Status: decision support only. This memo does not change scores, thresholds,
schemas, validation artifacts, or code.

## Decision frame

The research object is local state, split into two questions:

1. **Occupy:** what rhythmic necklace symmetries does the current window
   occupy?
2. **Continuation:** how does the current window continue the previous one?

A high mathematical fit is not automatically enough evidence to activate a
state. This memo therefore separates:

- a **raw score / fit**, which remains the existing mathematical result in
  \([0,1]\);
- **support / evidence**, which describes how much observable material
  produced it; and
- an **active-state decision**, which requires both sufficient score and
  sufficient support.

Current pitch continuation already makes the first and third objects easy to
confuse. `S_transposition` and `S_inversion` store the raw winning fits.
`_score_map()` delegates to `_cont_map()`, which applies the confidence gate to
those T/I fits; `_soft_actives()` thresholds the resulting gated values.
Rotation, reflection, and repetition are not confidence-gated there. Thus a
raw T/I fit, its alignment support/confidence, and the value currently used to
decide activity are distinct objects even before a new support rule is added.

The current `ACTIVE_MIN = 0.70` and all existing score formulas are held fixed
throughout. The choices below concern eligibility to activate, not rescoring.

## 1. Support versus score

### Quantities that must not be conflated

| Quantity | Meaning | Why it is not a substitute for the others |
| --- | --- | --- |
| Note count \(N\) | MIDI note events in a window | A 12-note chord can still have one onset and one rhythm bin. |
| Distinct onsets \(U\) | Distinct attack times after the existing onset convention | Measures event opportunities; ignores how attacks collide after beat-class folding. |
| Occupied rhythm bins \(Q_r\) | Nonzero bins in the 16-bin beat-class histogram | Measures necklace support; repeated attacks in one class do not increase it. |
| Alignment length \(n\) | Paired top-voice pitch classes used by ordered \(T_k/I_a\) | Relevant to melodic alignment, not by itself to a chroma-histogram fit. |
| Exact-match confidence \(c\) | Fraction of aligned pitch classes matching exactly | A fit can be high with few exact matches. The useful exact-evidence count is \(m=nc\). |
| Energy \(E\) | Positive mass/norm in the relevant histogram | Distinguishes silence from data, but any nonzero event has energy; magnitude also depends on representation and should not become a loudness threshold. |

For pitch continuation, support must be **source-aware**. The current score is
the larger of an ordered top-voice alignment and a chroma-histogram transform.
An alignment length must not be cited as support for a score that actually came
from chroma. Conversely, histogram energy is not evidence of ordered melodic
agreement.

### Candidate support rules

In every candidate, activation is:

\[
\text{active}_g(t) \iff v_g(t)\ge 0.70
\quad\land\quad \operatorname{support}_g(t).
\]

Here \(v_g\) means the value the current code presents to `_soft_actives`
(confidence-gated for T/I, otherwise the raw fit). The raw fit is unchanged.
Whether a future design should continue using \(v_g\), threshold the raw fit
after a separate hard support predicate, or retain both decisions is an
explicit Step 10 implementation choice. It must not be hidden by naming both
objects “score.”

#### Rule A — minimal identifiability

- **Rotation/reflection:** \(E_r>0,\ U\ge2,\ Q_r\ge2\).
- **Melodic transposition/inversion source:** \(n\ge2\) and \(c\ge0.50\).
- **Chroma transposition/inversion source:** both windows have positive pitched
  chroma energy and at least two occupied pitch classes.

This removes vacuous and singleton symmetries while retaining two-event
examples. It is mathematically permissive: with only two events, several axes
or transforms can fit equally well.

#### Rule B — source-aware event evidence

- **Rotation/reflection:** \(E_r>0,\ U\ge3,\ Q_r\ge3\).
- **Melodic transposition/inversion source:** \(n\ge3,\ c\ge0.50\), and
  \(m=nc\ge2\).
- **Chroma transposition/inversion source:** positive pitched chroma energy in
  both windows and at least three occupied pitch classes in each.

This is the balanced option. It asks for three geometrically informative
positions, while allowing a one-onset triad to support a *distributional*
chroma transform. It does not pretend that such a chord supports an ordered
melodic transform.

#### Rule C — cross-onset continuation evidence

- **Rotation/reflection:** \(E_r>0,\ U\ge3,\ Q_r\ge2\).
- **Transposition/inversion, regardless of which score source wins:** each
  window has at least three distinct pitched onsets; for the melodic source
  also require \(n\ge3,\ c\ge0.50,\ m\ge2\); for the chroma source also require
  positive pitched chroma energy and at least two occupied pitch classes.

This best matches a strict reading of “continuation”: a chord-to-chord map is
not enough; the transform must persist across attacks. It is also the most
likely to suppress valid short gestures.

The current confidence gate is not already one of these support rules. Below
0.50 it multiplies the transposition/inversion fit by confidence; at 0.50 it
abruptly returns the raw fit. The candidates make support explicit and leave
both the stored raw fit and current gating behavior unchanged pending the Step
10 decision.

### Edge-case table

“Eligible” below still requires the current activation value to clear 0.70.
For pitch rows, a chord or motif means a pair of consecutive windows containing
that material.

| Case | Current activation risk | Rule A | Rule B | Rule C |
| --- | --- | --- | --- | --- |
| Silence | Occupy rotation and reflection score 1.0 and activate. Continuation is normally empty, although raw short-sequence inversion can be 1.0 before gating. | Occupy off; T/I off | Occupy off; T/I off | Occupy off; T/I off |
| One note / one pitched onset | Reflection is 1.0 and activates; rotation is 0. Ordered \(n\le1\) is not credible support. | Occupy off; T/I off | Occupy off; T/I off | Occupy off; T/I off |
| One-onset chord | Note count and pitch-class energy can be large while rhythm has one onset/bin. Reflection can activate; chroma T/I can fit. | Occupy off; chroma T/I eligible with at least 2 PCs | Occupy off; chroma T/I eligible with at least 3 PCs | Occupy off; T/I off because there is no cross-onset evidence |
| Sparse two-onset window | A two-point necklace or pitch pair can have non-unique perfect transforms. | Occupy and T/I may be eligible | Occupy and T/I off | Occupy and T/I off |
| Normal repeated motif | Scores have multiple event opportunities; identity \(k=0\) remains repetition, not transposition. | Eligible; only groups with score ≥0.70 activate | Eligible; only groups with score ≥0.70 activate | Eligible; only groups with score ≥0.70 activate |
| Drums-only window | Rhythm occupation is meaningful. The all-drum chroma fallback can be one-dimensional onset energy, so a pitch-named continuation can spuriously fit. | Occupy eligible if \(U,Q_r\ge2\); T/I off for no pitched support | Occupy eligible if \(U,Q_r\ge3\); T/I off | Occupy eligible if \(U\ge3,Q_r\ge2\); T/I off |

### Assessment

- Rule A answers “is the transform identifiable at all?” It is useful as a
  permissive sensitivity condition, but two points provide weak evidence.
- Rule B distinguishes rhythmic support from ordered and distributional pitch
  support without erasing short harmonic transforms.
- Rule C is closest to a melodic-continuation claim, but it makes a substantive
  decision that chordal continuation is outside the construct.

**Support recommendation:** carry Rule B forward as the candidate default,
with Rule A and Rule C reported as explicit sensitivity alternatives. Rule B is
not a validated threshold choice: the present evidence does not establish that
three positions, 0.50 confidence, or two exact matches are optimal. If the
owners intend transposition/inversion to mean only ordered continuation, choose
Rule C and remove the chroma candidate from the activation decision in a
separately approved design; do not use an onset gate to conceal that construct
change.

## 2. Multi-label transition semantics

Let

\[
P=\text{prior active set},\quad C=\text{current active set},
\]
\[
K=P\cap C,\quad L=P-C,\quad G=C-P.
\]

All predicates below are set predicates. They do not depend on list ordering or
on whichever group happens to be the current highest-scoring shared member.

Transition description should be **factorized**, not forced into one primary
label. Compute three separate descriptive dimensions:

- `establishment_change`: `unestablished` | `newly_established` |
  `remains_established` | `lost`;
- `membership_change`: `none` | `expanded` | `contracted` |
  `partial_reconfiguration` | `total_reconfiguration`;
- **strength:** the full continuous per-group delta vector first, with an
  optional provisional `strength_change`: `stable` | `weakened` |
  `strengthened`.

These dimensions answer different questions: whether the block has any active
state, how its named members changed, and how each score moved.
They are not mathematically independent. Establishment and membership are both
deterministic views of the same \(P,C,K,L,G\) sets; factorization prevents one
description from erasing another, rather than claiming statistical or logical
independence.

### Truth table

| Condition | `establishment_change` | `membership_change` |
| --- | --- | --- |
| \(P=\varnothing,\ C=\varnothing\) | `unestablished` | `none` |
| \(P=\varnothing,\ C\ne\varnothing\) | `newly_established` | `expanded` |
| \(P\ne\varnothing,\ C=\varnothing\) | `lost` | `contracted` |
| \(P,C\ne\varnothing,\ L=G=\varnothing\) | `remains_established` | `none` |
| \(P,C\ne\varnothing,\ L=\varnothing,\ G\ne\varnothing\) | `remains_established` | `expanded` |
| \(P,C\ne\varnothing,\ L\ne\varnothing,\ G=\varnothing\) | `remains_established` | `contracted` |
| \(P,C\ne\varnothing,\ K,L,G\ne\varnothing\) | `remains_established` | `partial_reconfiguration` |
| \(P,C\ne\varnothing,\ K=\varnothing,\ L,G\ne\varnothing\) | `remains_established` | `total_reconfiguration` |

Use **reconfiguration** for replacement of active-set members. Reserve
**transform** for an actual musical operation—rotation, reflection,
transposition, or inversion—and its parameter. A state can reconfigure from
repetition to transposition; the transposition is the musical transform.

For strength, retain the full per-group continuous delta vector for every group
in the block:

\[
\boldsymbol{\Delta}_b(t)
=\left(\Delta_g(t)\right)_{g\in H_b},\qquad
\Delta_g(t)=x_g(t)-x_g(t-1),
\]

where \(H_o=\{\text{rotation},\text{reflection}\}\) for occupy and
\(H_c=\{\text{repetition},\text{transposition},\text{inversion}\}\) for
continuation. This vector—not a categorical word or block mean—is the
underlying proposed strength state.

The symbol \(x_g\) is intentionally unresolved. For T/I it could mean the raw
`S_transposition` / `S_inversion` fit or the confidence-gated value returned
through `_score_map()`; those produce different deltas. Step 10 must choose and
name the semantic input, or preserve both vectors as `raw_fit_delta` and
`activation_value_delta`. This memo does not silently select one.

A fixed-universe mean may be exposed for convenience:

\[
\texttt{mean\_strength\_delta}_b
=\frac{1}{|H_b|}\sum_{g\in H_b}\Delta_g.
\]

It is always defined, including when the active set is empty, but it is a
lossy descriptive scalar: opposing group changes can cancel, and the mean
cannot identify which symmetry weakened. It is not the scientific definition
of strength.

Any categorical `strength_change` is provisional. For example, applying
`WEAK_DROP = 0.12` symmetrically to the mean—`weakened` at \(\le-0.12\),
`stable` inside \((-0.12,0.12)\), and `strengthened` at \(\ge0.12\)—is a new
hypothesis. `WEAK_DROP` was originally a one-direction weakening cut, not a
validated symmetric strength threshold. Preserve the continuous per-group
deltas first and sensitivity-test any categorical projection.

Pure gain while another group persists is therefore
`remains_established` + `expanded`, not “newly established.” Pure loss while
another group persists is `remains_established` + `contracted`, not “lost.”
Strength is reported independently in both cases.

`from_g` and `to_g` are insufficient for a multi-label state. The semantic
objects are the full \(L\) and \(G\) sets. A single representative may remain
for display compatibility, but must not define any factor.

## 3. Occupy versus continuation transitions

### Current behavior

The code already computes occupation and continuation active sets separately,
but it does not expose their transition types separately.

1. `_transition_type` is first applied to continuation sets.
2. It is separately applied to occupation sets.
3. A partial override table replaces the continuation result with the
   occupation result in selected cases.

The policy is continuation-first only until an override fires:

- occupation `transform` replaces continuation `preservation`,
  `unestablished`, or `breaking`;
- occupation `transform`, `breaking`, or `new_established` replaces
  continuation `preservation` or `unestablished`;
- occupation `preservation` does not replace continuation `unestablished`;
- occupation `weakening` never replaces it; and continuation `weakening` is
  generally sticky.

This is not a mathematical combination rule. It is a precedence table, and it
can discard a legitimate story from either block.

### Proposed representation

Compute, store, and interpret first:

- `occupy_establishment_change`, `occupy_membership_change`, full
  \(P_o,C_o,K_o,L_o,G_o\), and the occupy per-group score-delta vector;
- `continuation_establishment_change`, `continuation_membership_change`, full
  \(P_c,C_c,K_c,L_c,G_c\), and the continuation per-group score-delta vector.

The primary scientific result is the factorized pair

\[
\bigl(
  (e_o,m_o,\boldsymbol{\Delta}_o),
  (e_c,m_c,\boldsymbol{\Delta}_c)
\bigr),
\]

where \(e\), \(m\), and \(\boldsymbol{\Delta}\) are establishment, membership,
and the continuous per-group strength changes. Optional
`mean_strength_delta` and categorical `strength_change` fields are downstream
descriptive summaries. A later `transition_type`, if needed for compatibility
or a plot, should be explicitly derived from these components. It must not
replace them.
The mapping should be documented as a compatibility projection, not presented
as the mathematical state transition.

The two blocks legitimately differ when:

- a repeated melody continues while its onset necklace loses reflection;
- the rhythm keeps the same necklace occupation while pitches begin a
  transposed sequence;
- a new occupation symmetry appears while repetition continues;
- continuation is absent at the first window while occupation is already
  established; or
- silence has no supported occupation or continuation after a support rule is
  adopted.

### Existing synthetic cases under the factorized scheme

The deltas below use the committed `conf_*` values (therefore the current
confidence-gated T/I activation values) only to describe the existing
timelines. This does not choose gated rather than raw T/I fits for Step 10.
Parenthetical categories are the illustrative, lossy mean with a symmetric
±0.12 cut; they do not replace the vectors and are not validated.

| Existing case and step | Block and \(P\to C\) | Establishment | Membership (\(L;G\)) | Per-group \(\Delta_g\) (illustrative mean category) | Current combined label |
| --- | --- | --- | --- | --- | --- |
| `rotation_to_reflection`, \(t=2\to3\) | continuation: `{repetition,inversion}` → `{transposition,inversion}` | `remains_established` | `partial_reconfiguration` (`{repetition}`; `{transposition}`) | repetition −0.629; T +0.928; I −0.072 (`stable`) | `transform`, `repetition→transposition` |
| `rotation_to_reflection`, \(t=2\to3\) | occupy: `{reflection,rotation}` → `∅` | `lost` | `contracted` (both; `∅`) | rotation −0.298; reflection −0.338 (`weakened`) | hidden by the continuation result |
| `rotation_to_reflection`, \(t=4\to5\) | continuation: `{repetition,inversion}` → same | `remains_established` | `none` | repetition +0.072; T −0.138; I +0.072 (`stable`) | `new_established`, `none→reflection` |
| `rotation_to_reflection`, \(t=4\to5\) | occupy: `∅` → `{reflection}` | `newly_established` | `expanded` (`∅`; `{reflection}`) | rotation −0.042; reflection +0.208 (`stable`) | supplies the combined label |
| `rotation_to_reflection`, \(t=6\to7\) | continuation: `{repetition,inversion}` → same | `remains_established` | `none` | repetition 0; T 0; I 0 (`stable`) | `breaking`, `reflection→none` |
| `rotation_to_reflection`, \(t=6\to7\) | occupy: `{reflection}` → `∅` | `lost` | `contracted` (`{reflection}`; `∅`) | rotation −0.071; reflection −0.190 (`weakened`) | supplies the combined label |
| `break_aaab`, A→B at \(t=5\to6\) | continuation: `{repetition,inversion}` → `{inversion}` | `remains_established` | `contracted` (`{repetition}`; `∅`) | repetition −0.320; T −0.485; I −0.173 (`weakened`) | `breaking`, `repetition→none` |
| `break_aaab`, \(t=5\to6\) | occupy: `{rotation,reflection}` → same | `remains_established` | `none` | rotation 0; reflection 0 (`stable`) | hidden |
| `break_aaab`, B→B at \(t=6\to7\) | continuation: `{inversion}` → `{repetition,inversion}` | `remains_established` | `expanded` (`∅`; `{repetition}`) | repetition +0.320; T +0.401; I +0.229 (`strengthened`) | `new_established`, `inversion→repetition` |

The “current combined” labels above are the actual committed timelines. The
AAAB rows provide a pure contraction and a pure expansion while the
continuation block remains established. They show why establishment,
membership, and strength should not be synonyms.

At `rotation_to_reflection` \(t=7\), saying only `breaking` hides that
pitch-material continuation remains established, unchanged in membership, and
stable in aggregate strength. Saying only `preservation` would hide that
rhythmic reflection occupation was lost. Both descriptions are true.

## What would change numerically if each option were implemented?

### Support options

All three rules leave `S_rotation`, `S_reflection`, `S_transposition`,
`S_inversion`, transform parameters, alignment \(n\), confidence, and energy
unchanged.

| Option | Numerical fields that would change | Predictable edge changes |
| --- | --- | --- |
| Rule A | Active sets, `n_active`, dominant/ambiguity fields, and transition labels/counts | Silence and singleton reflection stop activating; two-event cases may remain active; drum-only T/I stop activating. |
| Rule B | Same label/count fields, generally more rows than Rule A become unsupported | Also suppresses two-onset/two-bin activation; one-onset triads may still activate chroma T/I; normal motifs remain eligible. |
| Rule C | Same label/count fields; largest expected reduction in T/I activation | Suppresses chord-only and fewer-than-three-onset T/I even when chroma fit is high. |

If support is implemented as a separate eligibility mask, as recommended,
existing score-valued `conf_*`, \(C_g\), \(D_g\), and \(B_g=C_gD_g\) need not
change. Reusing `_cont_map` or `_score_map` to zero unsupported scores would
change those numeric products and would violate the score/support separation.

The exact synthetic and real-timeline count deltas should be shown by a later
implementation PR, not guessed here. In particular, no option should be chosen
to preserve 23/23; the current fixtures are dense and do not adjudicate the
edge cases above.

### Factorized transition components

The factorized scheme leaves every state score and active set unchanged. It
adds six component series—three for occupy and three for continuation—and
counts for each value. Pure additions and losses no longer overload
establishment language: they are `expanded` or `contracted`, while
establishment independently says whether the block remains established.
Simultaneous loss and gain becomes partial or total `reconfiguration`, with
complete \(L/G\) sets.

The strength state adds continuous per-group delta vectors but does not alter
any input score. An optional `mean_strength_delta` adds a lossy scalar.
Categorical `strength_change` counts depend on the score family selected in
Step 10 and on a provisional projection such as the new symmetric ±0.12
hypothesis. Per-group \(B_g\) remains unchanged.

If recovery, break duration, temporary-break, and regime-change continue to
depend on a derived legacy `transition_type`, their counts depend on the chosen
compatibility mapping. They should not be silently redefined from one of the
separate components.

### Separate occupy and continuation outputs

Adding separate factorized components does not change either block's inputs or
scores. Removing the override as the scientific result changes the meaning and
counts of the existing combined `transition_type` unless that field is
retained explicitly as a legacy summary.

For the existing `rotation_to_reflection` example, \(t=5\) reports occupy
(`newly_established`, `expanded`) with deltas
`{rotation: −0.042, reflection: +0.208}`, and continuation
(`remains_established`, `none`) with its three deltas. At \(t=7\), occupy
reports (`lost`, `contracted`) with
`{rotation: −0.071, reflection: −0.190}`, while continuation again reports
(`remains_established`, `none`) with zero deltas. No score changes. Persisted
new columns would be a schema decision; this memo makes none.

## Ranked recommendation

1. **First expose the three factorized transition components separately for
   occupy and continuation.** The factorized pair directly represents the
   research question and prevents an override table from erasing valid
   evidence. Establishment and membership remain related views of the same
   sets, not independent variables.
2. **Use full \(K,L,G\) sets for membership, and call replacement
   reconfiguration.** Reserve `transform` for measured musical operations and
   their parameters.
3. **Carry Rule B as the candidate default, not a validated threshold
   choice.** Keep Rules A and C explicit as sensitivity alternatives. Choose
   Rule C instead only if owners decide that chordal/distributional
   continuation is outside the intended construct.
4. **Keep any combined transition as a compatibility summary, not the primary
   semantic object.** Derive it only after all six block components are
   visible.
5. **Preserve per-group continuous score deltas before adding a categorical
   strength summary.** Treat the score family and any symmetric threshold as
   explicit Step 10 hypotheses.

These are ranked recommendations, not implementation authorization. The final
semantic choice belongs to the project owners.
