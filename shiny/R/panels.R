empty_plot <- function(msg) {
  p <- ggplot() +
    annotate("text", x = 0.5, y = 0.5, label = msg) +
    theme_void()
  ggplotly(p)
}

`%||%` <- function(a, b) {
  if (is.null(a) || length(a) == 0 || (length(a) == 1 && is.na(a))) b else a
}

fmt_num <- function(x, digits = 3) {
  if (length(x) == 0 || is.null(x)) return("—")
  vapply(x, function(v) {
    if (is.null(v) || length(v) == 0 || is.na(v)) return("—")
    if (abs(v) >= 0.01 || v == 0) formatC(v, format = "f", digits = digits)
    else formatC(v, format = "e", digits = 2)
  }, character(1))
}

fmt_p <- function(x) {
  if (length(x) == 0 || is.null(x)) return("—")
  vapply(x, function(v) {
    if (is.null(v) || length(v) == 0 || is.na(v)) return("—")
    if (v < 1e-3) formatC(v, format = "e", digits = 2) else formatC(v, format = "f", digits = 3)
  }, character(1))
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
    legacy_banner("Popularity joins are an exploratory corpus study, not a CORE finding."),
    div(
      class = "ms-hero mb-3",
      div(class = "ms-kicker", "Legacy Part 1 · Lakh MIDI × Million Song Dataset"),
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
      h1("Algorithms: occupy, continuation, and B_g,t")
    ),
    bslib::card(
      class = "mb-3",
      bslib::card_body(
        class = "ms-prose",
        p("The prototype does not ask whether a piece is “good,” and it does not collapse a song to “how much symmetry.” It asks ",
          strong("which"), " symmetry/transform is active in a window and whether that continuation is preserved, weakened, broken, transformed, or newly established."),
        p("Times are quarter-note beats. The MIDI time signature sets the bar (default 4/4). General MIDI channel 10 is percussion: it counts for rhythm, not for pitch-class or melody. Empty files are treated as vacuously symmetric."),
        p(span(class = "ms-chip ms-chip-drop", "DROP / COMPAT"),
          tags$code("R_s"), " / ", tags$code("P_s"), " and generic production ",
          tags$code("B_t"), " remain on the 15-metric surface (extract schema 0.6) for plots and old tables. Sequential T/I and per-group ",
          tags$code("B_g,t"), " live beside them (schema 0.8) and are ", strong("not"), " folded into those aggregates.")
      )
    ),
    bslib::accordion(
      open = TRUE,
      bslib::accordion_panel(
        "Occupy vs continuation (the S_t split)",
        div(
          class = "ms-prose",
          p(span(class = "ms-chip ms-chip-occ", "Occupy"),
            " Beat-class rotation and reflection are ", em("within-window necklace occupation"),
            ". A regular 4/4 grid scores both near 1.0 even while the next bar is a transposition. Early drafts labeled T_k sequences as preservation because necklace scores stayed high and rhythm-copy cosine of a transposed phrase is 1."),
          p(span(class = "ms-chip ms-chip-cont", "Continuation"),
            " ", tags$code("S_repetition"), " is chroma-material copy of ",
            tags$code("W_(t−1)"), ", not rhythm copy (", tags$code("S_rhythm_repeat"),
            " is stored beside it). Identity transposition (k = 0) is repetition, not a sequence."),
          p(TI_RAW_SCORE_PROSE),
          p("Soft multi-label: none and multiple allowed; no forced winner.")
        )
      ),
      bslib::accordion_panel(
        "Sequential melody T/I vs renamed distributional PC scores",
        div(
          class = "ms-prose",
          p("Part 1 keys ", tags$code("pitch_transpositional_symmetry"), " / ",
            tags$code("pitch_inversion_symmetry"), " are ", strong("distributional PC-necklace"),
            " scores. Canonical names: ",
            tags$code("pitch_class_transposition_distribution_similarity"), " / ",
            tags$code("pitch_class_inversion_distribution_similarity"),
            ". A shuffled melody with the same histogram can still score high. That mismatch is a validity problem for the old ", em("name"), ", not a bug in the residual."),
          p("Sequential scores (CLI 16–17, not in ", tags$code("P_s"), "): best k ≠ 0 for ",
            tags$code("y_i ≈ x_i + k"), "; best axis a for ", tags$code("y_i ≈ a − x_i (mod 12)"),
            ". Required behaviour (7/7 passed): exact transposition ≈ max; one note change lower; more changes lower; shuffle does not keep the sequential score.")
        )
      ),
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
          p(span(class = "ms-chip ms-chip-drop", "DROP / COMPAT"),
            " Overall rhythmic symmetry ", tags$code("R_s"),
            " averages rotation, reflection, and that IOI palindrome. Validation: Pearson vs IOI palindrome ≈ 0.907. Report components; do not let R_s stand for “rhythm symmetry.”")
        )
      ),
      bslib::accordion_panel(
        "Pitch — distributional necklace (renamed) and melody contour",
        div(
          class = "ms-prose",
          p("Pitched notes (not drums) fill a duration×velocity pitch-class histogram on Z₁₂. ",
            strong("Distributional transpositional symmetry"), " asks whether some non-zero rotation of the chromatic bracelet looks like the original. Whole-tone, diminished, and chromatic aggregates score high; a single tonic scores 0. That is ", em("not"), " “this motive sequences by a fifth.”"),
          p(strong("Distributional inversion symmetry"), " is the reflection of the same bracelet. The diatonic collection is famously inversion-symmetric (axis around D); a tight chromatic cluster is not. Sequential “I inverted the tune” is ", tags$code("melodic_inversion_symmetry"), "."),
          p("Melody is the highest sounding pitch at each onset. Sequential contour symmetry (already in P_s) is 1 minus the better of retrograde and retrograde inversion. ",
            tags$code("P_s"), " still averages the two necklace scores and that contour — sequential T/I are extra fields, not folded in. ",
            span(class = "ms-chip ms-chip-drop", "DROP / COMPAT as primary."))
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
        "Per-group B_g,t = C·D (not a section detector)",
        div(
          class = "ms-prose",
          p("For each g ∈ {rotation, reflection, repetition, transposition, inversion}: ",
            tags$code("C_g,t"), " = confidence g was established; ",
            tags$code("D_g,t"), " = deviation from g’s prediction; ",
            tags$code("B_g,t = C_g,t · D_g,t"),
            ". High B_g means an ", strong("expected established g was violated"),
            ". It is not a verse/chorus label. Production mean-of-priors ",
            tags$code("B_t"), " is unchanged and labeled BASELINE only (Legacy Windows tab)."),
          p("Previous-window ", tags$code("Ŵ = W_(t−1)"), " is the CORE baseline any lag/transform predictor must beat with extra information. ",
            tags$code("periodicity_lag"), " is exploratory: extra vs previous-window only when a longer period is actually present (ABAB).")
        )
      ),
      bslib::accordion_panel(
        "Typed transitions and material recovery",
        div(
          class = "ms-prose",
          p("Transitions are typed, not a generic change bit: preservation, weakening, breaking, transform, new_established. AAAA after warmup is preservation of repetition; through-composed T_k is preservation of transposition."),
          p("A type-only rule g→none→g is not enough: AAABBB is also repetition→none→repetition. Material recovery (pre-break chroma mode vs the returning window) plus persistence ≥ 3 separates a transient glitch from a new instance of the same g-name."),
          p("Generic previous-window distance already separates “MIDI changed” from “MIDI stayed” (Pearson vs typed change ≈ 0.16). The state table says ", em("how"), " it continued.")
        )
      ),
      bslib::accordion_panel(
        "Production contextual B_t (baseline / compat)",
        div(
          class = "ms-prose",
          p(span(class = "ms-chip ms-chip-drop", "DROP / COMPAT as detector"),
            " Large breaking only when prior windows have already established a pattern. Predicted window = mean of priors. C_t is how tightly those priors cluster (0 until two live priors). D_t is 1 − cosine(current, prediction). Irregular-from-the-start music keeps C_t low. See Legacy Windows and analysis/CONTEXTUAL.md. Mean F1 vs synthetic sections was 0.29 (random 0.33).")
        )
      )
    ),
    div(
      class = "caveat mt-3",
      p(strong("Dependence among scores."),
        " overall_* averages component symmetries. rhythmic_symmetry_breaking is exactly 1 − overall_rhythmic_symmetry (and likewise for pitch). Those pairs are not independent tests — keep that in mind when counting “significant” correlations on the legacy popularity tab.")
    )
  )
}

