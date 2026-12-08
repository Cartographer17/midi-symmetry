# Collection comparison, ZIP validation, and hosted-audio gate.
# These tests do not rescore and do not change reference values.

test_that("hosted audio stays off without a hosted run", {
  expect_false(HOSTED_AUDIO_ENABLED)
  options(midi_symmetry.basic_pitch_installed = TRUE)
  on.exit(options(midi_symmetry.basic_pitch_installed = NULL), add = TRUE)
  expect_false(hosted_audio_enabled())
  options(midi_symmetry.hosted_transcription_evidence = TRUE)
  on.exit(options(midi_symmetry.hosted_transcription_evidence = NULL), add = TRUE)
  expect_false(hosted_audio_enabled())
})

test_that("deployment tables match the research extract when both are present", {
  bundled_songs <- file.path(shiny_dir, "data", "songs.csv")
  extract_songs <- file.path(shiny_dir, "..", "analysis", "features", "songs.csv")
  expect_true(file.exists(bundled_songs))
  if (file.exists(extract_songs)) {
    expect_identical(unname(tools::md5sum(bundled_songs)), unname(tools::md5sum(extract_songs)))
  }
  bundled_corr <- file.path(shiny_dir, "data", "validation", "feature_correlations.csv")
  extract_corr <- file.path(shiny_dir, "..", "analysis", "validation", "feature_correlations.csv")
  expect_true(file.exists(bundled_corr))
  if (file.exists(extract_corr)) {
    expect_identical(unname(tools::md5sum(bundled_corr)), unname(tools::md5sum(extract_corr)))
  }
})

test_that("inspection does not change group medians, and filters drive every surface", {
  df <- tibble::tibble(
    item_id = c("a", "b", "c", "d"),
    source_id = c("a", "b", "c", "d"),
    song_id = c("a", "b", "c", "d"),
    artist = c("Ada", "Bea", "Cy", "Dee"),
    title = c("Only Ada", "Bea piece", "Cy piece", "Dee piece"),
    display_name = c("Only Ada", "Bea piece", "Cy piece", "Dee piece"),
    group_label = c("Rock", "Rock", "Pop", "Pop"),
    pitch_transpositional_symmetry = c(0.2, 0.4, 0.8, 1.0),
    rhythmic_rotational_symmetry = c(0.1, 0.3, 0.5, 0.7),
    timing_source = c("supplied", "supplied", "supplied", "supplied"),
    result_origin = "reference",
    bundle_dir = NA_character_
  )
  base <- comparison_view(
    df, "pitch_transpositional_symmetry", "Rock", "Pop", "", character()
  )
  expect_true(base$ok)
  expect_equal(base$stats$n_a, 2L)
  expect_equal(base$stats$n_b, 2L)
  expect_equal(base$stats$median_a, 0.3)
  expect_equal(base$stats$median_b, 0.9)
  expect_equal(base$stats$difference, 0.6)
  expect_true(base$stats$interpret)
  inspected <- comparison_view(
    df, "pitch_transpositional_symmetry", "Rock", "Pop", "", c("a", "c")
  )
  expect_identical(inspected$stats, base$stats)
  expect_identical(inspected$records, base$records)
  expect_identical(inspected$download, inspected$records)
  expect_equal(nrow(inspected$side), 2L)
  expect_equal(sort(inspected$side$item_id), c("a", "c"))

  filtered <- comparison_view(
    df, "pitch_transpositional_symmetry", "Rock", "Pop", "Only Ada", character()
  )
  expect_identical(filtered$records, filtered$download)
  expect_equal(filtered$stats$n_a, 1L)
  expect_equal(filtered$stats$n_b, 0L)
  expect_equal(filtered$stats$median_a, 0.2)
  expect_true(all(grepl("Only Ada", filtered$records$title, fixed = TRUE)))
  expect_lt(nrow(filtered$records), nrow(base$records))

  assumed <- df
  assumed$timing_source <- "assumed-default"
  restricted <- comparison_view(
    assumed, "rhythmic_rotational_symmetry", "Rock", "Pop", "", character()
  )
  expect_false(restricted$stats$interpret)
  expect_match(restricted$restriction, "assumed default", fixed = TRUE)
  allowed <- comparison_view(
    assumed, "pitch_transpositional_symmetry", "Rock", "Pop", "", character()
  )
  expect_true(allowed$stats$interpret)
  expect_equal(allowed$info$kind, "pitch-class distribution")
  expect_match(allowed$info$definition, "histogram", ignore.case = TRUE)
})

