# Studies A–I (sample, not a census)

- Analysis unit: **msd_track** (N=195)
- MIDI transcription rows: **796**
- Windows: **9544**
- Seed: `20260914`

These analyses read `analysis/features/` tables. MIDI was not re-parsed.

## A. Descriptive

See `A_descriptive.csv` for mean/sd/quartiles of component symmetries, z-coords, contextual breaking, and controls.

## B. Correlations vs popularity

Strongest |Pearson r| is `rhythmic_reflection_symmetry` vs `artist_hotttnesss` at r=0.197 (N=195, FDR p=0.02656637440208385).

## C. Nonlinear (exploratory polynomial + running mean)

Quadratic fits and equal-count running means are in `C_nonlinear.json`. Not a GAM; no black-box optimizer.

## D. Genre comparisons

- `R_s`: Kruskal–Wallis H=3.926 on 2 groups, N=25.
- `P_s`: Kruskal–Wallis H=2.513 on 2 groups, N=25.
- `contextual_breaking_mean`: Kruskal–Wallis H=3.282 on 2 groups, N=25.
- `artist_hotttnesss`: Kruskal–Wallis H=0.462 on 2 groups, N=25.

## E–G. Space, PCA, clusters

z = (R_s, P_s, R_b, P_b) is plotted in `figures/E_coords_Rs_Ps.png`. PCA loadings: `F_pca_loadings.csv`. Clustering fits **without genre**; genre/popularity are compared after.

## H. Event timing

Mean location of the strongest contextual peak: 0.47 of duration (1 = end). N_songs=775.

## I. Uncertainty

Bootstrap 95% CIs and permutation tests for selected Pearson r are in `I_uncertainty.csv`.

## Caveats

- Convenience sample / tar prefix unless you scored a random slice.
- Genre coverage is whatever matched tagtraum/Last.fm; unmatched ids are in `exclusions.csv`.
- Clustering and PCA are descriptive, not a ground-truth taxonomy.