score_card <- function(row, chip_class) {
  bslib::card(
    bslib::card_body(
      span(class = chip_class, sprintf("%s · %s", row$family, row$axis)),
      if (!is.null(row$verdict) && !is.na(row$verdict)) {
        span(class = verdict_chip_class(row$verdict), row$verdict)
      },
      h4(sprintf("%d. %s", row$number, row$title)),
      p(tags$code(row$key), if (!is.null(row$canonical) && !is.na(row$canonical) && row$canonical != row$key) {
        tagList(" · canonical ", tags$code(row$canonical))
      }),
      p(strong(row$direction), " · range ", row$range),
      p(row$definition),
      p(class = "text-muted mb-0", em("In the ear: "), row$musical_example)
    )
  )
}

scores_tab_ui <- function() {
  seq_cards <- lapply(seq_len(nrow(SEQUENTIAL_CATALOG)), function(i) {
    score_card(SEQUENTIAL_CATALOG[i, ], "ms-chip ms-chip-cont")
  })
  cards <- lapply(seq_len(nrow(METRIC_CATALOG)), function(i) {
    row <- METRIC_CATALOG[i, ]
    chip <- if (row$role %in% c("occupy")) {
      "ms-chip ms-chip-occ"
    } else if (row$role %in% c("compat")) {
      "ms-chip ms-chip-drop"
    } else if (row$family %in% c("Breaking", "Compat breaking")) {
      "ms-chip ms-chip-brk"
    } else {
      "ms-chip ms-chip-sym"
    }
    score_card(row, chip)
  })
  tagList(
    div(
      class = "ms-hero mb-3",
      div(class = "ms-kicker", "Schema 0.8 names · extract schema 0.6 still ships 15 keys"),
      h1("Scores: sequential T/I, renamed PC necklaces, compat 15")
    ),
    bslib::layout_column_wrap(
      width = 1 / 4,
      kpi_card("16–17 Sequential T/I", "continuation + parameters", "Not in P_s"),
      kpi_card("3–4 PC necklace", "renamed distributional", "Not sequential T/I"),
      kpi_card("7–8 R_s / P_s", "DROP / COMPAT", "IOI-heavy / mixed necklace"),
      kpi_card("Production B_t", "BASELINE only", "Not a section detector")
    ),
    h3(class = "mt-3", "Sequential continuation (schema 0.8, not in songs.csv aggregates)"),
    p(class = "ms-prose",
      "These cards are the ordered top-voice method. Identity k = 0 is repetition, not a sequence. Melodic support for that method requires alignment length at least 3, exact-match confidence at least 0.50, and at least two exact matches. S_transposition and S_inversion keep the stronger raw fit of the melodic and chroma candidates; Policy B activation uses source-specific support, not this confidence check alone."),
    bslib::layout_column_wrap(width = 1 / 2, !!!seq_cards),
    h3(class = "mt-4", "Part 1 production 15 (legacy surface, with verdicts)"),
    p(class = "ms-prose mt-2",
      "Two families share one run, with opposite “high is interesting” directions on purpose. Keys 3–4 keep their old names in ",
      tags$code("songs.csv"), " as aliases of the renamed distributional constructs. ",
      tags$code("R_s"), " / ", tags$code("P_s"), " are not the research object."),
    bslib::layout_column_wrap(width = 1 / 2, !!!cards)
  )
}

