test_that("the app opens on Song list and keeps a window selected across sections", {
  html <- paste(as.character(ui), collapse = "\n")
  expect_match(html, "Song list &amp; import", fixed = TRUE)
  expect_match(html, "Occupation analysis", fixed = TRUE)
  expect_match(html, "Continuation analysis", fixed = TRUE)
  expect_match(html, "Transform results", fixed = TRUE)
  expect_match(html, "Analyzer kit", fixed = TRUE)
  expect_match(html, "Combined data viewer", fixed = TRUE)
  expect_match(html, "User guide", fixed = TRUE)
  expect_match(html, "Open occupation", fixed = TRUE)
  expect_match(html, "Grouped demo", fixed = TRUE)

  testServer(server, {
    session$setInputs(
      main_nav = "Occupation analysis",
      data_source = "builtin",
      timeline_id = "preservation_aaaa",
      window_index = "0"
    )
    session$flushReact()
    session$setInputs(window_index = "3")
    session$flushReact()
    expect_equal(selected_window_index(), 3L)
    expect_equal(input$timeline_id, "preservation_aaaa")
    session$setInputs(main_nav = "Continuation analysis")
    session$flushReact()
    expect_equal(selected_window_index(), 3L)
    expect_equal(input$timeline_id, "preservation_aaaa")
    reading <- paste(as.character(output$window_detail_reading), collapse = "\n")
    expect_match(reading, "Window 3", fixed = TRUE)
    session$setInputs(main_nav = "Song list & import")
    session$flushReact()
    expect_equal(selected_window_index(), 3L)
  })
})

test_that("one Open song history action opens a processed reference state history", {
  windows <- reference_windows()
  expect_equal(nrow(windows), 29748L)
  expect_equal(length(trajectory_song_ids(windows)), 2481L)
  expect_null(analysis$windows)
  toy <- tibble::tibble(
    song_id = "s",
    window_index = c(0, 1),
    start_time = c(0, 1),
    end_time = c(1, 2),
    n_notes = c(0, 4),
    rhythm_symmetry = c(0.5, 0.2),
    pitch_symmetry = c(0.1, 0.2)
  )
  flagged <- trajectory_flags(toy)
  expect_match(flagged$onset_note[[1]], "without supporting note onsets", fixed = TRUE)
  expect_match(flagged$onset_note[[2]], "Note onsets recorded", fixed = TRUE)
  none <- history_availability_label(
    tibble::tibble(item_id = "missing", bundle_dir = NA_character_),
    character()
  )
  expect_equal(none, "No history stored")

  testServer(server, {
    session$setInputs(
      data_source = "builtin",
      cmp_dataset = "reference",
      cmp_preset = "distribution",
      cmp_measurement = "pitch_transpositional_symmetry",
      cmp_group_a = "Rock",
      cmp_group_b = "Pop",
      cmp_query = "",
      cmp_inspect = character()
    )
    session$flushReact()
    session$flushReact()
    note <- paste(as.character(output$history_availability), collapse = "\n")
    expect_match(note, "Select one or more songs", fixed = TRUE)
    id <- collection_api$inspect_choices()[[1]]
    session$setInputs(cmp_inspect = id, cmp_open_history = 1L)
    session$flushReact()
    session$flushReact()
    expect_identical(collection_api$collection_state$history_focus, "states")
    expect_identical(collection_api$collection_state$song_id, id)
    expect_identical(collection_api$collection_state$opened_item_id, id)
    expect_true(nrow(collection_api$collection_state$states) >= 1L)
    expect_true(is.null(collection_api$collection_state$trajectory) || nrow(collection_api$collection_state$trajectory) == 0L)
    announced <- paste(as.character(output$opened_song_announcement), collapse = "\n")
    expect_match(announced, collection_api$collection_state$display_name, fixed = TRUE)
  })
})

