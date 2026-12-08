backup_heading <- function(title, instruction) {
  div(class = "backup-heading", h1(title), p(instruction))
}

backup_card <- function(title, ...) {
  bslib::card(
    class = "backup-card",
    bslib::card_header(title),
    bslib::card_body(...)
  )
}

backup_actions <- function(...) div(class = "backup-actions", ...)

backup_help <- function(...) {
  tags$details(class = "backup-help",
    tags$summary("How to use and interpret this page."),
    div(class = "backup-help-body", ...)
  )
}

backup_view <- function(id, extra = NULL) {
  selectInput(id, "View", c("Chart" = "chart", "Table" = "table", extra), width = "12rem")
}

backup_reference_counts <- function(analysis) {
  songs <- analysis$songs
  hashes <- songs$midi_md5
  counts <- c(
    tracks = NROW(songs),
    hashes = length(unique(hashes[!is.na(hashes) & nzchar(hashes)])),
    windows = NROW(analysis$windows),
    genre = sum(research_value_recorded(songs$genre) & songs$genre_source %in% "tagtraum_cd2"),
    listening = sum(research_value_recorded(songs$play_count) & research_value_recorded(songs$n_listeners)),
    popularity = sum(research_value_recorded(songs$song_hotttnesss))
  )
  format(counts, big.mark = ",", trim = TRUE, scientific = FALSE)
}

backup_analysis_settings_ui <- function() {
  tags$details(class = "mb-3",
    tags$summary("Analysis settings"),
    p(class = "backup-note", "A window is a short part of the song. Choose its size and how closely a pattern has to match."),
    selectInput("backup_window_mode", "Window layout",
      c("Equal sections across the song" = "count", "Fixed length in beats" = "beats"), selectize = FALSE),
    conditionalPanel("input.backup_window_mode == 'count'",
      numericInput("backup_window_count", "Number of windows", 8, min = 2, max = 128, step = 1)
    ),
    conditionalPanel("input.backup_window_mode == 'beats'",
      numericInput("backup_window_beats", "Window length (quarter-note beats)", 8, min = 0, step = 0.5),
      p(class = "backup-note", "Windows start at the first note. The last window can be shorter. Up to 128 windows per song.")
    ),
    selectInput("backup_rhythm_bins", "Rhythm bins per bar",
      c("16 positions (default)" = "16", "48 positions (finer timing)" = "48"), selectize = FALSE),
    numericInput("backup_active_min", "Minimum fit to activate", 0.70, min = 0, max = 1, step = 0.05),
    numericInput("backup_melodic_min", "Minimum melodic exact-match fraction", 0.50, min = 0, max = 1, step = 0.05),
    p(class = "backup-note", "Rhythm bins are slots within a bar. The exact-match setting checks how much of the melody matches the shift or mirror. The fit setting decides when a pattern with enough evidence counts as active."),
    uiOutput("backup_reanalysis_action")
  )
}

backup_songs_ui <- function(analysis) {
  counts <- backup_reference_counts(analysis)
  coverage <- reference_history_coverage(analysis$reference_history, analysis$songs)
  tagList(
    backup_heading("Song List Viewer and Importer", "New here? Choose Prepared collection, then Load example collection. Pick a song and open Occupation to see its rhythm patterns."),
    bslib::layout_sidebar(
      sidebar = sidebar(
        width = 320,
        radioButtons(
          "data_source", "Song source",
          choices = c("Built-in examples" = "builtin", "Prepared collection" = "collection", "Uploaded MIDI" = "upload",
            "Audio recordings" = "audio")
        ),
        conditionalPanel(
          "input.data_source == 'builtin'",
          radioButtons(
            "backup_catalog", "Built-in song list",
            c("Reference song collection" = "reference", "Examples with detailed results" = "examples"),
            selected = "reference"
          ),
          conditionalPanel("input.backup_catalog == 'examples'",
            p(class = "backup-note", "These are saved results. To try different settings on a sample file, choose Uploaded MIDI and open Try an example MIDI.")
          ),
          conditionalPanel(
            "input.backup_catalog == 'reference'",
            div(
              id = "backup_reference_summary", class = "backup-note",
              p(sprintf(
                "The Million Song Dataset supplies %s recording entries linked to %s files from the Lakh MIDI Dataset. Some recordings share a MIDI file.",
                counts[["tracks"]], counts[["hashes"]]
              )),
              p(sprintf(
                "Genre from Tagtraum CD2 for %s entries. Song popularity from the Million Song Dataset for %s. Play and listener counts from Echo Nest Taste Profile for %s.",
                counts[["genre"]], counts[["popularity"]], counts[["listening"]]
              )),
              if (coverage[["tracks"]] > 0L) p(sprintf("Newer pattern results are available for %s entries. Earlier scores are in Combined Data.",
                format(coverage[["tracks"]], big.mark = ","))) else p("Find earlier scores in Combined Data.")
            ),
            selectInput(
              "backup_reference_view", "Show",
              c("Genre (Tagtraum)" = "genre", "MIDI pattern scores (Lakh)" = "structure", "Recording details (MSD)" = "metadata", "Listening counts (Taste Profile)" = "listening")
            ),
            conditionalPanel("input.backup_reference_view == 'genre'",
              p(class = "backup-note", "A recording may have a second genre label.")
            ),
            conditionalPanel("input.backup_reference_view == 'structure'",
              p(class = "backup-note", "Scores closer to 1 mean the rhythm or mix of note names looks more alike after a shift.")
            ),
            conditionalPanel("input.backup_reference_view == 'metadata'",
              p(class = "backup-note", "Year is the recorded release year. The popularity score comes from the time the data was collected.")
            ),
            conditionalPanel("input.backup_reference_view == 'listening'",
              p(class = "backup-note", "Play count includes repeat plays. Listener count counts each person once in these records.")
            )
          )
        ),
        conditionalPanel(
          "input.data_source == 'collection'",
          actionButton("backup_demo", "Load example collection", class = "btn-primary"),
          tags$a(href = "examples/grouped-demo.zip", download = NA, class = "backup-demo-link", "Download example ZIP"),
          fileInput("collection_zip", "Import a prepared collection ZIP", accept = ".zip"),
          uiOutput("backup_import_status"),
          tags$details(tags$summary("Import details"), uiOutput("collection_import_status"))
        ),
        conditionalPanel(
          "(input.data_source == 'upload' && output.midi_upload_available === true) || (input.data_source == 'audio' && output.backup_audio_available == 'TRUE')",
          backup_analysis_settings_ui()
        ),
        conditionalPanel(
          "input.data_source == 'upload' && output.midi_upload_available === true",
          fileInput("midi_file", "Choose MIDI files", accept = c(".mid", ".midi"), multiple = TRUE),
          tags$details(class = "mb-3",
            tags$summary("Try an example MIDI"),
            selectInput("backup_midi_example", "Example file", MIDI_EXAMPLE_FILES, selectize = FALSE),
            actionButton("backup_analyze_example", "Analyze example MIDI"),
            tags$a(href = "examples/symmetric.mid", download = NA, class = "backup-demo-link", "Download example MIDI")
          ),
          p(class = "backup-note", "Successful analyses stay in this session and are available in Analyzer Kit."),
          uiOutput("upload_status"),
          uiOutput("download_panel")
        ),
        conditionalPanel(
          "input.data_source == 'upload' && output.midi_upload_available === false",
          p("The MIDI engine is unavailable. You can still open a prepared collection ZIP.")
        ),
        conditionalPanel(
          "input.data_source == 'audio'",
          uiOutput("backup_audio_controls"),
          uiOutput("backup_audio_status")
        )
      ),
      backup_card(
        "Songs",
        selectizeInput("backup_piece", "Selected song", choices = NULL, width = "100%"),
        uiOutput("backup_song_status"),
        DT::DTOutput("backup_songs", fill = FALSE)
      )
    ),
    backup_help(
      p("To try the app, choose Prepared collection, click Load example collection and select symmetric.mid. The same song stays selected as you move to the analysis pages."),
      p("A MIDI file stores notes and when they start. Choose Uploaded MIDI to measure your own file. A prepared collection ZIP reopens saved results. Audio recordings can turn audio into MIDI on an installation with a transcription model.")
    )
  )
}

