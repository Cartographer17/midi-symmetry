# Step 10 T/I source-selection analysis

This analysis compares two activation policies without changing raw
transposition/inversion scores or their winning sources.

- **A — winner-first (shipped by this PR):** choose the greater raw melodic or
  chroma candidate, then apply that winner's support predicate.
- **B — support-first (diagnostic candidate):** evaluate melodic and chroma
  support independently, then choose the greater raw fit among supported
  candidates.

The fields `S_transposition`, `S_inversion`, `source_transposition`, and
`source_inversion` remain the existing winner-first raw result. Policy B is
reported separately as additive state diagnostics:
`transposition_activation_fit`,
`transposition_activation_source`, `inversion_activation_fit`, and
`inversion_activation_source`. These diagnostics do not vote in the active set
in this PR. Existing columns are not renamed or removed; `B_g`, production
schemas, and the 15 production metrics retain their current inputs.

## Construct-level counterexamples

The same logic applies to transposition and inversion.

| Melodic candidate | Chroma candidate | A — winner-first | B — support-first |
| --- | --- | --- | --- |
| fit .90, unsupported | fit .80, supported | inactive; raw winner melody | active at .80 from chroma |
| fit .80, supported | fit .90, unsupported | inactive; raw winner chroma | active at .80 from melody |
| fit .90, supported | fit .80, supported | active at .90 from melody | active at .90 from melody |
| fit .90, unsupported | fit .80, unsupported | inactive; raw winner melody | inactive; no activation source |

Policy A makes support a property of the numerical winner. Policy B makes
support a property of each measurement route and activity a property of the
best eligible route. Therefore A can report no active T/I even when a
source-appropriate, above-threshold candidate exists.

## Ten-state-case comparison

This table recomputes only T/I activation under policy B and then passes the
result through the unchanged legacy transition classifier. `groups | dominant
| label` shows only windows where A and B differ.

| `STATE_CASE` | Active/dominant differences | Legacy-label differences |
| --- | --- | --- |
| `preservation_aaaa` | none | none |
| `break_aaab` | none | none |
| `new_irregular_then_aaaa` | t4: A `rep+I+rot+ref | rep`; B `rep+I+T+rot+ref | rep` | t4: `transform` → `new_established`; t5: `preservation` → `breaking` |
| `transform_sequence` | none | none |
| `transform_then_repeat` | none | none |
| `invert_sequence` | none | none |
| `rotation_to_reflection` | t3: A `none | none`; B `T+I | T`; t4: A `rep | rep`; B `rep+I | rep` | t3: `breaking` → `transform`; t4: `new_established` → `transform` |
| `transient_break` | none | none |
| `permanent_regime` | none | none |
| `ambiguous_multi` | none | none |

At `new_irregular_then_aaaa` t4, the raw melodic transposition winner is
unsupported (`.786`), while supported chroma transposition is `.727`; B
recovers transposition. At `rotation_to_reflection` t3, raw chroma wins T and I
at `.928` but lacks chroma support; supported melodic T and I are `.857`, so B
recovers both. At t4, B similarly recovers melodic inversion at `.833`.

The label changes are consequences of different active sets under the current
legacy classifier. They do not alter or endorse its Step 11 semantics.

## Recommendation

Prefer **policy B** for the construct: support is source-specific evidence, so
an unsupported measurement route should not veto a distinct supported route
that independently clears `ACTIVE_MIN`. Keep the global raw maximum and its
source unchanged for scientific inspection, and use the separate activation
fit/source only for the supported active-state decision.

This recommendation is based on measurement semantics, not the 23-predicate
pass count. The PR intentionally continues to ship policy A until the owner
chooses the policy; B remains an inspectable diagnostic.