test_that("a reference song with no processed history opens the stored trajectory", {
  id <- trajectory_song_ids(reference_windows())[[1]]
  empty <- tempfile("no-processed-history-")
  dir.create(empty)
  old <- getOption("midi_symmetry.reference_histories")
  options(midi_symmetry.reference_histories = empty)
  reference_histories$loaded <- FALSE
  reference_histories$metrics <- NULL
  on.exit({
    if (is.null(old)) {
      options(midi_symmetry.reference_histories = NULL)
    } else {
      options(midi_symmetry.reference_histories = old)
    }
    reference_histories$loaded <- FALSE
    reference_histories$metrics <- NULL
  }, add = TRUE)
  expect_identical(reference_history_status(id)$kind, "absent")
  testServer(server, {
    session$setInputs(
      data_source = "builtin",
      cmp_dataset = "reference",
      cmp_query = ""
    )
    session$flushReact()
    session$flushReact()
    session$setInputs(cmp_inspect = id, cmp_open_history = 1L)
    session$flushReact()
    session$flushReact()
    expect_identical(collection_api$collection_state$history_focus, "trajectory")
    expect_equal(as.character(collection_api$collection_state$trajectory$song_id[[1]]), id)
    expect_gte(nrow(collection_api$collection_state$trajectory), 1L)
    expect_match(
      paste(as.character(output$history_banner), collapse = "\n"),
      "Older stored window trajectory",
      fixed = TRUE
    )
  })
})

test_that("selecting a song does not rebuild the piece table", {
  testServer(server, {
    session$setInputs(
      data_source = "builtin",
      cmp_dataset = "reference",
      cmp_preset = "distribution",
      cmp_measurement = "pitch_transpositional_symmetry",
      cmp_group_a = "Rock",
      cmp_group_b = "Pop",
      cmp_query = "",
      cmp_inspect = character()
    )
    session$flushReact()
    session$flushReact()
    reads <- 0L
    observe({
      collection_api$question_table_data()
      reads <<- reads + 1L
    })
    session$flushReact()
    expect_equal(reads, 1L)
    before <- collection_api$question_table_data()
    session$setInputs(question_table_rows_selected = 1L)
    session$flushReact()
    session$flushReact()
    expect_equal(reads, 1L)
    expect_identical(collection_api$question_table_data(), before)
    expect_equal(length(collection_api$pinned_selection()), 1L)
    expect_true(nzchar(collection_api$pinned_selection()))
    held <- collection_api$pinned_selection()
    catalogue <- collection_api$question_table_data()
    for (question in c("contrasts", "histories", "transcriptions", "relationships", "listening", "distribution")) {
      session$setInputs(cmp_preset = question)
      session$flushReact()
      expect_identical(collection_api$pinned_selection(), held)
      expect_identical(collection_api$question_table_data(), catalogue)
    }
    session$setInputs(cmp_clear_selection = 1L)
    session$flushReact()
    expect_equal(length(collection_api$pinned_selection()), 0L)
    session$setInputs(cmp_preset = "histories")
    session$flushReact()
    expect_equal(length(collection_api$pinned_selection()), 0L)
    expect_identical(collection_api$question_table_data(), catalogue)
  })
})

