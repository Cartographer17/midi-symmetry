test_that("linear regression keeps complete cases, known zeros, and repeated MIDI assignments", {
  frame <- tibble(
    item_id = letters[1:6], midi_md5 = c("shared", "shared", "c", "d", "e", "f"),
    x = c(0, 1, 2, 3, 4, NA_real_), z = c(0, 1, 4, 1, 4, 2)
  )
  frame$outcome <- 2 * frame$x + frame$z
  result <- analyzer_regression(frame, "outcome", c("x", "z"), "raw", "upload")
  expect_true(result$ok)
  expect_equal(result$n, 5L)
  expect_equal(result$hashes, 4L)
  expect_equal(result$rows$observed[c(1, 6)], c(0, NA_real_))
  expect_equal(result$table$estimate, c(0, 2, 1), tolerance = 1e-10)
  expect_equal(result$table$r_squared, rep(1, 3))
  expect_identical(result$table$outcome_source, rep("Uploaded MIDI (session)", 3))
  expect_match(analyzer_regression(frame, "outcome", c("x", "outcome"), "raw", "upload")$message, "separately")
  frame$alias <- frame$x
  expect_match(analyzer_regression(frame, "outcome", c("x", "alias"), "raw", "upload")$message, "repeat the same information")
})

test_that("matrix coefficients share one complete sample including valid zero and exclude unknown years", {
  frame <- tibble(item_id = letters[1:6], x = c(1, 2, 3, 4, 5, NA_real_),
    play_count = c(0, 8, 2, 11, NA_real_, 1), year = c(2000, 0, 2007, 2004, 1995, 1999))
  result <- analyzer_correlations(frame, c("x", "play_count", "year"), "spearman", "reference")
  expect_true(result$ok)
  expect_identical(which(result$complete), c(1L, 3L, 4L))
  expect_equal(result$table$complete_rows, rep(3L, 3))
  expect_equal(result$matrix, cor(frame[c(1, 3, 4), c("x", "play_count", "year")], method = "spearman"))
  expect_true(any(result$table$y_source == REFERENCE_SOURCE_NAMES[["taste"]]))
  frame$timing_source <- "assumed-default"
  frame$rhythmic_rotational_symmetry <- frame$x
  expect_identical(analyzer_correlations(frame, c("x", "rhythmic_rotational_symmetry"), "pearson", "upload")$message,
    RESTRICTED_GRID_MESSAGE)
})

test_that("the same reference cohort feeds regression, matrix, ordinary relationships and downloads", {
  testServer(server, {
    session$setInputs(backup_nav = "analyzer", cmp_dataset = "reference", cmp_preset = "regression",
      cmp_view = "table", cmp_ref_genre = "Rock", cmp_ref_listening = TRUE,
      cmp_reg_outcome = "song_hotttnesss", cmp_reg_predictors = c("pitch_transpositional_symmetry", "year"),
      cmp_reg_scale = "raw")
    regression <- collection_api$preset_state()
    expect_true(regression$ok)
    expect_equal(regression$total, 168L)
    expect_lt(regression$n, regression$total)
    expect_identical(output$cmp_stats_ready, "TRUE")
    summary_path <- output$cmp_dl_measurements
    expect_match(summary_path, "regression_coefficients.csv$", fixed = FALSE)
    coefficients <- readr::read_csv(summary_path, show_col_types = FALSE)
    expect_identical(coefficients$term, c("(Intercept)", "pitch_transpositional_symmetry", "year"))
    cases <- readr::read_csv(output$cmp_dl_fit_rows, show_col_types = FALSE)
    expect_equal(nrow(cases), 168L)
    expect_equal(sum(cases$sample_status == "Included"), regression$n)
    expect_true(all(c("msd_track_id", "msd_song_id", "midi_md5") %in% names(cases)))

    session$setInputs(cmp_preset = "correlations", cmp_matrix_fields = c("play_count", "n_listeners", "pitch_transpositional_symmetry"),
      cmp_matrix_method = "spearman")
    matrix <- collection_api$preset_state()
    expect_equal(matrix$total, 168L)
    expect_equal(matrix$n, 168L)
    expect_equal(nrow(readr::read_csv(output$cmp_dl_measurements, show_col_types = FALSE)), 3L)

    session$setInputs(cmp_preset = "relationships", cmp_x = "play_count", cmp_y = "pitch_transpositional_symmetry")
    expect_equal(collection_api$preset_state()$n_both, 168L)
  })
})
