# Contextual symmetry breaking

Breaking is **not** “this window is internally irregular.” It is:

\[
B_t = C_t \cdot D(W_t, \widehat{W}_t)
\]

- \(\widehat{W}_t\): mean of all **prior** windows (established texture continues).
- \(C_t\): mean cosine of those priors to their mean. \(C_t=0\) until two live priors exist.
- \(D_t = 1-\cos(W_t,\widehat{W}_t)\) on L1-normalized chroma or beat-class histograms.

Irregular-from-the-start music never builds \(C_t\), so \(B_t\) stays small. A repeated groove that is then violated has high \(C_t\) and high \(D_t\).

Rhythm and pitch are computed separately; the combined \(B_t\) is their mean.

Window-local rhythm/pitch symmetries (necklace only) are still stored on each row. Song-level overall \(R_s\) / \(P_s\) remain equal-weight means of the named components (see `midi_symmetry.weights`). Metrics 12–15 of the original 15-score surface still use the older internal+partner local series for continuity; contextual summaries are extra columns.

Assumptions: equal-time windows (not phrase-aware); 16-bin beat-class; duration×velocity pitch-class histograms; drums are rhythm-only; polyphony is kept; melody contour (song-level) quantizes onsets to 1/32 beat.

Experimental v2 predictors (previous window, repeating ABAB, nearest motif, periodicity/lag, transformation-aware) and a separate surprise score \(U_t \approx -\log P(\mathrm{obs}\mid\mathrm{context})\) live in `midi_symmetry.validation.predictors`. They are compared in `analysis/validation/` and are **not** mixed into production \(B_t\) or the extract schema.

Schema 0.8 adds an independent per-group vector \(B_{g,t}=C_{g,t}\cdot D_{g,t}\) (rotation, reflection, repetition, transposition, inversion) in `midi_symmetry.transform_breaking`. Confidence and deviation stay separate. Mean-of-priors remains the labeled **baseline** only.
