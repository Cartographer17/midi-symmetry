context_tab_ui <- function(analysis) {
  tagList(
    legacy_banner("This table is production mean-of-priors B_t (BASELINE / COMPAT). Transform-specific B_g,t and typed transitions live on the Transitions tab. B_t is not a section-boundary detector."),
    div(
      class = "ms-hero mb-3",
      div(class = "ms-kicker", "Legacy Part 1 · production B_t baseline"),
      h1("Windows and generic contextual breaking")
    ),
    bslib::card(
      class = "mb-3",
      bslib::card_body(
        class = "ms-prose",
        p("Each song is sliced into the same equal-time windows used for form (K in {4,6,8,9,12}). The window table is a first-class export: one row per window, with rhythm/pitch necklace scores ", em("and"), " contextual breaking."),
        p(strong("Production B_t = C_t × D(W_t, predicted_W_t)"),
          " with predicted_W_t = mean of all prior windows. This is labeled ",
          strong("BASELINE"), " only. The research object is per-group ",
          tags$code("B_g,t = C_g,t · D_g,t"),
          " linked to typed transitions — “expected established g was violated,” not “the chorus started.”"),
        p("If a piece is irregular from the first bar, C_t stays low, so B_t stays low even when windows are internally messy. A groove that is then violated has high C_t and high D_t."),
        p(span(class = "ms-chip ms-chip-drop", "DROP / COMPAT"),
          " z = (R_s, P_s, R_b, P_b) is a projection for old plots. Mean F1 of this B_t as a section detector was 0.29 vs random 0.33.")
      )
    ),
    if (is.null(analysis$windows) || nrow(analysis$windows) == 0) {
      div(class = "caveat", p("No window table found. Run ", tags$code("midi-symmetry extract"), " and leave ", tags$code("analysis/features/windows.csv"), " in the repo."))
    } else {
      tagList(
        bslib::layout_column_wrap(
          width = 1 / 3,
          kpi_card("Windows loaded", nrow(analysis$windows)),
          kpi_card("Unique files", length(unique(analysis$windows$midi_md5))),
          kpi_card("Mean B_t", sprintf("%.3f", mean(analysis$windows$contextual_breaking, na.rm = TRUE)))
        ),
        bslib::card(
          class = "mt-3",
          bslib::card_header("Window rows (filterable)"),
          bslib::card_body(DT::DTOutput("window_table"))
        )
      )
    }
  )
}

studies_tab_ui <- function(analysis) {
  st <- analysis$studies
  findings <- st$findings
  tagList(
    legacy_banner("Studies A–I are exploratory corpus descriptions of the Part 1 15-score sample. They must not be read as contradicting CORE symmetry-state findings: R_s / P_s are compat aggregates, popularity is not a target, B_t is not a section detector."),
    div(
      class = "ms-hero mb-3",
      div(class = "ms-kicker", "Legacy Part 1 · analyses A–I"),
      h1("What the feature tables show in this sample")
    ),
    bslib::card(
      class = "mb-3",
      bslib::card_body(
        class = "ms-prose",
        p("These studies read ", tags$code("analysis/features/"), " — MIDI is not re-parsed. Inferential N is unique MSD tracks. Seed 20260914. Sampling is a stratified random draw of tracks from the LMD-matched tree (folder letter × year decade), one highest-confidence MIDI per track. Genre labels are tagtraum CD2 majority where the track id matched; unmatched ids are recorded in exclusions, not dropped from songs. Song-level outcomes are ", tags$code("song_hotttnesss"), " (MSD summary HDF5) and Taste Profile ", tags$code("play_count"),
          " — both exploratory. The post–PR #2 object is local S_t, not a song-level popularity regression.")
      )
    ),
    if (!is.null(findings)) {
      bslib::card(bslib::card_header("Writeup"), bslib::card_body(tags$pre(style = "white-space: pre-wrap;", findings)))
    } else {
      p("No studies/FINDINGS.md yet. Run ", tags$code("midi-symmetry analyze-studies"), ".")
    },
    bslib::layout_column_wrap(
      width = 1 / 2,
      bslib::card(
        bslib::card_header("B. Correlations vs popularity"),
        bslib::card_body(DT::DTOutput("study_B"))
      ),
      bslib::card(
        bslib::card_header("I. Bootstrap CI / permutation"),
        bslib::card_body(DT::DTOutput("study_I"))
      )
    ),
    bslib::layout_column_wrap(
      width = 1 / 2,
      bslib::card(
        bslib::card_header("D. Genre Kruskal–Wallis"),
        bslib::card_body(DT::DTOutput("study_D"))
      ),
      bslib::card(
        bslib::card_header("F. PCA loadings"),
        bslib::card_body(DT::DTOutput("study_F"))
      )
    ),
    bslib::card(
      class = "mt-3",
      bslib::card_header("A. Descriptive distributions"),
      bslib::card_body(DT::DTOutput("study_A"))
    ),
    bslib::card(
      class = "mt-3 mb-4",
      bslib::card_header("Saved figures"),
      bslib::card_body(
        p("E: (R_s, P_s) space. F: PCA. H: strongest contextual peak location."),
        if (dir.exists("../analysis/studies/figures") || dir.exists("www/studies")) {
          tagList(
            tags$img(src = "studies/E_coords_Rs_Ps.png", style = "max-width: 32%;"),
            tags$img(src = "studies/F_pca.png", style = "max-width: 32%;"),
            tags$img(src = "studies/H_event_timing.png", style = "max-width: 32%;")
          )
        } else {
          p(class = "text-muted", "Copy figures into shiny/www/studies/ or open analysis/studies/figures/.")
        }
      )
    )
  )
}
