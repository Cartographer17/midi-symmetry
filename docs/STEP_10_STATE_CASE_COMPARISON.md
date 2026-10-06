# Step 10 `STATE_CASES` comparison

This is a non-generated comparison against `main` at `11e8028`. It does not
replace or regenerate `VALIDATION_FINDINGS.md`.

Notation:

- windows are `t0..t7`; `×N` repeats the preceding entry for N windows;
- groups are `rot`, `ref`, `rep`, `T`, and `I`;
- transitions are `new`, `pres`, `break`, `transform`, and `unest`;
- each B vector is `[B_rot, B_ref, B_rep, B_T, B_I]`, rounded to two decimals.

An explicit cross-check found exact equality, before versus after, for every raw
`S_rotation`, `S_reflection`, `S_repetition`, `S_transposition`, `S_inversion`
and every `B_g` value in all 80 rows. Thus the B column has one sequence rather
than duplicating identical before and after values.

| Case | Active groups by window, before → after | Dominant by window, before → after | Legacy `transition_type` by window, before → after | B vectors by window, before = after |
| --- | --- | --- | --- | --- |
| `preservation_aaaa` | `rot+ref; rep+I+rot+ref×7` → same | `rot; rep×7` → same | `new×2; pres×6` → same | `[0,0,0,0,0]×2; [0,0,0,.22,.05]×6` |
| `break_aaab` | `rot+ref; rep+I+rot+ref×5; I+rot+ref; rep+I+rot+ref` → same | `rot; rep×5; I; rep` → same | `new×2; pres×4; break; new` → same | `[0,0,0,0,0]×2; [0,0,0,.22,.05]×4; [0,0,.32,.55,.22]; [0,0,0,.08,0]` |
| `new_irregular_then_aaaa` | `ref; ref; T+I+ref+rot; T+ref+rot; rep+I+rot+ref; rep+I+ref+rot×3` → `ref; ref; T+I+ref+rot; T+ref+rot; rep+I+T+rot+ref; rep+I+ref+rot×3` | `ref×2; T×2; rep×4` → same | `new; unest; new; break; transform; pres×3` → `new; unest; new; break; new; break; pres×2` | `[0,0,0,0,0]; [.22,.16,0,0,0]; [.17,.14,.29,.01,.02]; [.16,.17,.20,.23,.30]; [0,0,.06,.58,.10]; [.14,0,.02,.07,.08]; [.12,0,0,.21,.06]; [.12,0,.01,.22,.09]` |
| `transform_sequence` | `rot+ref; T+I+rot+ref×7` → same | `rot; T×7` → same | `new×2; pres×6` → same | `[0,0,0,0,0]×2; [0,0,.22,0,.05]×6` |
| `transform_then_repeat` | `rot+ref; rep+I+rot+ref×2; T+I+rot+ref; rep+I+rot+ref×4` → same | `rot; rep×2; T; rep×4` → same | `new×2; pres; transform×2; pres×3` → same | `[0,0,0,0,0]×2; [0,0,0,.22,.05]; [0,0,.72,0,.05]; [0,0,0,.33,.05]; [0,0,0,.22,.05]×3` |
| `invert_sequence` | `rot+ref; I+T+rot+ref×7` → same | `rot; I×7` → same | `new×2; pres×6` → same | `[0,0,0,0,0]×2; [0,0,.24,.12,0]×6` |
| `rotation_to_reflection` | `rot+ref; rep+I+ref+rot×2; T+I; rep+I; rep+I+ref×2; rep+I` → same | `rot; rep×2; T; rep×4` → same | `new×2; pres; transform×2; new; pres; break` → same | `[0,0,0,0,0]; [.18,.09,0,0,0]; [.21,.08,0,0,0]; [.42,.39,.63,0,.07]; [.14,.19,.03,.80,.07]; [.25,.08,0,.14,0]; [.27,.12,0,0,0]; [.29,.29,0,0,0]` |
| `transient_break` | `rot+ref; rep+I+rot+ref×2; rot+ref×2; rep+I+rot+ref×3` → same | `rot; rep×2; rot×2; rep×3` → same | `new×2; pres; break; unest; new; pres×2` → same | `[0,0,0,0,0]×2; [0,0,0,.22,.05]; [0,0,.66,.57,.77]; [0,0,.22,.12,.15]; [0,0,0,.05,.01]; [0,0,0,.22,.05]×2` |
| `permanent_regime` | `rot+ref; rep+I+rot+ref×3; I+rot+ref; rep+I+rot+ref×3` → same | `rot; rep×3; I; rep×3` → same | `new×2; pres×2; break; new; pres×2` → same | `[0,0,0,0,0]×2; [0,0,0,.22,.05]×2; [0,0,.32,.55,.22]; [0,0,0,.08,0]; [0,0,0,.24,0]×2` |
| `ambiguous_multi` | `rot+ref; rep+rot+ref×7` → same | `rot; rep×7` → same | `new×2; pres×6` → same | `[0,0,0,0,0]×2; [0,0,0,.10,.22]×6` |

The only main-to-shipped-Policy-B state-case semantic difference is in
`new_irregular_then_aaaa`:

- at `t4`, the raw melodic transposition winner remains stored, while
  support-first activation uses the slightly lower supported chroma candidate
  and adds transposition to the active set;
- the unchanged legacy classifier consequently changes t4 from `transform` to
  `new_established` and t5 from `preservation` to `breaking`.

In `rotation_to_reflection`, Policy B recovers supported melodic candidates
behind unsupported raw chroma winners, so the main-to-Step-10 active groups and
legacy labels remain unchanged. The separate A/B analysis explains why
winner-first Policy A differed there.

No Step 11 transition rule or factorized transition field is introduced.
