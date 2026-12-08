backup_methods_ui <- function() {
  tagList(
    h4("Musical patterns and windows", class = "mt-3"),
    p("Symmetry measures how closely a pattern is preserved by a shift or reflection. The app works from MIDI note events. A newer state history typically divides the span from first attack to last note ending into eight equal windows, measured in quarter-note beats."),
    p(strong("Occupation"), " groups note attacks by position in the bar within one window. Rotation measures fit after a circular shift. Reflection measures fit after mirroring those positions around a point on the bar."),
    p(strong("Continuation"), " compares neighboring windows. The first window has no predecessor."),
    tags$ul(
      tags$li(strong("Repetition"), " measures similarity of pitch-class profiles, which group notes across octaves and weight them by duration and velocity."),
      tags$li(strong("Transposition"), " tests whether shifting pitch classes by a common, nonzero interval matches the next window."),
      tags$li(strong("Inversion"), " tests whether mirroring pitches about a pitch-class axis matches the next window.")
    ),
    p("The AAAA repetition and transposition-sequence examples both have rotation fit 1. From window 1, AAAA has repetition fit 1 and the transposition sequence has transposition fit 1."),

    h4("Fit, support, and breaking", class = "mt-3"),
    p("Raw fits range from 0 to 1. Support checks whether there is enough evidence to use a fit. Occupation requires at least three distinct attacks and three occupied bar positions. Repetition requires pitched material and two pitched attacks per window. A silent window can have occupation fit 1 with support absent."),
    p("A group activates with support and a fit that reaches the cutoff, which defaults to 0.70. Several groups can activate together. Transposition and inversion test ordered melody and pitch-class profiles. The raw score and its shift or axis come from the strongest fit. Activation uses the strongest supported fit, which can come from a different source. The melodic support check requires at least three aligned notes, two exact matches, and an exact-match fraction that reaches its separate minimum, which defaults to 0.50."),
    p("Occupation uses 16 or 48 equal rhythm positions per bar. With K positions, reflection axis index a pairs bin i with (a − i) modulo K. Continuation pitch shifts are semitones modulo 12. An inversion axis index a pairs pitch class p with (a − p) modulo 12."),
    p("For each group, expectation (C) is the prior fit. Deviation (D) is 1 minus the current fit. ", tags$code("B = C × D"), " is high when prior fit was strong and current fit is weak. For example, C = 0.80 and D = 0.75 give B = 0.60."),
    p("Breaking uses stored fits independently of activation. When transposition or inversion confidence falls below 0.50, the fit used for C and D is multiplied by confidence. Check support alongside a peak. The first window has no comparison."),
    p("Transitions records occupation and continuation membership separately. Kept groups persist. Lost or gained groups mark membership changes. Fit changes are current minus prior raw scores. The legacy recovery flags look ahead up to two windows for a lost group to return. The material recovery heuristic also checks the dominant pitch class."),

    h4("Whole-piece measures and older trajectories", class = "mt-3"),
    p("Whole-piece pitch-class symmetry compares the pitch profile under shifts or reflections. Sequential melodic scores use pitch order. Repetition and temporal reflection compare chroma across regions of the piece. Overall rhythm and pitch scores combine measures. A breaking value defined as 1 minus an overall score is its complement."),
    p("Older reference trajectories have rhythm and pitch window scores. Their contextual breaking compares each window with an average of earlier windows. Confidence reflects how consistently those earlier windows fit the average and requires at least two with signal. The combined score averages rhythm and pitch breaking."),

    h4("Data and comparisons", class = "mt-3"),
    p("The scored sample uses the original LMD-matched links. For each sampled MSD track, the extract selected one MIDI by match confidence. The MSD track ID links recording metadata and Tagtraum CD2 genre, and the linked MSD song ID brings in Taste Profile totals. A reused MIDI hash repeats the same MIDI evidence across assignments."),
    p("Taste Profile play counts sum the recorded plays for each song in the released train-set triplets. Listener counts tally the listener–song pairs. The MSD song hotttnesss field is a historical Echo Nest popularity score on a separate scale. These fields measure recorded listening or popularity signals. Individual preferences require separate evidence."),
    p("Read medians and spread with the group counts. A relationship uses only rows with both measurements recorded, so its count can be smaller than either source’s coverage. Small groups, repeated files, and incomplete coverage limit generalization. Correlations describe the selected data. Causal claims require a separate study."),
    p("The midterm across-song analysis used descriptive structural comparisons and Pearson and Spearman correlations. Explorer also offers a correlation matrix and a descriptive linear fit. They use rows that have all chosen measurements. The fitted coefficients describe this sample, and the reported R² measures in-sample fit. Use the cohort export to check which rows entered the calculation."),
    p("Transcription methods can assign different pitches, durations, and timings. Compare versions of the same recording to see how sensitive a score is to the method."),

    h4("Timing and interpretation", class = "mt-3"),
    p("An assumed tempo or meter can misplace notes in the bar, so the app limits beat-grid comparisons. Window numbers are local to each piece. Compare boundaries in seconds when versions cover the same excerpt and timing allows a reliable conversion."),
    p("Controlled MIDI examples check that known patterns produce the expected fits. Claims about section boundaries, musical quality, intent, or listener preference need independent evidence.")
  )
}
