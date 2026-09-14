# Studies A–I (sample, not a census)

- Analysis unit: **msd_track** (N=2481)
- MIDI transcription rows: **2481**
- Windows: **29748**
- Seed: `20260914`

These analyses read `analysis/features/` tables. MIDI was not re-parsed.

## Sampling

- Method: **stratified random, proportional allocation (largest remainder)**.
- Frame: **31034** unique MSD tracks (116189 MIDI files) in the LMD-matched tree/tar.
- Strata: MSD track-id folder letter (id[2]) × year decade from track_metadata.db (unknown year is its own bin)
- Requested tracks: 2500; selected: **2500**; MIDI rule: highest match_score among LMD-matched files for that track; MD5 ascending tie-break via reverse sort.
- Folder letters in the draw: `A,B,C,D,E,F,G,H,I,J,K,L,M,N,O,P,Q,R,S,T,U,V,W,X,Y,Z`.
- This is **not** an alphabetical prefix of `lmd_matched.tar.gz`.

- Frame is unique MSD track ids present in LMD-matched (tree or tar), not match_scores.json alone.
- Not an alphabetical prefix of lmd_matched.tar.gz.
- One (or k) MIDI per track: highest match_scores.json confidence among files in the frame; MD5 tie-break.

## Coverage (track-level)

- `song_hotttnesss`: N=1306 (MSD summary HDF5 / Echo Nest buzz; missingness is real NA).
- `play_count` / `log_play_count`: N=951 (Taste Profile train triplets, ~2011 listening).
- `n_listeners`: N=951.
- `artist_hotttnesss`: N=2481 (secondary, artist-level).
- genre labeled: N=762 (tagtraum_cd2).

## Versus the tar-prefix sample

Previous convenience sample: 800-file prefix of lmd_matched.tar.gz (archive starts at L/…). N=195 tracks / 796 MIDI rows / 9544 windows. Genre (tagtraum CD2c) N=25. `song_hotttnesss` N=0. Strongest |r| was `rhythmic_reflection_symmetry` vs `artist_hotttnesss` at r=0.197 (N=195).

This run: N=2481 tracks / 2481 MIDI rows / 29748 windows. Genre N=762. `song_hotttnesss` N=1306. `play_count` N=951.

The prefix peak pair `rhythmic_reflection_symmetry` vs `artist_hotttnesss` is r=-0.007 here (N=2481), versus r=0.197 on the L-prefix sample. Treat the earlier |r|≈0.20 as a small-N / prefix artifact unless it returns in other draws.

## A. Descriptive

See `A_descriptive.csv` for mean/sd/quartiles of component symmetries, z-coords, contextual breaking, listening, and controls.

## B. Correlations vs popularity / listening

Strongest |Pearson r| among symmetry/breaking features is `contextual_breaking_mean` vs `artist_familiarity` at r=-0.086 (N=2480, FDR p=0.00021075599471189634).
Among duration/density controls, strongest |r| is `note_density_per_beat` vs `log_play_count` at r=0.097 (N=951).
- `song_hotttnesss` (N=1306): strongest |r| is `contextual_breaking_max` at r=-0.051 (FDR p=0.5762049363660449).
- `play_count` (N=951): strongest |r| is `ioi_palindrome_symmetry` at r=0.038 (FDR p=0.6844966360721764).
- `n_listeners` (N=951): strongest |r| is `ioi_palindrome_symmetry` at r=0.044 (FDR p=0.7306159769698916).
- `log_play_count` (N=951): strongest |r| is `mean_established_pattern_confidence` at r=0.056 (FDR p=0.4226215894713985).
- `artist_hotttnesss` (N=2481): strongest |r| is `contextual_breaking_mean` at r=-0.082 (FDR p=0.0006025584624269962).
- `artist_familiarity` (N=2480): strongest |r| is `contextual_breaking_mean` at r=-0.086 (FDR p=0.00021075599471189634).

## C. Nonlinear (exploratory polynomial + running mean)

Quadratic fits and equal-count running means are in `C_nonlinear.json`. Fits are attempted for `song_hotttnesss`, `log_play_count`, and `artist_hotttnesss` when N≥12. Not a GAM; no black-box optimizer.

## D. Genre comparisons

- `R_s`: Kruskal–Wallis H=36.586 on 14 groups, N=760 (Rock=264, Pop=227, Country=63, RnB=45, Rap=18, Latin=27, New Age=8, Jazz=19, Folk=7, Electronic=50, Blues=4, Metal=15, Reggae=5, World=8).
- `P_s`: Kruskal–Wallis H=25.791 on 14 groups, N=760 (Rock=264, Pop=227, Country=63, RnB=45, Rap=18, Latin=27, New Age=8, Jazz=19, Folk=7, Electronic=50, Blues=4, Metal=15, Reggae=5, World=8).
- `contextual_breaking_mean`: Kruskal–Wallis H=32.577 on 14 groups, N=760 (Rock=264, Pop=227, Country=63, RnB=45, Rap=18, Latin=27, New Age=8, Jazz=19, Folk=7, Electronic=50, Blues=4, Metal=15, Reggae=5, World=8).
- `song_hotttnesss`: Kruskal–Wallis H=14.181 on 13 groups, N=486 (Rock=177, Pop=138, Country=45, RnB=25, Rap=10, Latin=16, New Age=8, Jazz=12, Folk=4, Electronic=32, Blues=3, Metal=11, World=5).
- `artist_hotttnesss`: Kruskal–Wallis H=44.563 on 14 groups, N=760 (Rock=264, Pop=227, Country=63, RnB=45, Rap=18, Latin=27, New Age=8, Jazz=19, Folk=7, Electronic=50, Blues=4, Metal=15, Reggae=5, World=8).

## E–G. Space, PCA, clusters

z = (R_s, P_s, R_b, P_b) is plotted in `figures/E_coords_Rs_Ps.png`. PCA loadings: `F_pca_loadings.csv`. Clustering fits **without genre**; genre/popularity are compared after.

## H. Event timing

Mean location of the strongest contextual peak: 0.48 of duration (1 = end). N_songs=2307.

## I. Uncertainty

Bootstrap 95% CIs and permutation tests for selected Pearson r are in `I_uncertainty.csv` (song-level outcomes first when they exist, then artist_hotttnesss).

## Caveats

- Stratified sample of **LMD-matched**, still not a census of the matched tree (116189 MIDI / 31034 tracks) or MSD (~1M).
- LMD-matched is already transcription-biased (Western pop/rock; songs someone wrote as MIDI).
- Echo Nest hotttnesss is ~2010 buzz, not current streams. Taste Profile is ~2011 listening for a subset of songs.
- `song_hotttnesss` is often missing in MSD even when the summary file is joined; that is Echo Nest NA, not a silent drop.
- Unmatched genre/popularity/listening ids are in `exclusions.csv`; songs stay in `songs.csv` unless the MIDI was unreadable.
- Clustering and PCA are descriptive, not a ground-truth taxonomy.