test_that("grouped demo walks from the song list through export without losing the selection", {
  zip <- file.path(shiny_dir, "data", "collections", "grouped-demo.zip")
  skip_if(!file.exists(zip), "grouped demo is not bundled")
  testServer(server, {
    session$setInputs(
      saved_analysis = normalizePath(zip, mustWork = TRUE),
      data_source = "collection",
      cmp_dataset = "collection",
      cmp_preset = "distribution",
      cmp_measurement = "pitch_transpositional_symmetry",
      cmp_query = ""
    )
    session$flushReact()
    session$setInputs(saved_analysis = normalizePath(zip, mustWork = TRUE))
    session$flushReact()
    session$flushReact()
    ids <- collection_api$inspect_choices()
    expect_true(any(grepl("sample-|maestro", ids)))
    session$setInputs(question_table_rows_selected = 1L)
    session$flushReact()
    session$flushReact()
    one <- collection_api$pinned_selection()
    expect_equal(length(one), 1L)
    session$setInputs(cmp_open_history = 1L)
    session$flushReact()
    session$flushReact()
    expect_true(isTRUE(collection_api$using_item()) || identical(collection_api$collection_state$history_focus, "states"))
    session$setInputs(window_index = "3", main_nav = "Continuation analysis")
    session$flushReact()
    expect_equal(selected_window_index(), 3L)
    transform_html <- paste(as.character(output$transform_song), collapse = "\n")
    expect_true(grepl("Per-group|Not available|B rotation", transform_html))
    several <- ids[seq_len(min(2L, length(ids)))]
    session$setInputs(cmp_inspect = several)
    session$flushReact()
    session$flushReact()
    expect_true(all(several %in% collection_api$pinned_selection()))
    catalogue <- collection_api$question_table_data()
    compared <- paste(as.character(output$selected_vs_dataset), collapse = "\n")
    expect_match(compared, "Selected songs compared with the active dataset", fixed = TRUE)
    expect_true(all(vapply(several, function(id) grepl(id, compared, fixed = TRUE), logical(1))))
    for (question in c("contrasts", "histories", "transcriptions", "relationships", "listening", "distribution")) {
      session$setInputs(cmp_preset = question)
      session$flushReact()
      expect_true(all(several %in% collection_api$pinned_selection()))
      expect_identical(collection_api$question_table_data(), catalogue)
    }
    viewer <- paste(as.character(output$viewer_table), collapse = "\n")
    expect_true(nzchar(viewer))
    exported <- output$cmp_export
    expect_true(file.exists(exported))
    names <- utils::unzip(exported, list = TRUE)$Name
    expect_true("collection_manifest.json" %in% names || "question.csv" %in% names)
  })
})

test_that("two selected demo songs stay selected while one song opens", {
  zip <- file.path(shiny_dir, "data", "collections", "grouped-demo.zip")
  skip_if(!file.exists(zip), "grouped demo is not bundled")
  one <- tibble::tibble(
    item_id = "only",
    pitch_transpositional_symmetry = 0.5,
    song_hotttnesss = NA_real_,
    play_count = NA_real_
  )
  expect_equal(
    relationship_availability_message(one),
    "This saved analysis stores only one measurement, so no pair can be compared."
  )
  expect_equal(
    listening_availability_message(one),
    "No listening metadata stored for this saved analysis."
  )
  testServer(server, {
    session$setInputs(
      saved_analysis = normalizePath(zip, mustWork = TRUE),
      data_source = "collection",
      cmp_dataset = "collection",
      cmp_preset = "distribution",
      cmp_query = ""
    )
    session$flushReact()
    session$setInputs(saved_analysis = normalizePath(zip, mustWork = TRUE))
    session$flushReact()
    session$flushReact()
    note <- paste(as.character(output$catalogue_import_note), collapse = "\n")
    expect_match(note, "failed to import", fixed = TRUE)
    expect_match(note, "not-midi.mid", fixed = TRUE)
    session$setInputs(question_table_rows_selected = c(1L, 2L))
    session$flushReact()
    session$flushReact()
    picked <- collection_api$pinned_selection()
    expect_equal(length(picked), 2L)
    session$setInputs(cmp_open_which = picked[[1]])
    session$flushReact()
    session$setInputs(cmp_open_history = 1L)
    session$flushReact()
    session$flushReact()
    expect_equal(sort(collection_api$pinned_selection()), sort(picked))
    expect_true(isTRUE(collection_api$using_item()))
    expect_equal(as.character(collection_api$collection_state$song_id), picked[[1]])
    session$setInputs(cmp_preset = "relationships")
    session$flushReact()
    rel <- paste(as.character(output$preset_relationship_plot), collapse = "\n")
    expect_false(grepl("An error has occurred", rel, fixed = TRUE))
    expect_true(nzchar(rel))
    session$setInputs(cmp_preset = "listening")
    session$flushReact()
    expect_error(
      output$preset_listening_plot,
      "No listening metadata stored for this saved analysis",
      class = "shiny.silent.error"
    )
    listen_ui <- paste(as.character(output$preset_listening), collapse = "\n")
    expect_match(listen_ui, "No listening metadata stored for this saved analysis", fixed = TRUE)
    viewer <- paste(as.character(output$viewer_table), collapse = "\n")
    expect_match(viewer, "B rotation mean", fixed = TRUE)
    expect_match(viewer, "pitch transpositional symmetry", fixed = TRUE)
    session$setInputs(data_source = "builtin")
    session$flushReact()
    session$flushReact()
    expect_identical(collection_api$saved_menu(), "")
    expect_identical(collection_api$dataset_choice(), "reference")
    expect_gt(length(collection_api$inspect_choices()), 4L)
    session$setInputs(saved_analysis = "")
    session$flushReact()
    expect_identical(collection_api$dataset_choice(), "reference")
  })
})

