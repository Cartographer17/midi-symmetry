test_that("legacy trajectories match the song assignment and its MIDI", {
  windows <- tibble::tibble(
    song_id = c("track-a", "track-a", "track-a", "track-b"),
    midi_md5 = c("a", "a", "b", "a"),
    window_index = c(1L, 0L, 0L, 0L),
    contextual_breaking = c(0.5, 0, 0.9, 0.8)
  )
  songs <- tibble::tibble(
    song_id = c("track-a", "track-b", "track-b", "track-a"),
    midi_md5 = c("a", "a", "b", NA_character_)
  )
  expect_identical(reference_window_counts(windows, songs), c(2L, 1L, NA_integer_, NA_integer_))
  expect_identical(reference_window_rows(windows, songs[1, ])$contextual_breaking, c(0, 0.5))
  expect_equal(nrow(reference_window_rows(windows, songs[3, ])), 0L)
})

test_that("the legacy extract is available independently of newer state results", {
  songs <- reference_comparison_frame(analysis$songs)
  song <- songs[songs$item_id == "TRADTKC12903D0BB81", , drop = FALSE]
  expect_equal(nrow(reference_window_rows(analysis$windows, song)), 12L)

  history <- history_context(song, legacy_windows = analysis$windows)
  expect_identical(history$rows$legacy_windows, 12L)
  expect_identical(history$rows$n_windows, NA_integer_)
  expect_identical(history$rows$history_status, "No state history is stored for this piece.")
})
