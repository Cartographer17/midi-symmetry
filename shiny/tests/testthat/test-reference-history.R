test_that("reference histories use the MIDI hash and report incomplete or missing results", {
  directory <- tempfile("reference-history-")
  dir.create(directory)
  on.exit(unlink(directory, recursive = TRUE))
  good <- strrep("a", 32L)
  incomplete <- strrep("b", 32L)
  missing <- strrep("c", 32L)
  readr::write_csv(tibble(
    midi_md5 = c(good, incomplete, missing), status = c("ready", "ready", "missing"),
    detail = NA_character_, timing_source = "supplied", timing_note = NA_character_,
    n_states = c(2L, 2L, 0L), n_transitions = c(2L, 2L, 0L)
  ), file.path(directory, "reference-history-index.csv"))
  rows <- tibble(midi_md5 = good, song_id = "first-assignment", window_index = 0:1, S_reflection = c(0.6, 0.9))
  readr::write_csv(rows, file.path(directory, "reference-states.csv.gz"))
  readr::write_csv(rows[, c("midi_md5", "song_id", "window_index")], file.path(directory, "reference-transitions.csv.gz"))

  history <- load_reference_history(directory)
  piece <- history$lookup(good)
  expect_true(piece$ok)
  expect_identical(piece$timing_source, "supplied")
  expect_equal(piece$states$S_reflection, c(0.6, 0.9))
  expect_equal(nrow(piece$transitions), 2L)
  expect_false(history$lookup(incomplete)$ok)
  expect_match(history$lookup(incomplete)$note, "incomplete")
  expect_identical(history$lookup(missing)$status, "missing")
  expect_false(history$lookup(strrep("d", 32L))$ok)
  expect_equal(reference_history_coverage(history, tibble(midi_md5 = c(good, good, missing))),
    c(files = 2L, tracks = 2L))
})

test_that("the reference song workflow opens newer histories and retains older windows", {
  skip_if(!NROW(analysis$reference_history$index), "The generated reference histories are unavailable")
  id <- "TRAMPQY128F9304A18"
  hash <- "a3c83daa0d81d8a1b0665505f6c3ac76"
  testServer(server, {
    session$setInputs(data_source = "builtin", backup_catalog = "reference", backup_piece = id)
    session$setInputs(backup_transform = "repetition")
    expect_identical(output$backup_has_states, "TRUE")
    scores <- readr::read_csv(output$backup_csv_occupation, show_col_types = FALSE)
    transitions <- readr::read_csv(output$backup_transitions_csv, show_col_types = FALSE)
    expect_equal(scores$window_index, 0:7)
    expect_equal(transitions$window_index, 0:7)
    expect_identical(unique(scores$msd_track_id), id)
    expect_identical(unique(scores$timing_source), "supplied")
    expect_identical(unique(transitions$msd_track_id), id)
    expect_identical(unique(transitions$song_id), id)
    expect_identical(unique(transitions$midi_md5), hash)

    session$setInputs(backup_fields = "legacy")
    older <- readr::read_csv(output$backup_combined_csv, show_col_types = FALSE)
    expect_equal(older$window_index, 0:11)
    expect_identical(unique(older$midi_md5), hash)
    expect_true("contextual_breaking" %in% names(older))
  })
})
