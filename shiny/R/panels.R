`%||%` <- function(a, b) {
  if (is.null(a) || length(a) == 0 || (length(a) == 1 && is.na(a))) b else a
}

fmt_num <- function(x, digits = 3) {
  if (length(x) == 0 || is.null(x) || is.na(x)) return("—")
  if (abs(x) >= 0.01 || x == 0) formatC(x, format = "f", digits = digits)
  else formatC(x, format = "e", digits = 2)
}

fmt_p <- function(x) {
  if (length(x) == 0 || is.null(x) || is.na(x)) return("—")
  if (x < 1e-3) formatC(x, format = "e", digits = 2) else formatC(x, format = "f", digits = 3)
}

stat_row <- function(cors, field, metric) {
  dplyr::filter(cors, .data$popularity_field == field, .data$metric == metric)
}

kpi_card <- function(title, value, subtitle = NULL) {
  bslib::card(
    bslib::card_body(
      class = "p-3",
      div(class = "ms-kicker", title),
      h2(class = "metric-num mb-0", value),
      if (!is.null(subtitle)) p(class = "text-muted mb-0", subtitle)
    )
  )
}

data_tab_ui <- function(analysis) {
  ctx <- analysis$context
  n_tracks <- analysis$n_tracks
  n_midi <- analysis$n_midi
  attempted <- ctx$midi_attempted %||% n_midi
  scored <- ctx$midi_scored %||% n_midi
  corrupt <- ctx$midi_corrupt %||% NA
  n_song <- sum(is.finite(analysis$tracks$song_hotttnesss))
  n_play <- if ("play_count" %in% names(analysis$tracks)) sum(is.finite(analysis$tracks$play_count)) else 0
  sampling <- ctx$sampling %||% "See analysis/features/manifest.json"
  tagList(
    div(
      class = "ms-hero mb-3",
      div(class = "ms-kicker", "Lakh MIDI × Million Song Dataset"),
      h1("What was scored, and what “popularity” means here")
    ),
    bslib::layout_column_wrap(
      width = 1 / 4,
      kpi_card("MIDI files scored", scored, sprintf("%s attempted, %s unreadable", attempted, corrupt)),
      kpi_card("Unique MSD tracks", n_tracks, "Inferential sample (means of sibling MIDIs)"),
      kpi_card("song_hotttnesss N", as.character(n_song), "MSD summary HDF5 (Echo Nest buzz)"),
      kpi_card("Taste Profile N", as.character(n_play), "play_count from train triplets")
    ),
    bslib::layout_column_wrap(
      width = 1 / 2,
      bslib::card(
        bslib::card_header("Two corpora, one join"),
        bslib::card_body(
          class = "ms-prose",
          p(strong("Lakh MIDI Dataset (LMD)"), " is about 176,000 MIDI transcriptions. ",
            strong("LMD-matched"), " is the slice aligned to Million Song Dataset recordings. Paths look like ",
            tags$code("lmd_matched/A/A/B/<MSD_TRACK_ID>/<md5>.mid"),
            "."),
          p(strong("Million Song Dataset (MSD)"), " is metadata and audio ", em("features"),
            " for about one million commercial recordings — not a MIDI corpus, and this project does not download MSD audio. Echo Nest ",
            tags$code("song_hotttnesss"), " is buzz, not streams. Taste Profile triplets are song-level listening (~2011)."),
          p("The join is the MSD track id. LMD-matched already encodes it in the folder name. Official ",
            tags$code("match_scores.json"),
            " maps each MSD id to MIDI MD5 hashes with a DTW confidence. Several MIDI files can match one recording; they are alternative transcriptions, not independent songs.")
        )
      ),
      bslib::card(
        bslib::card_header("This sample — not the population"),
        bslib::card_body(
          class = "ms-prose",
          p(ctx$archive %||% "Stratified random sample of unique MSD tracks from the LMD-matched tree (not a tar prefix)."),
          p(sprintf(
            "%s files were readable (%s corrupt). After averaging scores per MSD track, N = %s. Do not read these correlations as facts about all matched files or the million-song catalog.",
            scored, corrupt, n_tracks
          )),
          p(class = "text-muted", sampling),
          div(
            class = "caveat",
            p(strong("Matching and selection bias."),
              " MIDI exists for songs someone bothered to transcribe — skewed toward Western pop/rock and well-known catalogs. Weak DTW matches can pair the wrong recording. Echo Nest hotttnesss is not Spotify streams.")
          )
        )
      )
    ),
    bslib::card(
      bslib::card_header("Popularity / listening variables"),
      bslib::card_body(
        p("Primary song-level outcomes are Echo Nest ", tags$code("song_hotttnesss"),
          " (from ", tags$code("msd_summary_file.h5"), ") and Taste Profile ",
          tags$code("play_count"), " / ", tags$code("log_play_count"),
          ". Artist fields are secondary."),
        bslib::layout_column_wrap(
          width = 1 / 3,
          !!!lapply(seq_len(nrow(POPULARITY_CATALOG)), function(i) {
            row <- POPULARITY_CATALOG[i, ]
            n_obs <- NA
            if (!is.null(analysis$summary$popularity_fields[[row$key]])) {
              n_obs <- analysis$summary$popularity_fields[[row$key]]$n_with_popularity
            }
            bslib::card(
              bslib::card_body(
                div(class = "ms-kicker", row$level),
                h4(row$title),
                p(tags$code(row$key)),
                p(row$why),
                p(class = "mb-0", strong(sprintf(
                  "N with values (track-level): %s",
                  ifelse(is.na(n_obs), "—", n_obs)
                )))
              )
            )
          })
        )
      )
    )
  )
}

