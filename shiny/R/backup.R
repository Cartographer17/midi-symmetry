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

backup_songs_ui <- function() {
  tagList(
    backup_heading("Song List Viewer and Importer", "Choose a piece, then open its scores or combined data."),
    bslib::layout_sidebar(
      sidebar = sidebar(
        width = 350,
        radioButtons(
          "data_source", "Source",
          choices = c("Built-in examples" = "builtin", "Prepared collection" = "collection", "Uploaded MIDI" = "upload")
        ),
        conditionalPanel(
          "input.data_source == 'builtin'",
          radioButtons(
            "backup_catalog", "Song list",
            c("Examples with histories" = "examples", "Reference corpus" = "reference")
          )
        ),
        conditionalPanel(
          "input.data_source == 'collection'",
          actionButton("backup_demo", "Load example collection", class = "btn-primary"),
          tags$a(href = "examples/grouped-demo.zip", download = NA, class = "backup-demo-link", "Download example ZIP"),
          fileInput("collection_zip", "Import a prepared collection ZIP", accept = ".zip"),
          p("Hosted audio import is unavailable."),
          uiOutput("backup_import_status"),
          tags$details(tags$summary("Item details"), uiOutput("collection_import_status"))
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
        "Pieces",
        selectizeInput("backup_piece", "Selected piece", choices = NULL, width = "100%"),
        uiOutput("backup_song_status"),
        DT::DTOutput("backup_songs", fill = FALSE)
      )
    )
  )
}

backup_score_ui <- function(family) {
  occupation <- identical(family, "occupation")
  title <- if (occupation) "Occupation Analysis and Scoring" else "Continuation Analysis and Scoring"
  instruction <- if (occupation) {
    "Inspect rotation and reflection within each window."
  } else {
    "Inspect repetition, transposition, and inversion from the previous window."
  }
  tagList(
    backup_heading(title, instruction),
    uiOutput(paste0("backup_context_", family)),
    conditionalPanel(
      "output.backup_has_states == 'TRUE'",
      backup_card(
        "Scores by window",
        plotOutput(paste0("backup_plot_", family), height = 300),
        p(class = "backup-note", "Window bounds are in quarter-note beats."),
        DT::DTOutput(paste0("backup_table_", family), fill = FALSE)
      )
    )
  )
}

backup_transform_ui <- function() {
  tagList(
    backup_heading("Transform Data Results", "Inspect the selected piece’s transform evidence and breaking scores."),
    uiOutput("backup_context_transforms"),
    conditionalPanel(
      "output.backup_has_states == 'TRUE'",
      backup_card(
        "Per-song transform results",
        selectInput(
          "backup_transform", "Transform",
          stats::setNames(STATE_GROUPS, tools::toTitleCase(STATE_GROUPS)),
          selected = "repetition"
        ),
        p(class = "backup-note", "C = expectation, D = deviation, B = breaking."),
        plotOutput("backup_transform_plot", height = 300),
        backup_actions(downloadButton("backup_transform_csv", "Download transform table")),
        DT::DTOutput("backup_transform_table", fill = FALSE)
      )
    )
  )
}

backup_analyzer_ui <- function(analysis) {
  tagList(
    backup_heading("Transform Data Analyzer Kit", "Choose a question and compare the pieces that support it."),
    uiOutput("backup_context_analyzer"),
    collection_comparison_ui(analysis, compact = TRUE)
  )
}

BACKUP_COMBINED_CHOICES <- c("All", "Structure", "Transform", "Metadata")

backup_combined_ui <- function() {
  tagList(
    backup_heading("Combined Data Viewer", "Inspect structural scores, transform results, and metadata for the selected piece."),
    uiOutput("backup_context_combined"),
    backup_card(
      "Selected piece",
      selectInput("backup_fields", "View", BACKUP_COMBINED_CHOICES, selected = "All"),
      conditionalPanel(
        "input.backup_fields == 'legacy'",
        plotOutput("backup_legacy_plot", height = 300),
        p(class = "backup-note", "Older reference measurements. Window bounds are in quarter-note beats.")
      ),
      backup_actions(downloadButton("backup_combined_csv", "Download CSV")),
      DT::DTOutput("backup_combined_table", fill = FALSE)
    )
  )
}

backup_guide_ui <- function(technical_guide) {
  tagList(
    backup_heading("User Guide", "Follow the demo workflow or look up score definitions and limitations."),
    backup_card(
      "Demonstrate the workflow",
      tags$ol(
        tags$li("Open Song List, choose Prepared collection, and select Load example collection. The example includes ready analyses and one intentional failure. You can also download the ZIP and import it with the file picker."),
        tags$li("Select symmetric.mid. Open Occupation, then Continuation. Each table shows the stored window bounds, raw scores, and support information."),
        tags$li("Open Transform Results and select Repetition. Download the window table, then open Analyzer Kit from the navigation."),
        tags$li("In Analyzer Kit, choose a question and a View. Group distributions offers a box plot, cumulative curve, table, and selected pieces. Other questions offer a chart and a table."),
        tags$li("Open Combined Data for the same piece. Choose a field category and export the visible rows.")
      )
    ),
    backup_card(
      "Interpret the results",
      tags$ul(
        tags$li("Occupation scores describe the beat-class pattern inside each window. An assumed-default grid can distort rotation and reflection. The table preserves stored values with that qualification."),
        tags$li("Continuation compares successive windows. The first window has no predecessor. A raw fit can be high even when there is insufficient support for activation."),
        tags$li("In Transform Results, C is evidence for an established expectation, D is deviation, and B is their product. Inspect C and D together before interpreting a peak in B. The first window has no preceding comparison. These scores describe transform-specific breaking and do not establish section boundaries."),
        tags$li("Use Group distributions to compare finite observations and check sample sizes and medians. The interquartile range covers the middle half of scores and is unavailable for groups with fewer than two usable observations."),
        tags$li("Use Stored histories to compare state coverage and transform peak B. Coverage is the fraction of known windows containing notes. Active proportion counts windows with a supported active group among windows with a recorded count. The longest unchanged dominant label counts consecutive windows within one piece."),
        tags$li("For reference pieces, open Combined Data and choose Legacy window trajectory. The older corpus extract records rhythm symmetry, pitch symmetry, and generic contextual breaking. The newer state and transition histories provide occupation, continuation, and transform-specific breaking for imported analyses and separately curated examples. Window bounds may differ between methods."),
        tags$li("Use transcription comparisons for versions of the same labeled recording. Window indices are local to each version. Treat disagreement as a difference between versions, with timing and support qualifications."),
        tags$li("Use relationship plots for descriptive associations. Check for algebraic identities, missing values, and repeated source recordings. Listening counts and hotttnesss are historical proxy measures."),
        tags$li("Combined Data keeps missing values explicit. The per-song peak B uses finite stored per-transform B values after the initial window.")
      )
    ),
    backup_card(
      "Audio, MIDI, and prepared collections",
      p("Local MIDI upload uses the repository’s Python engine. Install it from the checkout with python -m pip install -e . before starting Shiny."),
      p("For local audio transcription, prepare a jobs CSV with path, source_id, and kind=audio. Install Basic Pitch locally and supply an ONNX checkpoint. Import the resulting ZIP in Song List."),
      tags$pre("midi-symmetry collection-batch --jobs jobs.csv --out-dir collection --zip collection.zip --basic-pitch-model model.onnx"),
      p("Hosted audio import is unavailable. The example’s MT3 and Onsets and Frames analyses are cached versions of a MAESTRO Bach excerpt. The collection retains their source attribution."),
      tags$details(
        tags$summary("Upload assumptions and limitations"),
        p(researcher_privacy_note()),
        tags$ul(lapply(researcher_limitations(), tags$li))
      )
    ),
    tags$h2(class = "mt-4", "Technical reference and validation"),
    technical_guide
  )
}

backup_history <- function(rows, id) {
  if (is.null(rows) || !"song_id" %in% names(rows)) return(tibble())
  rows[which(rows$song_id == id), , drop = FALSE]
}

backup_table <- function(rows, page_length = 8) {
  numeric_fields <- setdiff(names(rows)[vapply(rows, is.numeric, logical(1))], "window_index")
  table <- DT::datatable(
    rows, rownames = FALSE,
    options = list(pageLength = page_length, scrollX = TRUE, autoWidth = TRUE, searching = FALSE, lengthChange = FALSE)
  )
  if (length(numeric_fields)) table <- DT::formatRound(table, numeric_fields, 3)
  table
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
    shiny::validate(shiny::need(!is.null(piece), "Choose a piece in Song List."))
    shiny::validate(shiny::need(nrow(piece$states) > 0, piece$note %||% "State and transition history unavailable."))
    piece$states
  })

  context <- function(legacy_hint = FALSE) {
    piece <- selected()
    if (is.null(piece)) return(p(class = "backup-note", "Choose a piece in Song List."))
    tagList(
      div(class = "backup-context",
        strong(piece$label),
        span(if (nrow(piece$states)) sprintf("%d state-history windows", nrow(piece$states)) else "State and transition history unavailable"),
        if (piece$reference) span(if (NROW(piece$legacy)) {
          suffix <- if (legacy_hint) " · see Combined Data" else ""
          sprintf("%d legacy windows%s", NROW(piece$legacy), suffix)
        } else "Legacy window trajectory unavailable"),
        if (!is.na(piece$timing)) span(paste("Timing:", piece$timing))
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
    fields <- c(Piece = "display_name", Group = "group_label", Source = "result_origin", Method = "transcription_method")
    fields <- fields[fields %in% names(rows)]
    show <- rows[, fields, drop = FALSE]
    names(show) <- names(fields)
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
  output$backup_plot_occupation <- renderPlot({
    rows <- occupation()
    shiny::validate(shiny::need(!identical(selected()$timing, "assumed-default"), RESTRICTED_GRID_MESSAGE))
    backup_plot(rows, OCCUPY_KEYS, setNames(c("Rotation", "Reflection"), OCCUPY_KEYS), "Occupation score")
  })
  output$backup_table_occupation <- DT::renderDT(backup_table(occupation()))
  output$backup_plot_continuation <- renderPlot({
    backup_plot(continuation(), CONTINUATION_KEYS, setNames(c("Repetition", "Transposition", "Inversion"), CONTINUATION_KEYS), "Continuation score")
  })
  output$backup_table_continuation <- DT::renderDT(backup_table(continuation()))

  transform <- reactive({
    group <- input$backup_transform %||% "repetition"
    shiny::validate(shiny::need(group %in% STATE_GROUPS, "Choose a transform."))
    backup_transform_rows(history(), group)
  })
  output$backup_transform_plot <- renderPlot({
    rows <- transform()
    group <- input$backup_transform %||% "repetition"
    if (group %in% c("rotation", "reflection")) {
      shiny::validate(shiny::need(!identical(selected()$timing, "assumed-default"), RESTRICTED_GRID_MESSAGE))
    }
    keys <- paste0(c("C_", "D_", "B_"), group)
    backup_plot(rows, keys, setNames(c("Expectation (C)", "Deviation (D)", "Breaking (B)"), keys), "Score")
  })
  output$backup_transform_table <- DT::renderDT(backup_table(transform()))
  output$backup_transform_csv <- downloadHandler(
    filename = function() paste0("transform-", input$backup_transform, ".csv"),
    content = function(file) {
      rows <- transform()
      write_csv(add_column(rows, item_id = selected()$song$item_id[[1]], .before = 1), file)
    }
  )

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
    shiny::validate(shiny::need(!is.null(piece), "Choose a piece in Song List."))
    category <- combined_view()
    if (identical(category, "legacy")) return(piece$legacy)
    rows <- backup_combined_rows(piece)
    if (category != "All") rows <- rows[rows$Category == category, , drop = FALSE]
    rows
  })
  output$backup_legacy_plot <- renderPlot({
    req(identical(combined_view(), "legacy"))
    backup_plot(combined(), names(LEGACY_TRAJECTORY_METRICS), LEGACY_TRAJECTORY_METRICS, "Legacy score")
  })
  output$backup_combined_table <- DT::renderDT(backup_table(combined(), page_length = 12))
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