backup_score_ui <- function(family) {
  occupation <- identical(family, "occupation")
  title <- if (occupation) "Occupation Analysis and Scoring" else "Continuation Analysis and Scoring"
  instruction <- if (occupation) {
    "See which parts of the song have a rhythm that matches itself after a shift or a mirror."
  } else {
    "See whether each part repeats, shifts, or mirrors the notes from the part before it."
  }
  view <- paste0("backup_view_", family)
  tagList(
    backup_heading(title, instruction),
    uiOutput(paste0("backup_context_", family)),
    conditionalPanel(
      "output.backup_has_states == 'TRUE'",
      backup_card(
        "Scores by window",
        backup_view(view),
        p(class = "backup-note", "A window is one part of the song. A fit closer to 1 means a closer match."),
        conditionalPanel(paste0("input.", view, " == 'chart'"), uiOutput(paste0("backup_chart_", family))),
        conditionalPanel(
          paste0("input.", view, " == 'table'"),
          DT::DTOutput(paste0("backup_table_", family), fill = FALSE),
          backup_actions(downloadButton(paste0("backup_csv_", family), "Download CSV"))
        )
      )
    ),
    if (occupation) {
      backup_help(
        p("Rotation slides the note starts around a bar, a group of beats. Reflection mirrors the starts inside that bar. The chart shows how closely each version matches the original rhythm."),
        p("Choose Table and check Supported alongside the scores. A quiet part can score high with too few distinct note starts to count as an active pattern."),
        p("For symmetric.mid in the example collection, Reflection stays near 1 across the song. The rhythm keeps matching its mirror.")
      )
    } else {
      backup_help(
        p("Repetition compares the mix of notes in two neighboring parts. Transposition asks whether the pattern matches after moving notes up or down by the same amount. Inversion checks for a mirror, where an upward step becomes an equal downward step."),
        p("The first window has no earlier part to compare. In Table, compare the best fit with the supported fit. Support checks for enough evidence. An active pattern has enough evidence and reaches the fit cutoff."),
        p("Try following the Repetition line for symmetric.mid to see where the mix of notes stays similar.")
      )
    }
  )
}

backup_transform_ui <- function() {
  tagList(
    backup_heading("Transform Data Results", "Find where a rhythm or pitch pattern that fit earlier stops fitting."),
    uiOutput("backup_context_transforms"),
    conditionalPanel(
      "output.backup_has_states == 'TRUE'",
      backup_card(
        "Changes by window",
        div(class = "backup-controls",
          backup_view("backup_view_transforms", c(Transitions = "transitions")),
          conditionalPanel(
            "input.backup_view_transforms != 'transitions'",
            selectInput(
              "backup_transform", "Pattern to follow",
              stats::setNames(STATE_GROUPS, tools::toTitleCase(STATE_GROUPS)),
              selected = "repetition", width = "14rem"
            )
          )
        ),
        conditionalPanel(
          "input.backup_view_transforms != 'transitions'",
          p(class = "backup-note", "A high Breaking score marks a pattern that fit well one window ago and fits poorly here."),
          conditionalPanel("input.backup_view_transforms == 'chart'", uiOutput("backup_chart_transforms")),
          conditionalPanel("input.backup_view_transforms == 'table'", DT::DTOutput("backup_transform_table", fill = FALSE)),
          backup_actions(downloadButton("backup_transform_csv", "Download transform table"))
        ),
        conditionalPanel(
          "input.backup_view_transforms == 'transitions'",
          uiOutput("backup_transitions_panel")
        )
      )
    ),
    backup_help(
      p("Previous fit (C) shows how closely the pattern matched before. Current mismatch (D) shows how different it is here. Breaking (B) is high when both numbers are high."),
      p("Use Table to find the start and end beat of a high point. Choose Transitions to see which patterns stayed, stopped, or started. A negative fit change means the match got weaker."),
      p("Choose asymmetric.mid from the example collection and follow Repetition. The high point marks where a similar mix of notes gives way to a different one.")
    )
  )
}

backup_analyzer_ui <- function(analysis) {
  tagList(
    backup_heading("Transform Data Analyzer Kit", "Pick a question about several songs, then choose which songs and measurements to compare."),
    uiOutput("backup_context_analyzer"),
    collection_comparison_ui(analysis, compact = TRUE),
    backup_help(
      p("Try comparing Rock and Pop from the Reference song collection. Check how many songs in each group have the chosen measurement before you compare the scores."),
      p("Use View to switch between a chart and exact values. Choose one song to open its detailed results, or download the table to keep the comparison.")
    )
  )
}

BACKUP_COMBINED_CHOICES <- c("All details" = "All", "MIDI measurements" = "Structure", "Pattern changes" = "Transform", "Song details" = "Metadata")