test_that("window bounds match seconds, not equal window numbers", {
  shifted <- match_window_bounds(
    tibble::tibble(window_index = c(0, 1), start_time = c(0, 1), end_time = c(1, 2)),
    tibble::tibble(window_index = c(0, 1), start_time = c(5, 6), end_time = c(6, 7)),
    0.5, 0.5
  )
  expect_length(shifted$matches, 0)
  expect_equal(shifted$unmatched_a, c(0L, 1L))

  aligned <- match_window_bounds(
    tibble::tibble(window_index = 0L, start_time = 0, end_time = 1),
    tibble::tibble(window_index = 3L, start_time = 0, end_time = 2),
    0.5, 0.25
  )
  expect_length(aligned$matches, 1)
  expect_equal(aligned$matches[[1]]$window_a, 0L)
  expect_equal(aligned$matches[[1]]$window_b, 3L)
  expect_false(aligned$matches[[1]]$same_index)
  expect_match(aligned$note, "not a claim that eight is optimal", fixed = TRUE)
})

write_collection_item <- function(root, item_id, source_id, group, value, timing, origin,
                                  method = NA, start = 0, display = item_id,
                                  state_song_id = item_id) {
  dir <- file.path(root, "items", item_id)
  dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  readr::write_csv(
    tibble::tibble(
      song_id = item_id,
      title = display,
      artist = display,
      pitch_transpositional_symmetry = value,
      rhythmic_rotational_symmetry = value / 2,
      tempo_bpm = 120,
      beats_per_bar = 4,
      n_notes = 8,
      n_pitched = 8
    ),
    file.path(dir, "song.csv")
  )
  readr::write_csv(
    tibble::tibble(
      song_id = state_song_id,
      window_index = 0:7,
      start_time = start + seq(0, 7),
      end_time = start + seq(1, 8),
      n_notes = 4,
      S_rotation = 0.8,
      S_repetition = 0.2
    ),
    file.path(dir, "states.csv")
  )
  readr::write_csv(
    tibble::tibble(
      song_id = state_song_id,
      window_index = 0:7,
      transition_type = "preservation"
    ),
    file.path(dir, "transitions.csv")
  )
  jsonlite::write_json(
    list(status = "ok", song_id = state_song_id, input_filename = paste0(display, ".mid"), n_windows = 8L),
    file.path(dir, "manifest.json"),
    auto_unbox = TRUE
  )
  list(
    item_id = item_id,
    source_id = source_id,
    directory = file.path("items", item_id),
    status = "ok",
    error = NULL,
    display_name = display,
    group = group,
    result_origin = origin,
    timing_source = timing,
    timing_note = if (identical(timing, "assumed-default")) "Assumed default grid." else "Supplied by the file.",
    transcription_method = method,
    transcription_version = if (is.na(method)) NULL else "cached-example",
    model_id = if (is.na(method)) NULL else "example-checkpoint",
    input_kind = if (is.na(method)) "original_midi" else "saved_transcription",
    attribution = if (identical(origin, "cached")) "Saved MT3 example, attribution retained." else NULL,
    velocity_policy = "midi_velocity",
    input_sha256 = paste0("hash-", item_id)
  )
}

build_prepared_collection <- function(root) {
  dir.create(root, recursive = TRUE, showWarnings = FALSE)
  items <- list(
    write_collection_item(root, "take_a", "recording-1", "Takes", 0.2, "supplied", "newly_processed", display = "Take A"),
    write_collection_item(root, "take_b", "recording-1", "Takes", 0.6, "assumed-default", "cached", "mt3", start = 10, display = "Take B MT3"),
    write_collection_item(root, "alt_c", "recording-2", "Alts", 0.9, "supplied", "imported", "onsets_and_frames", display = "Alt C Onsets and Frames"),
    write_collection_item(root, "mismatch", "recording-3", "Alts", 0.1, "supplied", "imported", state_song_id = "other-id", display = "Mismatched item")
  )
  items[[5]] <- list(
    item_id = "broken",
    source_id = "recording-broken",
    directory = "items/broken",
    status = "error",
    error = "deliberate failure",
    display_name = "Broken item",
    group = "Alts",
    result_origin = "newly_processed",
    timing_source = "assumed-default",
    transcription_method = NULL,
    input_kind = "original_midi"
  )
  jsonlite::write_json(
    list(
      format_version = 1L,
      collection_id = "c_test",
      concatenated_song_csv = FALSE,
      items = items
    ),
    file.path(root, "collection_manifest.json"),
    auto_unbox = TRUE,
    pretty = TRUE,
    null = "null"
  )
  invisible(root)
}

