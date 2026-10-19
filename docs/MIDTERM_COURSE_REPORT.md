# STA 6106 course report: midi-symmetry

Python measures mathematical symmetries in MIDI. The R Shiny app in `shiny/` is the Statistical Computing project.

## The research

Occupy asks whether a window’s beat-class histogram is unchanged by rotation or reflection. Continuation asks whether the next window repeats, transposes, or inverts it. \(R_s\) cannot answer either question.

Activation requires `ACTIVE_MIN = 0.70` and the support checks. Several groups may be active, or none. Policy B may choose a supported route and leave the raw-best interval and axis unchanged. Each block lists groups kept, lost, and gained. `transition_type` is a compatibility label only.

## The application

**Symmetry state**, **Transitions**, and **Across songs** are tabs in one `server` function, not formal namespaced Shiny modules. The first two tabs share the selected window.

## How the variables are obtained

`export_one_midi` parses one file, runs the song-level and eight-window analyses, and writes the song, state, and transition tables from the histograms, contour, chroma windows, scores, support flags, and factorized transitions. An upload calls it from `shiny/R/upload.R` with `system2()` and stays out of the corpus.

`analysis/features/songs.csv` has 2,481 MSD track rows and 2,307 distinct MIDI hashes. `analysis/features/windows.csv` has 29,748 production windows, not Step 10/11 state rows. Local examples are 13 timelines of eight windows.

## What each module does

Python has already measured the rows. R selects, displays, and computes the statistics.

**Local Symmetry Explorer** shows one window’s five scores, its active groups, and whether the displayed interval is the supported parameter. A reactive filter selects that window; `module1_window_detail()` builds the table, and `pivot_longer()` reshapes the scores for the plot.

**Symmetry Dynamics Explorer** shows how occupy and continuation changed for that same window. `step11_strip_data()` shapes the stored transition fields, and `step11_strip_plot()` draws the occupy and continuation tiles.

**Across-Song Relationship Explorer** reports how two song-level measurements vary together. `structural_points()` keeps finite numeric pairs, `structural_association()` calls `stats::cor()` for Pearson and Spearman, and `corpus_association_ignoring_overlay()` keeps the uploaded overlay out of those statistics.

## What the checks do not show

The 23/23 count checks the legacy word on synthetic pieces, not what listeners hear. The correlations do not show that one symmetry causes another, or that symmetry causes popularity.
