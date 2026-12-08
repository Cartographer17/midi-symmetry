legacy_banner <- function(extra = NULL) {
  div(
    class = "legacy-banner mb-3",
    p(
      strong("Legacy Part 1 / exploratory corpus studies."),
      " These views are the early 15-score × popularity sample (N = 2481 MSD tracks).",
      " They are ", em("secondary"), ". Song-level ", tags$code("R_s"), "/", tags$code("P_s"),
      " and generic production ", tags$code("B_t"),
      " are ", strong("DROP / COMPAT"), " — not the research object.",
      " Primary science: ",
      tags$a(href = "#", onclick = "return false;", "Symmetry state"),
      " / Validation verdicts.",
      if (!is.null(extra)) extra
    )
  )
}

overview_tab_ui <- function(analysis) {
  v <- analysis$validation
  n_states <- if (!is.null(v$states)) nrow(v$states) else 0
  n_songs <- if (!is.null(v$states)) length(unique(v$states$song_id)) else 0
  n_checks <- 0
  if (!is.null(v$synthetics) && "passed" %in% names(v$synthetics)) {
    n_checks <- sum(v$synthetics$passed, na.rm = TRUE)
  }
  tagList(
    div(
      class = "ms-hero mb-3",
      div(class = "ms-kicker", "Schema 0.8 · seed 20260915 · no LMD download"),
      h1("Which symmetry is active locally — and how it continues")
    ),
    p(
      class = "ms-prose",
      "Research path: local structure, then temporal transformation, then corpus relationships. ",
      "Local Symmetry Explorer asks which symmetries are present in a passage, with scores, support, and transformation parameters. ",
      "Symmetry Dynamics Explorer asks how those structures persist, weaken, break, recover, or transform. ",
      "Across-Song Relationship Explorer compares structural measurements across songs and describes relationships with other variables. ",
      "Occupation and continuation are distinct measurements. A high raw score is not an active transformation without support. ",
      "Ordered melodic transformation is not a whole-song pitch-class distribution. ",
      "Activation thresholds are documented choices, not an optimized perceptual standard. Controlled algorithm checks are not human perceptual validity."
    ),
    p(
      class = "ms-prose",
      "songs.csv is 2,481 MSD track records with song-level structural measurements and available metadata (2,307 distinct MIDI hashes). ",
      "windows.csv is 29,748 older production-window observations in quarter-note beats. It is not the state and transition history. ",
      "The reference state histories are a separate product: 19,848 state rows and 19,848 transition rows, eight windows on each of the 2,481 track assignments, from one engine run per MIDI hash. ",
      "The 104-row example bundle remains the small built-in timeline set. ",
      "The presentation describes an LMD-matched subset of 45,129 files. This app does not process that subset. ",
      "Prepared example collections demonstrate local analysis and transcription comparison. They do not carry MSD, Tagtraum, or Taste Profile metadata."
    ),
    bslib::layout_column_wrap(
      width = 1 / 4,
      kpi_card("S_t windows", n_states, sprintf("%s example timelines", n_songs)),
      kpi_card("Synthetic checks", sprintf("%s/23", n_checks), "state-transition suite"),
      kpi_card("Previous-window", "CORE baseline", "Ŵ = W_(t−1)"),
      kpi_card("periodicity_lag", "EXPLORATORY", "extra only on true periods")
    ),
    bslib::card(
      class = "mt-3",
      bslib::card_header("Three modules"),
      bslib::card_body(
        class = "ms-prose",
        tags$ol(
          tags$li(
            strong("Module 1 — Local Symmetry Explorer."),
            " What mathematical structure is present here?",
            " Tab: ", strong("Symmetry state"),
            ". One built-in timeline, or one uploaded MIDI, and one window."
          ),
          tags$li(
            strong("Module 2 — Symmetry Dynamics Explorer."),
            " How does structure evolve through the song?",
            " Tab: ", strong("Transitions"),
            ". Step 11 splits occupy and continuation. ",
            tags$code("transition_type"), " stays a legacy compatibility label."
          ),
          tags$li(
            strong("Module 3 — Across-Song Relationship Explorer."),
            " What patterns and relationships appear across many songs?",
            " Tab: ", strong("Analyzer kit"),
            " (structural scatter). Legacy Part 1 → Popularity analysis is the separate score × popularity view."
          )
        )
      )
    ),
    bslib::layout_column_wrap(
      width = 1 / 2,
      bslib::card(
        bslib::card_header("The question that changed"),
        bslib::card_body(
          class = "ms-prose",
          p(strong("Not"), " “how much symmetry does this song have?”"),
          p("Whether we can infer ", strong("which"), " symmetry or transform is active ",
            em("in this window"), ", and detect when music preserves, weakens, breaks, ",
            "transforms, or newly establishes that symmetry."),
          p("Primary object: the time-local vector ", tags$code("S_t"),
            " plus a soft multi-label of active g plus parameters ",
            tags$code("(k, axis, lag)"), " plus per-group ", tags$code("B_g,t = C·D"),
            " plus a typed continuation. Not ", tags$code("z"), ", not a single ",
            tags$code("R_s"), ".")
        )
      ),
      bslib::card(
        bslib::card_header("Occupy vs continuation"),
        bslib::card_body(
          class = "ms-prose",
          p(span(class = "ms-chip ms-chip-occ", "Occupy"),
            " Within-window necklace: ", tags$code("S_rotation"), ", ",
            tags$code("S_reflection"),
            ". A regular 4/4 grid saturates both near 1.0 even while the next bar is a transposition. Occupation is not “the active transform.”"),
          p(span(class = "ms-chip ms-chip-cont", "Continuation"),
            " How ", tags$code("W_t"), " continues ", tags$code("W_(t−1)"), ": ",
            tags$code("S_repetition"), " = chroma-material copy (not rhythm copy)."),
          p(TI_RAW_SCORE_PROSE)
        )
      )
    ),
    bslib::layout_column_wrap(
      width = 1 / 3,
      bslib::card(
        bslib::card_header("Soft multi-label"),
        bslib::card_body(
          class = "ms-prose",
          p("None is allowed (first window, weak irregular). Multiple are allowed (palindromic ostinato = repetition + necklace occupy + often inversion). ",
            strong("No forced winner."), " Dominant g is continuation-first. Uncertainty is kept.")
        )
      ),
      bslib::card(
        bslib::card_header("Legacy / compatibility: combined transition_type (not Step 11 factors)"),
        bslib::card_body(
          class = "ms-prose",
          tags$ul(
            tags$li(strong("Preserve"), " — same g continues (AAAA is repetition; T_k is transposition)."),
            tags$li(strong("Weaken"), " — same g, score drop ≥ 0.12."),
            tags$li(strong("Break"), " — g → none."),
            tags$li(strong("Transform"), " — g1 → g2."),
            tags$li(strong("New established"), " — none → g.")
          ),
          p("Temporary glitch vs regime change needs ", strong("material recovery"),
            " plus persistence ≥ 3. Type-only g→none→g confuses AAABBB with a blip.")
        )
      ),
      bslib::card(
        bslib::card_header("B_g,t is not a section detector"),
        bslib::card_body(
          class = "ms-prose",
          p(tags$code("B_g,t = C_g,t · D_g,t"),
            " is a high prior fit followed by a lower current fit. A peak points to a window worth inspecting. Support and transition membership are the evidence that an active pattern was actually lost. A high score without support does not establish that loss. In asymmetric.mid, repetition breaking reaches 0.9205 at window 7 even though repetition lacked support there."),
          p("Production mean-of-priors ", tags$code("B_t"),
            " mean F1 was 0.29 vs random 0.33. Boundary F1 is DROP / COMPAT, not the objective."),
          p("Previous-window remains the predictor any lag/transform model must beat. Pearson(previous-window D, typed change) ≈ 0.16: which-g is extra ",
            em("labeling"), ", not a stronger change detector.")
        )
      )
    ),
    bslib::card(
      class = "mt-3",
      bslib::card_header("Classification at a glance"),
      bslib::card_body(
        p("From ", tags$code("VALIDATION_FINDINGS.md"),
          ". Open the Validation tab for the full KEEP / DROP table."),
        uiOutput("overview_verdicts")
      )
    ),
    if (!is.null(v$excerpt)) {
      bslib::card(
        class = "mt-3 mb-4",
        bslib::card_header("Findings excerpt (committed, no LMD required)"),
        bslib::card_body(tags$pre(class = "findings-pre", v$excerpt))
      )
    }
  )
}

