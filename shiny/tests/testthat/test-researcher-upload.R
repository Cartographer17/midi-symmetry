# Researcher-use upload. These tests do not rescore and do not write into
# analysis/ or shiny/data/.

fixture_dir <- file.path(tempdir(), "researcher-upload-fixture")
unlink(fixture_dir, recursive = TRUE)
dir.create(fixture_dir, recursive = TRUE, showWarnings = FALSE)

fixture_states <- tibble::tibble(
  song_id = "demo_upload",
  window_index = 0:7,
  start_time = seq(0, 7),
  end_time = seq(1, 8),
  n_notes = 4L,
  n_pitched = 4L,
  S_rotation = 0.8,
  S_reflection = 0.2,
  S_repetition = 0.1,
  S_transposition = 0.3,
  S_inversion = 0.4,
  occupy_actives = "rotation",
  transform_actives = "transposition",
  active_groups = "rotation,transposition",
  dominant_g = "transposition",
  n_active = 2L,
  ambiguous = FALSE,
  competitor_g = "",
  rotation_offset = 0L,
  reflection_axis = 0L,
  source_transposition = "chroma",
  transposition_k = 3L,
  transposition_confidence = 0.9,
  source_inversion = "chroma",
  inversion_axis = 11L,
  inversion_confidence = 0.2,
  transposition_activation_source = "melody",
  transposition_activation_fit = 0.5,
  inversion_activation_source = "none",
  inversion_activation_fit = NA_real_,
  rotation_support_eligible = TRUE,
  rotation_support_reason = "eligible",
  reflection_support_eligible = TRUE,
  reflection_support_reason = "eligible",
  repetition_support_eligible = FALSE,
  repetition_support_reason = "ineligible",
  transposition_support_eligible = TRUE,
  transposition_support_reason = "eligible:melody",
  inversion_support_eligible = FALSE,
  inversion_support_reason = "ineligible"
)
fixture_transitions <- tibble::tibble(
  song_id = "demo_upload",
  window_index = 0:7,
  occupy_observed = c(TRUE, rep(TRUE, 7)),
  occupy_establishment_change = c("initial", rep("remains_established", 7)),
  occupy_membership_change = c("initial", rep("none", 7)),
  occupy_prior_groups = c("", rep("rotation", 7)),
  occupy_current_groups = "rotation",
  occupy_kept_groups = c("", rep("rotation", 7)),
  occupy_lost_groups = "",
  occupy_gained_groups = c("rotation", rep("", 7)),
  occupy_rotation_score_delta = c(NA, rep(0, 7)),
  occupy_reflection_score_delta = c(NA, rep(0, 7)),
  continuation_observed = c(FALSE, rep(TRUE, 7)),
  continuation_establishment_change = c("unobserved", rep("remains_established", 7)),
  continuation_membership_change = c("unobserved", rep("partial_reconfiguration", 7)),
  continuation_prior_groups = c("", rep("repetition", 7)),
  continuation_current_groups = c("", rep("transposition", 7)),
  continuation_kept_groups = "",
  continuation_lost_groups = c("", rep("repetition", 7)),
  continuation_gained_groups = c("", rep("transposition", 7)),
  continuation_repetition_score_delta = c(NA, rep(-0.1, 7)),
  continuation_transposition_score_delta = c(NA, rep(0.2, 7)),
  continuation_inversion_score_delta = c(NA, rep(0, 7)),
  transition_type = c("unestablished", rep("transform", 7)),
  from_g = c("none", rep("repetition", 7)),
  to_g = c("none", rep("transposition", 7)),
  prior_actives = "",
  current_actives = "rotation,transposition",
  material_recovered = FALSE,
  temporary_break = FALSE,
  regime_change = FALSE,
  break_duration = NA_real_
)
fixture_song <- tibble::tibble(
  song_id = "demo_upload",
  title = "demo.mid",
  n_notes = 32,
  n_pitched = 30,
  n_drum = 2,
  beats_per_bar = 4,
  tempo_bpm = 120,
  duration_beats = 32,
  duration_seconds = 16,
  R_s = 0.5,
  P_s = 0.4,
  R_b = 0.5,
  P_b = 0.6,
  rhythmic_rotational_symmetry = 0.91,
  pitch_transpositional_symmetry = 0.22
)
readr::write_csv(fixture_song, file.path(fixture_dir, "song.csv"))
readr::write_csv(fixture_states, file.path(fixture_dir, "states.csv"))
readr::write_csv(fixture_transitions, file.path(fixture_dir, "transitions.csv"))
jsonlite::write_json(
  list(
    status = "ok",
    input_filename = "demo.mid",
    song_id = "demo_upload",
    n_windows = 8,
    beats_per_bar = 4,
    n_notes = 32,
    n_pitched = 30,
    thresholds_note = "Thresholds are the current documented defaults and were not fitted to this file."
  ),
  file.path(fixture_dir, "manifest.json"),
  auto_unbox = TRUE
)