test_that("blank imported groups stay visible and one group is not a comparison", {
  root <- file.path(tempdir(), "ungrouped-collection")
  unlink(root, recursive = TRUE)
  dir.create(root, recursive = TRUE)
  items <- list(
    write_collection_item(root, "plain_a", "src-a", group = NA, 0.2, "supplied", "imported", display = "Plain A"),
    write_collection_item(root, "plain_b", "src-b", group = NA, 0.8, "supplied", "imported", display = "Plain B")
  )
  items[[1]]$group <- NULL
  items[[2]]$group <- NULL
  jsonlite::write_json(
    list(format_version = 1L, collection_id = "c_ungrouped", items = items),
    file.path(root, "collection_manifest.json"),
    auto_unbox = TRUE, null = "null"
  )
  table <- collection_song_table(validate_collection_dir(root))
  expect_equal(unique(table$group_label), "Ungrouped")
  picked <- comparison_group_selection(table$group_label, "collection", "Rock", "Pop")
  expect_equal(picked$group_a, "Ungrouped")
  expect_equal(picked$group_b, "Ungrouped")
  expect_true(picked$single)
  view <- comparison_view(
    table, "pitch_transpositional_symmetry", picked$group_a, picked$group_b, "", "plain_a"
  )
  expect_true(view$ok)
  expect_true(view$stats$single_group)
  expect_equal(view$stats$n_a, 2L)
  expect_true(is.na(view$stats$difference))
  expect_equal(nrow(view$records), 2L)
  expect_equal(nrow(view$download), 2L)
  expect_equal(view$side$item_id, "plain_a")
  stale <- comparison_view(
    table, "pitch_transpositional_symmetry", "Rock", "Pop", "", character()
  )
  expect_equal(stale$stats$n_a, 0L)
})

test_that("a prepared collection keeps failures and rejects a mismatched item", {
  root <- file.path(tempdir(), "prepared-collection-fixture")
  unlink(root, recursive = TRUE)
  build_prepared_collection(root)
  report <- validate_collection_dir(root)
  ready <- vapply(report$items, function(item) isTRUE(item$ready), logical(1))
  expect_equal(sum(ready), 3L)
  broken <- Filter(function(item) identical(item$item_id, "broken"), report$items)[[1]]
  expect_false(broken$ready)
  expect_match(broken$problem, "deliberate failure", fixed = TRUE)
  mismatch <- Filter(function(item) identical(item$item_id, "mismatch"), report$items)[[1]]
  expect_false(mismatch$ready)
  expect_match(mismatch$problem, "same item", fixed = TRUE)

  table <- collection_song_table(report)
  expect_equal(nrow(table), 3L)
  expect_equal(sort(table$item_id), c("alt_c", "take_a", "take_b"))
  expect_equal(table$source_id[table$item_id == "take_a"], "recording-1")
  expect_equal(table$source_id[table$item_id == "take_b"], "recording-1")
  expect_equal(table$result_origin[table$item_id == "take_b"], "cached")
  expect_equal(table$transcription_method[table$item_id == "alt_c"], "onsets_and_frames")
  expect_false(file.exists(file.path(root, "song.csv")))

  opened <- load_researcher_bundle(file.path(root, "items", "take_a"))
  expect_true(opened$ok)
  expect_equal(opened$song_id, "take_a")
  expect_equal(nrow(opened$song), 1L)
  expect_equal(opened$states$window_index, 0:7)

  zip_path <- file.path(tempdir(), "prepared-collection.zip")
  unlink(zip_path)
  old <- setwd(root)
  on.exit(setwd(old), add = TRUE)
  utils::zip(zipfile = zip_path, files = c("collection_manifest.json", "items"), flags = "-qr")
  setwd(old)
  imported <- read_collection_zip(zip_path, file.path(tempdir(), "prepared-collection-unzipped"))
  imported_ready <- vapply(imported$items, function(item) isTRUE(item$ready), logical(1))
  expect_equal(sum(imported_ready), 3L)

  view <- comparison_view(
    table, "pitch_transpositional_symmetry", "Takes", "Alts", "", "take_a"
  )
  expect_equal(view$stats$n_a, 2L)
  expect_equal(view$stats$n_b, 1L)
  expect_equal(view$stats$median_a, 0.4)
  expect_equal(view$stats$median_b, 0.9)
  again <- comparison_view(
    table, "pitch_transpositional_symmetry", "Takes", "Alts", "", c("take_a", "alt_c")
  )
  expect_identical(again$stats, view$stats)
  expect_identical(again$download, again$records)
  beat <- comparison_view(
    table, "rhythmic_rotational_symmetry", "Takes", "Alts", "", character()
  )
  expect_false(beat$interpret)
})