backup_combined_ui <- function() {
  tagList(
    backup_heading("Combined Data Viewer", "Find the song’s length, notes, pattern scores, and available recording details in one place."),
    uiOutput("backup_context_combined"),
    backup_card(
      "Song data",
      div(class = "backup-controls",
        selectInput("backup_fields", "Data to show", BACKUP_COMBINED_CHOICES, selected = "All", width = "16rem"),
        conditionalPanel("input.backup_fields == 'legacy'", backup_view("backup_legacy_view"))
      ),
      conditionalPanel("input.backup_fields == 'Structure'",
        p(class = "backup-note", "These values describe the MIDI file, including how long its notes last, how many notes it has, and how closely patterns match.")
      ),
      conditionalPanel("input.backup_fields == 'Transform'",
        p(class = "backup-note", "Peak breaking is the highest break score for each pattern. Open Transform Results to see where that happened.")
      ),
      conditionalPanel("input.backup_fields == 'Metadata'",
        p(class = "backup-note", "These details describe the recording and its MIDI file. Beat grid source tells you whether the file supplied the speed and the number of beats per bar.")
      ),
      conditionalPanel("input.backup_fields == 'Listening'",
        p(class = "backup-note", "These historical Taste Profile counts show total plays and distinct listeners in that sample.")
      ),
      conditionalPanel(
        "input.backup_fields == 'legacy' && input.backup_legacy_view == 'chart'",
        uiOutput("backup_legacy_chart")
      ),
      conditionalPanel(
        "input.backup_fields == 'legacy'",
        p(class = "backup-note", "These are rhythm and pitch scores from an earlier analysis. A high score for Change from earlier windows flags a part that differs from a consistent earlier pattern.")
      ),
      conditionalPanel(
        "input.backup_fields != 'legacy' || input.backup_legacy_view == 'table'",
        DT::DTOutput("backup_combined_table", fill = FALSE)
      ),
      backup_actions(downloadButton("backup_combined_csv", "Download CSV"))
    ),
    backup_help(
      p("Choose what to show. In the Reference song collection, Source tells you where the information came from. Unavailable means there is no recorded value. Zero means a value was recorded as zero."),
      conditionalPanel("input.backup_fields == 'Structure'",
        p("Note span runs from the first note start to the last note end. The estimated seconds use one speed for the whole file, so they can differ from the length of the recording."),
        p("Note count includes each note in a chord. Notes per beat tells you how tightly the notes are packed. A peak position of 0.5 is halfway through the note span.")
      ),
      p("Open Bread · Make It With You from the Reference song collection and choose Earlier window scores. It has 12 results from the earlier method.")
    )
  )
}

backup_history <- function(rows, id) {
  if (is.null(rows) || !"song_id" %in% names(rows)) return(tibble())
  rows[which(rows$song_id == id), , drop = FALSE]
}

BACKUP_WINDOW_LABELS <- c(
  window_index = "Window", start_time = "Start (beats)", end_time = "End (beats)",
  n_notes = "Notes",
  S_rotation = "Rotation", S_reflection = "Reflection",
  S_repetition = "Repetition", S_transposition = "Best transposition fit before evidence check",
  S_inversion = "Best inversion fit before evidence check",
  occupy_actives = "Active patterns", transform_actives = "Active transformations",
  rotation_support_eligible = "Rotation supported", reflection_support_eligible = "Reflection supported",
  rotation_support_reason = "Rotation evidence", reflection_support_reason = "Reflection evidence",
  repetition_support_eligible = "Repetition supported",
  transposition_support_eligible = "Transposition supported", inversion_support_eligible = "Inversion supported",
  rotation_offset = "Rotation shift (bar bins)", reflection_axis = "Reflection axis index (bar grid)",
  transposition_activation_source = "Comparison used for transposition", inversion_activation_source = "Comparison used for inversion",
  transposition_activation_fit = "Supported transposition fit", inversion_activation_fit = "Supported inversion fit",
  transposition_support_alignment_confidence = "Melodic transposition exact-match fraction",
  inversion_support_alignment_confidence = "Melodic inversion exact-match fraction",
  transposition_k = "Pitch shift for best fit (semitones)", inversion_axis = "Pitch mirror index for best fit",
  source_transposition = "Comparison behind best transposition fit", source_inversion = "Comparison behind best inversion fit"
)

BACKUP_TRANSITION_LABELS <- c(
  window_index = "Window",
  occupy_membership_change = "Changes to active rhythms",
  continuation_membership_change = "Changes to active pitch patterns",
  occupy_kept_groups = "Occupation kept", occupy_lost_groups = "Occupation lost", occupy_gained_groups = "Occupation gained",
  continuation_kept_groups = "Continuation kept", continuation_lost_groups = "Continuation lost", continuation_gained_groups = "Continuation gained",
  occupy_establishment_change = "Any active rhythm patterns?", continuation_establishment_change = "Any active pitch patterns?",
  occupy_rotation_score_delta = "Rotation fit change", occupy_reflection_score_delta = "Reflection fit change",
  continuation_repetition_score_delta = "Repetition fit change", continuation_transposition_score_delta = "Transposition fit change",
  continuation_inversion_score_delta = "Inversion fit change",
  transition_type = "Earlier transition label", from_g = "Previous pattern (earlier label)", to_g = "Next pattern (earlier label)",
  temporary_break = "Temporary break (heuristic)", recovered = "Group recovered (heuristic)",
  material_recovered = "Material recovery (heuristic)", recovery_time = "Recovery time (windows)",
  regime_change = "Regime change (heuristic)"
)

backup_table <- function(rows, page_length = 8, labels = NULL, searchable = nrow(rows) > page_length) {
  headings <- names(rows)
  if (length(labels)) {
    friendly <- unname(labels[headings])
    headings <- ifelse(is.na(friendly), headings, friendly)
  }
  numeric_fields <- which(vapply(rows, is.double, logical(1)) & !names(rows) %in% c("window_index", "n_notes"))
  table <- DT::datatable(
    rows, colnames = headings, rownames = FALSE,
    options = list(
      pageLength = page_length, paging = nrow(rows) > page_length, info = nrow(rows) > page_length,
      scrollX = TRUE, autoWidth = TRUE, searching = searchable, lengthChange = FALSE
    )
  )
  if (length(numeric_fields)) table <- DT::formatRound(table, numeric_fields, 3)
  table
}

