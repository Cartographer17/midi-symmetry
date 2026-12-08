test_that("state export runs from the engine inside shiny/ and not from an installed copy", {
  root <- vendored_engine_dir()
  expect_false(is.null(root))
  expect_true(file.exists(file.path(root, "midi_symmetry", "state_export.py")))
  py <- engine_python()
  skip_if(is.null(py), "Python was not found")
  py_path <- engine_pythonpath(root)
  expect_true(grepl("_vendor", py_path, fixed = TRUE))
  located <- system2(
    py,
    c("-c", shQuote("import midi_symmetry, mido, os; print(os.path.realpath(midi_symmetry.__file__)); print(os.path.realpath(mido.__file__))")),
    stdout = TRUE,
    stderr = TRUE,
    env = paste0("PYTHONPATH=", shQuote(py_path))
  )
  expect_null(attr(located, "status"))
  expect_true(startsWith(normalizePath(located[[1]]), normalizePath(root)))
  expect_true(startsWith(normalizePath(located[[2]]), normalizePath(file.path(root, "_vendor"))))

  sample <- file.path(root, "midi_symmetry", "samples", "symmetric.mid")
  expect_true(file.exists(sample))
  out <- tempfile("vendored-export-")
  dir.create(out)
  result <- run_state_export(sample, out, "symmetric", "symmetric.mid")
  expect_true(isTRUE(result$ok))
  expect_equal(nrow(result$bundle$states), 8L)
  expect_equal(nrow(result$bundle$transitions), 8L)
  expect_true("S_rotation" %in% names(result$bundle$states))
  status <- check_engine_once()
  expect_true(isTRUE(status$ok))
  expect_match(status$startup_line, "^MIDI engine available: python [0-9]+[.][0-9]+, mido ", perl = TRUE)
})

test_that("a missing engine is reported and does not throw", {
  old <- engine_status$checked
  old_ok <- engine_status$ok
  old_reason <- engine_status$reason
  on.exit({
    engine_status$checked <- old
    engine_status$ok <- old_ok
    engine_status$reason <- old_reason
  }, add = TRUE)
  engine_status$checked <- TRUE
  engine_status$ok <- FALSE
  engine_status$reason <- "Python was not found."
  message <- engine_unavailable_message(engine_status$reason)
  expect_match(message, "MIDI processing unavailable on this server: Python was not found.", fixed = TRUE)
  html <- paste(as.character(researcher_source_ui()), collapse = "\n")
  expect_match(html, "engine_availability_note", fixed = TRUE)
})
