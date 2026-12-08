# Preset questions share one row set. These tests do not rescore.

expect_same_preset_rows <- function(result) {
  expect_true(isTRUE(result$ok))
  expect_true(same_context(result))
  expect_equal(length(result$table_ids), nrow(result$rows %||% result$records))
}

test_that("each preset keeps the table, the plot, and the download on the same rows", {
  df <- tibble::tibble(
    item_id = c("a", "b", "c", "d", "e"),
    source_id = c("rec", "rec", "rec", "other", "solo"),
    display_name = c("A basic", "A mt3", "A frames", "Other", "Solo"),
    group_label = c("Takes", "Takes", "Alts", "Alts", "Ungrouped"),
    transcription_method = c("basic_pitch", "mt3", "onsets_and_frames", NA, "basic_pitch"),
    pitch_transpositional_symmetry = c(0.2, 0.5, NA, 0.9, 0.4),
    rhythmic_rotational_symmetry = c(0.1, 0.2, 0.3, 0.4, 0.5),
    duration_seconds = c(10, 12, 80, 90, NA),
    note_density_per_beat = c(1, 1.2, 4, 5, 2),
    song_hotttnesss = c(0.1, NA, 0.4, 0.2, NA),
    play_count = c(3, 4, NA, 10, NA),
    bundle_dir = NA_character_,
    result_origin = "imported",
    timing_source = "assumed-default"
  )
  dist <- distribution_context(df, "pitch_transpositional_symmetry", "Takes", "Alts", "", "a")
  expect_same_preset_rows(dist)
  expect_equal(dist$stats$n_a, 2L)
  expect_equal(dist$stats$n_b, 1L)
  expect_equal(dist$stats$median_b, 0.9)
  expect_equal(sort(dist$table_ids), sort(c("a", "b", "d")))
  expect_equal(sort(distribution_ecdf_plot(dist$records)$data$item_id), sort(dist$plot_ids))

  contrast <- contrast_context(df, "pitch_transpositional_symmetry", k = 2, text = "")
  expect_same_preset_rows(contrast)
  expect_equal(contrast$n_missing, 1L)
  expect_false("e" %in% contrast$table_ids)
  expect_equal(sort(contrast_plot(contrast$rows)$data$item_id), sort(contrast$plot_ids))

  hist <- history_context(df, "")
  expect_same_preset_rows(hist)
  expect_true(all(hist$rows$history_status != "stored"))
  expect_true(all(is.na(hist$rows$coverage)))
  expect_match(hist$guidance, "not the generic", fixed = TRUE)
  expect_match(hist$guidance, "Longest unchanged dominant label, in windows.", fixed = TRUE)
  expect_match(hist$guidance, "Occupy membership changes.", fixed = TRUE)
  expect_match(hist$guidance, "the share of windows with a recorded count that contain any supported active group", fixed = TRUE)
  expect_equal(sort(history_plot(hist$rows)$data$item_id), sort(hist$plot_ids))

  pairs <- transcription_context(df, "pitch_transpositional_symmetry", "")
  expect_same_preset_rows(pairs)
  expect_true(any(grepl("No second transcription", pairs$rows$pair_status)))
  expect_true(any(is.na(pairs$rows$difference)))
  expect_match(pairs$guidance, "does not line up window numbers", fixed = TRUE)
  expect_equal(sort(transcription_plot(pairs$rows)$data$item_id), sort(pairs$plot_ids))

  rel <- relationship_context(df, "rhythmic_rotational_symmetry", "pitch_transpositional_symmetry", "")
  expect_same_preset_rows(rel)
  expect_equal(rel$n_both, sum(is.finite(df$rhythmic_rotational_symmetry) & is.finite(df$pitch_transpositional_symmetry)))
  expect_equal(length(rel$table_ids), nrow(df))
  expect_equal(sort(relationship_plot(rel$rows)$data$item_id), sort(rel$plot_ids))

  listen <- listening_context(df, "")
  expect_same_preset_rows(listen)
  expect_equal(sum(listen$rows$hotttnesss_status == "unknown"), 2L)
  expect_match(listen$guidance, "not individual preference", fixed = TRUE)
  expect_equal(sort(listening_plot(listen$rows)$data$item_id), sort(listen$plot_ids))
})

