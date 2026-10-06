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

- a **score**, which remains the existing number in \([0,1]\);
- **support**, which describes how much observable material produced it; and
- an **active-state decision**, which requires both sufficient score and
  sufficient support.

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
\text{active}_g(t) \iff s_g(t)\ge 0.70
\quad\land\quad \operatorname{support}_g(t).
\]

The score \(s_g(t)\) is unchanged.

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

The current confidence gate is not already one of these rules. Below 0.50 it
multiplies the transposition/inversion fit by confidence; at 0.50 it abruptly
returns the raw fit. The candidates make the support predicate explicit and
leave the stored score unchanged.

### Edge-case table

“Eligible” below still requires the existing score to clear 0.70. For pitch
rows, a chord or motif means a pair of consecutive windows containing that
material.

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
label. Compute three orthogonal descriptive components:

- `establishment_change`: `unestablished` | `newly_established` |
  `remains_established` | `lost`;
- `membership_change`: `none` | `expanded` | `contracted` |
  `partial_reconfiguration` | `total_reconfiguration`;
- `strength_change`: `stable` | `weakened` | `strengthened`.

These components answer different questions: whether the block has any active
state, how its named members changed, and whether total evidence rose or fell.
They may be correlated on an edge, but none is derived from another.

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

For strength, compare the same fixed block universe at both times, including
scores below the activation threshold:

\[
a_b(t)=\frac{1}{|H_b|}\sum_{g\in H_b}s_g(t),\qquad
d_b=a_b(t)-a_b(t-1),
\]

where \(H_o=\{\text{rotation},\text{reflection}\}\) for occupy and
\(H_c=\{\text{repetition},\text{transposition},\text{inversion}\}\) for
continuation. With the existing 0.12 magnitude as a provisional descriptive
cut:

| Condition | `strength_change` |
| --- | --- |
| \(d_b\le-0.12\) | `weakened` |
| \(-0.12<d_b<0.12\) | `stable` |
| \(d_b\ge0.12\) | `strengthened` |

The fixed-universe mean is always defined, including empty active sets, and
does not let a newly dominant group silently choose which prior member is
compared. It is only a proposed aggregate. The 0.12 cut remains unfitted and
should be sensitivity-tested; a later implementation decision may prefer a
full vector of per-group deltas over any scalar strength summary.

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

- `occupy_establishment_change`, `occupy_membership_change`, and
  `occupy_strength_change`, with full \(P_o,C_o,K_o,L_o,G_o\);
- `continuation_establishment_change`, `continuation_membership_change`, and
  `continuation_strength_change`, with full \(P_c,C_c,K_c,L_c,G_c\).

The primary scientific result is the factorized pair

\[
\bigl(
  (e_o,m_o,q_o),
  (e_c,m_c,q_c)
\bigr),
\]

where \(e\), \(m\), and \(q\) are establishment, membership, and strength
changes. A later `transition_type`, if needed for compatibility or a plot,
should be explicitly derived from these components. It must not replace them.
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

The score changes below use the proposed fixed-universe means and the existing
0.12 cut. They illustrate the architecture; they do not validate that
aggregate or threshold.

| Existing case and step | Block and \(P\to C\) | Establishment | Membership (\(L;G\)) | Strength | Current combined label |
| --- | --- | --- | --- | --- | --- |
| `rotation_to_reflection`, \(t=2\to3\) | continuation: `{repetition,inversion}` → `{transposition,inversion}` | `remains_established` | `partial_reconfiguration` (`{repetition}`; `{transposition}`) | `stable` | `transform`, `repetition→transposition` |
| `rotation_to_reflection`, \(t=2\to3\) | occupy: `{reflection,rotation}` → `∅` | `lost` | `contracted` (both; `∅`) | `weakened` | hidden by the continuation result |
| `rotation_to_reflection`, \(t=4\to5\) | continuation: `{repetition,inversion}` → same | `remains_established` | `none` | `stable` | `new_established`, `none→reflection` |
| `rotation_to_reflection`, \(t=4\to5\) | occupy: `∅` → `{reflection}` | `newly_established` | `expanded` (`∅`; `{reflection}`) | `stable` | supplies the combined label |
| `rotation_to_reflection`, \(t=6\to7\) | continuation: `{repetition,inversion}` → same | `remains_established` | `none` | `stable` | `breaking`, `reflection→none` |
| `rotation_to_reflection`, \(t=6\to7\) | occupy: `{reflection}` → `∅` | `lost` | `contracted` (`{reflection}`; `∅`) | `weakened` | supplies the combined label |
| `break_aaab`, A→B at \(t=5\to6\) | continuation: `{repetition,inversion}` → `{inversion}` | `remains_established` | `contracted` (`{repetition}`; `∅`) | `weakened` | `breaking`, `repetition→none` |
| `break_aaab`, \(t=5\to6\) | occupy: `{rotation,reflection}` → same | `remains_established` | `none` | `stable` | hidden |
| `break_aaab`, B→B at \(t=6\to7\) | continuation: `{inversion}` → `{repetition,inversion}` | `remains_established` | `expanded` (`∅`; `{repetition}`) | `strengthened` | `new_established`, `inversion→repetition` |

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

`strength_change` introduces a proposed numeric block aggregate \(a_b\), but
does not alter any input score. Its categorical counts depend on the
provisional 0.12 cut. Per-group \(B_g\) remains unchanged.

If recovery, break duration, temporary-break, and regime-change continue to
depend on a derived legacy `transition_type`, their counts depend on the chosen
compatibility mapping. They should not be silently redefined from one of the
orthogonal components.

### Separate occupy and continuation outputs

Adding separate factorized components does not change either block's inputs or
scores. Removing the override as the scientific result changes the meaning and
counts of the existing combined `transition_type` unless that field is
retained explicitly as a legacy summary.

For the existing `rotation_to_reflection` example, \(t=5\) reports occupy
(`newly_established`, `expanded`, `stable`) and continuation
(`remains_established`, `none`, `stable`). At \(t=7\), occupy reports (`lost`,
`contracted`, `weakened`) while continuation again reports
(`remains_established`, `none`, `stable`). No score changes. Persisted new
columns would be a schema decision; this memo makes none.

## Ranked recommendation

1. **First expose the three orthogonal transition components separately for
   occupy and continuation.** The factorized pair directly represents the
   research question and prevents an override table from erasing valid
   evidence.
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

These are ranked recommendations, not implementation authorization. The final
semantic choice belongs to the project owners.
