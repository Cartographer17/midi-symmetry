test_that("the reference sources panel states the sample and not the presentation subset", {
  html <- paste(as.character(overview_tab_ui(analysis)), collapse = "\n")
  expect_match(html, "45,129", fixed = TRUE)
  expect_match(html, "does not process that subset", fixed = TRUE)
  expect_match(html, "29,748", fixed = TRUE)
  expect_match(html, "Prepared example collections", fixed = TRUE)
})

test_that("the reference extract reports the four source coverage counts", {
  frame <- reference_comparison_frame(analysis$songs)
  inv <- source_inventory(frame)
  expect_equal(inv$n_tracks, 2481L)
  expect_equal(inv$n_midi, 2307L)
  expect_equal(inv$n_genre, 762L)
  expect_equal(inv$n_hotttnesss, 1306L)
  expect_equal(inv$n_taste, 951L)
  expect_equal(inv$n_play, 951L)
  expect_equal(inv$n_listeners, 951L)
  expect_equal(inv$n_year, 1348L)
  windows <- reference_windows()
  expect_equal(nrow(windows), 29748L)
  expect_equal(length(unique(windows$song_id)), 2481L)
})

test_that("Tagtraum genre boxes use only matched songs and keep small genres out", {
  frame <- reference_comparison_frame(analysis$songs)
  result <- tagtraum_context(frame, "pitch_transpositional_symmetry", min_n = 5L)
  expect_true(result$ok)
  expect_equal(result$n_tracks, 2481L)
  expect_equal(result$n_matched, 762L)
  expect_true(all(c("Blues", "Punk") %in% result$small_genres))
  expect_false(any(result$rows$genre[result$rows$plotted %in% TRUE] %in% c("Blues", "Punk")))
  expect_true(all(result$rows$genre %in% frame$genre))
})

test_that("Taste Profile association leaves missing play counts out of the correlation", {
  df <- tibble::tibble(
    item_id = c("a", "b", "c", "d"),
    result_origin = "reference",
    pitch_transpositional_symmetry = c(0.2, 0.4, 0.6, 0.8),
    play_count = c(10, NA, 1000, 100),
    n_listeners = c(4, NA, 20, 8),
    genre = c("Rock", NA, "Pop", "Jazz")
  )
  result <- taste_context(df, "pitch_transpositional_symmetry")
  expect_true(result$ok)
  expect_equal(result$n_play, 3L)
  expect_equal(result$n_both, 3L)
  expect_true(is.finite(result$pearson))
  demo <- df
  demo$result_origin <- "newly_processed"
  missing <- taste_context(demo, "pitch_transpositional_symmetry")
  expect_false(missing$ok)
  expect_equal(missing$message, "not available for this dataset")
  hot <- msd_hot_context(demo, "pitch_transpositional_symmetry")
  expect_equal(hot$message, "not available for this dataset")
  genres <- tagtraum_context(demo, "pitch_transpositional_symmetry")
  expect_equal(genres$message, "not available for this dataset")
})

test_that("a demonstration catalogue does not present Tagtraum or Taste Profile fields as stored", {
  rows <- tibble::tibble(
    item_id = "sample",
    display_name = "symmetric.mid",
    artist = NA_character_,
    group_label = "Example",
    result_origin = "newly_processed",
    genre = NA_character_
  )
  tagged <- catalogue_source_columns(rows)
  expect_equal(tagged$genre_tagtraum, "not available for this dataset")
  expect_equal(tagged$play_taste, "not available for this dataset")
  expect_equal(tagged$hotttnesss_msd, "not available for this dataset")
  expect_false(any(tagged$genre_tagtraum == "Example"))
})
