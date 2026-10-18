# STA 6106 course report: midi-symmetry

Python measures mathematical symmetries in MIDI. The R Shiny application in `shiny/` is the Statistical Computing project: it lets a user select a window, read the derived state, and compare song-level summaries. The longer exploratory draft remains `docs/MIDTERM_REPORT_DRAFT.md`.

## The research

Pitch and time can match under a small set of actions. Inside one window, occupy asks whether the beat-class histogram is unchanged by rotation or by reflection. From one window to the next, continuation asks whether the new window repeats the previous one, transposes it, or inverts it. A song-level average such as \(R_s\) collapses the file and cannot answer either question.

A group is active only when its fit meets the documented cutoff `ACTIVE_MIN = 0.70` and its support checks pass. Several groups may be active, and none may be. The stored transposition interval and inversion axis are the raw-best parameters. Policy B may activate a different, supported route and leave those parameters in place. Change is reported the same way: occupy and continuation each list the groups kept, lost, and gained. The older single word `transition_type` is retained only as a compatibility label.

## The application

The measurements stay in the Python package. Shiny reads the tables, reacts to the selection, and computes the across-song correlations. The three parts of the assignment are three tabs, not formal namespaced Shiny modules: **Symmetry state**, **Transitions**, and **Across songs**. One `server` function shares the selected window between the first two tabs.

## How the variables are obtained

`parse_midi` turns MIDI messages into notes in memory. From those notes the package builds a 16-bin beat-class histogram, a 12-bin pitch-class histogram, a top-voice contour, and equal-time chroma windows, then the local scores, the support flags, and the factorized transitions. `export_one_midi` writes the song, state, and transition tables. For an upload, `shiny/R/upload.R` starts that command with `system2()` and loads the session files. Those files are not added to the corpus.

The built-in corpus is a different table. `analysis/features/songs.csv` has 2,481 MSD track rows and 2,307 distinct MIDI hashes. `analysis/features/windows.csv` has 29,748 production windows. Those production windows are not the local Step 10/11 state rows. The local examples are 13 timelines of eight windows each. An uploaded file is a third source: one MIDI, for the current session only.

## What each module does

**Local Symmetry Explorer** shows the five scores, the occupy and continuation active sets, and whether the displayed interval is the active supported parameter. Choosing a window filters the stored rows. It does not rescore the file.

**Symmetry Dynamics Explorer** shows the factorized occupy and continuation transition for that same window. The legacy word stays on a separate compatibility strip.

**Across-Song Relationship Explorer** scatters two song-level columns and reports Pearson \(r\), Spearman rho, and \(N\). Columns that are not numeric structural measurements, and pairs that are not finite, are left out. An uploaded song is drawn as an overlay and is excluded from those three statistics. The pair \(R_b\), \(R_s\) raises an identity warning because \(R_b = 1 - R_s\) restates one measurement.

## What the checks do not show

The 23/23 count is a synthetic check that the legacy compatibility word matches its definition on toy pieces. It is not evidence about what listeners hear. The across-song correlations are descriptive. They do not show that one symmetry causes another, or that symmetry causes popularity.
