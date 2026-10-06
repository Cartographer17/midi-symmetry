# Schema versions

| Surface | Version | What it is |
| --- | --- | --- |
| Extract tables (`songs.csv`, `windows.csv`) | **0.6.0** | 15 production keys + components + `z=(R_s,P_s,R_b,P_b)` + contextual summaries. Unchanged in 0.8 so CLI batch / Shiny do not silently break. |
| Analysis JSON (`midi-symmetry file.mid --json`) | **0.8.0** | Same 15 keys, plus `canonical_pitch`, `sequential_pitch`, and a `schema` block documenting the rename. |
| Package | **0.8.0** | Measurement-redesign: accurate names, sequence-aware top-voice contour scores, experimental `B_g,t`. |

## Pitch rename (aliases, not a silent replacement)

| Part 1 key (kept) | Canonical name (schema 0.8) | What it actually measures |
| --- | --- | --- |
| `pitch_transpositional_symmetry` | `pitch_class_transposition_distribution_similarity` | Best non-identity rotation of a duration×velocity PC histogram on Z_12 |
| `pitch_inversion_symmetry` | `pitch_class_inversion_distribution_similarity` | Best circular reflection of that histogram |

Both old keys remain on the 15-metric surface and in extract CSVs.

## Sequence-aware scores (new, not in `R_s` / `P_s`)

| Key | Rule |
| --- | --- |
| `melodic_transposition_symmetry` | Ordered top-voice contour PCs (highest pitch at each quantized onset); best `k ∈ Z_12`, `k ≠ 0`, for `y_i ≈ x_i + k`. Identity (`k=0`) is repetition, not a sequence. Reports score, `k`, alignment length `n`, exact-match confidence. |
| `melodic_inversion_symmetry` | Best axis `a` for `y_i ≈ a − x_i (mod 12)`. Same extras: axis, `n`, confidence. |

`R_s` is still the equal-weight mean of rotation, reflection, and IOI palindrome.
`P_s` is still the equal-weight mean of the two distributional PC scores and sequential *contour* (retrograde / RI). The new sequential T/I scores are extra fields.

## Breaking vectors

Production `B_t` remains mean-of-prior-windows (labeled BASELINE).
Experimental `B_g,t = C_g,t · D_g,t` for `g ∈ {rotation, reflection, repetition, transposition, inversion}` lives in validation / `midi_symmetry.transform_breaking` and is not collapsed into a scalar.