backup_occupation_evidence <- function(values) {
  labels <- c(eligible = "Enough evidence", rhythm_energy = "No note starts",
    distinct_onsets = "Too few distinct note starts", occupied_beat_classes = "Too few timing positions filled")
  parts <- strsplit(sub("^ineligible:", "", values), ",", fixed = TRUE)
  vapply(parts, function(keys) paste(coalesce(unname(labels[keys]), keys, "—"), collapse = " · "), character(1))
}

backup_chart_ui <- function(rows, keys, id, restriction = NULL) {
  if (length(restriction)) return(p(class = "backup-note", restriction))
  keys <- intersect(keys, names(rows))
  has_values <- any(vapply(rows[keys], function(values) any(is.finite(as.numeric(values))), logical(1)))
  if (!has_values) return(p(class = "backup-note", "No recorded values are available for this chart."))
  plotOutput(id, height = 300)
}

backup_combined_label <- function(fields, reference = FALSE) {
  metrics <- unique(c(METRIC_CATALOG$key, METRIC_CATALOG$canonical, SEQUENTIAL_CATALOG$key, "R_b", "P_b"))
  contextual_types <- c(
    contextual_breaking = "Contextual breaking",
    rhythm_contextual_breaking = "Rhythm contextual breaking",
    pitch_contextual_breaking = "Pitch contextual breaking"
  )
  contextual_summaries <- c(
    mean = "mean score", median = "median score", max = "peak score", variance = "score variance",
    n_events = "event count", breaking_duration_proportion = "fraction of note span at or above cutoff",
    strongest_event_location = "peak position (fraction of note span)",
    mean_event_spacing = "mean gap between event starts (quarter-note beats)",
    min_event_spacing = "shortest gap between event starts (quarter-note beats)"
  )
  contextual_fields <- as.vector(outer(names(contextual_types), names(contextual_summaries), paste, sep = "_"))
  contextual_labels <- as.vector(outer(contextual_types, contextual_summaries, paste, sep = " · "))
  labels <- c(
    "Legacy window trajectory" = "Earlier window scores",
    "State and transition history" = "Pattern results by window",
    duration_seconds = "Note span (estimated seconds)", duration_beats = "Note span (quarter-note beats)",
    tempo_bpm = "Analysis tempo (beats per minute)", beats_per_bar = "Bar length (quarter-note beats)",
    n_notes = "MIDI note count", note_density_per_beat = "Note density (notes per beat)",
    n_pitched = "Pitched note count", n_drum = "Drum note count",
    pitched_density_per_beat = "Pitched-note density (notes per beat)",
    n_windows = "Song-summary window count", window_span_beats = "Span across song-summary windows (quarter-note beats)",
    contextual_event_threshold = "Contextual breaking event cutoff",
    mean_established_pattern_confidence = "Mean confidence in the earlier pattern",
    mean_rhythm_window_symmetry = "Mean rhythm symmetry across song-summary windows",
    mean_pitch_window_symmetry = "Mean pitch symmetry across song-summary windows",
    ioi_palindrome_symmetry = "Symmetry of gaps between note starts",
    z_rhythm_symmetry = "Overall rhythm symmetry (stored copy)", z_pitch_symmetry = "Overall pitch symmetry (stored copy)",
    z_rhythm_breaking = "Rhythm breaking (stored copy)", z_pitch_breaking = "Pitch breaking (stored copy)",
    item_id = "Analysis ID", song_id = "Song ID", source_id = "Source recording ID",
    display_name = "Song name", result_origin = "Analysis origin",
    timing_source = "Beat grid source", timing_note = "Beat grid note",
    msd_track_id = "MSD track ID", msd_song_id = "MSD song ID",
    song_hotttnesss = "Song popularity proxy", artist_hotttnesss = "Artist popularity proxy",
    artist_familiarity = "Artist familiarity proxy", n_listeners = "Listener count", model_id = "Model ID",
    stats::setNames(comparison_measurement_titles(metrics), metrics),
    stats::setNames(contextual_labels, contextual_fields)
  )
  known <- unname(labels[fields])
  if (reference) known <- coalesce(research_measurement_labels(fields), known)
  fallback <- sub("^([[:lower:]])", "\\U\\1", gsub("_", " ", fields, fixed = TRUE), perl = TRUE)
  fallback <- sub(" peak B$", " peak breaking (B)", fallback)
  ifelse(is.na(known), fallback, known)
}

backup_combined_display_values <- function(rows) {
  values <- rows$Value
  measurements <- rows$Category %in% c("Structure", "Transform", "Listening") |
    rows$Field %in% c("match_score", "song_hotttnesss", "artist_hotttnesss", "artist_familiarity")
  numbers <- suppressWarnings(as.numeric(values))
  measured <- which(measurements & is.finite(numbers))
  digits <- ifelse(rows$Field[measured] %in% c("duration_seconds", "duration_beats"), 2L, 3L)
  rounded <- round(numbers[measured], digits)
  tiny <- rounded == 0 & numbers[measured] != 0
  rounded[tiny] <- signif(numbers[measured][tiny], 3L)
  values[measured] <- vapply(seq_along(rounded), function(i) {
    format(rounded[[i]], trim = TRUE, big.mark = ",", scientific = tiny[[i]])
  }, character(1))
  coalesce(values, "—")
}

backup_plot <- function(rows, keys, labels, y_title) {
  keys <- intersect(keys, names(rows))
  shiny::validate(shiny::need(length(keys) > 0, "This measurement is unavailable in the stored history."))
  long <- rows %>%
    select(window_index, all_of(keys)) %>%
    mutate(across(all_of(keys), as.numeric)) %>%
    pivot_longer(all_of(keys), names_to = "measurement", values_to = "score") %>%
    filter(is.finite(score))
  shiny::validate(shiny::need(nrow(long) > 0, "This measurement has no usable observations."))
  long$measurement <- factor(long$measurement, levels = keys, labels = unname(labels[keys]))
  windows <- sort(unique(rows$window_index))
  ticks <- windows[seq(1, length(windows), by = ceiling(length(windows) / 12))]
  ggplot(long, aes(window_index, score, color = measurement)) +
    geom_line(linewidth = 0.8) +
    geom_point(size = 2.5) +
    scale_colour_manual(values = c("#136b5c", "#8a4617", "#425fa3")) +
    scale_x_continuous(breaks = ticks) +
    coord_cartesian(ylim = c(0, 1)) +
    labs(x = "Window (part of the song)", y = y_title, color = NULL) +
    theme_minimal(base_size = 13) +
    theme(legend.position = "bottom", panel.grid.minor = element_blank())
}