test_that("uploaded result loader reads song, states, and transitions", {
  bundle <- load_researcher_bundle(fixture_dir)
  expect_true(isTRUE(bundle$ok))
  expect_equal(nrow(bundle$song), 1)
  expect_equal(nrow(bundle$states), 8)
  expect_equal(nrow(bundle$transitions), 8)
  expect_equal(bundle$song_id, "demo_upload")
  expect_equal(bundle$display_name, "demo.mid")
  expect_equal(bundle$song$n_notes[[1]], 32)
  expect_equal(bundle$song$beats_per_bar[[1]], 4)
  expect_equal(bundle$states$window_index, 0:7)
  expect_true(all(STEP11_FIELDS %in% names(bundle$transitions)))
  expect_true("transition_type" %in% names(bundle$transitions))
  expect_equal(bundle$manifest$n_windows, 8)
})

test_that("download tables equal the session-derived tables", {
  bundle <- load_researcher_bundle(fixture_dir)
  tables <- researcher_download_tables(bundle)
  expect_equal(tables$song, bundle$song)
  expect_equal(tables$states, bundle$states)
  expect_equal(tables$transitions, bundle$transitions)

  dest <- tempfile(fileext = ".csv")
  copy_derived_table(fixture_dir, "states.csv", dest)
  expect_identical(readLines(dest), readLines(file.path(fixture_dir, "states.csv")))

  zip_path <- tempfile(fileext = ".zip")
  write_researcher_zip(fixture_dir, zip_path)
  packed <- unzip(zip_path, list = TRUE)$Name
  expect_true(all(c(
    "song.csv", "states.csv", "transitions.csv", "manifest.json"
  ) %in% packed))
})

test_that("selected window and Step 11 fields work on uploaded states", {
  bundle <- load_researcher_bundle(fixture_dir)
  wins <- window_choice_values(bundle$states$window_index)
  expect_equal(wins[[1]], "0")
  row <- bundle$states[bundle$states$window_index == 3, ]
  detail <- module1_window_detail(row)
  expect_true(all(c(
    "S_rotation", "S_reflection", "S_repetition", "S_transposition", "S_inversion",
    "occupy_actives", "transform_actives", "dominant_g", "ambiguous"
  ) %in% detail$field))
  expect_match(
    detail$reading[detail$field == "transposition_k"],
    "not the active supported parameter",
    fixed = TRUE
  )

  step <- step11_table_frame(bundle$transitions, bundle$states)
  expect_true(all(STEP11_FIELDS %in% names(step)))
  expect_true(all(c("occupy_actives", "transform_actives") %in% names(step)))
  expect_false("transition_type" %in% names(step))
  expect_equal(step$continuation_membership_change[step$window_index == 3], "partial_reconfiguration")
  legacy <- legacy_transition_table(bundle$transitions)
  expect_true("transition_type" %in% names(legacy))
  expect_false("occupy_membership_change" %in% names(legacy))
})

test_that("Module 3 overlay is separate from corpus N, r, and rho", {
  songs <- analysis$songs
  x <- "rhythmic_rotational_symmetry"
  y <- "pitch_transpositional_symmetry"
  base <- structural_association(songs, x, y)
  expect_equal(base$n, 2481)

  upload <- fixture_song
  upload$rhythmic_rotational_symmetry <- 999
  upload$pitch_transpositional_symmetry <- -999
  ov <- uploaded_overlay_point(upload, x, y, upload_point_label("demo.mid"))
  expect_false(is.null(ov))
  expect_equal(ov$x, 999)
  expect_equal(ov$label, "Uploaded MIDI: demo.mid")
  expect_null(uploaded_overlay_point(upload, "not_a_column", y, "Uploaded MIDI"))
  missing <- upload
  missing$pitch_transpositional_symmetry <- NA_real_
  expect_null(uploaded_overlay_point(missing, x, y, "Uploaded MIDI"))

  again <- corpus_association_ignoring_overlay(songs, upload, x, y)
  expect_equal(again$n, base$n)
  expect_equal(again$pearson, base$pearson)
  expect_equal(again$spearman, base$spearman)
})

