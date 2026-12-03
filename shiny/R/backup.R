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

backup_view <- function(id) {
  selectInput(id, "View", c("Chart" = "chart", "Table" = "table"), width = "12rem")
}

backup_songs_ui <- function() {
  tagList(
    backup_heading("Song List Viewer and Importer", "Choose a source and select a song to analyze."),
    bslib::layout_sidebar(
      sidebar = sidebar(
        width = 320,
        radioButtons(
          "data_source", "Song source",
          choices = c("Built-in examples" = "builtin", "Prepared collection" = "collection", "Uploaded MIDI" = "upload")
        ),
        conditionalPanel(
          "input.data_source == 'builtin'",
          radioButtons(
            "backup_catalog", "Built-in song list",
            c("Examples with histories" = "examples", "Reference corpus" = "reference")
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
          "input.data_source == 'upload' && !output.on_shinyapps",
          fileInput("midi_file", "Choose one MIDI file", accept = c(".mid", ".midi")),
          uiOutput("upload_status"),
          uiOutput("download_panel")
        ),
        conditionalPanel(
          "input.data_source == 'upload' && output.on_shinyapps",
          p("MIDI processing requires the local Python engine. Import a prepared collection ZIP here.")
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
      p("Choose a source, then click a row or use Selected song. The analysis pages follow this selection. The song status lists which window histories are available."),
      p("A prepared ZIP contains analyses that already ran. Some reference songs have older windows only. Raw audio requires local transcription."),
      p(strong("Try it. "), "Load the example collection and select symmetric.mid to see eight state-history windows. The collection includes one intentional import failure.")
    )
  )
}

backup_score_ui <- function(family) {
  occupation <- identical(family, "occupation")
  title <- if (occupation) "Occupation Analysis and Scoring" else "Continuation Analysis and Scoring"
  instruction <- if (occupation) {
    "See rotation and reflection scores within each window."
  } else {
    "See how each window repeats, transposes, or inverts the previous one."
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
        p("Use View to switch between the score trend and exact values. Window bounds in the table are quarter-note beats. Choose Table to download the scores."),
        p("Rotation measures how well the beat pattern matches a shifted version of itself. Reflection measures mirror symmetry within the window. Higher scores indicate a closer match. Check the support columns before interpreting a score. An assumed beat grid can distort both measurements."),
        p(strong("Try it. "), "Open symmetric.mid and find windows where the reflection score stays high.")
      )
    } else {
      backup_help(
        p("Use View to see the score trend or open the table and download the scores. Window bounds are quarter-note beats. The first window has no previous window to compare."),
        p("Higher scores mean a closer fit for material repetition, pitch shift, or pitch inversion. The table shows supported transformations and identifies the evidence behind transposition and inversion. A high raw score can have insufficient support."),
        p(strong("Try it. "), "Open symmetric.mid and inspect the first scored transition for a strong repetition fit.")
      )
    }
  )
}

backup_transform_ui <- function() {
  tagList(
    backup_heading("Transform Data Results", "Find where an established pattern changes in the selected song."),
    uiOutput("backup_context_transforms"),
    conditionalPanel(
      "output.backup_has_states == 'TRUE'",
      backup_card(
        "Breaking by window",
        div(class = "backup-controls",
          selectInput(
            "backup_transform", "Transformation",
            stats::setNames(STATE_GROUPS, tools::toTitleCase(STATE_GROUPS)),
            selected = "repetition", width = "14rem"
          ),
          backup_view("backup_view_transforms")
        ),
        conditionalPanel("input.backup_view_transforms == 'chart'", uiOutput("backup_chart_transforms")),
        conditionalPanel("input.backup_view_transforms == 'table'", DT::DTOutput("backup_transform_table", fill = FALSE)),
        backup_actions(downloadButton("backup_transform_csv", "Download transform table"))
      )
    ),
    backup_help(
      p("Select a transformation, then choose Chart or Table. The download contains all stored windows for that transformation."),
      p("Expectation (C) measures how established the pattern was. Deviation (D) measures how far the current window departs from it. Breaking (B) is C × D. The first window has no preceding comparison. A peak marks a window to inspect and cannot identify a section boundary on its own."),
      p(strong("Try it. "), "Choose Repetition for symmetric.mid and compare expectation with deviation before interpreting the breaking score.")
    )
  )
}

backup_analyzer_ui <- function(analysis) {
  tagList(
    backup_heading("Transform Data Analyzer Kit", "Choose a question and compare songs with the measurements it requires."),
    uiOutput("backup_context_analyzer"),
    collection_comparison_ui(analysis, compact = TRUE),
    backup_help(
      p("Choose a comparison dataset and a question. View switches between the available result formats. Select individual songs to inspect their rows or download their original analysis files."),
      p("Read the measurement definition and usable song counts before comparing results. Small groups and repeated versions of the same recording limit what the comparison can show. Unsupported or missing measurements stay unavailable."),
      p(strong("Try it. "), "Compare Example and Piano under Group distributions. Then choose Transcription comparisons to inspect the two cached versions of the Bach excerpt.")
    )
  )
}

BACKUP_COMBINED_CHOICES <- c("All", "Structure", "Transform", "Metadata")

backup_combined_ui <- function() {
  tagList(
    backup_heading("Combined Data Viewer", "Review the selected song’s measurements, transform summaries, and metadata."),
    uiOutput("backup_context_combined"),
    backup_card(
      "Song data",
      div(class = "backup-controls",
        selectInput("backup_fields", "Data to show", BACKUP_COMBINED_CHOICES, selected = "All", width = "16rem"),
        conditionalPanel("input.backup_fields == 'legacy'", backup_view("backup_legacy_view"))
      ),
      conditionalPanel(
        "input.backup_fields == 'legacy' && input.backup_legacy_view == 'chart'",
        uiOutput("backup_legacy_chart")
      ),
      conditionalPanel(
        "input.backup_fields != 'legacy' || input.backup_legacy_view == 'table'",
        DT::DTOutput("backup_combined_table", fill = FALSE)
      ),
      backup_actions(downloadButton("backup_combined_csv", "Download CSV"))
    ),
    backup_help(
      p("Choose a field category to filter the selected song’s data. The CSV includes the current category or the full legacy trajectory."),
      p("Transform peaks summarize finite stored breaking scores after the first window. Reference songs can have older rhythm, pitch, and contextual-breaking windows even when newer state and transition histories are unavailable. Window bounds are quarter-note beats."),
      p(strong("Try it. "), "Select Bread · Make It With You from the reference corpus and choose Legacy window trajectory to see its 12 stored windows.")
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
  S_repetition = "Repetition", S_transposition = "Transposition", S_inversion = "Inversion",
  occupy_actives = "Active patterns", transform_actives = "Active transformations",
  rotation_support_eligible = "Rotation supported", reflection_support_eligible = "Reflection supported",
  rotation_support_reason = "Rotation evidence", reflection_support_reason = "Reflection evidence",
  repetition_support_eligible = "Repetition supported",
  transposition_support_eligible = "Transposition supported", inversion_support_eligible = "Inversion supported",
  transposition_activation_source = "Transposition evidence", inversion_activation_source = "Inversion evidence"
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

backup_chart_ui <- function(rows, keys, id, restriction = NULL) {
  if (length(restriction)) return(p(class = "backup-note", restriction))
  keys <- intersect(keys, names(rows))
  has_values <- any(vapply(rows[keys], function(values) any(is.finite(as.numeric(values))), logical(1)))
  if (!has_values) return(p(class = "backup-note", "No recorded values are available for this chart."))
  plotOutput(id, height = 300)
}

backup_combined_label <- function(fields) {
  metrics <- c(METRIC_CATALOG$key, SEQUENTIAL_CATALOG$key)
  labels <- c(
    duration_seconds = "Duration (seconds)", duration_beats = "Duration (beats)",
    tempo_bpm = "Tempo (beats per minute)", beats_per_bar = "Beats per bar",
    n_notes = "Notes", note_density_per_beat = "Notes per beat",
    item_id = "Analysis ID", song_id = "Song ID", source_id = "Source recording ID",
    display_name = "Song name", result_origin = "Analysis origin",
    timing_source = "Beat grid source", timing_note = "Beat grid note",
    msd_track_id = "MSD track ID", msd_song_id = "MSD song ID",
    song_hotttnesss = "Song popularity proxy", artist_hotttnesss = "Artist popularity proxy",
    artist_familiarity = "Artist familiarity proxy", n_listeners = "Listener count", model_id = "Model ID",
    stats::setNames(comparison_measurement_titles(metrics), metrics)
  )
  known <- unname(labels[fields])
  fallback <- sub("^([[:lower:]])", "\\U\\1", gsub("_", " ", fields, fixed = TRUE), perl = TRUE)
  fallback <- sub(" peak B$", " peak breaking (B)", fallback)
  ifelse(is.na(known), fallback, known)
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
  ggplot(long, aes(window_index, score, color = measurement)) +
    geom_line(linewidth = 0.8) +
    geom_point(size = 2.5) +
    scale_colour_manual(values = c("#136b5c", "#8a4617", "#425fa3")) +
    scale_x_continuous(breaks = sort(unique(rows$window_index))) +
    coord_cartesian(ylim = c(0, 1)) +
    labs(x = "Window", y = y_title, color = NULL) +
    theme_minimal(base_size = 13) +
    theme(legend.position = "bottom", panel.grid.minor = element_blank())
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
    "item_id", "song_id", "source_id", "display_name", "title", "artist", "year",
    "release", "genre", "genre_source", "msd_track_id", "msd_song_id", "match_score",
    "group_label", "result_origin", "input_kind", "timing_source", "timing_note",
    "transcription_method", "transcription_version", "model_id", "attribution",
    "velocity_policy", "song_hotttnesss", "artist_hotttnesss", "artist_familiarity",
    "play_count", "n_listeners"
  )
  structure_keys <- unique(c(
    "duration_seconds", "duration_beats", "tempo_bpm", "beats_per_bar", "n_notes",
    "note_density_per_beat", METRIC_CATALOG$key, SEQUENTIAL_CATALOG$key,
    structural_numeric_columns(piece$song, min_distinct = 1L)
  ))
  fields <- function(category, keys) {
    vals <- vapply(keys, function(key) {
      value <- piece$song[[key]]
      if (!length(value) || is.na(value[[1]]) || !nzchar(as.character(value[[1]]))) return(NA_character_)
      as.character(value[[1]])
    }, character(1))
    tibble(Category = category, Field = keys, Value = unname(vals))
  }
  peaks <- transform_peak_scores(piece$states)
  combined <- bind_rows(
    fields("Metadata", metadata_keys),
    fields("Structure", setdiff(structure_keys, metadata_keys)),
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
  combined
}

register_backup <- function(input, output, session, analysis, collection, upload) {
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
  catalog <- reactive({
    switch(source(),
      collection = collection$collection_state$table %||% tibble(),
      upload = {
        if (!upload$using_upload()) return(tibble())
        state <- upload$upload_state
        mutate(state$song, item_id = state$song_id, display_name = state$display_name, result_origin = "Local MIDI")
      },
      if (identical(input$backup_catalog, "reference")) reference else examples
    )
  })

  seen_selection <- reactiveVal(0L)
  observeEvent(list(catalog(), collection$backup_selection()$serial), {
    rows <- catalog()
    ids <- rows[["item_id"]] %||% character()
    labels <- rows[["display_name"]] %||% character()
    duplicates <- duplicated(labels) | duplicated(labels, fromLast = TRUE)
    labels[duplicates] <- paste(labels[duplicates], ids[duplicates], sep = " · ")
    requested <- collection$backup_selection()
    matches <- requested$serial > seen_selection() && identical(requested$source, source()) && length(requested$id) && requested$id %in% ids
    picked <- if (matches) {
      seen_selection(requested$serial)
      requested$id
    } else if (length(input$backup_piece) && input$backup_piece %in% ids) {
      input$backup_piece
    } else {
      head(ids, 1)
    }
    updateSelectizeInput(session, "backup_piece", choices = stats::setNames(ids, labels), selected = picked, server = TRUE)
    DT::selectRows(DT::dataTableProxy("backup_songs", session = session), NULL)
  }, ignoreNULL = FALSE)

  observeEvent(input$backup_songs_rows_selected, {
    index <- input$backup_songs_rows_selected
    rows <- catalog()
    if (length(index) == 1 && index <= nrow(rows)) {
      updateSelectizeInput(session, "backup_piece", selected = rows$item_id[[index]])
    }
  })

  observeEvent(source(), {
    if (source() != "upload") {
      updateRadioButtons(session, "cmp_dataset", selected = if (source() == "collection") "collection" else "reference")
    }
  })

  selected <- reactive({
    rows <- catalog()
    id <- input$backup_piece %||% ""
    if (!id %in% rows[["item_id"]]) return(NULL)
    song <- rows[match(id, rows$item_id), , drop = FALSE]
    states <- tibble()
    legacy <- tibble()
    is_reference <- source() == "builtin" && identical(input$backup_catalog, "reference")
    note <- NULL
    timing <- as.character(song[["timing_source"]] %||% NA_character_)
    if (source() == "collection") {
      bundle <- load_researcher_bundle(song$bundle_dir[[1]])
      if (isTRUE(bundle$ok)) states <- bundle$states else note <- bundle$message
    } else if (source() == "upload") {
      states <- upload$upload_state$states
      timing <- as.character(upload$upload_state$manifest$timing_source %||% timing)
    } else if (is_reference) {
      legacy <- reference_window_rows(analysis$windows, song)
    } else {
      song$song_id <- id
      states <- backup_history(analysis$validation$states, id)
    }
    list(song = song, states = states, legacy = legacy, reference = is_reference,
         label = song$display_name[[1]], timing = timing, note = note)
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
        span(if (nrow(piece$states)) sprintf("%d state-history windows", nrow(piece$states)) else "State and transition history unavailable"),
        if (piece$reference) span(if (NROW(piece$legacy)) {
          suffix <- if (legacy_hint) " · see Combined Data" else ""
          sprintf("%d legacy windows%s", NROW(piece$legacy), suffix)
        } else "Legacy window trajectory unavailable"),
        if (identical(piece$timing, "assumed-default")) span("Beat grid assumed")
      ),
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
    shiny::validate(shiny::need(nrow(rows) > 0, "Import a collection or choose another source."))
    fields <- c(Song = "display_name", Group = "group_label", "Analysis origin" = "result_origin",
                "Transcription method" = "transcription_method")
    fields <- fields[fields %in% names(rows)]
    show <- rows[, fields, drop = FALSE]
    names(show) <- names(fields)
    if ("Analysis origin" %in% names(show)) {
      origin <- c(newly_processed = "Prepared analysis", cached = "Cached analysis")
      friendly <- unname(origin[show[["Analysis origin"]]])
      show[["Analysis origin"]] <- coalesce(friendly, show[["Analysis origin"]])
    }
    DT::datatable(
      show, rownames = FALSE, selection = "single",
      options = list(pageLength = 8, scrollX = TRUE, searching = TRUE, lengthChange = FALSE)
    )
  })

  occupation <- reactive({
    rows <- history()
    fields <- c("window_index", "start_time", "end_time", OCCUPY_KEYS, "occupy_actives",
      "rotation_support_eligible", "rotation_support_reason", "reflection_support_eligible", "reflection_support_reason")
    rows[, intersect(fields, names(rows)), drop = FALSE]
  })
  continuation <- reactive({
    rows <- history()
    fields <- c("window_index", "start_time", "end_time", CONTINUATION_KEYS, "transform_actives",
      "repetition_support_eligible", "transposition_support_eligible", "inversion_support_eligible",
      "transposition_activation_source", "inversion_activation_source")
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
    backup_plot(rows, OCCUPY_KEYS, setNames(c("Rotation", "Reflection"), OCCUPY_KEYS), "Occupation score")
  })
  output$backup_table_occupation <- DT::renderDT(backup_table(occupation(), labels = BACKUP_WINDOW_LABELS))
  output$backup_plot_continuation <- renderPlot({
    backup_plot(continuation(), CONTINUATION_KEYS, setNames(c("Repetition", "Transposition", "Inversion"), CONTINUATION_KEYS), "Continuation score")
  })
  output$backup_table_continuation <- DT::renderDT(backup_table(continuation(), labels = BACKUP_WINDOW_LABELS))

  score_download <- function(rows, filename) {
    downloadHandler(
      filename = filename,
      content = function(file) {
        write_csv(add_column(rows(), item_id = selected()$song$item_id[[1]], .before = 1), file)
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
    setNames(c("Expectation (C)", "Deviation (D)", "Breaking (B)"), paste0(c("C_", "D_", "B_"), group))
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
    backup_plot(rows, names(labels), labels, "Score")
  })
  output$backup_transform_table <- DT::renderDT(
    backup_table(transform(), labels = c(BACKUP_WINDOW_LABELS, transform_labels()))
  )
  output$backup_transform_csv <- score_download(transform, function() paste0("transform-", input$backup_transform, ".csv"))

  had_legacy <- reactiveVal(FALSE)
  observeEvent(selected(), {
    has_legacy <- NROW(selected()$legacy) > 0L
    if (identical(had_legacy(), has_legacy)) return()
    had_legacy(has_legacy)
    choices <- setNames(BACKUP_COMBINED_CHOICES, BACKUP_COMBINED_CHOICES)
    if (has_legacy) choices <- c(choices, "Legacy window trajectory" = "legacy")
    current <- input$backup_fields %||% "All"
    field <- if (has_legacy) "legacy" else if (current %in% choices) current else "All"
    updateSelectInput(session, "backup_fields", choices = choices, selected = field)
  }, ignoreNULL = FALSE)

  combined_view <- reactive({
    view <- input$backup_fields %||% "All"
    if (identical(view, "legacy") && !NROW(selected()$legacy)) "All" else view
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
    backup_plot(combined(), names(LEGACY_TRAJECTORY_METRICS), LEGACY_TRAJECTORY_METRICS, "Legacy score")
  })
  output$backup_combined_table <- DT::renderDT({
    rows <- combined()
    if (identical(combined_view(), "legacy")) {
      return(backup_table(rows, page_length = 12, labels = c(BACKUP_WINDOW_LABELS, LEGACY_TRAJECTORY_METRICS)))
    }
    rows$Field <- backup_combined_label(rows$Field)
    rows$Value[is.na(rows$Value)] <- "—"
    backup_table(rows, page_length = 12, searchable = TRUE)
  })
  output$backup_combined_csv <- downloadHandler(
    filename = function() {
      if (identical(combined_view(), "legacy")) "legacy-window-trajectory.csv" else "combined-song-data.csv"
    },
    content = function(file) {
      rows <- combined()
      song <- selected()$song
      if (identical(combined_view(), "legacy")) {
        rows <- add_column(rows, midi_md5 = song$midi_md5[[1]], .before = 1)
      }
      write_csv(add_column(rows, item_id = song$item_id[[1]], .before = 1), file)
    }
  )
}
