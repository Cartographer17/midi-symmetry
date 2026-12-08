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
  expect_match(validate_midi_upload(tempfile(), "notes.txt"), "does not process audio")
  expect_match(validate_midi_upload(NULL, NULL), "does not process audio")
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
  expect_match(src, "args = args", fixed = TRUE)
  expect_false(grepl("system(", src, fixed = TRUE))
  expect_false(grepl("shell(", src, fixed = TRUE))
  expect_false(grepl("paste(c(", src, fixed = TRUE))
  args_src <- paste(deparse(state_export_args), collapse = "\n")
  expect_match(args_src, "state-export", fixed = TRUE)
  expect_match(args_src, "shQuote", fixed = TRUE)
  expect_false(grepl("paste(", args_src, fixed = TRUE))
  cmd <- midi_symmetry_command()
  expect_false(is.null(cmd$cmd))
})

test_that("state_export_args quotes variable paths and names and leaves flags plain", {
  args <- state_export_args(
    c("-m", "midi_symmetry"),
    "/tmp/my song.mid",
    "/tmp/out dir",
    "song id",
    "My Song (final).mid"
  )
  expect_equal(args[1:3], c("-m", "midi_symmetry", "state-export"))
  expect_equal(args[[4]], shQuote("/tmp/my song.mid"))
  expect_equal(args[[5]], "--out-dir")
  expect_equal(args[[6]], shQuote("/tmp/out dir"))
  expect_equal(args[[7]], "--song-id")
  expect_equal(args[[8]], shQuote("song id"))
  expect_equal(args[[9]], "--display-name")
  expect_equal(args[[10]], shQuote("My Song (final).mid"))
  flags <- args[c(1, 2, 3, 5, 7, 9)]
  expect_false(any(grepl("^'", flags)))
})

quoted_export_case <- function(midi_path, out_dir, song_id, display_name) {
  bin <- unname(Sys.which("midi-symmetry"))
  expect_true(nzchar(bin))
  log_path <- tempfile("argv-log-")
  file.create(log_path)
  wrapper <- tempfile("ms-argv-", fileext = ".sh")
  writeLines(
    c(
      "#!/bin/sh",
      sprintf("printf '%%s\\n' \"$@\" >> %s", shQuote(log_path)),
      sprintf("exec %s \"$@\"", shQuote(bin))
    ),
    wrapper
  )
  Sys.chmod(wrapper, "0755")
  old <- Sys.getenv("MIDI_SYMMETRY_BIN", unset = NA_character_)
  Sys.setenv(MIDI_SYMMETRY_BIN = normalizePath(wrapper, mustWork = TRUE))
  on.exit({
    if (is.na(old)) Sys.unsetenv("MIDI_SYMMETRY_BIN") else Sys.setenv(MIDI_SYMMETRY_BIN = old)
  }, add = TRUE)
  dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)
  result <- run_state_export(midi_path, out_dir, song_id, display_name)
  argv <- readLines(log_path, warn = FALSE)
  list(result = result, argv = argv)
}

expect_one_argv_each <- function(argv, midi_path, out_dir, song_id, display_name) {
  expect_equal(argv[[1]], "state-export")
  expect_equal(argv[[2]], as.character(midi_path))
  expect_equal(argv[[3]], "--out-dir")
  expect_equal(argv[[4]], as.character(out_dir))
  expect_equal(argv[[5]], "--song-id")
  expect_equal(argv[[6]], as.character(song_id))
  expect_equal(argv[[7]], "--display-name")
  expect_equal(argv[[8]], as.character(display_name))
  expect_equal(length(argv), 8)
}

sample_midi_path <- function() {
  skip_if(!nzchar(Sys.which("midi-symmetry")), "midi-symmetry is not on PATH")
  path <- file.path(shiny_dir, "..", "samples", "symmetric.mid")
  skip_if(
    !file.exists(path),
    "samples/symmetric.mid is outside this app directory"
  )
  normalizePath(path)
}

test_that("ordinary filename is one state-export argument and stays in the manifest", {
  sample <- sample_midi_path()
  out <- tempfile("ordinary-export-")
  shown <- "symmetric.mid"
  launched <- quoted_export_case(sample, out, "symmetric", shown)
  expect_true(isTRUE(launched$result$ok))
  expect_one_argv_each(launched$argv, sample, out, "symmetric", shown)
  expect_equal(launched$result$bundle$manifest$input_filename, shown)
  expect_equal(launched$result$bundle$display_name, shown)
})

