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

**Support recommendation:** Rule B, with Rule A and Rule C reported as
sensitivity bounds. If the owners intend transposition/inversion to mean only
ordered continuation, choose Rule C and remove the chroma candidate from the
activation decision in a separately approved design; do not use an onset gate
to conceal that construct change.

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

For strength, define scores even when a group is inactive and use

\[
\Delta_P=\max_{g\in P}\bigl(s_g(t-1)-s_g(t)\bigr).
\]

The maximum over \(P\), rather than only \(K\), is recommended because a group
that just fell below the activation boundary is relevant evidence of
weakening. A mean over \(P\) can hide one severe loss among stable groups, and
\(\max_{g\in K}\) ignores the lost groups entirely. Keep the current
`WEAK_DROP = 0.12`; this memo does not recommend a new threshold.

### Truth table

Predicates are evaluated from top to bottom to produce one primary type.
`membership_change` should separately record `none`, `expanded`,
`contracted`, `partial_reconfiguration`, or `total_reconfiguration`.

| \(P\) | \(C\) / set condition | \(K\) | \(L\) | \(G\) | Primary transition predicate | Membership qualifier |
| --- | --- | --- | --- | --- | --- | --- |
| \(\varnothing\) | \(\varnothing\) | \(\varnothing\) | \(\varnothing\) | \(\varnothing\) | `unestablished` | `none` |
| \(\varnothing\) | \(C\ne\varnothing\) | \(\varnothing\) | \(\varnothing\) | \(C\) | `new_established` | `expanded` |
| \(P\ne\varnothing\) | \(\varnothing\) | \(\varnothing\) | \(P\) | \(\varnothing\) | `breaking` | `contracted` |
| \(P,C\ne\varnothing\) | \(L\ne\varnothing,\ G\ne\varnothing,\ K=\varnothing\) | \(\varnothing\) | nonempty | nonempty | `transform` / total reconfiguration | `total_reconfiguration` |
| \(P,C\ne\varnothing\) | \(L\ne\varnothing,\ G\ne\varnothing,\ K\ne\varnothing\) | nonempty | nonempty | nonempty | `transform` / partial reconfiguration | `partial_reconfiguration` |
| \(P,C\ne\varnothing\) | not a reconfiguration and \(\Delta_P\ge0.12\) | nonempty | empty or nonempty | empty or nonempty | `weakening` | `contracted`, `expanded`, or `none` |
| \(P,C\ne\varnothing\) | not a reconfiguration and \(\Delta_P<0.12\) | nonempty | empty or nonempty | empty or nonempty | `preservation` | `contracted`, `expanded`, or `none` |

Thus:

- **Preservation** means at least one active symmetry continues, there is no
  simultaneous replacement, and prior evidence has not materially weakened.
- **Weakening** means at least one active symmetry continues, there is no
  simultaneous replacement, and the largest prior-group drop reaches 0.12.
- **Breaking** is reserved for a nonempty-to-empty block transition.
- **Transform/reconfiguration** requires both loss and gain. It may be total
  (\(K=\varnothing\)) or partial (\(K\ne\varnothing\)).
- **New established** is reserved for empty-to-nonempty.
- **Unestablished** is empty-to-empty.

Pure gain while another group persists is preservation plus `expanded`, not
`new_established`. Pure loss while another group persists is preservation or
weakening plus `contracted`, not total breaking. This retains the musically
important set change without overstating it.

`from_g` and `to_g` are insufficient for a multi-label state. The semantic
objects are the full \(L\) and \(G\) sets. A single representative may remain
for display compatibility, but must not define the transition.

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

- `occupy_transition_type`, with its own \(P_o,C_o,K_o,L_o,G_o\);
- `continuation_transition_type`, with its own \(P_c,C_c,K_c,L_c,G_c\).

The primary scientific result is the ordered pair

\[
(\tau_{\mathrm{occupy}},\tau_{\mathrm{continuation}}),
\]

not one overridden word. A later combined summary, if needed for a plot, should
be explicitly derived and named `combined_transition_summary`; it should not
replace either component. A compact summary can say `agreement` when the two
types match and `dual_story` when they differ.

The two blocks legitimately differ when:

- a repeated melody continues while its onset necklace loses reflection;
- the rhythm keeps the same necklace occupation while pitches begin a
  transposed sequence;
- a new occupation symmetry appears while repetition continues;
- continuation is absent at the first window while occupation is already
  established; or
- silence has no supported occupation or continuation after a support rule is
  adopted.

### Before/after conceptual example from `STATE_CASES`

The committed `rotation_to_reflection` timeline demonstrates the problem
without inventing a new fixture.

| Step | Active continuation sets | Active occupy sets | Current combined result | Separate-block interpretation |
| --- | --- | --- | --- | --- |
| \(t=4\to5\) | `{repetition, inversion}` → `{repetition, inversion}` | `∅` → `{reflection}` | `new_established`, `none→reflection` | continuation `preservation`; occupy `new_established` |
| \(t=6\to7\) | `{repetition, inversion}` → `{repetition, inversion}` | `{reflection}` → `∅` | `breaking`, `reflection→none` | continuation `preservation`; occupy `breaking` |

The “before” labels above are the actual current timeline. At \(t=7\), saying
only `breaking` hides that pitch-material continuation is preserved. Saying
only `preservation` would hide the loss of rhythmic reflection. Both are true,
and neither should override the other.

The same fixture also shows why a single `from_g→to_g` is lossy: several
continuation groups persist while an occupation group changes.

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

### Transition predicate option

The proposed truth table leaves every state score and active set unchanged. It
changes transition labels and their counts:

- current pure additions become `preservation` or `weakening` plus `expanded`,
  rather than `new_established`;
- current partial losses become `preservation` or `weakening` plus
  `contracted`, rather than `breaking`;
- simultaneous loss and gain remains reconfiguration, now with complete
  \(L/G\) sets and a partial/total distinction;
- weakening can be detected from any prior active group, including one that
  leaves the active set, rather than only the first current shared group.

Consequently, recovery, break duration, temporary-break, and regime-change
counts can also change because they currently depend on the primary label.
Scores and \(B_g\) do not.

### Separate occupy and continuation outputs

Adding the two transition types does not change either block's inputs or
scores. It adds two label series and therefore two sets of counts. Removing the
override as the scientific result changes the meaning and counts of the
existing combined `transition_type` unless that field is retained explicitly
as a legacy summary.

For the existing `rotation_to_reflection` example, \(t=5\) becomes two reported
labels (`occupy=new_established`, `continuation=preservation`) and \(t=7\)
becomes (`occupy=breaking`, `continuation=preservation`). No score changes.
Persisted new columns would be a schema decision; this memo makes none.

## Ranked recommendation

1. **First expose separate occupy and continuation transition types.** The
   ordered pair directly represents the research question and prevents an
   override table from erasing valid evidence.
2. **Adopt the set truth table with full \(K,L,G\),**
   \(\Delta_P=\max_{g\in P}(s_g(t-1)-s_g(t))\), and a separate membership
   qualifier. Reserve `breaking` and `new_established` for block-level
   nonempty↔empty changes.
3. **For support, prefer Rule B** as the best balance of identifiability and
   interpretability. Use Rules A and C as sensitivity bounds. Choose Rule C
   instead only if owners decide that chordal/distributional continuation is
   outside the intended construct.
4. **Keep any combined transition as a compatibility summary, not the primary
   semantic object.** It should be derived after both block labels are visible.

These are ranked recommendations, not implementation authorization. The final
semantic choice belongs to the project owners.