test_that("invalid upload messages are useful and do not include a traceback", {
  expect_match(validate_midi_upload(tempfile(), "notes.txt"), "one \\.mid or \\.midi file")
  expect_match(validate_midi_upload(NULL, NULL), "one \\.mid or \\.midi file")
  missing <- tempfile()
  expect_match(validate_midi_upload(missing, "gone.mid"), "not available")

  msg <- friendly_python_error(c(
    "Traceback (most recent call last):",
    "  File \"state_export.py\", line 10, in <module>",
    "error: This MIDI does not have enough notes for local state analysis (at least 2 notes are required)."
  ))
  expect_false(grepl("Traceback", msg, fixed = TRUE))
  expect_match(msg, "enough notes", fixed = TRUE)

  bad_dir <- tempfile("bad-manifest-")
  dir.create(bad_dir)
  jsonlite::write_json(
    list(status = "error", message = "Could not parse this file as MIDI."),
    file.path(bad_dir, "manifest.json"),
    auto_unbox = TRUE
  )
  failed <- load_researcher_bundle(bad_dir)
  expect_false(isTRUE(failed$ok))
  expect_match(failed$message, "Could not parse", fixed = TRUE)
  expect_null(researcher_download_tables(failed))
})

test_that("the upload command is system2 with separate arguments", {
  src <- paste(deparse(run_state_export), collapse = "\n")
  expect_match(src, "system2\\(")
  expect_false(grepl("system(", src, fixed = TRUE))
  expect_false(grepl("shell(", src, fixed = TRUE))
  expect_match(src, "state-export", fixed = TRUE)
  cmd <- midi_symmetry_command()
  expect_false(is.null(cmd$cmd))
})

test_that("source switch preserves built-in examples and serves uploaded windows", {
  n_before <- nrow(analysis$validation$states)
  ids_before <- sort(unique(as.character(analysis$validation$states$song_id)))
  options(midi_symmetry.test_upload_dir = fixture_dir)
  on.exit(options(midi_symmetry.test_upload_dir = NULL), add = TRUE)

  testServer(server, {
    session$setInputs(data_source = "builtin", timeline_id = "preservation_aaaa")
    session$flushReact()
    expect_false(isTRUE(using_upload()))
    expect_equal(as.character(states_sel()$song_id[[1]]), "preservation_aaaa")
    expect_equal(selected_window_index(), 0L)

    session$setInputs(data_source = "upload")
    session$flushReact()
    session$flushReact()
    expect_true(isTRUE(using_upload()))
    expect_equal(as.character(states_sel()$song_id[[1]]), "demo_upload")
    expect_equal(selected_window_index(), 0L)

    session$setInputs(window_index = "3")
    session$flushReact()
    expect_equal(selected_window_index(), 3L)
    expect_equal(as.integer(window_state()$window_index[[1]]), 3L)
    session$setInputs(window_index_t = "5")
    session$flushReact()
    expect_equal(selected_window_index(), 5L)
    expect_equal(as.integer(window_state()$window_index[[1]]), 5L)
    step <- step11_table_frame(trans_sel(), active_states())
    expect_true("occupy_establishment_change" %in% names(step))
    expect_equal(
      step$continuation_membership_change[step$window_index == 3],
      "partial_reconfiguration"
    )
    expect_false("transition_type" %in% names(step))
    legacy <- legacy_transition_table(trans_sel())
    expect_equal(legacy$transition_type[legacy$window_index == 3], "transform")

    session$setInputs(
      struct_x = "rhythmic_rotational_symmetry",
      struct_y = "pitch_transpositional_symmetry"
    )
    session$flushReact()
    base <- structural_association(
      analysis$songs,
      "rhythmic_rotational_symmetry",
      "pitch_transpositional_symmetry"
    )
    expect_equal(structural_stats()$n, base$n)
    expect_equal(structural_stats()$pearson, base$pearson)
    expect_equal(structural_stats()$spearman, base$spearman)
    ov <- uploaded_overlay_point(
      upload_state$song,
      "rhythmic_rotational_symmetry",
      "pitch_transpositional_symmetry",
      upload_point_label(upload_state$display_name)
    )
    expect_equal(ov$x, 0.91)
    expect_equal(ov$y, 0.22)
    tables <- researcher_download_tables(list(
      ok = TRUE,
      song = upload_state$song,
      states = upload_state$states,
      transitions = upload_state$transitions
    ))
    expect_equal(tables$states$window_index, upload_state$states$window_index)

    session$setInputs(data_source = "builtin", timeline_id = "rotation_to_reflection")
    session$flushReact()
    expect_false(isTRUE(using_upload()))
    expect_equal(as.character(states_sel()$song_id[[1]]), "rotation_to_reflection")
    expect_equal(selected_window_index(), 0L)
    expect_equal(nrow(analysis$validation$states), n_before)
  })

  expect_equal(sort(unique(as.character(analysis$validation$states$song_id))), ids_before)
  expect_equal(nrow(analysis$validation$states), n_before)
})