test_that("demo collections answer each preset from the files in the ZIP", {
  for (name in c("grouped-demo.zip", "ungrouped-demo.zip")) {
    zip <- file.path(shiny_dir, "..", "examples", "collections", name)
    skip_if(!file.exists(zip), paste(name, "is outside this app directory"))
    report <- read_collection_zip(zip, tempfile(name))
    table <- collection_song_table(report)
    expect_gt(nrow(table), 0)
    dist <- distribution_context(table, "pitch_transpositional_symmetry", "Example", "Piano", "", character())
    if (identical(name, "ungrouped-demo.zip")) {
      dist <- distribution_context(table, "pitch_transpositional_symmetry", "Ungrouped", "Ungrouped", "", character())
      expect_true(dist$stats$single_group)
    }
    expect_true(same_context(dist))
    expect_true(same_context(contrast_context(table, "pitch_transpositional_symmetry", k = 2)))
    expect_true(same_context(history_context(table, "")))
    expect_true(any(history_context(table, "")$rows$history_status == "stored"))
    pairs <- transcription_context(table, "pitch_transpositional_symmetry", "")
    expect_true(same_context(pairs))
    expect_true(any(grepl("Bach", pairs$rows$piece_a)))
  }
})

test_that("presets render for the reference corpus and a demo collection", {
  testServer(server, {
    session$setInputs(
      data_source = "builtin",
      cmp_dataset = "reference",
      cmp_preset = "distribution",
      cmp_measurement = "pitch_transpositional_symmetry",
      cmp_group_a = "Rock",
      cmp_group_b = "Pop",
      cmp_query = "",
      struct_x = "rhythmic_rotational_symmetry",
      struct_y = "pitch_transpositional_symmetry"
    )
    session$flushReact()
    session$flushReact()
    dist <- collection_api$preset_state()
    expect_true(same_context(dist))
    expect_equal(dist$stats$n_a, 264L)
    expect_equal(dist$stats$n_b, 227L)
    summary_html <- paste(as.character(output$cmp_summary), collapse = "\n")
    expect_match(summary_html, "Spread (interquartile range)", fixed = TRUE)
    tbl <- try(output$cmp_table, silent = TRUE)
    expect_false(inherits(tbl, "try-error"))
    downloaded <- readr::read_csv(output$preset_dl, show_col_types = FALSE)
    expect_equal(sort(downloaded$item_id), sort(dist$table_ids))
    expect_equal(nrow(downloaded), dist$stats$n_a + dist$stats$n_b)

    session$setInputs(cmp_preset = "relationships")
    session$flushReact()
    rel_html <- paste(as.character(output$preset_relationships), collapse = "\n")
    expect_match(rel_html, "supporting", ignore.case = TRUE)
    rel <- collection_api$preset_state()
    expect_true(same_context(rel))
    expect_equal(length(rel$table_ids), nrow(collection_api$filtered_rows()))

    session$setInputs(cmp_preset = "listening")
    session$flushReact()
    listen_html <- paste(as.character(output$preset_listening), collapse = "\n")
    expect_match(listen_html, "not individual preference", fixed = TRUE)

    session$setInputs(cmp_preset = "histories")
    session$flushReact()
    hist_html <- paste(as.character(output$preset_histories), collapse = "\n")
    expect_match(hist_html, "Newer state history is unavailable", fixed = TRUE)

    session$setInputs(cmp_preset = "transcriptions")
    session$flushReact()
    tx_html <- paste(as.character(output$preset_transcriptions), collapse = "\n")
    expect_match(tx_html, "lack a second version to compare", fixed = TRUE)

    session$setInputs(cmp_preset = "contrasts")
    session$flushReact()
    contrast_html <- paste(as.character(output$preset_contrasts), collapse = "\n")
    expect_match(contrast_html, "length cutoff", fixed = TRUE)
    contrast <- collection_api$preset_state()
    expect_true(same_context(contrast))
    contrast_file <- readr::read_csv(output$preset_dl, show_col_types = FALSE)
    expect_equal(sort(contrast_file$item_id), sort(contrast$table_ids))
  })

  zip <- file.path(shiny_dir, "..", "examples", "collections", "grouped-demo.zip")
  skip_if(!file.exists(zip), "grouped-demo.zip is outside this app directory")
  report <- read_collection_zip(zip, tempfile("preset-server-"))
  options(midi_symmetry.test_collection_dir = report$root)
  on.exit(options(midi_symmetry.test_collection_dir = NULL), add = TRUE)
  testServer(server, {
    session$setInputs(
      data_source = "collection",
      cmp_dataset = "collection",
      cmp_preset = "transcriptions",
      cmp_measurement = "pitch_transpositional_symmetry",
      cmp_group_a = "Example",
      cmp_group_b = "Piano",
      cmp_query = ""
    )
    session$flushReact()
    session$flushReact()
    pairs <- transcription_context(collection_api$filtered_rows(), "pitch_transpositional_symmetry", "")
    expect_true(same_context(pairs))
    html <- paste(as.character(output$preset_transcriptions), collapse = "\n")
    expect_match(html, "Bach", fixed = TRUE)
    session$setInputs(cmp_preset = "histories")
    session$flushReact()
    hist <- history_context(collection_api$filtered_rows(), "")
    expect_true(any(hist$rows$history_status == "stored"))
    expect_true(same_context(hist))
  })
})