test_that("display name with spaces and parentheses is one argument", {
  sample <- sample_midi_path()
  spaced <- file.path(tempdir(), "upload dir")
  dir.create(spaced, recursive = TRUE, showWarnings = FALSE)
  midi_path <- file.path(spaced, "My Song (final).mid")
  expect_true(file.copy(sample, midi_path, overwrite = TRUE))
  out <- tempfile("paren-export-")
  shown <- "My Song (final).mid"
  launched <- quoted_export_case(midi_path, out, "my_song_final", shown)
  expect_true(isTRUE(launched$result$ok))
  expect_one_argv_each(launched$argv, midi_path, out, "my_song_final", shown)
  expect_equal(launched$result$bundle$manifest$input_filename, "My Song (final).mid")
  expect_equal(launched$result$bundle$display_name, "My Song (final).mid")
  expect_false(grepl("\"", launched$result$bundle$manifest$input_filename))
})

test_that("apostrophe parentheses and brackets arrive as one display name", {
  sample <- sample_midi_path()
  shown <- "My Song's (final) [take 2].mid"
  quoted <- shQuote(shown)
  skip_if(
    !grepl("'", quoted, fixed = TRUE),
    "this platform's shQuote does not use single quotes for apostrophes"
  )
  out <- tempfile("apostrophe-export-")
  launched <- quoted_export_case(sample, out, "take 2", shown)
  expect_true(isTRUE(launched$result$ok))
  expect_one_argv_each(launched$argv, sample, out, "take 2", shown)
  expect_equal(launched$result$bundle$manifest$input_filename, shown)
  expect_equal(launched$result$bundle$display_name, shown)
  expect_equal(sum(launched$argv == shown), 1)
  expect_equal(sum(launched$argv == "take 2"), 1)
})

test_that("output directory path with spaces is one argument", {
  sample <- sample_midi_path()
  out <- file.path(tempdir(), "export dir with spaces")
  shown <- "symmetric.mid"
  launched <- quoted_export_case(sample, out, "symmetric", shown)
  expect_true(isTRUE(launched$result$ok))
  expect_one_argv_each(launched$argv, sample, out, "symmetric", shown)
  expect_true(grepl(" ", launched$argv[[4]], fixed = TRUE))
  expect_equal(sum(launched$argv == launched$argv[[4]]), 1)
  expect_equal(launched$result$bundle$manifest$input_filename, shown)
  expect_true(file.exists(file.path(out, "manifest.json")))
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
  expect_match(html, "Upload assumptions and limitations", fixed = TRUE)
  expect_match(html, "<details", fixed = TRUE)
  expect_false(grepl("<details[^>]*\\bopen\\b", html))
  priv_at <- regexpr(researcher_privacy_note(), html, fixed = TRUE)
  limits_at <- regexpr("Upload assumptions and limitations", html, fixed = TRUE)
  expect_true(priv_at[[1]] > 0 && limits_at[[1]] > priv_at[[1]])
  expect_match(html, "up to 20 files and 8 MB each", fixed = TRUE)
  expect_match(html, "8 equal-time windows", fixed = TRUE)
  expect_match(html, "beats_per_bar", fixed = TRUE)
  expect_match(html, "No listener or perceptual validation", fixed = TRUE)
  expect_match(html, "ACTIVE_MIN", fixed = TRUE)
  expect_match(html, "Taste Profile", fixed = TRUE)
  expect_match(html, "not a normative population", fixed = TRUE)
  expect_match(html, "prepared collection ZIP", ignore.case = TRUE)
  expect_match(html, "Live audio transcription: off.", fixed = TRUE)
  expect_false(hosted_audio_enabled())
  expect_match(html, "Audio is not processed on the hosted app", fixed = TRUE)
  expect_true(hosted_midi_enabled())
  state_html <- paste(as.character(state_tab_ui(analysis)), collapse = "\n")
  expect_match(state_html, "module1_upload_context", fixed = TRUE)
  expect_match(state_html, "Analysis source", fixed = TRUE)
  expect_match(state_html, "Example timeline", fixed = TRUE)
  struct_html <- paste(as.character(analyzer_section_ui(analysis)), collapse = "\n")
  expect_match(struct_html, "uploaded_song_summary", fixed = TRUE)
  expect_match(struct_html, "Algebraic identities", fixed = TRUE)
  expect_match(struct_html, "struct_identity_warning", fixed = TRUE)
  trans_html <- paste(as.character(transitions_tab_ui(analysis)), collapse = "\n")
  expect_match(trans_html, "trans_step11_plot", fixed = TRUE)
  expect_match(trans_html, "trans_step11_table", fixed = TRUE)
  expect_match(trans_html, "Committed example plot", fixed = TRUE)
  expect_match(trans_html, "Synthetic STATE_CASES oracle", fixed = TRUE)
  expect_match(trans_html, "periodicity_lag vs previous-window", fixed = TRUE)
  expect_match(trans_html, "State vs generic MIDI change", fixed = TRUE)
  expect_match(trans_html, "input.data_source == &#39;builtin&#39;", fixed = TRUE)
  plot_at <- regexpr("trans_step11_plot", trans_html, fixed = TRUE)
  ref_at <- regexpr("Committed example plot", trans_html, fixed = TRUE)
  legacy_at <- regexpr("trans_table", trans_html, fixed = TRUE)
  expect_true(plot_at[[1]] > 0 && plot_at[[1]] < ref_at[[1]])
  expect_true(legacy_at[[1]] > ref_at[[1]])
  expect_equal(length(gregexpr("Committed example plot", trans_html, fixed = TRUE)[[1]]), 1)
})

