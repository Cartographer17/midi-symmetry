test_that("a bundled interpreter can recover an execute mode stripped by packaging", {
  skip_on_os("windows")
  engine <- tempfile("test-midi-engine-")
  dir.create(file.path(engine, "bin"), recursive = TRUE)
  on.exit(unlink(engine, recursive = TRUE), add = TRUE)
  executable <- file.path(engine, "bin", "python3.12")
  writeLines(c("#!/bin/sh", "exit 0"), executable)
  Sys.chmod(executable, mode = "0600", use_umask = FALSE)

  expect_message(spec <- bundled_midi_command(engine), "worker-private copy", fixed = TRUE)
  expect_true(spec$verified)
  expect_equal(file.access(spec$cmd, mode = 1L)[[1]], 0L)
  expect_equal(file.access(executable, mode = 1L)[[1]], -1L)
  unlink(dirname(dirname(dirname(spec$cmd))), recursive = TRUE)
})

test_that("valid MIDI files are retained separately from upload failures", {
  skip_if_not(midi_symmetry_can_export(), "The state-export CLI is unavailable")
  withr::local_options(list(midi_symmetry.on_shinyapps = TRUE))
  symmetric <- normalizePath(file.path(shiny_dir, "..", "samples", "symmetric.mid"), mustWork = TRUE)
  asymmetric <- normalizePath(file.path(shiny_dir, "..", "samples", "asymmetric.mid"), mustWork = TRUE)
  corrupt <- tempfile(fileext = ".mid")
  writeBin(charToRaw("not MIDI"), corrupt)
  on.exit(unlink(corrupt), add = TRUE)

  # Two note events on the MIDI tick grid, with no tempo or meter metadata.
  assumed <- tempfile(fileext = ".midi")
  hex <- paste(
    "4d 54 68 64 00 00 00 06 00 00 00 01 01 e0",
    "4d 54 72 6b 00 00 00 16",
    "00 90 3c 40 83 60 80 3c 40 00 90 40 40 83 60 80 40 40 00 ff 2f 00"
  )
  writeBin(as.raw(strtoi(strsplit(hex, " ")[[1]], base = 16L)), assumed)
  on.exit(unlink(assumed), add = TRUE)

  upload_server <- function(input, output, session) {
    upload <- register_researcher_upload(input, output, session)
  }
  checked <- new.env()
  testServer(upload_server, {
    session$setInputs(data_source = "upload")
    expect_true(output$on_shinyapps)
    expect_true(output$midi_upload_available)
    expect_equal(nrow(upload$catalog()), 0L)

    session$setInputs(midi_file = data.frame(
      name = c("same name.mid", "corrupt.mid", "same name.mid"),
      datapath = c(symmetric, corrupt, asymmetric)
    ))
    rows <- upload$catalog()
    expect_equal(rows$display_name, rep("same name.mid", 2L))
    expect_equal(n_distinct(rows$item_id), 2L)
    expect_equal(rows$midi_md5, unname(tools::md5sum(c(symmetric, asymmetric))))
    expect_equal(rows$timing_source, rep("supplied", 2L))
    expect_equal(upload$latest_id(), rows$item_id[[2]])
    expect_match(as.character(output$upload_status$html), "corrupt.mid: Could not parse")
    expect_null(upload$piece("upload-2"))

    first <- upload$piece(rows$item_id[[1]])
    expect_equal(nrow(first$states), 8L)
    expect_equal(nrow(first$transitions), 8L)
    expect_equal(first$states$S_reflection, rep(1, 8L))
    checked$session_dir <- dirname(dirname(first$dir))
    expect_true(file.exists(first$midi_path))
    expect_equal(unname(tools::md5sum(first$midi_path)), rows$midi_md5[[1]])

    session$setInputs(backup_piece = rows$item_id[[1]])
    exported <- readr::read_csv(output$dl_states, show_col_types = FALSE)
    expect_equal(unique(exported$song_id), first$song_id)
    expect_equal(exported$S_reflection, rep(1, 8L))

    session$setInputs(backup_window_count = 1, backup_rerun_midi = 1)
    expect_match(as.character(output$upload_status$html), "whole number from 2 to 128")
    expect_equal(upload$piece(first$song_id)$dir, first$dir)

    session$setInputs(backup_window_count = 16, backup_rhythm_bins = "48", backup_active_min = 0.85,
      backup_melodic_min = 0.65, backup_rerun_midi = 2)
    updated <- upload$piece(first$song_id)
    expect_equal(nrow(updated$states), 16L)
    expect_equal(nrow(updated$transitions), 16L)
    expect_equal(updated$manifest$rhythm_bins, 48L)
    expect_equal(updated$manifest$thresholds$ACTIVE_MIN, 0.85)
    expect_equal(updated$manifest$thresholds$MELODIC_CONFIDENCE_MIN, 0.65)
    expect_match(as.character(output$upload_status$html), "Updated the analysis")
    expect_false(dir.exists(first$dir))
    expect_true(file.exists(first$midi_path))
    expect_equal(nrow(upload$catalog()), 2L)

    session$setInputs(midi_file = data.frame(name = "--new.MIDI", datapath = assumed))
    expect_equal(nrow(upload$catalog()), 3L)
    expect_equal(upload$piece(upload$latest_id())$display_name, "--new.MIDI")
    expect_equal(upload$piece(upload$latest_id())$manifest$timing_source, "assumed-default")
    expect_equal(upload$piece(rows$item_id[[1]])$states, updated$states)

    session$setInputs(midi_file = data.frame(name = "failed-again.mid", datapath = corrupt))
    expect_equal(nrow(upload$catalog()), 3L)
    expect_match(as.character(output$upload_status$html), "failed-again.mid: Could not parse")
    expect_false(dir.exists(file.path(checked$session_dir, "upload-5")))
  })
  expect_false(dir.exists(checked$session_dir))

  testServer(upload_server, {
    session$setInputs(data_source = "upload")
    expect_equal(nrow(upload$catalog()), 0L)
    expect_null(upload$latest_id())
    expect_false(upload$using_upload())
  })
})

test_that("MIDI upload validates the actual server-side size", {
  oversized <- tempfile(fileext = ".mid")
  con <- file(oversized, open = "wb")
  seek(con, where = MIDI_UPLOAD_MAX_BYTES, rw = "write")
  writeBin(as.raw(0L), con)
  close(con)
  on.exit(unlink(oversized), add = TRUE)
  expect_match(validate_midi_upload(oversized, "oversized.mid"), "exceeds the 5 MB limit")
})

test_that("trying a bundled example applies the current MIDI settings", {
  skip_if_not(midi_symmetry_can_export(), "The state-export CLI is unavailable")
  withr::local_dir(shiny_dir)
  testServer(function(input, output, session) {
    upload <- register_researcher_upload(input, output, session)
  }, {
    session$setInputs(data_source = "upload", backup_window_count = 16, backup_rhythm_bins = "48",
      backup_midi_example = "asymmetric.mid")
    session$setInputs(backup_analyze_example = 1)
    bundle <- upload$piece(upload$latest_id())
    expect_true(isTRUE(bundle$ok))
    expect_equal(bundle$display_name, "asymmetric.mid")
    expect_equal(nrow(bundle$states), 16L)
    expect_equal(bundle$manifest$rhythm_bins, 48L)
    expect_true(file.exists(bundle$midi_path))
  })
})