test_that("none is a real saved-analysis choice and listening stays a sentence on both demos", {
  html <- paste(as.character(collection_comparison_ui(analysis)), collapse = "\n")
  expect_match(html, "None (reference corpus)", fixed = TRUE)
  expect_match(html, "value=\"none\"", fixed = TRUE)
  viewer <- paste(as.character(combined_viewer_ui()), collapse = "\n")
  expect_match(viewer, "LMD structural", fixed = TRUE)
  expect_match(viewer, "viewer_optional_groups", fixed = TRUE)
  expect_match(viewer, "Transform results", fixed = TRUE)
  expect_match(viewer, "Provenance", fixed = TRUE)
  for (name in c("grouped-demo.zip", "ungrouped-demo.zip")) {
    zip <- file.path(shiny_dir, "data", "collections", name)
    skip_if(!file.exists(zip), paste(name, "is not bundled"))
    testServer(server, {
      session$setInputs(
        saved_analysis = normalizePath(zip, mustWork = TRUE),
        data_source = "collection",
        cmp_dataset = "collection",
        cmp_preset = "listening",
        cmp_query = ""
      )
      session$flushReact()
      session$setInputs(saved_analysis = normalizePath(zip, mustWork = TRUE))
      session$flushReact()
      session$flushReact()
      session$setInputs(cmp_preset = "listening")
      session$flushReact()
      expect_error(
        output$preset_listening_plot,
        "No listening metadata stored for this saved analysis",
        class = "shiny.silent.error"
      )
      session$setInputs(question_table_rows_selected = 1L)
      session$flushReact()
      expect_equal(length(collection_api$pinned_selection()), 1L)
      session$setInputs(saved_analysis = "none")
      session$flushReact()
      session$flushReact()
      expect_identical(collection_api$saved_menu(), "")
      expect_identical(collection_api$dataset_choice(), "reference")
      expect_gt(length(collection_api$inspect_choices()), 4L)
      note <- paste(as.character(output$selection_dataset_note), collapse = "\n")
      expect_match(note, "Selection cleared because the dataset changed", fixed = TRUE)
    })
  }
})

test_that("the dataset-cleared note stays only while that clear is still the latest change", {
  zip <- file.path(shiny_dir, "data", "collections", "grouped-demo.zip")
  skip_if(!file.exists(zip), "grouped demo is not bundled")
  zip <- normalizePath(zip, mustWork = TRUE)
  testServer(server, {
    note_text <- function() paste(as.character(output$selection_dataset_note), collapse = "\n")
    session$setInputs(saved_analysis = zip, data_source = "collection", cmp_dataset = "collection", cmp_query = "")
    session$flushReact()
    session$setInputs(saved_analysis = zip)
    session$flushReact()
    session$flushReact()
    session$setInputs(question_table_rows_selected = 1L)
    session$flushReact()
    expect_equal(length(collection_api$pinned_selection()), 1L)
    session$setInputs(saved_analysis = "none")
    session$flushReact()
    session$flushReact()
    expect_match(note_text(), "Selection cleared because the dataset changed", fixed = TRUE)
    session$setInputs(saved_analysis = zip)
    session$flushReact()
    session$flushReact()
    expect_false(grepl("Selection cleared because the dataset changed", note_text(), fixed = TRUE))
    session$setInputs(question_table_rows_selected = 1L)
    session$flushReact()
    session$setInputs(saved_analysis = "none")
    session$flushReact()
    session$flushReact()
    expect_match(note_text(), "Selection cleared because the dataset changed", fixed = TRUE)
    session$setInputs(cmp_clear_selection = 1L)
    session$flushReact()
    expect_false(grepl("Selection cleared because the dataset changed", note_text(), fixed = TRUE))
    session$setInputs(saved_analysis = zip)
    session$flushReact()
    session$flushReact()
    session$setInputs(question_table_rows_selected = 1L)
    session$flushReact()
    session$setInputs(saved_analysis = "none")
    session$flushReact()
    session$flushReact()
    expect_match(note_text(), "Selection cleared because the dataset changed", fixed = TRUE)
    session$setInputs(question_table_rows_selected = 1L)
    session$flushReact()
    expect_false(grepl("Selection cleared because the dataset changed", note_text(), fixed = TRUE))
  })
})