algorithms_tab_ui <- function() {
  tagList(
    div(
      class = "ms-hero mb-3",
      div(class = "ms-kicker", "How the scorer hears a MIDI file"),
      h1("Algorithms, in musical terms")
    ),
    bslib::card(
      class = "mb-3",
      bslib::card_body(
        class = "ms-prose",
        p("midi-symmetry does not try to decide if a piece is “good.” It asks how balanced a transcription is under a few classical symmetries: rotation and reflection of rhythm, transposition and inversion of pitch class, and large-scale palindrome or repeat of formal windows."),
        p("Times are quarter-note beats. The MIDI time signature sets the bar (default 4/4). General MIDI channel 10 is percussion: it counts for rhythm, not for pitch-class or melody. Empty files are treated as vacuously symmetric.")
      )
    ),
    bslib::accordion(
      open = TRUE,
      bslib::accordion_panel(
        "The shared necklace residual",
        div(
          class = "ms-prose",
          p("Rhythm and pitch both start as a histogram on a circle — 16 beat-class bins around the bar, or 12 pitch classes around the octave. After L1 normalization, a residual asks how far the necklace is from a rotated or reflected copy of itself:"),
          tags$ul(
            tags$li("Rotation residual of shift s: half the L1 distance between h[p] and h[(p+s) mod n]. Identity s = 0 is skipped, otherwise every regular grid would look perfect."),
            tags$li("Reflection residual of axis a: half the L1 distance between h[p] and h[(a−p) mod n]. All axes are searched.")
          ),
          p("Each residual lives in [0, 1]. The matching ", strong("symmetry score is 1 − residual"),
            ". Residual 0 is a perfect bracelet; residual 1 is as far as this distance can go.")
        )
      ),
      bslib::accordion_panel(
        "Rhythm — timeline symmetry inside the bar, and IOI palindrome",
        div(
          class = "ms-prose",
          p("Every onset is folded into a 16-bin beat-class histogram (a timeline necklace). ",
            strong("Rotational symmetry"), " is high when the pattern tiles itself under a non-zero spin — four-on-the-floor, a repeating clave. ",
            strong("Reflection symmetry"), " is high when the timeline is a palindrome around some point in the bar (Toussaint-style)."),
          p("Separately, the sequence of inter-onset intervals is compared to its reverse. That whole-span IOI palindrome is not the same as bar-level reflection: a piece can groove symmetrically inside each bar and still accelerate across the form."),
          p("Overall rhythmic symmetry averages rotation, reflection, and that IOI palindrome.")
        )
      ),
      bslib::accordion_panel(
        "Pitch — chromatic necklace and melody contour",
        div(
          class = "ms-prose",
          p("Pitched notes (not drums) fill a duration×velocity pitch-class histogram on Z₁₂. ",
            strong("Transpositional symmetry"), " asks whether some non-zero rotation of the chromatic bracelet looks like the original. Whole-tone, diminished, and chromatic aggregates score high; a single tonic scores 0. That is distributional, not “this motive sequences by a fifth.”"),
          p(strong("Inversion symmetry"), " is the reflection of the same bracelet. The diatonic collection is famously inversion-symmetric (axis around D); a tight chromatic cluster is not."),
          p("Melody is the highest sounding pitch at each onset. Sequential contour symmetry is 1 minus the better of retrograde (the line vs its reverse) and retrograde inversion (pairwise sums hugging one axis). Overall pitch symmetry averages transposition, inversion, and that contour score.")
        )
      ),
      bslib::accordion_panel(
        "Form — equal-time chroma windows",
        div(
          class = "ms-prose",
          p("The piece is sliced into K ∈ {4, 6, 8, 9, 12} equal-time windows (K chosen to sit near the bar count). Each window is a chroma vector."),
          p(strong("Phrase reflection"), " is the mean cosine of window i with window K−1−i — arch form, a harmonic palindrome."),
          p(strong("Repetition / self-similarity"), " takes the best of: first half vs second half (AA), first third vs last third (ABA), and the best positive-lag mean cosine (ostinato or sequence)."),
          p("Windows are equal in time, not phrase-aware. A fermata or a pickup does not get a special cut.")
        )
      ),
      bslib::accordion_panel(
        "Local breaking — when a window fails the global pattern",
        div(
          class = "ms-prose",
          p("A window is hypothesized to be breaking symmetry when it is internally asymmetric ", em("and"),
            " fails to match a global partner (its palindrome pair or a half-cycle repeat):"),
          p("localᵢ = ½ internalᵢ + ½ (1 − max cosine to palindrome partner, half-cycle partner)."),
          p("Internalᵢ is the mean of that window’s pitch-class inversion residual and beat-class reflection residual. Silence is 0, not an event."),
          p("Metrics 12–14 are the mean, max, and population variance of this series. Metric 15 counts ", strong("contiguous runs"),
            " with local ≥ 0.5. A through-composed piece that is wild everywhere is ", em("one"),
            " event, not one per window. The 0.5 cutoff is a labeled hypothesis, checked against the bundled palindrome vs through-composed fixtures.")
        )
      ),
      bslib::accordion_panel(
        "Contextual breaking — B_t = C_t × D",
        div(
          class = "ms-prose",
          p("A separate, first-class definition: large breaking only when prior windows have already established a pattern. Predicted window = mean of priors. C_t is how tightly those priors cluster (0 until two live priors). D_t is 1 − cosine(current, prediction). Irregular-from-the-start music keeps C_t low. See the Windows tab and analysis/CONTEXTUAL.md.")
        )
      )
    ),
    div(
      class = "caveat mt-3",
      p(strong("Dependence among scores."),
        " overall_* averages component symmetries. rhythmic_symmetry_breaking is exactly 1 − overall_rhythmic_symmetry (and likewise for pitch). Those pairs are not independent tests — keep that in mind when counting “significant” correlations.")
    )
  )
}

