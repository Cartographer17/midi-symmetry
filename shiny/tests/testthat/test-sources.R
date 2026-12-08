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

test_that("source filters drop missing values and never insert empty rows", {
  df <- tibble::tibble(
    item_id = c("c1", "missing", "c2", "b1", "blank"),
    result_origin = "reference",
    genre = c("Country", NA, "Country", "Blues", "Blues"),
    play_count = c(5, 8, NA, 3, NA),
    song_hotttnesss = c(NA, 0.2, 0.4, NA, 0.1),
    year = c(1999, NA, 2001, 0, 1980),
    artist = c("A", NA, "C", "D", "E"),
    title = c("Keep", "Hidden", "Also", "Blue", "Other")
  )
  expect_no_na_rows <- function(out) {
    expect_false(any(is.na(out$item_id)))
    expect_false(any(out$item_id == ""))
    expect_gt(nrow(out), 0L)
  }
  country <- apply_source_filters(df, genre = "Country")
  expect_equal(country$item_id, c("c1", "c2"))
  expect_no_na_rows(country)
  blues <- apply_source_filters(df, genre = "Blues")
  expect_equal(blues$item_id, c("b1", "blank"))
  expect_no_na_rows(blues)
  blues_listen <- apply_source_filters(df, genre = "Blues", has_listening = TRUE)
  expect_equal(blues_listen$item_id, "b1")
  expect_no_na_rows(blues_listen)
  hot <- apply_source_filters(df, has_hotttnesss = TRUE)
  expect_equal(hot$item_id, c("missing", "c2", "blank"))
  expect_no_na_rows(hot)
  years <- apply_source_filters(df, year_min = 1990, year_max = 2000)
  expect_equal(years$item_id, "c1")
  expect_no_na_rows(years)
  text <- apply_text_filter(df, "Keep")
  expect_equal(text$item_id, "c1")
  expect_no_na_rows(text)
  choices <- named_item_choices(c("a", NA, "", "b"), c("Alpha", "Missing", NA, ""))
  expect_equal(unname(choices), c("a", "b"))
  expect_equal(names(choices), c("Alpha", "b"))
  expect_false(anyNA(names(choices)))
  frame <- reference_comparison_frame(analysis$songs)
  real_country <- apply_source_filters(frame, genre = "Country")
  expect_equal(nrow(real_country), 63L)
  expect_true(all(real_country$genre == "Country"))
  expect_false(any(is.na(real_country$item_id)))
  real_blues <- apply_source_filters(frame, genre = "Blues")
  expect_equal(nrow(real_blues), 4L)
  expect_true(all(real_blues$genre == "Blues"))
  real_blues_listen <- apply_source_filters(frame, genre = "Blues", has_listening = TRUE)
  expect_equal(nrow(real_blues_listen), 2L)
  expect_true(all(is.finite(safe_numeric_column(real_blues_listen$play_count, nrow(real_blues_listen)))))
})

test_that("a precomputed reference history opens ready rows and names a failed hash", {
  dir <- tempfile("hist-")
  dir.create(dir)
  states <- tibble::tibble(
    song_id = c("song-a", "song-a"),
    window_index = c(0L, 1L),
    S_rotation = c(0.2, 0.4)
  )
  transitions <- tibble::tibble(
    song_id = c("song-a", "song-a"),
    window_index = c(0L, 1L),
    B_repetition = c(0, 0.1)
  )
  readr::write_csv(states, gzfile(file.path(dir, "states.csv.gz")))
  readr::write_csv(transitions, gzfile(file.path(dir, "transitions.csv.gz")))
  write.csv(
    data.frame(song_id = "song-b", midi_md5 = "abc", title = "Missing", reason = "missing file"),
    file.path(dir, "failures.csv"),
    row.names = FALSE
  )
  options(midi_symmetry.reference_histories = dir)
  reference_histories$loaded <- FALSE
  on.exit({
    options(midi_symmetry.reference_histories = NULL)
    reference_histories$loaded <- FALSE
  }, add = TRUE)
  expect_identical(reference_history_status("song-a")$kind, "ready")
  bundle <- reference_history_bundle("song-a")
  expect_equal(nrow(bundle$states), 2L)
  expect_equal(nrow(bundle$transitions), 2L)
  failed <- reference_history_status("song-b")
  expect_identical(failed$kind, "failed")
  expect_identical(failed$reason, "missing file")
  expect_identical(reference_history_status("song-c")$kind, "absent")
})