test_that("opening So Far Away announces that title and not the live version", {
  frame <- reference_comparison_frame(analysis$songs)
  studio <- frame$item_id[frame$display_name == "So Far Away"][[1]]
  live <- frame$item_id[frame$display_name == "So Far Away (Live)"][[1]]
  expect_equal(item_display_name(frame, studio), "So Far Away")
  expect_equal(item_display_name(frame, live), "So Far Away (Live)")
  expect_false(grepl("(Live)", item_display_name(frame, studio), fixed = TRUE))
  testServer(server, {
    session$setInputs(data_source = "builtin", cmp_dataset = "reference", cmp_query = "")
    session$flushReact()
    session$flushReact()
    rows <- collection_api$filtered_rows()
    idx <- which(as.character(rows$item_id) == studio)[[1]]
    session$setInputs(question_table_rows_selected = idx, cmp_open_which = studio)
    session$flushReact()
    session$flushReact()
    session$setInputs(cmp_open_history = 1L)
    session$flushReact()
    session$flushReact()
    expect_identical(collection_api$collection_state$opened_item_id, studio)
    expect_identical(collection_api$collection_state$history_focus, "states")
    expect_identical(collection_api$collection_state$display_name, "So Far Away")
    announced <- paste(as.character(output$opened_song_announcement), collapse = "\n")
    banner <- paste(as.character(output$history_banner), collapse = "\n")
    expect_match(announced, "So Far Away", fixed = TRUE)
    expect_false(grepl("So Far Away (Live)", announced, fixed = TRUE))
    expect_match(banner, "So Far Away", fixed = TRUE)
    expect_false(grepl("So Far Away (Live)", banner, fixed = TRUE))
  })
})

test_that("reference histories stay a message and a demo collection still has stored rows", {
  frame <- reference_comparison_frame(analysis$songs)
  started <- proc.time()[["elapsed"]]
  hist <- history_context(frame, "")
  expect_lt(proc.time()[["elapsed"]] - started, 30)
  expect_false(isTRUE(hist$no_stored_history))
  expect_match(hist$guidance, "Reference state and transition histories", fixed = TRUE)
  expect_gt(sum(hist$rows$history_status == "stored"), 2000)

  kit <- paste(as.character(analyzer_kit_ui(analysis)), collapse = "\n")
  expect_equal(lengths(regmatches(kit, gregexpr("How to read this result", kit, fixed = TRUE))), 8L)

  zip <- file.path(shiny_dir, "data", "collections", "grouped-demo.zip")
  skip_if(!file.exists(zip), "grouped demo is not bundled")
  report <- read_collection_zip(zip, tempfile("hist-demo-"))
  table <- collection_song_table(report)
  started <- proc.time()[["elapsed"]]
  demo <- history_context(table, "")
  expect_lt(proc.time()[["elapsed"]] - started, 3)
  expect_true(any(demo$rows$history_status == "stored"))
})

test_that("export of a question without rows stays closed", {
  expect_false(isTRUE(preset_export_frame(list(ok = FALSE, rows = tibble::tibble())) |> nrow() > 0))
  empty <- preset_export_frame(list(ok = TRUE, rows = tibble::tibble()))
  expect_equal(nrow(empty), 0L)
})