state_tab_ui <- function(analysis) {
  v <- analysis$validation
  if (is.null(v$states) || nrow(v$states) == 0) {
    return(div(class = "caveat", p("No symmetry_states.csv found. Bundle lives in shiny/data/validation/.")))
  }
  choices <- timeline_select_choices(v$states)
  default_id <- if ("preservation_aaaa" %in% v$states$song_id) "preservation_aaaa" else v$states$song_id[1]
  default_wins <- window_choice_values(v$states$window_index[rows_where(v$states$song_id == default_id)])
  tagList(
    tags$details(
      tags$summary("How to read this timeline"),
      p("Module 1. What mathematical structure is present here?"),
      p("Each window carries an interpretable vector. The plot splits ",
          span(class = "ms-chip ms-chip-occ", "occupy"),
          " (rotation / reflection necklace inside the bar) from ",
          span(class = "ms-chip ms-chip-cont", "continuation"),
          " (how this window continues the previous one). Active g is a ",
          strong("soft multi-label"), ": empty, one, or several. ",
          "S_transposition and S_inversion compare melodic and chroma candidates; Policy B activates the strongest candidate with sufficient source-specific support."),
        p("Compare ", tags$code("preservation_aaaa"), " (continuation = repetition) with ",
          tags$code("transform_sequence"), " (continuation = transposition, occupy still saturated).")
    ),
    bslib::layout_sidebar(
      sidebar = sidebar(
        width = 320,
        conditionalPanel(
          condition = "input.data_source == 'builtin'",
          h5("Example timeline"),
          selectInput("timeline_id", NULL, choices = choices, selected = default_id)
        ),
        conditionalPanel(
          condition = "input.data_source == 'upload' || input.data_source == 'collection'",
          h5("Analysis source"),
          uiOutput("module1_upload_context")
        ),
        selectInput(
          "window_index",
          "Window (window_index)",
          choices = default_wins,
          selected = if (length(default_wins)) default_wins[[1]] else NULL
        ),
        uiOutput("timeline_blurb"),
        hr(),
        p(class = "text-muted", style = "font-size: 0.9rem;",
          "The classifier uses documented defaults, not cuts fitted to labels: ACTIVE_MIN=0.70, WEAK_DROP=0.12, AMBIGUITY_GAP=0.10, and a runner-up floor of 0.65. BROKEN_MAX=0.45 is recorded and is not read by that classifier.")
      ),
      tagList(
        bslib::card(
          class = "mt-3",
          full_screen = TRUE,
          bslib::card_header("S_t — five scores; dotted line marks the selected window"),
          bslib::card_body(
            p("Window 0 has no continuation score. Those continuation points stay blank. They are not drawn as zero."),
            plotly::plotlyOutput("state_s_plot", height = "360px")
          )
        ),
        tags$details(
          tags$summary("More of this timeline"),
        bslib::layout_column_wrap(
          width = 1 / 4,
          kpi_card("n windows", textOutput("state_nwin", inline = TRUE)),
          kpi_card("n active (mean)", textOutput("state_nact", inline = TRUE)),
          kpi_card("dominant g", textOutput("state_dom", inline = TRUE)),
          kpi_card("ambiguous windows", textOutput("state_amb", inline = TRUE))
        ),
        bslib::card(
          class = "mt-3",
          full_screen = TRUE,
          bslib::card_header("Soft multi-label actives (occupy vs transform continuation)"),
          bslib::card_body(plotly::plotlyOutput("state_active_plot", height = "280px"))
        ),
        bslib::card(
          class = "mt-3",
          bslib::card_header("Selected window"),
          bslib::card_body(
            p(class = "ms-prose", RAW_SCORE_GLOSSARY),
            p(
              class = "ms-prose",
              tags$code("transposition_k"), " and ", tags$code("inversion_axis"),
              " are raw-best parameters. The reading column calls one the active supported parameter only when its raw source equals its activation source."
            ),
            DT::DTOutput("state_param_table")
          )
        ),
        bslib::card(
          class = "mt-3 mb-4",
          bslib::card_header("S_t component catalog"),
          bslib::card_body(
            tags$ul(
              lapply(seq_len(nrow(STATE_COMPONENT_CATALOG)), function(i) {
                row <- STATE_COMPONENT_CATALOG[i, ]
                tags$li(
                  span(class = if (row$split == "Occupy") "ms-chip ms-chip-occ" else if (row$split == "Continuation") "ms-chip ms-chip-cont" else "ms-chip ms-chip-expl",
                       row$split),
                  tags$code(row$key), " — ", row$title, ". ", em(row$note)
                )
              })
            )
          )
        )
        )
      )
    )
  )
}