scores_tab_ui <- function() {
  cards <- lapply(seq_len(nrow(METRIC_CATALOG)), function(i) {
    row <- METRIC_CATALOG[i, ]
    chip <- switch(
      row$family,
      "Symmetry" = "ms-chip ms-chip-sym",
      "Breaking" = "ms-chip ms-chip-brk",
      "ms-chip ms-chip-evt"
    )
    bslib::card(
      bslib::card_body(
        span(class = chip, sprintf("%s · %s", row$family, row$axis)),
        h4(sprintf("%d. %s", row$number, row$title)),
        p(tags$code(row$key)),
        p(strong(row$direction), " · range ", row$range),
        p(row$definition),
        p(class = "text-muted mb-0", em("In the ear: "), row$musical_example)
      )
    )
  })
  tagList(
    div(
      class = "ms-hero mb-3",
      div(class = "ms-kicker", "Convention"),
      h1("All 15 scores")
    ),
    bslib::layout_column_wrap(
      width = 1 / 3,
      kpi_card("1–8 Symmetry", "higher = more symmetric", "Range [0, 1]"),
      kpi_card("9–14 Breaking", "higher = more breaking", "Variance lives in [0, 0.25]"),
      kpi_card("15 Events", "count of runs", "local breaking ≥ 0.5")
    ),
    p(class = "ms-prose mt-2",
      "Two families share one run, with opposite “high is interesting” directions on purpose. The deprecated aliases ",
      tags$code("pitch"), ", ", tags$code("rhythm"), ", and ", tags$code("form"),
      " were breaking residuals; prefer the named 15-metric surface."),
    bslib::layout_column_wrap(width = 1 / 2, !!!cards)
  )
}