test_that("a failed import leaves the previous collection and a successful one clears the open piece", {
  current <- list(report = list(ok = TRUE, items = list()), opened = TRUE, generation = 2L, song_id = "take_a")
  failed <- apply_collection_report(current, list(ok = FALSE, message = "The ZIP could not be opened.", items = list()))
  expect_false(failed$replaced)
  expect_true(failed$opened)
  expect_equal(failed$generation, 2L)
  expect_equal(failed$song_id, "take_a")
  expect_match(failed$import_message, "unchanged", fixed = TRUE)
  ok_report <- list(ok = TRUE, message = NULL, items = list(list(ready = TRUE)))
  replaced <- apply_collection_report(current, ok_report)
  expect_true(replaced$replaced)
  expect_false(replaced$opened)
  expect_equal(replaced$generation, 3L)
  expect_null(replaced$song_id)
})

test_that("unsafe paths and bad song ids fail one item and keep its neighbor", {
  root <- file.path(tempdir(), "path-collection")
  unlink(root, recursive = TRUE)
  build_prepared_collection(root)
  outside <- file.path(tempdir(), "outside-collection-target")
  dir.create(outside, recursive = TRUE, showWarnings = FALSE)
  file.symlink(outside, file.path(root, "linked-out"))
  manifest <- jsonlite::fromJSON(file.path(root, "collection_manifest.json"), simplifyVector = FALSE)
  good <- manifest$items[[1]]
  manifest$items[[length(manifest$items) + 1]] <- good
  manifest$items[[length(manifest$items)]]$item_id <- "escape"
  manifest$items[[length(manifest$items)]]$directory <- "../outside-collection-target"
  manifest$items[[length(manifest$items)]]$status <- "ok"
  manifest$items[[length(manifest$items)]]$display_name <- "Escapes"
  manifest$items[[length(manifest$items) + 1]] <- good
  manifest$items[[length(manifest$items)]]$item_id <- "absolute"
  manifest$items[[length(manifest$items)]]$directory <- "/tmp"
  manifest$items[[length(manifest$items)]]$status <- "ok"
  manifest$items[[length(manifest$items)]]$display_name <- "Absolute"
  manifest$items[[length(manifest$items) + 1]] <- good
  manifest$items[[length(manifest$items)]]$item_id <- "linked"
  manifest$items[[length(manifest$items)]]$directory <- "linked-out"
  manifest$items[[length(manifest$items)]]$status <- "ok"
  manifest$items[[length(manifest$items)]]$display_name <- "Linked"
  jsonlite::write_json(manifest, file.path(root, "collection_manifest.json"), auto_unbox = TRUE, null = "null")
  states_path <- file.path(root, "items", "take_b", "states.csv")
  states <- readr::read_csv(states_path, show_col_types = FALSE)
  states$song_id[[1]] <- NA
  readr::write_csv(states, states_path)
  report <- validate_collection_dir(root)
  by_id <- stats::setNames(report$items, vapply(report$items, function(item) item$item_id, character(1)))
  expect_false(by_id$escape$ready)
  expect_match(by_id$escape$problem, "..", fixed = TRUE)
  expect_false(by_id$absolute$ready)
  expect_match(by_id$absolute$problem, "relative", ignore.case = TRUE)
  expect_false(by_id$linked$ready)
  expect_match(by_id$linked$problem, "link", ignore.case = TRUE)
  expect_false(by_id$take_b$ready)
  expect_match(by_id$take_b$problem, "song_id", fixed = TRUE)
  expect_true(by_id$take_a$ready)
  expect_true(by_id$alt_c$ready)
  stage <- tempfile("stage-")
  dir.create(stage)
  expect_null(stage_export_dir(stage, "../outside"))
  kept <- stage_export_dir(stage, "take_a")
  expect_true(startsWith(normalizePath(dirname(kept), mustWork = FALSE), normalizePath(stage)))
})