analysis_tab_ui <- function() {
  tagList(
    legacy_banner("Chasing popularity is on the ban list. These correlations are a corpus study, not a CORE finding."),
    div(
      class = "ms-hero mb-3",
      div(class = "ms-kicker", "Legacy Part 1 · score ↔ popularity"),
      h1("Statistical analysis of this sample")
    ),
    p(
      class = "ms-prose",
      "This page is score × popularity. Structural comparisons across songs are on the ",
      strong("Across songs"),
      " tab (Module 3 — Across-Song Relationship Explorer)."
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

# Module 3 — Across-Song Relationship Explorer
# "What patterns and relationships appear across many songs?"
# Structural scatter only. The popularity scatter stays on analysis_tab_ui.
structural_tab_ui <- function(analysis, include_comparison = TRUE) {
  frame <- structural_song_frame(analysis)
  cols <- structural_numeric_columns(frame)
  choices <- structural_choice_labels(cols)
  x_sel <- if ("rhythmic_rotational_symmetry" %in% cols) {
    "rhythmic_rotational_symmetry"
  } else if (length(cols)) {
    cols[[1]]
  } else {
    NULL
  }
  y_sel <- if ("pitch_transpositional_symmetry" %in% cols) {
    "pitch_transpositional_symmetry"
  } else if (length(cols) >= 2) {
    cols[[2]]
  } else {
    x_sel
  }
  src <- structural_source_label(analysis)
  tagList(
    div(
      class = "ms-hero mb-3",
      div(class = "ms-kicker", "Module 3 · Across-Song Relationship Explorer"),
      h1("What patterns and relationships appear across many songs?"),
      p(class = "mb-0", "Structural scatter of song-level measurements. Separate from score × popularity.")
    ),
    bslib::layout_sidebar(
      sidebar = sidebar(
        width = 320,
        h5("Structural pair"),
        if (length(cols) == 0) {
          p(class = "text-muted", "No numeric structural columns were loaded.")
        } else {
          tagList(
            selectInput("struct_x", "X structural variable", choices = choices, selected = x_sel),
            selectInput("struct_y", "Y structural variable", choices = choices, selected = y_sel)
          )
        },
        hr(),
        p(
          class = "text-muted",
          style = "font-size: 0.9rem;",
          "Selectors list numeric song-level structural columns from ",
          tags$code(src),
          ". Ids, paths, genre, year, and popularity fields are excluded. ",
          "Columns with fewer than two distinct finite values are excluded. ",
          "Score × popularity stays on Legacy Part 1 → Popularity analysis."
        )
      ),
      tagList(
        bslib::card(
          class = "mb-3",
          bslib::card_body(
            class = "ms-prose",
            p(corpus_unit_note(frame)),
            p(
              "Pearson r, Spearman rho, and N below use the finite pairs for the selected columns from ",
              tags$code(src),
              ". An uploaded MIDI, when both axes exist on its summary, is drawn as a distinguished overlay and is not included in those statistics. ",
              "The corpus is not a normative population."
            ),
            p(
              "Algebraic identities, including ",
              tags$code("rhythmic_symmetry_breaking = 1 - overall_rhythmic_symmetry"),
              ", ",
              tags$code("pitch_symmetry_breaking = 1 - overall_pitch_symmetry"),
              ", ",
              tags$code("R_b = 1 - R_s"),
              ", and ",
              tags$code("P_b = 1 - P_s"),
              ", are the same measurement written twice. The warning also uses ",
              tags$code("algebraic_identity"),
              " in ", tags$code("feature_correlations.csv"), " when that file is loaded."
            ),
            uiOutput("struct_identity_warning"),
            uiOutput("struct_overlay_note"),
            uiOutput("struct_blurb")
          )
        ),
        uiOutput("uploaded_song_summary"),
        bslib::layout_column_wrap(
          width = 1 / 3,
          kpi_card("N finite pairs", textOutput("struct_n", inline = TRUE)),
          kpi_card("Pearson r", textOutput("struct_r", inline = TRUE)),
          kpi_card("Spearman rho", textOutput("struct_rho", inline = TRUE))
        ),
        bslib::card(
          class = "mt-3 mb-4",
          full_screen = TRUE,
          bslib::card_header("Structural scatter (not the popularity scatter)"),
          bslib::card_body(
            p(
              class = "text-muted",
              "This scatter is the full reference table. An uploaded MIDI is an overlay and is not included in N, Pearson r, or Spearman rho. The group comparison below follows the active dataset and filters."
            ),
            plotly::plotlyOutput("struct_scatter", height = "460px")
          )
        )
      )
    ),
    if (include_comparison) collection_comparison_ui(analysis)
  )
}