backup_recorded_settings <- function(manifest) {
  if (!is.list(manifest)) return(list())
  scalar <- function(x) {
    if (is.numeric(x) && length(x) == 1L && is.finite(x)) x
  }
  thresholds <- if (is.list(manifest$thresholds)) manifest$thresholds
  Filter(Negate(is.null), list(
    window_beats = scalar(manifest$window_beats),
    rhythm_bins = scalar(manifest$rhythm_bins),
    activation_min = scalar(thresholds$ACTIVE_MIN),
    melodic_confidence_min = scalar(thresholds$MELODIC_CONFIDENCE_MIN)
  ))
}

backup_transform_rows <- function(states, group) {
  keys <- paste0(c("C_", "D_", "B_"), group)
  columns <- c("window_index", "start_time", "end_time", keys)
  rows <- states[, intersect(columns, names(states)), drop = FALSE]
  if (!"window_index" %in% names(rows)) return(tibble())
  for (key in setdiff(keys, names(rows))) rows[[key]] <- rep(NA_real_, nrow(rows))
  if (nrow(rows)) rows[rows$window_index == min(rows$window_index), keys] <- NA_real_
  rows
}

backup_combined_rows <- function(piece) {
  metadata_keys <- c(
    "item_id", "song_id", "source_id", "display_name", "title", "artist", "year", "midi_md5",
    "release", "genre", "genre_source", "msd_track_id", "msd_song_id", "match_score",
    "group_label", "result_origin", "input_kind", "timing_source", "timing_note",
    "transcription_method", "transcription_version", "model_id", "attribution",
    "velocity_policy", "song_hotttnesss", "artist_hotttnesss", "artist_familiarity",
    "play_count", "n_listeners"
  )
  listening_keys <- c("play_count", "n_listeners")
  if (isTRUE(piece$reference)) {
    metadata_keys <- c(
      "display_name", "title", "artist", "year", "msd_track_id", "msd_song_id",
      "genre", "genre_extra", "midi_md5", "match_score", "timing_source", "timing_note",
      "song_hotttnesss", "artist_hotttnesss", "artist_familiarity"
    )
  }
  structure_keys <- unique(c(
    "duration_seconds", "duration_beats", "tempo_bpm", "beats_per_bar", "n_notes",
    "note_density_per_beat", METRIC_CATALOG$key, SEQUENTIAL_CATALOG$key,
    structural_numeric_columns(piece$song, min_distinct = 1L)
  ))
  fields <- function(category, keys) {
    vals <- vapply(keys, function(key) {
      value <- piece$song[[key]]
      if (!length(value) || !research_value_recorded(value[[1]], key)) return(NA_character_)
      as.character(value[[1]])
    }, character(1))
    tibble(Category = category, Field = keys, Value = unname(vals))
  }
  peaks <- transform_peak_scores(piece$states)
  combined <- bind_rows(
    fields("Metadata", metadata_keys),
    if (isTRUE(piece$reference)) fields("Listening", listening_keys),
    fields("Structure", setdiff(structure_keys, c(metadata_keys, listening_keys))),
    tibble(
      Category = "Transform",
      Field = c("State and transition history", paste(tools::toTitleCase(STATE_GROUPS), "peak B")),
      Value = c(if (nrow(piece$states)) sprintf("%d windows", nrow(piece$states)) else NA_character_, as.character(peaks))
    )
  )
  if (isTRUE(piece$reference)) {
    combined <- bind_rows(combined, tibble(
      Category = "Structure",
      Field = "Legacy window trajectory",
      Value = if (NROW(piece$legacy)) sprintf("%d windows", NROW(piece$legacy)) else NA_character_
    ))
  }
  combined$Availability <- ifelse(is.na(combined$Value), "Unavailable", "Available")
  if (identical(piece$timing, "assumed-default")) {
    combined$Availability[combined$Field %in% BEAT_GRID_MEASUREMENTS & !is.na(combined$Value)] <- "Assumed beat grid"
    combined$Availability[combined$Field %in% paste(c("Rotation", "Reflection"), "peak B") & !is.na(combined$Value)] <- "Assumed beat grid"
  }
  if (isTRUE(piece$reference)) {
    combined$Source <- research_field_sources(combined$Field)
    from_midi <- combined$Category %in% c("Structure", "Transform") | combined$Field %in% c("timing_source", "timing_note")
    combined$Source[from_midi] <- REFERENCE_SOURCE_NAMES[["lmd"]]
  }
  combined
}