song_history_ui <- function(analysis) {
  tagList(
    h2("Occupation analysis"),
    p("Occupy-side scores for the selected song. The window you pick stays selected on Continuation analysis."),
    uiOutput("opened_song_announcement"),
    uiOutput("history_banner"),
    uiOutput("window_detail_reading"),
    conditionalPanel(
      condition = "output.history_focus == 'trajectory'",
      plotly::plotlyOutput("trajectory_plot", height = "320px"),
      uiOutput("trajectory_note")
    ),
    conditionalPanel(
      condition = "output.history_focus != 'trajectory'",
      state_tab_ui(analysis)
    ),
    actionButton("go_continuation", "Continuation analysis")
  )
}

continuation_ui <- function(analysis) {
  tagList(
    h2("Continuation analysis"),
    p("Continuation is unobserved at the first window. The selected window matches Occupation analysis."),
    uiOutput("continuation_banner"),
    conditionalPanel(
      condition = "output.history_focus != 'trajectory'",
      transitions_tab_ui(analysis)
    )
  )
}

transform_results_ui <- function(analysis) {
  tagList(
    h2("Transform results"),
    p("Per-group B_g,t = C·D is the factorized series for one group. It is not the legacy transition label and not the generic whole-song B_t baseline."),
    uiOutput("transform_song")
  )
}