test_that("missing metadata is named by field when an MSD id is present", {
  rows <- tibble::tibble(
    item_id = c("bread", "none"),
    result_origin = "reference",
    msd_track_id = c("TRABC", NA_character_),
    msd_song_id = c("SOABC", NA_character_),
    song_hotttnesss = c(NA_real_, NA_real_),
    year = c(0, NA_real_),
    genre = c(NA_character_, NA_character_),
    play_count = c(NA_real_, NA_real_),
    n_listeners = c(NA_real_, NA_real_)
  )
  tagged <- catalogue_source_columns(rows)
  expect_equal(tagged$hotttnesss_msd[[1]], "MSD hotttnesss unavailable")
  expect_equal(tagged$hotttnesss_msd[[2]], "not matched in MSD")
  expect_equal(field_missing_text(rows, "year")[[1]], "MSD year unavailable")
  expect_equal(tagged$genre_tagtraum[[1]], "No Tagtraum genre match")
  expect_equal(tagged$play_taste[[1]], "No Taste Profile listening data")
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

test_that("Tagtraum filters stay finite and the dataset-cleared note stays above the table", {
  html <- paste(as.character(collection_comparison_ui(analysis)), collapse = "\n")
  expect_match(html, "Clear filters", fixed = TRUE)
  expect_match(html, "does not change Data source", fixed = TRUE)
  expect_match(html, "Choose one or more .mid or .midi files", fixed = TRUE)
  expect_false(grepl("value=\"NA\"", html, fixed = TRUE))
  expect_false(grepl("One-file MIDI upload runs only on a local engine", html, fixed = TRUE))
  note_at <- regexpr("selection_dataset_note", html)
  table_at <- regexpr("question_table", html)
  expect_true(note_at > 0 && table_at > note_at)
  zip <- normalizePath(file.path(shiny_dir, "data", "collections", "grouped-demo.zip"), mustWork = TRUE)
  testServer(server, {
    note_text <- function() paste(as.character(output$selection_dataset_note), collapse = "\n")
    session$setInputs(data_source = "builtin", cmp_dataset = "reference", cmp_query = "")
    session$flushReact()
    session$flushReact()
    session$setInputs(cmp_genre = "Country", cmp_has_listening = FALSE, cmp_has_hotttnesss = FALSE)
    session$flushReact()
    session$flushReact()
    country <- collection_api$filtered_rows()
    expect_equal(nrow(country), 63L)
    expect_false(any(is.na(country$item_id)))
    expect_false(anyNA(collection_api$inspect_choices()))
    expect_equal(length(collection_api$inspect_choices()), 63L)
    shown <- collection_api$question_table_data()
    expect_equal(nrow(shown), 63L)
    expect_true(all(shown[["Genre (Tagtraum)"]] == "Country"))
    expect_error(output$question_table, NA)
    session$setInputs(cmp_genre = "Blues", cmp_has_listening = FALSE)
    session$flushReact()
    session$flushReact()
    blues <- collection_api$filtered_rows()
    expect_equal(nrow(blues), 4L)
    expect_true(all(blues$genre == "Blues"))
    expect_false(any(is.na(blues$item_id)))
    session$setInputs(cmp_has_listening = TRUE)
    session$flushReact()
    session$flushReact()
    both <- collection_api$filtered_rows()
    expect_equal(nrow(both), 2L)
    expect_true(all(both$genre == "Blues"))
    expect_true(all(is.finite(safe_numeric_column(both$play_count, nrow(both)))))
    expect_false(any(is.na(both$item_id)))
    session$setInputs(cmp_has_listening = FALSE)
    session$flushReact()
    session$flushReact()
    restored <- collection_api$filtered_rows()
    expect_equal(nrow(restored), 4L)
    expect_true(all(restored$genre == "Blues"))
    expect_false(any(is.na(restored$item_id)))
    session$setInputs(cmp_genre = "")
    session$flushReact()
    session$flushReact()
    expect_equal(nrow(collection_api$filtered_rows()), 2481L)
    session$setInputs(cmp_genre = "all")
    session$flushReact()
    session$flushReact()
    expect_equal(nrow(collection_api$filtered_rows()), 2481L)
    session$setInputs(cmp_genre = "Country", cmp_has_listening = TRUE, cmp_year_min = 1990)
    session$flushReact()
    session$flushReact()
    expect_lt(nrow(collection_api$filtered_rows()), 2481L)
    session$setInputs(cmp_clear_filters = 1L)
    session$flushReact()
    session$flushReact()
    expect_identical(collection_api$source_filter_state$genre, "")
    expect_false(isTRUE(collection_api$source_filter_state$has_listening))
    expect_false(is.finite(suppressWarnings(as.numeric(collection_api$source_filter_state$year_min))[[1]]))
    expect_equal(nrow(collection_api$filtered_rows()), 2481L)
    session$setInputs(
      saved_analysis = zip,
      data_source = "collection",
      cmp_dataset = "collection"
    )
    session$flushReact()
    session$setInputs(saved_analysis = zip)
    session$flushReact()
    session$flushReact()
    expect_false(grepl("Selection cleared because the dataset changed", note_text(), fixed = TRUE))
    expect_identical(collection_api$source_filter_state$genre, "")
    expect_false(isTRUE(collection_api$source_filter_state$has_listening))
    status <- paste(as.character(output$source_filter_status), collapse = "\n")
    expect_match(status, "not available for this dataset", fixed = TRUE)
    expect_identical(output$source_filters_enabled, "no")
    session$setInputs(saved_analysis = "none", data_source = "builtin", cmp_dataset = "reference")
    session$flushReact()
    session$setInputs(saved_analysis = "none")
    session$flushReact()
    session$flushReact()
    expect_identical(collection_api$dataset_choice(), "reference")
    expect_equal(nrow(collection_api$filtered_rows()), 2481L)
    expect_identical(output$source_filters_enabled, "yes")
    session$setInputs(cmp_has_listening = TRUE, cmp_has_hotttnesss = TRUE, cmp_year_min = 1900)
    session$flushReact()
    session$flushReact()
    session$setInputs(question_table_rows_selected = 1L)
    session$flushReact()
    expect_equal(length(collection_api$pinned_selection()), 1L)
    session$setInputs(saved_analysis = zip, data_source = "collection", cmp_dataset = "collection")
    session$flushReact()
    session$setInputs(saved_analysis = zip)
    session$flushReact()
    session$flushReact()
    expect_match(note_text(), "Selection cleared because the dataset changed", fixed = TRUE)
    expect_match(note_text(), "selection-dataset-note", fixed = TRUE)
    expect_match(note_text(), "caveat", fixed = TRUE)
    session$setInputs(question_table_rows_selected = NA_integer_)
    session$flushReact()
    expect_match(note_text(), "Selection cleared because the dataset changed", fixed = TRUE)
    expect_identical(collection_api$source_filter_state$genre, "")
    expect_false(isTRUE(collection_api$source_filter_state$has_listening))
    expect_false(isTRUE(collection_api$source_filter_state$has_hotttnesss))
    expect_false(is.finite(suppressWarnings(as.numeric(collection_api$source_filter_state$year_min))[[1]]))
    expect_match(paste(as.character(output$source_filter_status), collapse = "\n"), "not available for this dataset", fixed = TRUE)
    session$setInputs(question_table_rows_selected = 1L)
    session$flushReact()
    expect_false(grepl("Selection cleared because the dataset changed", note_text(), fixed = TRUE))
    session$setInputs(saved_analysis = "none", data_source = "builtin", cmp_dataset = "reference")
    session$flushReact()
    session$setInputs(saved_analysis = "none")
    session$flushReact()
    session$flushReact()
    expect_match(note_text(), "Selection cleared because the dataset changed", fixed = TRUE)
    session$setInputs(question_table_rows_selected = NA_integer_)
    session$flushReact()
    expect_match(note_text(), "Selection cleared because the dataset changed", fixed = TRUE)
    session$setInputs(cmp_clear_selection = 1L)
    session$flushReact()
    expect_false(grepl("Selection cleared because the dataset changed", note_text(), fixed = TRUE))
    session$setInputs(saved_analysis = zip, data_source = "collection", cmp_dataset = "collection")
    session$flushReact()
    session$setInputs(saved_analysis = zip)
    session$flushReact()
    session$flushReact()
    expect_false(grepl("Selection cleared because the dataset changed", note_text(), fixed = TRUE))
    session$setInputs(saved_analysis = "none")
    session$flushReact()
    session$flushReact()
    expect_false(grepl("Selection cleared because the dataset changed", note_text(), fixed = TRUE))
  })
})

test_that("opening a second song replaces the occupation song, title, and scores together", {
  zip <- normalizePath(file.path(shiny_dir, "data", "collections", "grouped-demo.zip"), mustWork = TRUE)
  score_at_zero <- function(frame) {
    wins <- suppressWarnings(as.integer(frame$window_index))
    as.numeric(frame$S_rotation[which(wins == 0L)[[1]]])
  }
  testServer(server, {
    session$setInputs(saved_analysis = zip, data_source = "collection", cmp_dataset = "collection", cmp_query = "")
    session$flushReact()
    session$setInputs(saved_analysis = zip)
    session$flushReact()
    session$flushReact()
    rows <- collection_api$filtered_rows()
    sym <- rows$item_id[grepl("^symmetric", rows$display_name)][[1]]
    asym <- rows$item_id[grepl("asymmetric", rows$display_name)][[1]]
    isym <- which(rows$item_id == sym)[[1]]
    iasym <- which(rows$item_id == asym)[[1]]
    session$setInputs(
      question_table_rows_selected = isym,
      question_table_row_last_clicked = isym,
      cmp_open_which = sym
    )
    session$flushReact()
    session$flushReact()
    session$setInputs(cmp_open_history = 1L)
    session$flushReact()
    session$flushReact()
    expect_identical(collection_api$collection_state$song_id, sym)
    expect_identical(collection_api$collection_state$opened_item_id, sym)
    banner <- paste(as.character(output$history_banner), collapse = "\n")
    expect_match(banner, "Opened piece: symmetric.mid", fixed = TRUE)
    expect_false(grepl("asymmetric", banner, fixed = TRUE))
    first_score <- score_at_zero(states_sel())
    expect_equal(first_score, 0.857142857, tolerance = 1e-6)
    session$setInputs(
      main_nav = "Song list & import",
      question_table_rows_selected = c(isym, iasym),
      question_table_row_last_clicked = iasym,
      cmp_open_which = sym
    )
    session$flushReact()
    session$flushReact()
    avail <- paste(as.character(output$history_availability), collapse = "\n")
    expect_match(avail, "Opening asymmetric.mid", fixed = TRUE)
    session$setInputs(cmp_open_history = 2L)
    session$flushReact()
    session$flushReact()
    expect_identical(collection_api$collection_state$song_id, asym)
    expect_identical(collection_api$collection_state$opened_item_id, asym)
    expect_identical(collection_api$collection_state$display_name, "asymmetric.mid")
    banner <- paste(as.character(output$history_banner), collapse = "\n")
    expect_match(banner, "Opened piece: asymmetric.mid", fixed = TRUE)
    expect_match(banner, asym, fixed = TRUE)
    expect_false(grepl(sym, banner, fixed = TRUE))
    context <- paste(as.character(output$module1_upload_context), collapse = "\n")
    expect_match(context, "asymmetric.mid", fixed = TRUE)
    second_score <- score_at_zero(states_sel())
    expect_equal(second_score, 0.55785124, tolerance = 1e-6)
    expect_gt(abs(first_score - second_score), 0.2)
  })
})

test_that("every analyzer view uses the Rock plus listening cohort of 168", {
  testServer(server, {
    session$setInputs(
      data_source = "builtin",
      cmp_dataset = "reference",
      cmp_query = "",
      cmp_preset = "distribution",
      cmp_measurement = "pitch_transpositional_symmetry",
      cmp_group_a = "Rock",
      cmp_group_b = "Pop",
      struct_x = "rhythmic_rotational_symmetry",
      struct_y = "pitch_transpositional_symmetry"
    )
    session$flushReact()
    session$flushReact()
    session$setInputs(cmp_genre = "Rock", cmp_has_listening = TRUE, cmp_has_hotttnesss = FALSE)
    session$flushReact()
    session$flushReact()
    expect_equal(nrow(collection_api$filtered_rows()), 168L)
    summary_html <- paste(as.character(output$cmp_summary), collapse = "\n")
    expect_match(summary_html, "Scope: active filters. N = 168", fixed = TRUE)
    expect_match(summary_html, "pitch_transpositional_symmetry", fixed = TRUE)
    session$setInputs(cmp_measurement = "pitch_inversion_symmetry")
    session$flushReact()
    session$flushReact()
    summary_html <- paste(as.character(output$cmp_summary), collapse = "\n")
    definition <- paste(as.character(output$cmp_definition), collapse = "\n")
    expect_match(summary_html, "pitch_inversion_symmetry", fixed = TRUE)
    expect_match(definition, "pitch_inversion_symmetry", fixed = TRUE)
    expect_false(grepl("pitch_transpositional_symmetry", summary_html, fixed = TRUE))
    session$setInputs(cmp_preset = "relationships")
    session$flushReact()
    session$flushReact()
    rel <- collection_api$preset_state()
    expect_equal(length(rel$table_ids), 168L)
    expect_equal(rel$n_both, 168L)
    rel_html <- paste(as.character(output$preset_relationships), collapse = "\n")
    expect_match(rel_html, "Scope: active filters. N = 168", fixed = TRUE)
    expect_equal(structural_stats()$n, 168L)
    session$setInputs(cmp_preset = "taste", cmp_measurement = "pitch_transpositional_symmetry")
    session$flushReact()
    session$flushReact()
    taste <- collection_api$preset_state()
    expect_equal(taste$n_tracks, 168L)
    taste_html <- paste(as.character(output$preset_taste), collapse = "\n")
    expect_match(taste_html, "Scope: active filters. N = 168", fixed = TRUE)
    session$setInputs(cmp_preset = "tagtraum")
    session$flushReact()
    session$flushReact()
    genres <- collection_api$preset_state()
    expect_equal(genres$n_tracks, 168L)
    expect_equal(genres$n_matched, 168L)
    counts <- paste(as.character(output$preset_tagtraum), collapse = "\n")
    expect_match(counts, "Rock (n=168)", fixed = TRUE)
    expect_match(counts, "Scope: active filters. N = 168", fixed = TRUE)
    session$setInputs(cmp_preset = "association", assoc_outcome = "log_play")
    session$flushReact()
    session$flushReact()
    assoc <- collection_api$preset_state()
    expect_equal(length(assoc$table_ids), 168L)
    assoc_html <- paste(as.character(output$stats_block), collapse = "\n")
    expect_match(assoc_html, "Scope: active filters. N = 168", fixed = TRUE)
    expect_match(assoc_html, "n used = 168", fixed = TRUE)
    session$setInputs(cmp_preset = "adjusted", adjust_x = "play_count", adjust_z = "")
    session$flushReact()
    session$flushReact()
    expect_equal(length(collection_api$preset_state()$table_ids), 168L)
    adjusted_html <- paste(as.character(output$stats_block), collapse = "\n")
    expect_match(adjusted_html, "Scope: active filters. N = 168", fixed = TRUE)
    expect_match(adjusted_html, "n used = 168", fixed = TRUE)
    session$setInputs(cmp_preset = "tools", stats_tool = "summary")
    session$flushReact()
    session$flushReact()
    tools_html <- paste(as.character(output$stats_block), collapse = "\n")
    expect_match(tools_html, "Scope: active filters. N = 168", fixed = TRUE)
    stats_file <- readr::read_csv(output$stats_dl, show_col_types = FALSE)
    expect_gt(nrow(stats_file), 0L)
    song_file <- readr::read_csv(output$cmp_dl_measurements, show_col_types = FALSE)
    expect_equal(nrow(song_file), 168L)
  })
})