test_that("the local CLI export loads when midi-symmetry is installed", {
  sample <- sample_midi_path()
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

test_that("two uploaded MIDI files stay distinct when each is opened", {
  sym <- file.path(shiny_dir, "..", "samples", "symmetric.mid")
  asym <- file.path(shiny_dir, "..", "samples", "asymmetric.mid")
  skip_if(!file.exists(sym) || !file.exists(asym), "sample MIDI files are not available")
  skip_if(is.null(midi_symmetry_command()), "the MIDI engine is not available")
  sym <- normalizePath(sym)
  asym <- normalizePath(asym)
  bad <- tempfile(fileext = ".mid")
  writeBin(charToRaw("not a midi file"), bad)
  info <- data.frame(
    name = c("symmetric.mid", "asymmetric.mid", "corrupt.mid"),
    size = c(file.info(sym)$size, file.info(asym)$size, file.info(bad)$size),
    type = "audio/midi",
    datapath = c(sym, asym, bad),
    stringsAsFactors = FALSE
  )
  score_at_zero <- function(frame) {
    wins <- suppressWarnings(as.integer(frame$window_index))
    as.numeric(frame$S_rotation[which(wins == 0L)[[1]]])
  }
  testServer(server, {
    session$flushReact()
    session$setInputs(midi_file = info)
    session$flushReact()
    session$flushReact()
    status <- paste(as.character(output$midi_batch_status), collapse = "\n")
    expect_match(status, "symmetric.mid — Ready", fixed = TRUE)
    expect_match(status, "asymmetric.mid — Ready", fixed = TRUE)
    expect_match(status, "corrupt.mid — Failed", fixed = TRUE)
    expect_false(grepl("Traceback", status, fixed = TRUE))
    session$setInputs(data_source = "collection", cmp_dataset = "collection")
    session$flushReact()
    rows <- collection_api$filtered_rows()
    expect_equal(nrow(rows), 2L)
    if ("song_hotttnesss" %in% names(rows)) {
      expect_true(all(is.na(rows$song_hotttnesss)))
    }
    if ("genre" %in% names(rows)) {
      expect_true(all(is.na(rows$genre) | !nzchar(rows$genre)))
    }
    open_one <- function(name) {
      idx <- which(rows$display_name == name)[[1]]
      session$setInputs(
        question_table_rows_selected = idx,
        question_table_row_last_clicked = idx
      )
      session$flushReact()
      session$setInputs(cmp_open_history = idx)
      session$flushReact()
      session$flushReact()
    }
    open_one("symmetric.mid")
    expect_identical(collection_api$collection_state$display_name, "symmetric.mid")
    sym_score <- score_at_zero(states_sel())
    open_one("asymmetric.mid")
    expect_identical(collection_api$collection_state$display_name, "asymmetric.mid")
    asym_score <- score_at_zero(states_sel())
    expect_equal(sym_score, 0.857142857, tolerance = 1e-6)
    expect_equal(asym_score, 0.55785124, tolerance = 1e-6)
  })
})