test_that("boxplot layers stay grouped when every piece has its own tooltip", {
  records <- tibble::tibble(
    group_label = rep(c("Rock", "Pop"), each = 4),
    value = c(1, 2, 3, 4, 10, 12, 14, 16),
    hover = paste("piece", 1:8),
    display_name = paste("piece", 1:8)
  )
  chart <- comparison_boxplot(records, "Score")
  expect_false("text" %in% names(chart$layers[[1]]$mapping))
  expect_true("group" %in% names(chart$layers[[1]]$mapping))
  expect_true("text" %in% names(chart$layers[[2]]$mapping))
  boxes <- ggplot2::ggplot_build(chart)$data[[1]]
  expect_equal(nrow(boxes), 2)
  expect_equal(sort(boxes$middle), sort(c(stats::median(c(1, 2, 3, 4)), stats::median(c(10, 12, 14, 16)))))
})

test_that("hosted mode hides one-file MIDI processing and keeps ZIP import", {
  expect_false(running_on_shinyapps())
  expect_false(hosted_audio_enabled())
  options(midi_symmetry.on_shinyapps = TRUE)
  on.exit(options(midi_symmetry.on_shinyapps = NULL), add = TRUE)
  expect_true(running_on_shinyapps())
  expect_false(hosted_audio_enabled())
  html <- paste(as.character(researcher_source_ui()), collapse = "\n")
  expect_match(html, "MIDI files (.mid or .midi)", fixed = TRUE)
  expect_match(html, "does not process audio", fixed = TRUE)
  expect_true(hosted_midi_enabled())
  expect_match(html, "collection_zip", fixed = TRUE)
  expect_match(html, "Live audio transcription: off.", fixed = TRUE)
})

test_that("tempo changes and missing eligibility do not claim alignment", {
  blocked <- version_alignment_text(tibble::tibble(
    source_id = c("rec", "rec"),
    alignment_eligible = c(TRUE, FALSE)
  ))
  expect_match(blocked, "Alignment is not claimed", fixed = TRUE)
  expect_match(blocked, "same excerpt", fixed = TRUE)
  missing <- version_alignment_text(tibble::tibble(source_id = c("rec", "rec")))
  expect_match(missing, "Alignment is not claimed", fixed = TRUE)
  allowed <- version_alignment_text(tibble::tibble(
    source_id = c("rec", "rec"),
    alignment_eligible = c(TRUE, TRUE)
  ))
  expect_false(startsWith(allowed, "Alignment is not claimed"))
  expect_match(allowed, "same excerpt", fixed = TRUE)
})

