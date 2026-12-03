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

test_that("one Open song history action reports a stored trajectory or no history", {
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
    expect_match(note, "Select one piece", fixed = TRUE)
    id <- collection_api$inspect_choices()[[1]]
    session$setInputs(cmp_inspect = id, cmp_open_history = 1L)
    session$flushReact()
    session$flushReact()
    expect_identical(collection_api$collection_state$history_focus, "trajectory")
    expect_equal(as.character(collection_api$collection_state$trajectory$song_id[[1]]), id)
    expect_true(nrow(collection_api$collection_state$trajectory) >= 1L)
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

test_that("reference histories stay a message and a demo collection still has stored rows", {
  frame <- reference_comparison_frame(analysis$songs)
  started <- proc.time()[["elapsed"]]
  hist <- history_context(frame, "")
  expect_lt(proc.time()[["elapsed"]] - started, 2)
  expect_true(isTRUE(hist$no_stored_history))
  expect_match(hist$guidance, "no stored state history", fixed = TRUE)
  expect_match(hist$guidance, "Choose a saved analysis", fixed = TRUE)
  expect_equal(nrow(hist$rows), 0L)

  kit <- paste(as.character(analyzer_kit_ui(analysis)), collapse = "\n")
  expect_equal(lengths(regmatches(kit, gregexpr("How to read this result", kit, fixed = TRUE))), 5L)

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