test_that("a failed upload leaves the session usable", {
  bad_dir <- tempfile("bad-upload-")
  dir.create(bad_dir)
  jsonlite::write_json(
    list(status = "error", message = "Could not parse this file as MIDI."),
    file.path(bad_dir, "manifest.json"),
    auto_unbox = TRUE
  )
  options(midi_symmetry.test_upload_dir = bad_dir)
  on.exit(options(midi_symmetry.test_upload_dir = NULL), add = TRUE)
  testServer(server, {
    session$setInputs(data_source = "upload")
    session$flushReact()
    session$flushReact()
    expect_false(isTRUE(using_upload()))
    expect_match(upload_state$message, "Could not parse", fixed = TRUE)
    session$setInputs(data_source = "builtin", timeline_id = "preservation_aaaa")
    session$flushReact()
    expect_equal(as.character(states_sel()$song_id[[1]]), "preservation_aaaa")
    expect_true(!is.null(output$state_s_plot))
  })
})

test_that("privacy note and limitations are visible in the upload UI", {
  html <- paste(as.character(researcher_source_ui()), collapse = "\n")
  expect_match(html, "Built-in examples", fixed = TRUE)
  expect_match(html, "Uploaded MIDI", fixed = TRUE)
  expect_match(html, "midi_file", fixed = TRUE)
  expect_match(html, "type=\"file\"", fixed = TRUE)
  expect_match(html, researcher_privacy_note(), fixed = TRUE)
  expect_match(html, "one uploaded MIDI at a time", ignore.case = TRUE)
  expect_match(html, "8 equal-time windows", fixed = TRUE)
  expect_match(html, "beats_per_bar", fixed = TRUE)
  expect_match(html, "No listener or perceptual validation", fixed = TRUE)
  expect_match(html, "ACTIVE_MIN", fixed = TRUE)
  expect_match(html, "Taste Profile", fixed = TRUE)
  expect_match(html, "not a normative population", fixed = TRUE)
  expect_match(html, "Batch MIDI upload is future work", fixed = TRUE)
  expect_match(html, "verified locally", fixed = TRUE)
  state_html <- paste(as.character(state_tab_ui(analysis)), collapse = "\n")
  expect_match(state_html, "module1_upload_context", fixed = TRUE)
  struct_html <- paste(as.character(structural_tab_ui(analysis)), collapse = "\n")
  expect_match(struct_html, "uploaded_song_summary", fixed = TRUE)
  expect_match(struct_html, "Algebraic identities", fixed = TRUE)
  expect_match(struct_html, "struct_identity_warning", fixed = TRUE)
})

test_that("the local CLI export loads when midi-symmetry is installed", {
  bin <- Sys.which("midi-symmetry")
  skip_if(!nzchar(bin), "midi-symmetry is not on PATH")
  sample <- normalizePath(file.path(shiny_dir, "..", "samples", "symmetric.mid"), mustWork = TRUE)
  out <- tempfile("cli-export-")
  dir.create(out)
  result <- run_state_export(sample, out, "symmetric", "symmetric.mid")
  expect_true(isTRUE(result$ok))
  expect_false(grepl("Traceback", result$message %||% ""))
  expect_equal(nrow(result$bundle$states), 8)
  expect_equal(nrow(result$bundle$transitions), 8)
  expect_equal(nrow(result$bundle$song), 1)
  expect_true("pitch_transpositional_symmetry" %in% names(result$bundle$song))
  expect_true("S_transposition" %in% names(result$bundle$states))
  expect_false("S_transposition" %in% names(result$bundle$song))
  tables <- researcher_download_tables(result$bundle)
  expect_equal(tables$song, result$bundle$song)
  bad <- tempfile(fileext = ".mid")
  writeBin(charToRaw("not a midi file"), bad)
  bad_out <- tempfile("cli-bad-")
  dir.create(bad_out)
  failed <- run_state_export(bad, bad_out, "bad", "corrupt.mid")
  expect_false(isTRUE(failed$ok))
  expect_false(grepl("Traceback", failed$message, fixed = TRUE))
  expect_match(failed$message, "MIDI")
})