test_that("the active collection comparison agrees across summary, records, and inspection", {
  root <- file.path(tempdir(), "prepared-collection-server")
  unlink(root, recursive = TRUE)
  build_prepared_collection(root)
  options(midi_symmetry.test_collection_dir = root)
  on.exit(options(midi_symmetry.test_collection_dir = NULL), add = TRUE)

  reference <- comparison_view(
    reference_comparison_frame(analysis$songs),
    "pitch_transpositional_symmetry",
    "Rock",
    "Pop",
    "",
    character()
  )
  expect_equal(reference$stats$n_a, 264L)
  expect_equal(reference$stats$n_b, 227L)

  testServer(server, {
    session$setInputs(
      data_source = "builtin",
      timeline_id = "preservation_aaaa",
      cmp_open = 0L,
      cmp_dataset = "reference",
      cmp_measurement = "pitch_transpositional_symmetry",
      cmp_group_a = "Rock",
      cmp_group_b = "Pop",
      cmp_query = ""
    )
    session$flushReact()
    corpus <- collection_api$current_view()
    expect_true(corpus$ok)
    expect_identical(corpus$stats, reference$stats)
    summary_html <- paste(as.character(output$cmp_summary), collapse = "\n")
    expect_match(summary_html, "reference corpus", fixed = TRUE)
    expect_match(summary_html, "Usable observations in Rock: 264", fixed = TRUE)
    expect_match(summary_html, "Usable observations in Pop: 227", fixed = TRUE)

    session$setInputs(cmp_inspect = corpus$records$item_id[[1]])
    session$flushReact()
    expect_identical(collection_api$current_view()$stats, reference$stats)
    expect_equal(nrow(collection_api$current_view()$side), 1L)

    session$setInputs(
      cmp_dataset = "collection",
      cmp_measurement = "pitch_transpositional_symmetry",
      cmp_group_a = "Takes",
      cmp_group_b = "Alts",
      cmp_query = "",
      cmp_inspect = "take_a"
    )
    session$flushReact()
    session$flushReact()
    collected <- collection_api$current_view()
    expect_true(collected$ok)
    expect_equal(collected$stats$n_a, 2L)
    expect_equal(collected$stats$n_b, 1L)
    expect_equal(collected$stats$median_a, 0.4)
    expect_false(identical(collected$stats, reference$stats))
    collected_html <- paste(as.character(output$cmp_summary), collapse = "\n")
    expect_match(collected_html, "imported collection", fixed = TRUE)
    expect_match(collected_html, "Usable observations in Takes: 2", fixed = TRUE)
    expect_identical(collected$download, collected$records)

    session$setInputs(cmp_open = 1L, data_source = "collection")
    session$flushReact()
    session$flushReact()
    expect_true(isTRUE(collection_api$using_item()))
    expect_equal(as.character(states_sel()$song_id[[1]]), "take_a")
    expect_equal(nrow(states_sel()), 8L)
    context <- paste(as.character(output$module1_upload_context), collapse = "\n")
    expect_match(context, "Newly processed analysis", fixed = TRUE)
    expect_identical(collection_api$current_view()$stats, collected$stats)

    session$setInputs(data_source = "builtin", timeline_id = "preservation_aaaa")
    session$flushReact()
    expect_equal(as.character(states_sel()$song_id[[1]]), "preservation_aaaa")
  })
})

test_that("side-by-side and analysis downloads stay closed until a selection exists", {
  html <- paste(as.character(collection_comparison_ui(analysis)), collapse = "\n")
  viewer <- paste(as.character(combined_viewer_ui()), collapse = "\n")
  expect_match(viewer, "viewer_export", fixed = TRUE)
  expect_match(viewer, "not stored for this piece", fixed = TRUE)
  expect_match(html, "Open occupation", fixed = TRUE)
  expect_match(viewer, "structural measurements", fixed = TRUE)
  empty <- side_export_ready(list(ok = TRUE, side = tibble::tibble()))
  expect_false(empty$ok)
  expect_false(bundle_export_ready(list(ok = TRUE, side = tibble::tibble(bundle_dir = NA_character_)))$ok)

  testServer(server, {
    session$setInputs(
      data_source = "builtin",
      cmp_dataset = "reference",
      cmp_measurement = "pitch_transpositional_symmetry",
      cmp_group_a = "Rock",
      cmp_group_b = "Pop",
      cmp_query = "",
      cmp_inspect = character()
    )
    session$flushReact()
    session$flushReact()
    expect_identical(output$cmp_side_ready, "FALSE")
    expect_identical(output$cmp_bundle_ready, "FALSE")
    expect_error(output$cmp_dl_side, class = "shiny.silent.error")
    expect_error(output$cmp_dl_bundles, class = "shiny.silent.error")
  })
})

test_that("validate is shiny's and the comparison table survives a jsonlite mask", {
  expect_false("package:jsonlite" %in% search())
  expect_identical(validate, shiny::validate)
  expect_identical(need, shiny::need)

  library(jsonlite)
  on.exit(detach("package:jsonlite"), add = TRUE)
  expect_false(identical(validate, shiny::validate))

  testServer(server, {
    session$setInputs(
      data_source = "builtin",
      timeline_id = "preservation_aaaa",
      cmp_dataset = "reference",
      cmp_measurement = "pitch_transpositional_symmetry",
      cmp_group_a = "Rock",
      cmp_group_b = "Pop",
      cmp_query = "",
      cmp_open = 0L
    )
    session$flushReact()
    session$flushReact()
    tbl <- try(output$cmp_table, silent = TRUE)
    expect_false(inherits(tbl, "try-error"))
    expect_false(grepl("is.character(txt)", conditionMessage(attr(tbl, "condition") %||% simpleError("")), fixed = TRUE))

    measurements <- output$cmp_dl_measurements
    expect_true(file.exists(measurements))
    measured <- readr::read_csv(measurements, show_col_types = FALSE)
    expect_gt(nrow(measured), 0)
    expect_true(all(c("Rock", "Pop") %in% measured$group_label))

    session$setInputs(cmp_inspect = collection_api$current_view()$records$item_id[[1]])
    session$flushReact()
    side_file <- output$cmp_dl_side
    expect_true(file.exists(side_file))
    side <- readr::read_csv(side_file, show_col_types = FALSE)
    expect_equal(nrow(side), 1L)
  })
})

