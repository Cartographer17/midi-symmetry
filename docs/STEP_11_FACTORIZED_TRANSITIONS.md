# Step 11 factorized-transition comparison

This is a non-generated Step 11 comparison. It does **not** regenerate or edit `analysis/validation/VALIDATION_FINDINGS.md`. The ten synthetic timelines are computed with merged Step 10 Policy B. The three real-MIDI rows are explicitly historical: they factorize the already committed timeline data, which predates the Step 10 regeneration, rather than claiming a fresh Step-10/11 MIDI rerun.

Each sequence is `establishment/membership` for windows `t0..t7`; `×N` compresses consecutive equal entries. Occupy is first observed at `t0`. Continuation is `unobserved/unobserved` at `t0` and first observed at `t1`. Each block's first observation is `initial/initial`, has empty K/L/G lists, and has null score deltas. Continuation deltas are therefore null at both `t0` and `t1`. The combined `transition_type` sequence is retained only as a legacy compatibility projection.

## All 10 `STATE_CASES`

| Case | Occupy sequence | Continuation sequence | Legacy combined sequence | Blocks differ at |
| --- | --- | --- | --- | --- |
| `preservation_aaaa` | initial/initial; remains_established/none ×7 | unobserved/unobserved; initial/initial; remains_established/none ×6 | new_established ×2; preservation ×6 | t0, t1 |
| `break_aaab` | initial/initial; remains_established/none ×7 | unobserved/unobserved; initial/initial; remains_established/none ×4; remains_established/contracted; remains_established/expanded | new_established ×2; preservation ×4; breaking; new_established | t0, t1, t6, t7 |
| `new_irregular_then_aaaa` | initial/initial; remains_established/none; remains_established/expanded; remains_established/none ×5 | unobserved/unobserved; initial/initial; newly_established/expanded; remains_established/contracted; remains_established/expanded; remains_established/contracted; remains_established/none ×2 | new_established; unestablished; new_established; breaking; new_established; breaking; preservation ×2 | t0, t1, t2, t3, t4, t5 |
| `transform_sequence` | initial/initial; remains_established/none ×7 | unobserved/unobserved; initial/initial; remains_established/none ×6 | new_established ×2; preservation ×6 | t0, t1 |
| `transform_then_repeat` | initial/initial; remains_established/none ×7 | unobserved/unobserved; initial/initial; remains_established/none; remains_established/partial_reconfiguration ×2; remains_established/none ×3 | new_established ×2; preservation; transform ×2; preservation ×3 | t0, t1, t3, t4 |
| `invert_sequence` | initial/initial; remains_established/none ×7 | unobserved/unobserved; initial/initial; remains_established/none ×6 | new_established ×2; preservation ×6 | t0, t1 |
| `rotation_to_reflection` | initial/initial; remains_established/none ×2; lost/contracted; unestablished/none; newly_established/expanded; remains_established/none; lost/contracted | unobserved/unobserved; initial/initial; remains_established/none; remains_established/partial_reconfiguration ×2; remains_established/none ×3 | new_established ×2; preservation; transform ×2; new_established; preservation; breaking | t0, t1, t3, t4, t5, t7 |
| `transient_break` | initial/initial; remains_established/none ×7 | unobserved/unobserved; initial/initial; remains_established/none; lost/contracted; unestablished/none; newly_established/expanded; remains_established/none ×2 | new_established ×2; preservation; breaking; unestablished; new_established; preservation ×2 | t0, t1, t3, t4, t5 |
| `permanent_regime` | initial/initial; remains_established/none ×7 | unobserved/unobserved; initial/initial; remains_established/none ×2; remains_established/contracted; remains_established/expanded; remains_established/none ×2 | new_established ×2; preservation ×2; breaking; new_established; preservation ×2 | t0, t1, t4, t5 |
| `ambiguous_multi` | initial/initial; remains_established/none ×7 | unobserved/unobserved; initial/initial; remains_established/none ×6 | new_established ×2; preservation ×6 | t0, t1 |

## Three historical committed real-MIDI timelines

These rows factorize the historical committed timeline CSV, which predates the
Step 10 regeneration. They are comparison evidence, not a fresh current-code
rerun, and no validation artifact was overwritten.

| MIDI | Occupy sequence | Continuation sequence | Legacy combined sequence | Blocks differ at |
| --- | --- | --- | --- | --- |
| `TRLLZRQ128F93309D3` | initial/initial; remains_established/none ×7 | unobserved/unobserved; initial/initial; remains_established/none ×6 | new_established ×2; preservation ×6 | t0, t1 |
| `TRLLLJH12903CC3D7C` | initial/initial; remains_established/none ×7 | unobserved/unobserved; initial/initial; remains_established/none; remains_established/contracted; remains_established/expanded; remains_established/contracted; remains_established/expanded; remains_established/none | new_established ×2; preservation; breaking; new_established; breaking; new_established; preservation | t0, t1, t3, t4, t5, t6 |
| `TRLLTCK128F9307CEF` | initial/initial; remains_established/none ×7 | unobserved/unobserved; initial/initial; remains_established/none ×6 | new_established ×2; preservation ×6 | t0, t1 |

## Divergences hidden by the legacy label

`rotation_to_reflection` is the clearest example:

| Window | Occupy | Occupy raw deltas | Continuation | Continuation raw deltas | Legacy |
| --- | --- | --- | --- | --- | --- |
| t3 | lost/contracted; K=`∅`, L=`rotation,reflection`, G=`∅` | rot=-0.299, ref=-0.338 | remains_established/partial_reconfiguration; K=`inversion`, L=`repetition`, G=`transposition` | rep=-0.629, tra=+0.928, inv=-0.072 | `transform` |
| t5 | newly_established/expanded; K=`∅`, L=`∅`, G=`reflection` | rot=-0.042, ref=+0.208 | remains_established/none; K=`repetition,inversion`, L=`∅`, G=`∅` | rep=+0.072, tra=-0.371, inv=+0.072 | `new_established` |
| t7 | lost/contracted; K=`∅`, L=`reflection`, G=`∅` | rot=-0.071, ref=-0.190 | remains_established/none; K=`repetition,inversion`, L=`∅`, G=`∅` | rep=+0.000, tra=+0.000, inv=+0.000 | `breaking` |

`break_aaab` shows that loss or gain of one member is not loss or re-establishment of the whole block:

| Window | Occupy | Continuation | Continuation raw deltas | Legacy |
| --- | --- | --- | --- | --- |
| t6 | remains_established/none | remains_established/contracted; K=`inversion`, L=`repetition`, G=`∅` | rep=-0.320, tra=+0.062, inv=-0.174 | `breaking` |
| t7 | remains_established/none | remains_established/expanded; K=`inversion`, L=`∅`, G=`repetition` | rep=+0.320, tra=-0.146, inv=+0.229 | `new_established` |

Thus the scientific output does not collapse occupation and continuation into one word. `reconfiguration` describes active-set replacement; transform terminology remains reserved for measured rotation/reflection/transposition/inversion operations.

## Compatibility and validation

- `transition_type`, `from_g`, and `to_g` retain the prior continuation-first/occupy-override behavior.
- `recovery_time`, `recovered`, `material_recovered`, `temporary_break`, `regime_change`, and `break_duration` still depend on the legacy projection and are not silently redefined.
- Raw `S_*`, Policy-B activation fits/sources, active sets, all `B_g`, and schemas 0.6/0.8 are unchanged.
- The existing `_case_checks` oracle was run unchanged: **23/23 passed**.
- `VALIDATION_FINDINGS.md` was preserved; Step 12 was not run.
