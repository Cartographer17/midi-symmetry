test_that("the app opens on Song list and keeps a window selected across sections", {
  html <- paste(as.character(ui), collapse = "\n")
  expect_match(html, "Song list &amp; import", fixed = TRUE)
  expect_match(html, "Occupation analysis", fixed = TRUE)
  expect_match(html, "Continuation analysis", fixed = TRUE)
  expect_match(html, "Transform results", fixed = TRUE)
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
  expect_equal(nrow(analysis$windows), 29748L)
  expect_equal(length(trajectory_song_ids(analysis$windows)), 2481L)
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

test_that("export of a question without rows stays closed", {
  expect_false(isTRUE(preset_export_frame(list(ok = FALSE, rows = tibble::tibble())) |> nrow() > 0))
  empty <- preset_export_frame(list(ok = TRUE, rows = tibble::tibble()))
  expect_equal(nrow(empty), 0L)
})
