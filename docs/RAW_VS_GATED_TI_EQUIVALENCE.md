# Raw versus gated T/I activation: equivalence note

## Verdict

**The claim is true for support Rule B as currently proposed.** It is also true
for Rules A and C as written in `SEMANTIC_DECISION_MEMO.md`.

For both transposition and inversion, and for both melodic and chroma score
sources, replacing the current confidence-gated activation value with

\[
\text{raw fit} \ge \texttt{ACTIVE\_MIN}
\quad\land\quad
\text{support rule is satisfied}
\]

produces the same binary active/inactive decision. This is a mathematical
equivalence under the proposed support predicates, not evidence that their
support thresholds are validated.

## Current code

`S_transposition` and `S_inversion` store the raw winning fit \(s\).
`_cont_map()` passes each fit and its stored confidence \(c\) through:

\[
g(s,c)=
\begin{cases}
s, & c\ge0.50,\\
sc, & c<0.50.
\end{cases}
\]

`_soft_actives()` then requires \(g(s,c)\ge0.70\).

When the melodic source wins, \(c\) is exact-match confidence from the aligned
top-voice sequence. When the chroma source wins, `_continuation()` assigns the
chroma fit itself as confidence: \(c=s\). These assignments are the same for
transposition and inversion.

## Proof by source

### Melodic source

Rules A, B, and C all require \(c\ge0.50\) for melodic T/I support. Therefore,
whenever support is eligible, current `_gated()` returns \(g(s,c)=s\) exactly.
Whenever \(c<0.50\), support is false, so both candidate decisions are inactive
regardless of fit.

Thus, for every proposed rule:

\[
\operatorname{support}\land[g(s,c)\ge0.70]
=
\operatorname{support}\land[s\ge0.70].
\]

Rule B additionally requires \(n\ge3\) and \(nc\ge2\); Rule A requires
\(n\ge2\); Rule C additionally requires cross-onset evidence. Those conditions
change eligibility across rules, but not raw-versus-gated equivalence within a
rule.

### Chroma source

Current code stores \(c=s\). If \(s\ge0.70\), then \(c\ge0.50\), so
\(g(s,s)=s\). If \(s<0.70\), gating cannot raise it:

- for \(s\ge0.50\), \(g(s,s)=s<0.70\);
- for \(s<0.50\), \(g(s,s)=s^2<s<0.70\).

Therefore raw and gated activation agree for every chroma fit, independently
of whether Rule A, B, or C supplies the chroma support predicate. The rules
still differ in required pitch-class occupancy and, for Rule C, pitched-onset
support.

## Boundary and counterexample table

| Source | Raw fit \(s\) | Confidence \(c\) | Support consequence | Raw + support | Gated + support |
| --- | ---: | ---: | --- | --- | --- |
| melodic | 0.700 | 0.500 | Eligible when the rule's other counts pass | active | active |
| melodic | 0.700 | just below 0.500 | Ineligible under A, B, and C | inactive | inactive |
| melodic | just below 0.700 | 0.500 | Eligible, but fit misses `ACTIVE_MIN` | inactive | inactive |
| melodic | just above 0.700 | just above 0.500 | Eligible when other counts pass | active | active |
| chroma | 0.700 | 0.700 because \(c=s\) | Depends on A/B/C occupancy support | active if supported | active if supported |
| chroma | just below 0.700 | same as \(s\) | Depends on A/B/C occupancy support | inactive | inactive |

The confidence requirement is essential to the melodic proof. If support were
omitted or relaxed below 0.50, \(s=0.70,\ c=0.499\) would be a counterexample:
raw fit alone is active, while the current gated value is
\(0.70\times0.499=0.3493\), inactive. That point is rejected by all three
proposed support rules.

The discontinuity in `_gated()` at 0.50 remains a diagnostic concern:
`_gated(0.70, 0.499)` is about 0.3493 while `_gated(0.70, 0.50)` is 0.70.
The support predicates make this discontinuity irrelevant to the final binary
decision; they do not make the gated value a scientifically preferable score.

## Decision

For a later Step 10 implementation:

1. Keep the raw T/I fit as the scientific score.
2. Apply support Rule B as the candidate eligibility rule, while retaining
   Rules A and C as explicit sensitivity alternatives.
3. Define active T/I as raw fit ≥ `ACTIVE_MIN` **and** support eligible.
4. Retain the current gated value only as a compatibility or diagnostic field
   if needed.

This recommendation preserves the three-object separation: raw fit, support
evidence, and binary active-state decision. Equivalence does not validate Rule
B's counts or confidence boundary; it only shows that, under Rule B, removing
the gate from the scientific score does not change binary activation.
