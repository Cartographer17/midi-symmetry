# STA 6106 course report: midi-symmetry

Python measures mathematical symmetries in MIDI. The R Shiny app in `shiny/` is the Statistical Computing project.

## The research

Inside one window, occupy asks whether the beat-class histogram is unchanged by rotation or by reflection. From one window to the next, continuation asks whether the new window repeats, transposes, or inverts the previous one. A song-level average such as \(R_s\) collapses the file and cannot answer either question.

A group is active only when its fit meets `ACTIVE_MIN = 0.70` and its support checks pass. Several groups may be active, or none. The stored interval and axis are the raw-best parameters. Policy B may activate a different supported route and leave those parameters in place. Occupy and continuation each list the groups kept, lost, and gained. The word `transition_type` is only a compatibility label.

## The application

Shiny reads the Python tables, reacts to the selection, and computes the across-song correlations. The three parts of the assignment are tabs, not formal namespaced Shiny modules: **Symmetry state**, **Transitions**, and **Across songs**. One `server` function shares the selected window between the first two tabs.

## How the variables are obtained

`export_one_midi` is the entry point for one file. It parses the MIDI, runs the song-level analysis and the eight-window state series, and writes the song, state, and transition tables. Inside that series it builds beat-class and pitch-class histograms, a top-voice contour, and chroma windows, then the scores, support flags, and factorized transitions. An upload starts that command from `shiny/R/upload.R` with `system2()`. The session files are not added to the corpus.

`analysis/features/songs.csv` has 2,481 MSD track rows and 2,307 distinct MIDI hashes. `analysis/features/windows.csv` has 29,748 production windows. Those windows are not Step 10/11 state rows. The local examples are 13 timelines of eight windows. An uploaded file is a third source, for the current session only.

## What each module does

**Local Symmetry Explorer** shows the five scores, the active sets, and whether the displayed interval is the active supported parameter. Choosing a window filters stored rows. It does not rescore the file.

**Symmetry Dynamics Explorer** shows the factorized occupy and continuation transition for that window. The legacy word stays on a separate strip.

**Across-Song Relationship Explorer** scatters two song-level columns and reports Pearson \(r\), Spearman rho, and \(N\). An uploaded song is an overlay and is excluded from those statistics. The pair \(R_b\), \(R_s\) warns that \(R_b = 1 - R_s\).

## What the checks do not show

The 23/23 count checks the legacy compatibility word on synthetic pieces. It is not evidence about listeners. The correlations are descriptive. They do not show that one symmetry causes another, or that symmetry causes popularity.