analyzer_section_ui <- function(analysis) {
  tagList(
    h2("Analyzer kit"),
    analyzer_kit_ui(analysis)
  )
}

combined_viewer_ui <- function() {
  tagList(
    h2("Combined data viewer"),
    p("This table is every song selected in Song list & import. Columns are grouped into metadata, structural measurements, transform results, and provenance. A missing value is marked not stored for this piece."),
    checkboxGroupInput("viewer_lmd", "LMD structural", choices = character(0)),
    checkboxGroupInput("viewer_msd", "MSD metadata", choices = character(0)),
    checkboxGroupInput("viewer_tagtraum", "Tagtraum genre", choices = character(0)),
    checkboxGroupInput("viewer_taste", "Taste Profile listening", choices = character(0)),
    uiOutput("viewer_optional_groups"),
    checkboxGroupInput("viewer_transform", "Transform results", choices = character(0)),
    checkboxGroupInput("viewer_prov", "Provenance", choices = character(0)),
    DT::DTOutput("viewer_table"),
    uiOutput("viewer_export")
  )
}

user_guide_ui <- function() {
  tagList(
    h2("User guide"),
    p(strong("Demo click-path")),
    tags$ol(
      tags$li("Open the app. Song list & import is showing, and the reference corpus is already loaded."),
      tags$li("Under Saved analyses, choose Grouped demo."),
      tags$li("Click a song in the table to select it. Click another song to add it. Click a selected song again to remove it. No modifier key is required."),
      tags$li("Open this song names the one song Open occupation will open. The line under the button says whether that song has a state history, a stored window trajectory, or no history. Other selected songs stay selected."),
      tags$li("Click Open occupation. Pick a window in the Window menu."),
      tags$li("Click Continuation analysis. The same window stays selected for the opened song. If that song has only a stored trajectory, continuation says it is unavailable."),
      tags$li("Open Transform results to see that song's per-group B_g,t. If the song has no state files, the screen says not available."),
      tags$li("Open Analyzer kit. The comparison uses every selected song. Change Question. The song list and the selection stay as they are. If a saved analysis cannot support a pair or has no listening metadata, the chart says so."),
      tags$li("Open Combined data viewer. Choose columns from Metadata, Structural measurements, Transform results, or Provenance. Export table (CSV) writes this table. Export collection (ZIP) writes the selected songs for Prepared collection import."),
      tags$li("Choose None (reference corpus) under Saved analyses to return to the reference list. That menu changes the song list and does not change Data source. Open occupation sets Data source to Prepared collection so the opened song is what Occupation and Continuation read. A failed import is counted beside the table and is not one of the rows.")
    ),
    p("Saved analyses are bundled collections. A prepared ZIP is an import. Uploaded MIDI accepts one or more .mid or .midi files, including on the hosted app, when the engine can start. Audio is not processed. Live audio transcription is off."),
    p("An assumed tempo is not a recovered tempo. Beat and bar scores are withheld when a song in the question uses an assumed default grid."),
    p("Reference songs open their state and transition history. windows.csv remains the older quarter-note trajectory. A symmetry reading with no note onsets is marked.")
  )
}