test_that("the selector and the measurement download follow the active question", {
  testServer(server, {
    session$setInputs(
      data_source = "builtin",
      cmp_dataset = "reference",
      cmp_preset = "distribution",
      cmp_measurement = "pitch_transpositional_symmetry",
      cmp_group_a = "Rock",
      cmp_group_b = "Pop",
      cmp_query = "",
      cmp_inspect = character(),
      struct_x = "rhythmic_rotational_symmetry",
      struct_y = "pitch_transpositional_symmetry"
    )
    session$flushReact()
    session$flushReact()
    dist <- collection_api$preset_state()
    dist_ids <- sort(dist$table_ids)
    expect_equal(sort(collection_api$inspect_choices()), dist_ids)
    dist_file <- readr::read_csv(output$cmp_dl_measurements, show_col_types = FALSE, guess_max = Inf)
    expect_equal(sort(dist_file$item_id), dist_ids)
    expect_equal(nrow(dist_file), 491L)

    session$setInputs(cmp_preset = "relationships")
    session$flushReact()
    session$flushReact()
    rel <- collection_api$preset_state()
    rel_ids <- sort(rel$table_ids)
    expect_gt(length(rel_ids), length(dist_ids))
    expect_equal(sort(collection_api$inspect_choices()), rel_ids)
    rel_file <- readr::read_csv(output$cmp_dl_measurements, show_col_types = FALSE, guess_max = Inf)
    expect_equal(sort(rel_file$item_id), rel_ids)
    expect_equal(sort(preset_export_frame(rel)$item_id), rel_ids)
  })
})