register_backup <- function(input, output, session, analysis, collection, upload, audio = NULL) {
  example_choices <- timeline_select_choices(analysis$validation$states)
  examples <- tibble(
    item_id = unname(example_choices), display_name = names(example_choices),
    result_origin = "Built-in history"
  )
  reference <- reference_comparison_frame(analysis$songs)
  reference$display_name <- ifelse(
    is.na(reference$artist) | !nzchar(reference$artist),
    reference$display_name, paste(reference$artist, reference$display_name, sep = " · ")
  )
  source <- reactive(input$data_source %||% "builtin")
  show_reference <- reactive(identical(source(), "builtin") && identical(input$backup_catalog %||% "reference", "reference"))
  catalog <- reactive({
    switch(source(),
      collection = collection$collection_state$table %||% tibble(),
      upload = upload$catalog(),
      audio = if (is.null(audio)) tibble() else audio$catalog(),
      if (show_reference()) reference else examples
    )
  })

  piece_choices <- reactive({
    rows <- catalog()
    ids <- rows[["item_id"]] %||% character()
    labels <- rows[["display_name"]] %||% character()
    duplicates <- duplicated(labels) | duplicated(labels, fromLast = TRUE)
    labels[duplicates] <- paste(labels[duplicates], ids[duplicates], sep = " · ")
    stats::setNames(ids, labels)
  })

  seen_selection <- reactiveVal(0L)
  seen_upload <- reactiveVal(NULL)
  observeEvent(list(piece_choices(), collection$backup_selection()$serial, upload$latest_id()), {
    choices <- piece_choices()
    ids <- unname(choices)
    requested <- collection$backup_selection()
    matches <- requested$serial > seen_selection() && identical(requested$source, source()) && length(requested$id) && requested$id %in% ids
    recent <- if (identical(source(), "upload")) upload$latest_id()
    select_recent <- length(recent) && recent %in% ids && !identical(recent, seen_upload())
    if (select_recent) seen_upload(recent)
    picked <- if (matches) {
      seen_selection(requested$serial)
      requested$id
    } else if (select_recent) {
      recent
    } else if (length(input$backup_piece) && input$backup_piece %in% ids) {
      input$backup_piece
    } else {
      head(ids, 1)
    }
    updateSelectizeInput(session, "backup_piece", choices = choices, selected = picked, server = TRUE)
    DT::selectRows(DT::dataTableProxy("backup_songs", session = session), NULL)
  }, ignoreNULL = FALSE)

  observeEvent(input$backup_songs_rows_selected, {
    index <- input$backup_songs_rows_selected
    rows <- catalog()
    if (length(index) == 1 && index %in% seq_len(NROW(rows))) {
      id <- rows$item_id[[index]]
      if (!identical(id, input$backup_piece)) {
        # The server must include the selected ID in the options sent to the browser.
        updateSelectizeInput(session, "backup_piece", choices = piece_choices(), selected = id, server = TRUE)
      }
    }
  })

  observeEvent(source(), {
    dataset <- switch(source(), collection = "collection", upload = "upload", audio = "audio", "reference")
    updateRadioButtons(session, "cmp_dataset", selected = dataset)
  })

  selected <- reactive({
    rows <- catalog()
    id <- input$backup_piece %||% ""
    if (!id %in% rows[["item_id"]]) return(NULL)
    song <- rows[match(id, rows$item_id), , drop = FALSE]
    states <- tibble()
    transitions <- tibble()
    legacy <- tibble()
    is_reference <- show_reference()
    note <- NULL
    settings <- NULL
    timing <- as.character(song[["timing_source"]] %||% NA_character_)
    if (source() %in% c("collection", "audio")) {
      bundle <- load_researcher_bundle(song$bundle_dir[[1]])
      if (isTRUE(bundle$ok)) {
        states <- bundle$states
        transitions <- bundle$transitions
        settings <- bundle$manifest
      } else {
        note <- bundle$message
      }
    } else if (source() == "upload") {
      bundle <- upload$piece(id)
      if (!is.null(bundle)) {
        states <- bundle$states
        transitions <- bundle$transitions
        settings <- bundle$manifest
      }
    } else if (is_reference) {
      legacy <- reference_window_rows(analysis$windows, song)
      bundle <- analysis$reference_history$lookup(song$midi_md5)
      if (isTRUE(bundle$ok)) {
        states <- bundle$states
        transitions <- bundle$transitions
        # Several track assignments can share one MIDI. Label the selected export with its track.
        states$song_id <- id
        transitions$song_id <- id
        timing <- bundle$timing_source
        song$timing_source <- timing
        song$timing_note <- bundle$timing_note
      } else {
        note <- bundle$note
      }
    } else {
      song$song_id <- id
      states <- backup_history(analysis$validation$states, id)
      transitions <- backup_history(analysis$validation$transitions, id)
    }
    list(song = song, states = states, transitions = transitions, legacy = legacy, reference = is_reference,
         label = song$display_name[[1]], timing = timing, note = note, settings = backup_recorded_settings(settings))
  })

  history <- reactive({
    piece <- selected()
    shiny::validate(shiny::need(!is.null(piece), "Choose a song in Song List."))
    shiny::validate(shiny::need(nrow(piece$states) > 0, piece$note %||% "State and transition history unavailable."))
    piece$states
  })

  context <- function(legacy_hint = FALSE) {
    piece <- selected()
    if (is.null(piece)) return(p(class = "backup-note", "Choose a song in Song List."))
    tagList(
      div(class = "backup-context",
        strong(piece$label),
        span(if (NROW(piece$states)) {
          sprintf("%s pattern results for %d windows", if (piece$reference) "Newer" else "Song", NROW(piece$states))
        } else "No detailed pattern results for this song"),
        if (NROW(piece$states) && !NROW(piece$transitions)) span("No saved changes between windows"),
        if (piece$reference) span(if (NROW(piece$legacy)) {
          suffix <- if (legacy_hint) " · see Combined Data" else ""
          sprintf("%d windows from the earlier analysis%s", NROW(piece$legacy), suffix)
        } else "Earlier window scores unavailable"),
        if (identical(piece$timing, "assumed-default")) span("Beat grid assumed")
      ),
      if (NROW(piece$states) && length(piece$settings)) {
        settings <- piece$settings
        text_parts <- c(
          if (length(settings$window_beats)) sprintf("%g beats per window", settings$window_beats),
          sprintf("%g rhythm bins per bar", settings$rhythm_bins),
          sprintf("Activation fit ≥ %.2f", settings$activation_min),
          sprintf("Melodic exact-match fraction ≥ %.2f", settings$melodic_confidence_min)
        )
        p(class = "backup-note", paste(text_parts, collapse = " · "))
      },
      if (!is.null(piece$note)) p(class = "backup-note", piece$note)
    )
  }
  output$backup_import_status <- renderUI({
    notice <- collection$collection_state$import_message
    items <- collection$collection_state$report$items
    if (length(notice) && nzchar(notice)) {
      return(p(class = "backup-note", role = "status", notice))
    }
    if (length(items)) {
      ready <- sum(vapply(items, function(item) isTRUE(item$ready), logical(1)))
      p(class = "backup-note", role = "status", sprintf("%d ready · %d failed", ready, length(items) - ready))
    }
  })
  output$backup_has_states <- renderText(as.character(NROW(selected()$states) > 0L))
  outputOptions(output, "backup_has_states", suspendWhenHidden = FALSE)
  output$backup_song_status <- renderUI(context())
  output$backup_context_occupation <- renderUI(context(legacy_hint = TRUE))
  output$backup_context_continuation <- renderUI(context(legacy_hint = TRUE))
  output$backup_context_transforms <- renderUI(context(legacy_hint = TRUE))
  output$backup_context_analyzer <- renderUI(context())
  output$backup_context_combined <- renderUI(context())

  output$backup_songs <- DT::renderDT({
    rows <- catalog()
    empty <- switch(source(), upload = "Choose MIDI files to analyze.",
      audio = "Transcribe audio recordings to see their analyses here.", "Import a collection or choose another source.")
    shiny::validate(shiny::need(nrow(rows) > 0, empty))
    is_reference <- show_reference()
    if (is_reference) {
      view <- input$backup_reference_view %||% "genre"
      fields <- switch(view,
        structure = c("rhythmic_rotational_symmetry", "pitch_transpositional_symmetry"),
        metadata = c("year", "msd_track_id", "song_hotttnesss"),
        listening = c("play_count", "n_listeners"),
        c("genre", "genre_extra")
      )
      fields <- intersect(fields, names(rows))
      show <- rows[, c("display_name", fields), drop = FALSE]
      for (key in fields) {
        show[[key]][!research_value_recorded(show[[key]], key)] <- NA
        if (view == "structure") show[[key]] <- signif(show[[key]], 4)
      }
      labels <- if (view == "structure") {
        paste0(comparison_measurement_titles(fields), " (LMD)", recycle0 = TRUE)
      } else {
        research_measurement_labels(fields)
      }
      names(show) <- c("Song", labels)
    } else if (source() == "audio") {
      show <- tibble("Recording and model" = rows$display_name)
    } else {
      fields <- c(Song = "display_name", Group = "group_label", "Analysis origin" = "result_origin",
                  "Transcription method" = "transcription_method")
      fields <- fields[fields %in% names(rows)]
      show <- rows[, fields, drop = FALSE]
      names(show) <- names(fields)
    }
    if ("Analysis origin" %in% names(show)) {
      origin <- c(newly_processed = "Prepared analysis", cached = "Cached analysis", direct_upload = "Uploaded MIDI")
      friendly <- unname(origin[show[["Analysis origin"]]])
      show[["Analysis origin"]] <- coalesce(friendly, show[["Analysis origin"]])
    }
    DT::datatable(
      show, rownames = FALSE, selection = "single",
      options = list(
        pageLength = 8, scrollX = TRUE, searching = TRUE, lengthChange = FALSE,
        columnDefs = if (is_reference) list(list(targets = "_all", defaultContent = "Unavailable"))
      )
    )
  })

  occupation <- reactive({
    rows <- history()
    fields <- c("window_index", "start_time", "end_time", OCCUPY_KEYS, "occupy_actives",
      "rotation_support_eligible", "rotation_support_reason", "reflection_support_eligible", "reflection_support_reason",
      "rotation_offset", "reflection_axis")
    rows[, intersect(fields, names(rows)), drop = FALSE]
  })
  continuation <- reactive({
    rows <- history()
    fields <- c("window_index", "start_time", "end_time", CONTINUATION_KEYS, "transform_actives",
      "repetition_support_eligible", "transposition_support_eligible", "inversion_support_eligible",
      "transposition_activation_source", "inversion_activation_source", "transposition_activation_fit", "inversion_activation_fit",
      "transposition_support_alignment_confidence", "inversion_support_alignment_confidence",
      "transposition_k", "source_transposition", "inversion_axis", "source_inversion")
    rows <- rows[, intersect(fields, names(rows)), drop = FALSE]
    rows[rows$window_index == min(rows$window_index), intersect(CONTINUATION_KEYS, names(rows))] <- NA_real_
    rows
  })
  grid_restriction <- function() {
    if (identical(selected()$timing, "assumed-default")) {
      paste(RESTRICTED_GRID_MESSAGE, "The table shows stored scores.")
    }
  }
  output$backup_chart_occupation <- renderUI({
    backup_chart_ui(occupation(), OCCUPY_KEYS, "backup_plot_occupation", grid_restriction())
  })
  output$backup_chart_continuation <- renderUI({
    backup_chart_ui(continuation(), CONTINUATION_KEYS, "backup_plot_continuation")
  })
  output$backup_plot_occupation <- renderPlot({
    rows <- occupation()
    shiny::validate(shiny::need(!identical(selected()$timing, "assumed-default"), RESTRICTED_GRID_MESSAGE))
    backup_plot(rows, OCCUPY_KEYS, setNames(c("Rotation", "Reflection"), OCCUPY_KEYS), "Pattern fit (0–1)")
  })
  output$backup_table_occupation <- DT::renderDT({
    rows <- occupation()
    for (key in intersect(c("rotation_support_reason", "reflection_support_reason"), names(rows))) {
      rows[[key]] <- backup_occupation_evidence(rows[[key]])
    }
    backup_table(rows, labels = BACKUP_WINDOW_LABELS)
  })
  output$backup_plot_continuation <- renderPlot({
    backup_plot(continuation(), CONTINUATION_KEYS, setNames(c("Repetition", "Transposition", "Inversion"), CONTINUATION_KEYS), "Pattern fit (0–1)")
  })
  output$backup_table_continuation <- DT::renderDT({
    rows <- continuation()
    labels <- c(melody = "Melody in order", chroma = "Mix of note names", none = "No comparison available")
    source_fields <- c("source_transposition", "source_inversion", "transposition_activation_source", "inversion_activation_source")
    for (key in intersect(source_fields, names(rows))) {
      rows[[key]] <- coalesce(unname(labels[rows[[key]]]), rows[[key]])
    }
    backup_table(rows, labels = BACKUP_WINDOW_LABELS)
  })

  score_download <- function(rows, filename) {
    downloadHandler(
      filename = filename,
      content = function(file) {
        piece <- selected()
        show <- add_column(rows(), item_id = piece$song$item_id[[1]], .before = 1)
        for (key in setdiff(names(piece$settings), names(show))) {
          show[[key]] <- rep(piece$settings[[key]], NROW(show))
        }
        if (isTRUE(piece$reference)) {
          reference_fields <- c("msd_track_id", "msd_song_id", "midi_md5", "timing_source", "timing_note")
          for (key in setdiff(reference_fields, names(show))) {
            show[[key]] <- rep(piece$song[[key]][[1]] %||% NA_character_, NROW(show))
          }
        }
        write_csv(show, file)
      }
    )
  }
  output$backup_csv_occupation <- score_download(occupation, "occupation-scores.csv")
  output$backup_csv_continuation <- score_download(continuation, "continuation-scores.csv")

  transform <- reactive({
    group <- input$backup_transform %||% "repetition"
    shiny::validate(shiny::need(group %in% STATE_GROUPS, "Choose a transform."))
    backup_transform_rows(history(), group)
  })
  transform_labels <- reactive({
    group <- input$backup_transform %||% "repetition"
    setNames(c("Previous fit (C)", "Current mismatch (D)", "Breaking (B)"), paste0(c("C_", "D_", "B_"), group))
  })
  output$backup_chart_transforms <- renderUI({
    group <- input$backup_transform %||% "repetition"
    restriction <- if (group %in% c("rotation", "reflection")) grid_restriction()
    backup_chart_ui(transform(), names(transform_labels()), "backup_transform_plot", restriction)
  })
  output$backup_transform_plot <- renderPlot({
    rows <- transform()
    group <- input$backup_transform %||% "repetition"
    if (group %in% c("rotation", "reflection")) {
      shiny::validate(shiny::need(!identical(selected()$timing, "assumed-default"), RESTRICTED_GRID_MESSAGE))
    }
    labels <- transform_labels()
    backup_plot(rows, names(labels), labels, "Score (0–1)")
  })
  output$backup_transform_table <- DT::renderDT(
    backup_table(transform(), labels = c(BACKUP_WINDOW_LABELS, transform_labels()))
  )
  output$backup_transform_csv <- score_download(transform, function() paste0("transform-", input$backup_transform, ".csv"))

  transition_history <- reactive(selected()$transitions)
  transition_fields <- reactive(intersect(names(BACKUP_TRANSITION_LABELS), names(transition_history())))
  output$backup_transitions_panel <- renderUI({
    rows <- transition_history()
    if (!NROW(rows) || length(setdiff(transition_fields(), "window_index")) == 0) {
      return(p(class = "backup-note", "Transition details are unavailable for this song."))
    }
    has_membership <- any(c("occupy_membership_change", "continuation_membership_change") %in% transition_fields())
    tagList(
      p(class = "backup-note", if (has_membership) {
        "Kept, lost, and gained tell you which active patterns stayed, stopped, or started. The app flags patterns that return by applying a rule to the next windows."
      } else {
        "The earlier analysis saved one summary label for each change. A list of which patterns stayed, stopped, or started is unavailable."
      }),
      DT::DTOutput("backup_transitions_table", fill = FALSE),
      backup_actions(downloadButton("backup_transitions_csv", "Download transitions CSV"))
    )
  })
  output$backup_transitions_table <- DT::renderDT({
    rows <- transition_history()
    req(NROW(rows) > 0L, length(transition_fields()) > 0L)
    rows <- rows[, transition_fields(), drop = FALSE]
    event_fields <- intersect(c("occupy_membership_change", "continuation_membership_change",
      "occupy_establishment_change", "continuation_establishment_change", "transition_type"), names(rows))
    labels <- c(initial = "First result", unobserved = "No comparison", unestablished = "No active patterns",
      newly_established = "Patterns became active", lost = "No active patterns now",
      remains_established = "Patterns active in both windows", none = "No change", expanded = "Patterns added",
      contracted = "Patterns dropped", partial_reconfiguration = "Some patterns replaced",
      total_reconfiguration = "All patterns replaced")
    rows[event_fields] <- lapply(rows[event_fields], function(values) {
      coalesce(unname(labels[values]), gsub("_", " ", values, fixed = TRUE))
    })
    backup_table(rows, labels = BACKUP_TRANSITION_LABELS)
  })
  output$backup_transitions_csv <- score_download(transition_history, "window-transitions.csv")

  previous_views <- reactiveVal(c(reference = FALSE, legacy = FALSE))
  observeEvent(selected(), {
    piece <- selected()
    views <- c(reference = isTRUE(piece$reference), legacy = NROW(piece$legacy) > 0L)
    old_views <- previous_views()
    if (identical(old_views, views)) return()
    previous_views(views)
    choices <- BACKUP_COMBINED_CHOICES
    if (views[["reference"]]) choices <- c(choices, "Listening counts" = "Listening")
    if (views[["legacy"]]) choices <- c(choices, "Earlier window scores" = "legacy")
    current <- input$backup_fields %||% "All"
    field <- if (views[["legacy"]] && !old_views[["reference"]]) "legacy" else if (current %in% choices) current else "All"
    updateSelectInput(session, "backup_fields", choices = choices, selected = field)
  }, ignoreNULL = FALSE)

  combined_view <- reactive({
    view <- input$backup_fields %||% "All"
    piece <- selected()
    if (identical(view, "legacy") && !NROW(piece$legacy)) return("All")
    if (identical(view, "Listening") && !isTRUE(piece$reference)) return("All")
    view
  })
  combined <- reactive({
    piece <- selected()
    shiny::validate(shiny::need(!is.null(piece), "Choose a song in Song List."))
    category <- combined_view()
    if (identical(category, "legacy")) return(piece$legacy)
    rows <- backup_combined_rows(piece)
    if (category != "All") rows <- rows[rows$Category == category, , drop = FALSE]
    rows
  })
  output$backup_legacy_chart <- renderUI({
    req(identical(combined_view(), "legacy"))
    backup_chart_ui(combined(), names(LEGACY_TRAJECTORY_METRICS), "backup_legacy_plot")
  })
  output$backup_legacy_plot <- renderPlot({
    req(identical(combined_view(), "legacy"))
    backup_plot(combined(), names(LEGACY_TRAJECTORY_METRICS), LEGACY_TRAJECTORY_METRICS, "Earlier score (0–1)")
  })
  output$backup_combined_table <- DT::renderDT({
    rows <- combined()
    if (identical(combined_view(), "legacy")) {
      return(backup_table(rows, page_length = 12, labels = c(BACKUP_WINDOW_LABELS, LEGACY_TRAJECTORY_METRICS)))
    }
    rows$Value <- backup_combined_display_values(rows)
    rows$Field <- backup_combined_label(rows$Field, reference = isTRUE(selected()$reference))
    categories <- c(BACKUP_COMBINED_CHOICES, "Listening counts" = "Listening")
    rows$Category <- coalesce(names(categories)[match(rows$Category, categories)], rows$Category)
    measurement_heading <- if (identical(combined_view(), "Structure")) "Measurement" else "Measurement or detail"
    backup_table(rows, page_length = 12, labels = c(Field = measurement_heading, Value = "For this song"), searchable = TRUE)
  })
  output$backup_combined_csv <- downloadHandler(
    filename = function() {
      if (identical(combined_view(), "legacy")) "legacy-window-trajectory.csv" else "combined-song-data.csv"
    },
    content = function(file) {
      rows <- combined()
      piece <- selected()
      song <- piece$song
      if (identical(combined_view(), "legacy")) {
        rows <- add_column(rows, midi_md5 = song$midi_md5[[1]], .before = 1)
        rows$Source <- rep(REFERENCE_SOURCE_NAMES[["lmd"]], nrow(rows))
      }
      rows <- add_column(rows, item_id = song$item_id[[1]], .before = 1)
      if (isTRUE(piece$reference)) {
        for (key in setdiff(c("msd_track_id", "msd_song_id", "midi_md5"), names(rows))) {
          rows[[key]] <- rep(song[[key]][[1]] %||% NA_character_, nrow(rows))
        }
      }
      write_csv(rows, file)
    }
  )
}