transitions_tab_ui <- function(analysis) {
  v <- analysis$validation
  if (is.null(v$transitions) || nrow(v$transitions) == 0) {
    return(div(class = "caveat", p("No symmetry_transitions.csv found.")))
  }
  default_id <- "preservation_aaaa"
  if (!is.null(v$states) && nrow(v$states) > 0 && !"preservation_aaaa" %in% v$states$song_id) {
    default_id <- as.character(v$states$song_id[1])
  }
  default_wins <- if (!is.null(v$states) && nrow(v$states) > 0) {
    window_choice_values(v$states$window_index[rows_where(v$states$song_id == default_id)])
  } else {
    character()
  }
  tagList(
    div(
      class = "ms-hero mb-3",
      div(class = "ms-kicker", "Module 2 · Symmetry Dynamics Explorer"),
      h1("How does structure evolve through the song?"),
      p(class = "mb-0", "Transitions · Step 11 factors, with legacy transition_type kept as compatibility")
    ),
    bslib::card(
      class = "mb-3",
      bslib::card_body(
        class = "ms-prose",
        p(tags$code("B_g,t = C_g,t · D_g,t"),
          " is a high prior fit followed by a lower current fit. A peak is a window to inspect. Support and transition membership show whether an active pattern was actually lost. It is ", strong("not"), " a section-boundary detector. Production mean-of-priors ",
          tags$code("B_t"), " stays a labeled baseline (Legacy Windows tab)."),
        p("Previous-window ", tags$code("Ŵ = W_(t−1)"), " is CORE. ",
          tags$code("periodicity_lag"), " is exploratory — extra vs previous-window only on ABAB (mode lag=2)."),
        p("Temporary vs regime: material recovery (pre-break chroma mode vs returning window) plus persistence ≥ 3. AAABBB is repetition→none→repetition of a ", em("new"), " motif."),
        p(
          strong("CURRENT MEMBERSHIP"),
          " (", tags$code("occupy_actives"), " / ", tags$code("transform_actives"),
          ") is the active set in this window. ",
          strong("MEMBERSHIP CHANGE"),
          " (", tags$code("expanded"), ", ", tags$code("contracted"), ", ",
          tags$code("partial_reconfiguration"), ", ", tags$code("total_reconfiguration"),
          ", or ", tags$code("none"),
          ") is how that set differs from the prior window. The two labels answer different questions."
        ),
        conditionalPanel(
          condition = "input.data_source == 'builtin'",
          selectInput(
            "timeline_id_t",
            "Example timeline (synced with Symmetry state)",
            choices = timeline_select_choices(v$states),
            selected = default_id
          )
        ),
        conditionalPanel(
          condition = "input.data_source == 'upload' || input.data_source == 'collection'",
          uiOutput("module2_upload_context")
        ),
        selectInput(
          "window_index_t",
          "Window (synced with Module 1)",
          choices = default_wins,
          selected = if (length(default_wins)) default_wins[[1]] else NULL
        )
      )
    ),
    bslib::card(
      class = "mb-3",
      full_screen = TRUE,
      bslib::card_header("Step 11 · Occupy and continuation (establishment and membership change)"),
      bslib::card_body(
        p(
          class = "ms-prose",
          "Top row is Occupy. Bottom row is Continuation. Color is ",
          strong("membership change"),
          ". The words in each cell are establishment, then membership change. ",
          strong("Current membership"),
          " is the line under the strip and the ", tags$code("occupy_actives"), " / ",
          tags$code("transform_actives"), " columns of the table. ",
          "At the first window, occupy is ", tags$code("initial"),
          " and continuation is ", tags$code("unobserved"),
          "; kept, lost, and gained groups are empty. The dotted line is the Module 1 window."
        ),
        shiny::plotOutput("trans_step11_plot", height = "320px", fill = FALSE),
        uiOutput("trans_step11_caption")
      )
    ),
    bslib::card(
      class = "mb-3",
      bslib::card_header("Step 11 transition table (filterable)"),
      bslib::card_body(
        p(
          class = "ms-prose",
          tags$code("occupy_actives"), " and ", tags$code("transform_actives"),
          " are current membership. ",
          tags$code("occupy_membership_change"), " and ",
          tags$code("continuation_membership_change"),
          " are membership change. The highlighted row is the selected window."
        ),
        DT::DTOutput("trans_step11_table", fill = FALSE)
      )
    ),
    h3("Legacy / compatibility"),
    p(
      class = "ms-prose",
      "The type cards, the ", tags$code("transition_type"),
      " strip, and the table at the bottom are legacy compatibility diagnostics. ",
      "They do not redefine Step 11 establishment or membership change. ",
      tags$code("recovery_time"), ", ", tags$code("material_recovered"), ", ",
      tags$code("temporary_break"), ", ", tags$code("regime_change"),
      ", and ", tags$code("break_duration"), " stay in that legacy table."
    ),
    bslib::layout_column_wrap(
      width = 1 / 6,
      !!!lapply(seq_len(nrow(TRANSITION_TYPE_CATALOG)), function(i) {
        row <- TRANSITION_TYPE_CATALOG[i, ]
        bslib::card(
          bslib::card_body(
            div(class = "ms-kicker", sprintf("Type %s", row$letter)),
            h5(row$title),
            p(class = "mb-0", style = "font-size: 0.9rem;", row$meaning)
          )
        )
      })
    ),
    bslib::layout_column_wrap(
      width = 1 / 2,
      bslib::card(
        class = "mt-3",
        full_screen = TRUE,
        bslib::card_header("Legacy / compatibility: combined transition_type along the timeline"),
        bslib::card_body(plotly::plotlyOutput("trans_type_plot", height = "280px"))
      ),
      bslib::card(
        class = "mt-3",
        full_screen = TRUE,
        bslib::card_header("Per-group B_g,t = C · D (not a chorus detector)"),
        bslib::card_body(plotly::plotlyOutput("trans_b_plot", height = "280px"))
      )
    ),
    conditionalPanel(
      condition = "input.data_source == 'builtin'",
      bslib::layout_column_wrap(
        width = 1 / 2,
        bslib::card(
          class = "mt-3",
          bslib::card_header("Committed example plot"),
          bslib::card_body(
            uiOutput("timeline_png"),
            tags$pre(class = "findings-pre mt-2", textOutput("timeline_md"))
          )
        ),
        bslib::card(
          class = "mt-3",
          bslib::card_header("Synthetic STATE_CASES oracle (23/23 checks)"),
          bslib::card_body(DT::DTOutput("synth_table"))
        )
      ),
      bslib::layout_column_wrap(
        width = 1 / 2,
        bslib::card(
          class = "mt-3",
          bslib::card_header("periodicity_lag vs previous-window (exploratory)"),
          bslib::card_body(
            p(class = "ms-prose",
              "Pitch, K=8 is the headline in FINDINGS: ABAB mode lag=2, extra 0.228. AAAA/ostinato/rotation are lag=1."),
            plotly::plotlyOutput("periodicity_plot", height = "320px")
          )
        ),
        bslib::card(
          class = "mt-3",
          bslib::card_header("State vs generic MIDI change"),
          bslib::card_body(
            p(class = "ms-prose",
              "Which-g is extra labeling. High previous-window D is still ~48% preservation."),
            DT::DTOutput("generic_table")
          )
        )
      )
    ),
    bslib::card(
      class = "mt-3 mb-4",
      bslib::card_header("Legacy / compatibility table (transition_type and recovery diagnostics)"),
      bslib::card_body(DT::DTOutput("trans_table", fill = FALSE))
    )
  )
}