analysis_tab_ui <- function() {
  tagList(
    div(
      class = "ms-hero mb-3",
      div(class = "ms-kicker", "Score ↔ popularity"),
      h1("Statistical analysis of this sample")
    ),
    bslib::card(
      class = "mb-3",
      bslib::card_header("What was computed"),
      bslib::card_body(
        class = "ms-prose",
        p("For each of the 15 scores and each popularity field, the Python pipeline pairs complete observations and reports:"),
        tags$ul(
          tags$li(HTML("Pearson <em>r</em> and Spearman ρ, with two-sided p-values from the Fisher z transform.")),
          tags$li("Bonferroni and Benjamini–Hochberg FDR within each popularity field (15 tests), plus FDR across all field × metric tests."),
          tags$li("OLS slope of popularity ~ score, and Pearson partial r given MSD year when year > 0."),
          tags$li("Missing popularity (empty, NaN, negative sentinels) is dropped per pair; 0 is kept as a rare real value.")
        ),
        p("Effect sizes here are small even when FDR flags a pair. Treat the sample size (N tracks) as part of the result, not a footnote.")
      )
    ),
    bslib::layout_column_wrap(
      width = 1 / 4,
      kpi_card("N paired", textOutput("kpi_n", inline = TRUE)),
      kpi_card("Pearson r", textOutput("kpi_r", inline = TRUE)),
      kpi_card("Spearman ρ", textOutput("kpi_rho", inline = TRUE)),
      kpi_card("FDR p (within field)", textOutput("kpi_fdr", inline = TRUE))
    ),
    bslib::card(class = "mt-3", bslib::card_header("This pair"), bslib::card_body(uiOutput("stat_blurb"))),
    bslib::layout_column_wrap(
      width = 1,
      bslib::card(
        full_screen = TRUE,
        bslib::card_header("Scatter (selectable score × popularity)"),
        bslib::card_body(plotly::plotlyOutput("scatter", height = "420px"))
      ),
      bslib::card(
        full_screen = TRUE,
        bslib::card_header("Correlation heatmap"),
        bslib::card_body(plotly::plotlyOutput("heatmap", height = "320px"))
      )
    ),
    bslib::card(
      class = "mt-3",
      bslib::card_header("What stands out (track-level, from the saved tables)"),
      bslib::card_body(uiOutput("highlights"))
    ),
    bslib::card(
      class = "mt-3",
      bslib::card_header("Full correlation table"),
      bslib::card_body(DT::DTOutput("corr_table"))
    ),
    bslib::card(
      class = "mt-3 mb-4",
      bslib::card_header("Caveats to keep next to the plots"),
      bslib::card_body(
        tags$ul(
          tags$li("This is a stratified random sample of LMD-matched tracks, not a census of LMD or MSD."),
          tags$li("MIDI-level p-values (sensitivity unit) are anti-conservative: several files can describe one song."),
          tags$li("Dependent metrics (overall vs 1 − overall) inflate the count of “significant” tests."),
          tags$li("song_hotttnesss and Taste Profile play_count are song-level; artist_hotttnesss is not."),
          tags$li("Echo Nest fields and Taste Profile triplets are ~2010–2011 estimates, not current streams.")
        )
      )
    )
  )
}