test_that("an assumed beat grid withholds the cumulative curve, the boxes, and the relationship summary together", {
  df <- tibble::tibble(
    item_id = c("a", "b", "c"),
    source_id = c("a", "b", "c"),
    display_name = c("A", "B", "C"),
    group_label = c("Rock", "Rock", "Pop"),
    timing_source = "assumed-default",
    rhythmic_rotational_symmetry = c(0.2, 0.4, 0.6),
    pitch_transpositional_symmetry = c(0.1, 0.2, 0.3)
  )
  view <- comparison_view(df, "rhythmic_rotational_symmetry", "Rock", "Pop", "", character())
  rel <- relationship_context(df, "rhythmic_rotational_symmetry", "pitch_transpositional_symmetry", "")
  expect_false(view$interpret)
  expect_false(rel$interpret)
  expect_identical(distribution_plot_gate(view), RESTRICTED_GRID_MESSAGE)
  expect_identical(measurement_view_gate(rel), RESTRICTED_GRID_MESSAGE)
  expect_identical(distribution_plot_gate(view), measurement_view_gate(rel))
  expect_true(is.na(rel$pearson))
  expect_true(is.na(rel$spearman))
  expect_equal(length(rel$table_ids), 3L)

  allowed <- relationship_context(df, "pitch_transpositional_symmetry", "pitch_transpositional_symmetry", "")
  expect_true(allowed$interpret)
  expect_identical(measurement_view_gate(allowed), "show")
  pitch <- comparison_view(df, "pitch_transpositional_symmetry", "Rock", "Pop", "", character())
  expect_true(pitch$interpret)
  expect_identical(distribution_plot_gate(pitch), "show")
})

test_that("two items under one transcription method stay ambiguous and both ids are exported", {
  df <- tibble::tibble(
    item_id = c("mt3_early", "mt3_late", "frames_only"),
    source_id = c("rec", "rec", "rec"),
    display_name = c("MT3 early", "MT3 late", "Frames"),
    transcription_method = c("mt3", "mt3", "onsets_and_frames"),
    pitch_transpositional_symmetry = c(0.2, 0.8, 0.5),
    timing_source = "supplied",
    group_label = "Piano"
  )
  pairs <- transcription_context(df, "pitch_transpositional_symmetry", "")
  expect_equal(nrow(pairs$rows), 1L)
  expect_match(pairs$rows$pair_status, "Ambiguous", fixed = TRUE)
  expect_match(pairs$rows$pair_status, "Choose the exact items", fixed = TRUE)
  expect_true(is.na(pairs$rows$difference))
  exported <- preset_export_frame(pairs)
  expect_true(all(c("mt3_early", "mt3_late") %in% strsplit(exported$item_id_a, ";", fixed = TRUE)[[1]] |
    c("mt3_early", "mt3_late") %in% trimws(strsplit(exported$item_id_a, ";", fixed = TRUE)[[1]])))
  ids <- trimws(unlist(strsplit(c(exported$item_id_a, exported$item_id_b), ";", fixed = TRUE)))
  expect_equal(sort(ids), sort(c("mt3_early", "mt3_late", "frames_only")))
  expect_false(identical(exported$item_id_a, "mt3_early"))
  expect_true(is.na(exported$open_a) || !nzchar(exported$open_a))

  exact <- df[c(1, 3), , drop = FALSE]
  chosen <- transcription_context(exact, "pitch_transpositional_symmetry", "")
  expect_false(grepl("Ambiguous", chosen$rows$pair_status))
  expect_equal(chosen$rows$difference, 0.3)
  expect_equal(sort(c(chosen$rows$item_id_a, chosen$rows$item_id_b)), sort(c("mt3_early", "frames_only")))
})

test_that("active proportion counts only a supported group, and the run label is the unchanged dominant", {
  states <- tibble::tibble(
    window_index = 0:3,
    n_notes = c(2, 2, 0, NA),
    n_active = c(1, 1, 0, NA),
    dominant_g = c("repetition", "repetition", "none", NA)
  )
  transitions <- tibble::tibble(
    occupy_membership_change = c("initial", "none", "contracted", NA)
  )
  metrics <- history_metrics(states, transitions)
  expect_equal(metrics$active_proportion, 2 / 3)
  expect_equal(metrics$longest_confirmed_run, 2L)
  expect_equal(metrics$membership_changes, 1L)
  expect_match(metrics$membership_note, "Occupy membership changes.", fixed = TRUE)
})