test_that("an unopened collection halts Modules 1 and 2, and a ready item downloads", {
  root <- file.path(tempdir(), "validate-collection-waiting")
  unlink(root, recursive = TRUE)
  build_prepared_collection(root)
  options(midi_symmetry.test_collection_dir = root)
  on.exit(options(midi_symmetry.test_collection_dir = NULL), add = TRUE)

  testServer(server, {
    session$setInputs(
      data_source = "collection",
      timeline_id = "preservation_aaaa",
      cmp_dataset = "collection",
      cmp_measurement = "pitch_transpositional_symmetry",
      cmp_group_a = "Takes",
      cmp_group_b = "Alts",
      cmp_query = "",
      cmp_open = 0L
    )
    session$flushReact()
    session$flushReact()
    expect_false(isTRUE(collection_api$using_item()))
    expect_error(
      states_sel(),
      "Open one ready item from Song list & import.",
      class = "shiny.silent.error"
    )
    expect_error(
      trans_sel(),
      "Open one ready item from Song list & import.",
      class = "shiny.silent.error"
    )

    session$setInputs(cmp_inspect = "take_a")
    session$flushReact()
    bundle <- output$cmp_dl_bundles
    expect_true(file.exists(bundle))
    listed <- utils::unzip(bundle, list = TRUE)
    expect_true(any(grepl("song.csv$", listed$Name)))
    expect_true(any(grepl("states.csv$", listed$Name)))
    expect_true(any(grepl("transitions.csv$", listed$Name)))
  })
})

test_that("a saved collection ZIP imports in a fresh session with the same ids and groups", {
  root <- file.path(tempdir(), "subset-export-source")
  unlink(root, recursive = TRUE)
  build_prepared_collection(root)
  options(midi_symmetry.test_collection_dir = root)
  on.exit(options(midi_symmetry.test_collection_dir = NULL), add = TRUE)

  zip_path <- NULL
  testServer(server, {
    session$setInputs(
      data_source = "collection",
      cmp_dataset = "collection",
      cmp_preset = "distribution",
      cmp_measurement = "pitch_transpositional_symmetry",
      cmp_group_a = "Takes",
      cmp_group_b = "Alts",
      cmp_query = ""
    )
    session$flushReact()
    session$flushReact()
    ids <- collection_api$inspect_choices()
    expect_true(all(c("take_a", "take_b", "alt_c") %in% ids))
    session$setInputs(cmp_inspect = c("take_a", "alt_c"))
    session$flushReact()
    stable <- file.path(tempdir(), "saved-subset-keep.zip")
    file.copy(output$cmp_export, stable, overwrite = TRUE)
    zip_path <<- stable
  })
  expect_true(file.exists(zip_path))
  listed <- utils::unzip(zip_path, list = TRUE)$Name
  expect_true("question.csv" %in% listed)
  expect_true("collection_manifest.json" %in% listed)

  options(midi_symmetry.test_collection_dir = NULL)
  info <- file.info(zip_path)
  testServer(server, {
    session$setInputs(
      collection_zip = data.frame(
        name = "saved-subset.zip",
        size = info$size,
        type = "application/zip",
        datapath = zip_path,
        stringsAsFactors = FALSE
      ),
      data_source = "collection",
      cmp_dataset = "collection"
    )
    session$flushReact()
    session$setInputs(
      collection_zip = data.frame(
        name = "saved-subset.zip",
        size = info$size,
        type = "application/zip",
        datapath = zip_path,
        stringsAsFactors = FALSE
      )
    )
    session$flushReact()
    report <- collection_api$collection_state$report
    expect_true(isTRUE(report$ok))
    ready <- Filter(function(item) isTRUE(item$ready), report$items)
    got <- vapply(ready, function(item) item$item_id, character(1))
    groups <- vapply(ready, function(item) item$group, character(1))
    expect_equal(sort(got), c("alt_c", "take_a"))
    names(groups) <- got
    expect_equal(unname(groups[c("take_a", "alt_c")]), c("Takes", "Alts"))
  })
})