verdicts_tab_ui <- function(analysis) {
  v <- analysis$validation
  tagList(
    div(
      class = "ms-hero mb-3",
      div(class = "ms-kicker", "KEEP / DROP · adviser-approved classification"),
      h1("Validation verdicts")
    ),
    bslib::card(
      class = "mb-3",
      bslib::card_body(
        class = "ms-prose",
        p("Four bins from ", tags$code("VALIDATION_FINDINGS.md"),
          ": ", strong("CORE / READY"), ", ", strong("USEFUL WITH CONDITIONS"),
          ", ", strong("EXPLORATORY ONLY"), ", ", strong("DROP / COMPAT ONLY"),
          ". No LMD scale-up, no popularity chase, no Part 2."),
        p("Part 1 15-metric keys and extract schema 0.6 stay usable. Sequential T/I and ",
          tags$code("B_g,t"), " sit beside them (schema 0.8). ",
          tags$code("R_s"), "/", tags$code("P_s"), " are compatibility aliases of a vector mean.")
      )
    ),
    uiOutput("verdict_cards"),
    bslib::layout_column_wrap(
      width = 1 / 2,
      bslib::card(
        class = "mt-3",
        bslib::card_header("Sequential vs distributional pitch (7/7 checks)"),
        bslib::card_body(
          p(class = "ms-prose",
            "Exact transposition ≈ max sequential T; shuffled same PC histogram does ",
            strong("not"), " keep the sequential score (the necklace score may stay high — that is why it was renamed)."),
          DT::DTOutput("pitch_seq_table"),
          tags$img(src = "validation_plots/pitch_sequence.png", style = "max-width: 100%; margin-top: 0.75rem;")
        )
      ),
      bslib::card(
        class = "mt-3",
        bslib::card_header("Transform-specific C, D, B (group g)"),
        bslib::card_body(
          p(class = "ms-prose",
            "High C and low D: g established and preserved. High C and high D: candidate break/transform of that g. Low C: do not talk about breaking g yet."),
          DT::DTOutput("bg_table"),
          tags$img(src = "validation_plots/transformation_breaking.png", style = "max-width: 100%; margin-top: 0.75rem;")
        )
      )
    ),
    bslib::card(
      class = "mt-3",
      bslib::card_header("Conditional multi-MIDI (report every N; do not cherry-pick)"),
      bslib::card_body(
        p(class = "ms-prose",
          "ALL: n_songs=16, n_midis=58, n_pairs=81. ",
          tags$code("conf_repetition"), " ICC 0.83 already on ALL. Rotation ICC 0.31. ",
          strong("comparable_arrangement"), " collapses to n_songs=4 / n_pairs=4 with near-1 ICCs — arrangement twins, EXPLORATORY, not a license to claim intrinsic song traits."),
        DT::DTOutput("multimidi_table")
      )
    ),
    bslib::card(
      class = "mt-3 mb-4",
      bslib::card_header("Decision for the actual project"),
      bslib::card_body(
        class = "ms-prose",
        tags$ul(
          tags$li(strong("Trustworthy enough to design around:"),
                  " split vector S_t (occupy vs continuation), previous-window as baseline, stored transform parameters, typed transitions as labels of ", em("how"), " continuation happened — on controlled material, with uncertainty kept."),
          tags$li(strong("Primary time-local representation:"),
                  " S_t plus soft actives plus (k, axis, lag) plus B_g plus type. Not z, not a single R_s."),
          tags$li(strong("Contextual breaking"), " = expected established g failed to continue."),
          tags$li(strong("Part 2 is not justified"), " by this pass.")
        )
      )
    )
  )
}