zip_file_input <- function(path) {
  info <- file.info(path)
  data.frame(
    name = basename(path),
    size = info$size,
    type = "application/zip",
    datapath = path,
    stringsAsFactors = FALSE
  )
}

ready_id_group <- function(report) {
  ready <- Filter(function(item) isTRUE(item$ready), report$items)
  ids <- vapply(ready, function(item) as.character(item$item_id), character(1))
  groups <- vapply(ready, function(item) as.character(item$group), character(1))
  names(groups) <- ids
  list(ids = ids, groups = groups)
}

test_that("grouped and ungrouped ZIPs import, an invalid ZIP stays readable, and an export reimports", {
  grouped <- file.path(shiny_dir, "data", "collections", "grouped-demo.zip")
  ungrouped <- file.path(shiny_dir, "data", "collections", "ungrouped-demo.zip")
  invalid <- file.path(shiny_dir, "..", "examples", "collections", "invalid-import.zip")
  skip_if(!file.exists(grouped) || !file.exists(ungrouped) || !file.exists(invalid), "demo ZIPs are outside this checkout")
  grouped <- normalizePath(grouped, mustWork = TRUE)
  ungrouped <- normalizePath(ungrouped, mustWork = TRUE)
  invalid <- normalizePath(invalid, mustWork = TRUE)

  import_zip <- function(path) {
    report <- NULL
    status <- NULL
    first <- zip_file_input(path)
    second <- first
    second$name <- paste0("again-", first$name)
    testServer(server, {
      session$flushReact()
      session$setInputs(collection_zip = first, data_source = "collection", cmp_dataset = "collection")
      session$flushReact()
      session$setInputs(collection_zip = second)
      session$flushReact()
      session$flushReact()
      report <<- collection_api$collection_state$report
      status <<- paste(as.character(output$collection_import_status), collapse = "\n")
    })
    list(report = report, status = status)
  }

  grouped_in <- import_zip(grouped)
  grouped_ready <- ready_id_group(grouped_in$report)
  expect_true(any(grepl("^sample-", grouped_ready$ids)))
  expect_true(any(grepl("^maestro-", grouped_ready$ids)))
  expect_true("Example" %in% unname(grouped_ready$groups))
  expect_true("Piano" %in% unname(grouped_ready$groups))
  expect_false(any(grepl("^not-midi", grouped_ready$ids)))

  ungrouped_in <- import_zip(ungrouped)
  ungrouped_ready <- ready_id_group(ungrouped_in$report)
  expect_true(length(ungrouped_ready$ids) >= 1L)
  expect_false(any(ungrouped_ready$groups %in% c("Example", "Piano"), na.rm = TRUE))

  invalid_in <- import_zip(invalid)
  expect_false(isTRUE(invalid_in$report$ok))
  expect_match(invalid_in$status, "must not contain", fixed = TRUE)
  expect_false(grepl("Error in", invalid_in$status, fixed = TRUE))

  exported <- NULL
  testServer(server, {
    session$setInputs(saved_analysis = grouped, data_source = "collection", cmp_dataset = "collection", cmp_query = "")
    session$flushReact()
    session$setInputs(saved_analysis = grouped)
    session$flushReact()
    session$flushReact()
    ids <- collection_api$inspect_choices()
    session$setInputs(cmp_inspect = ids)
    session$flushReact()
    stable <- file.path(tempdir(), "grouped-export-keep.zip")
    file.copy(output$cmp_export, stable, overwrite = TRUE)
    exported <<- stable
  })
  expect_true(file.exists(exported))
  again <- import_zip(exported)
  again_ready <- ready_id_group(again$report)
  expect_equal(sort(again_ready$ids), sort(grouped_ready$ids))
  expect_equal(again_ready$groups[sort(names(again_ready$groups))], grouped_ready$groups[sort(names(grouped_ready$groups))])
})
