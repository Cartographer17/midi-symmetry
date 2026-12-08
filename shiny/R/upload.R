# Researcher-use upload helpers.
# These functions load tables produced by `midi-symmetry state-export`.
# They do not rescore, re-threshold, or rewrite Step 10 / Step 11 fields.
#
# Python assumption: the app runs `python3 -m midi_symmetry` (or `python` if
# `python3` is absent) with PYTHONPATH set to shiny/engine and
# shiny/engine/_vendor. The vendor folder holds mido and packaging, so the
# hosted app does not need pip. MIDI_SYMMETRY_BIN overrides the executable.

HOSTED_MIDI_ENABLED <- TRUE

hosted_midi_enabled <- function() {
  isTRUE(HOSTED_MIDI_ENABLED)
}

MIDI_UPLOAD_MAX_BYTES <- 8L * 1024L * 1024L
MIDI_UPLOAD_MAX_FILES <- 20L

running_on_shinyapps <- function() {
  if (isTRUE(getOption("midi_symmetry.on_shinyapps", FALSE))) return(TRUE)
  if (nzchar(Sys.getenv("SHINY_SERVER_VERSION", ""))) return(TRUE)
  flag <- Sys.getenv("SHINYAPPS", "")
  nzchar(flag) && !identical(tolower(flag), "false")
}

RESEARCHER_EXPORT_FILES <- c(
  "song.csv", "states.csv", "transitions.csv", "manifest.json"
)

researcher_privacy_note <- function() {
  paste(
    "The MIDI is analyzed for the current Shiny session.",
    "The app does not add it to the committed research corpus.",
    "Session-generated analysis is separate from the built-in examples."
  )
}

researcher_limitations <- function() {
  c(
    "MIDI upload accepts .mid and .midi files, up to 20 files and 8 MB each.",
    "Local analysis uses 8 equal-time windows of that item's own note span. Eight is the analyzer setting, not an optimality claim.",
    "The current parser exposes one beats_per_bar value for the performance. Changing time signatures are not modeled as a time-varying meter in this MVP.",
    "No listener or perceptual validation is implied. The 23/23 synthetic oracle is not a perceptual-validation claim.",
    "Thresholds and support cuts are fixed documented defaults (ACTIVE_MIN = 0.70). They are not fitted to the uploaded file.",
    "Upload analysis does not join MSD popularity, Taste Profile, or tagtraum metadata.",
    "The Module 3 overlay compares the uploaded structural summary with the existing corpus. It does not turn the uploaded file into a corpus member, and the corpus is not a normative population.",
    "A prepared collection ZIP imports per-item analysis. It is not a single combined song.csv.",
    "Live audio transcription is off in this app. An installed transcription package does not enable it.",
    "Each uploaded MIDI is analyzed by the same Python engine as a prepared collection. Audio is not processed on the hosted app."
  )
}

researcher_source_ui <- function() {
  bslib::card(
    class = "mb-3 researcher-source",
    bslib::card_header("Data source"),
    bslib::card_body(
      radioButtons(
        "data_source",
        NULL,
        choices = c(
          "Built-in examples" = "builtin",
          "Uploaded MIDI" = "upload",
          "Prepared collection" = "collection"
        ),
        selected = "builtin",
        inline = TRUE
      ),
      p(
        class = "upload-note mb-2",
        "Built-in examples are the committed timelines and the 2,481-row corpus. ",
        "Uploaded MIDI applies to Occupation analysis, Continuation analysis, and the song list."
      ),
      conditionalPanel(
        condition = "input.data_source == 'upload'",
        fileInput(
          "midi_file",
          "MIDI files (.mid or .midi)",
          accept = c(".mid", ".midi", "audio/midi", "audio/x-midi"),
          multiple = TRUE
        ),
        p(class = "upload-note", "Choose one or more .mid or .midi files. This app does not process audio."),
        uiOutput("engine_availability_note"),
        p(class = "upload-note", researcher_privacy_note()),
        uiOutput("upload_status"),
        uiOutput("midi_batch_status"),
        uiOutput("download_panel"),
        tags$details(
          class = "upload-limits",
          tags$summary("Upload assumptions and limitations"),
          tags$ul(lapply(researcher_limitations(), tags$li))
        )
      ),
      conditionalPanel(
        condition = "input.data_source == 'collection'",
        fileInput(
          "collection_zip",
          "Prepared collection ZIP",
          accept = c(".zip", "application/zip"),
          multiple = FALSE
        ),
        p(
          class = "upload-note",
          "The ZIP contains collection_manifest.json and one directory per item. ",
          "Live audio transcription is not available in this app."
        ),
        p(id = "hosted-audio-state", class = "upload-note", "Live audio transcription: off."),
        uiOutput("collection_import_status")
      )
    )
  )
}

safe_song_id <- function(name) {
  base <- basename(as.character(if (is.null(name) || !nzchar(name)) "upload" else name))
  stem <- sub("\\.[^.]+$", "", base)
  cleaned <- gsub("[^A-Za-z0-9._-]", "_", stem)
  cleaned <- gsub("^[._-]+|[._-]+$", "", cleaned)
  if (!nzchar(cleaned)) cleaned <- "upload"
  if (grepl("^[0-9]", cleaned)) cleaned <- paste0("s_", cleaned)
  substr(cleaned, 1, 80)
}

display_upload_name <- function(name) {
  base <- basename(as.character(if (is.null(name)) "" else name))
  base <- gsub("[\r\n]", "", base)
  if (!nzchar(base)) return("Uploaded MIDI")
  substr(base, 1, 180)
}

upload_point_label <- function(display_name) {
  name <- display_upload_name(display_name)
  if (identical(name, "Uploaded MIDI")) return(name)
  paste0("Uploaded MIDI: ", name)
}

validate_midi_upload <- function(datapath, filename) {
  ext <- tolower(tools::file_ext(if (is.null(filename) || !length(filename)) "" else filename[[1]]))
  if (!nzchar(ext) || !ext %in% c("mid", "midi")) {
    return("This app processes .mid and .midi files. It does not process audio.")
  }
  if (!is.null(datapath) && length(datapath) == 1 && file.exists(datapath[[1]])) {
    info <- file.info(datapath[[1]])
    if (is.finite(info$size) && info$size > MIDI_UPLOAD_MAX_BYTES) {
      return("This MIDI is larger than 8 MB.")
    }
  }
  if (is.null(datapath) || length(datapath) != 1 || !nzchar(as.character(datapath[[1]]))) {
    return("Choose a .mid or .midi file.")
  }
  if (!file.exists(datapath[[1]])) {
    return("The uploaded file is not available. Choose it again.")
  }
  NULL
}

python_output_lines <- function(text) {
  raw <- paste(as.character(text), collapse = "\n")
  lines <- strsplit(raw, "\n", fixed = TRUE)[[1]]
  lines <- trimws(lines)
  lines[nzchar(lines)]
}

python_exception_line <- function(text) {
  lines <- python_output_lines(text)
  if (!length(lines)) return("the engine failed to import.")
  lines[[length(lines)]]
}

friendly_python_error <- function(text) {
  python_exception_line(text)
}

vendored_engine_dir <- function() {
  here <- normalizePath(getwd(), mustWork = FALSE)
  for (step in seq_len(4)) {
    direct <- file.path(here, "engine", "midi_symmetry", "__main__.py")
    nested <- file.path(here, "shiny", "engine", "midi_symmetry", "__main__.py")
    if (file.exists(direct)) return(normalizePath(file.path(here, "engine"), mustWork = TRUE))
    if (file.exists(nested)) return(normalizePath(file.path(here, "shiny", "engine"), mustWork = TRUE))
    parent <- dirname(here)
    if (identical(parent, here)) break
    here <- parent
  }
  NULL
}

engine_python <- function() {
  py <- Sys.which("python3")
  if (!nzchar(py)) py <- Sys.which("python")
  if (!nzchar(py)) return(NULL)
  unname(py)
}

engine_pythonpath <- function(root = vendored_engine_dir()) {
  if (is.null(root) || !nzchar(root)) return(NULL)
  vendor <- file.path(root, "_vendor")
  parts <- c(root)
  if (dir.exists(vendor)) parts <- c(parts, vendor)
  paste(normalizePath(parts, mustWork = TRUE), collapse = .Platform$path.sep)
}

midi_symmetry_command <- function() {
  override <- Sys.getenv("MIDI_SYMMETRY_BIN", unset = "")
  if (nzchar(override)) {
    return(list(cmd = override, prefix = character(), pythonpath = NULL))
  }
  py <- engine_python()
  if (is.null(py)) return(NULL)
  list(cmd = py, prefix = c("-m", "midi_symmetry"), pythonpath = engine_pythonpath())
}

engine_status <- new.env(parent = emptyenv())

engine_unavailable_message <- function(reason) {
  reason <- trimws(paste(as.character(reason %||% ""), collapse = " "))
  if (!nzchar(reason)) reason <- "the engine did not start."
  paste0("MIDI processing unavailable on this server: ", reason)
}

log_engine_status <- function() {
  if (isTRUE(engine_status$ok) && nzchar(engine_status$startup_line %||% "")) {
    message(engine_status$startup_line)
  } else {
    message("unavailable: ", engine_status$reason %||% "the engine did not start.")
    tb <- engine_status$traceback %||% ""
    if (nzchar(tb) && !identical(tb, engine_status$reason)) message(tb)
  }
  engine_status
}

check_engine_once <- function() {
  if (isTRUE(engine_status$checked)) return(engine_status)
  engine_status$checked <- TRUE
  engine_status$ok <- FALSE
  engine_status$reason <- NULL
  engine_status$startup_line <- NULL
  engine_status$traceback <- NULL
  py <- tryCatch(engine_python(), error = function(e) NULL)
  pythonpath <- tryCatch(engine_pythonpath(), error = function(e) NULL)
  if (is.null(py) || !nzchar(py)) {
    engine_status$reason <- "Python was not found."
    return(log_engine_status())
  }
  if (is.null(pythonpath) || !nzchar(pythonpath)) {
    engine_status$reason <- "the vendored engine folder is missing."
    return(log_engine_status())
  }
  probe_code <- paste(
    "import sys, importlib.metadata as md, midi_symmetry, mido",
    "print(\"MIDI engine available: python %d.%d, mido %s\" % (sys.version_info[0], sys.version_info[1], md.version(\"mido\")))",
    sep = "; "
  )
  probe <- tryCatch(
    system2(
      py,
      c("-c", shQuote(probe_code)),
      stdout = TRUE,
      stderr = TRUE,
      env = paste0("PYTHONPATH=", shQuote(pythonpath))
    ),
    error = function(e) structure(conditionMessage(e), status = 1L)
  )
  code <- attr(probe, "status")
  if (is.null(code)) code <- 0L
  lines <- trimws(as.character(probe))
  lines <- lines[nzchar(lines)]
  ready <- lines[grepl("^MIDI engine available: python ", lines)]
  if (!identical(as.integer(code), 0L) || !length(ready)) {
    engine_status$reason <- python_exception_line(probe)
    engine_status$traceback <- paste(python_output_lines(probe), collapse = "\n")
    return(log_engine_status())
  }
  engine_status$ok <- TRUE
  engine_status$startup_line <- ready[[1]]
  log_engine_status()
}

# system2() quotes only the executable, then joins args with spaces.
# Quote path and name values so each arrives as one shell argument.
# Leave the python -m prefix and the fixed flags unquoted.
state_export_args <- function(prefix, midi_path, out_dir, song_id, display_name) {
  c(
    prefix,
    "state-export",
    shQuote(as.character(midi_path)[[1]]),
    "--out-dir",
    shQuote(as.character(out_dir)[[1]]),
    "--song-id",
    shQuote(as.character(song_id)[[1]]),
    "--display-name",
    shQuote(as.character(display_name)[[1]])
  )
}

run_state_export <- function(midi_path, out_dir, song_id, display_name) {
  spec <- midi_symmetry_command()
  if (is.null(spec)) {
    return(list(ok = FALSE, message = engine_unavailable_message("Python was not found.")))
  }
  if (is.null(spec$pythonpath) && !nzchar(Sys.getenv("MIDI_SYMMETRY_BIN", unset = ""))) {
    return(list(ok = FALSE, message = engine_unavailable_message("the vendored engine folder is missing.")))
  }
  dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)
  args <- state_export_args(spec$prefix, midi_path, out_dir, song_id, display_name)
  env <- if (!is.null(spec$pythonpath)) paste0("PYTHONPATH=", shQuote(spec$pythonpath)) else NULL
  out <- tryCatch(
    suppressWarnings(
      system2(spec$cmd, args = args, stdout = TRUE, stderr = TRUE, wait = TRUE, env = env)
    ),
    error = function(e) {
      structure(
        "The analysis command could not be started.",
        status = 1L
      )
    }
  )
  status <- attr(out, "status")
  if (is.null(status)) status <- 0L
  if (!identical(as.integer(status), 0L)) {
    full <- paste(python_output_lines(out), collapse = "\n")
    if (nzchar(full)) message(full)
    return(list(ok = FALSE, message = friendly_python_error(out)))
  }
  bundle <- load_researcher_bundle(out_dir)
  if (!isTRUE(bundle$ok)) return(list(ok = FALSE, message = bundle$message))
  list(ok = TRUE, bundle = bundle, message = NULL)
}

load_researcher_bundle <- function(dir) {
  fail <- function(message) {
    list(
      ok = FALSE,
      message = message,
      song = NULL,
      states = NULL,
      transitions = NULL,
      manifest = NULL,
      song_id = NA_character_,
      display_name = "Uploaded MIDI",
      dir = dir
    )
  }
  if (is.null(dir) || !nzchar(dir) || !dir.exists(dir)) {
    return(fail("The analysis directory is not available."))
  }
  manifest <- NULL
  manifest_path <- file.path(dir, "manifest.json")
  if (file.exists(manifest_path)) {
    manifest <- tryCatch(
      jsonlite::fromJSON(manifest_path, simplifyVector = TRUE),
      error = function(e) NULL
    )
    if (!is.null(manifest) && identical(as.character(manifest$status %||% ""), "error")) {
      msg <- manifest$message
      if (is.null(msg) || !nzchar(as.character(msg))) {
        msg <- "The MIDI file could not be analyzed."
      }
      return(fail(as.character(msg)[[1]]))
    }
  }
  song_path <- file.path(dir, "song.csv")
  states_path <- file.path(dir, "states.csv")
  trans_path <- file.path(dir, "transitions.csv")
  if (!file.exists(song_path) || !file.exists(states_path) || !file.exists(trans_path)) {
    return(fail("The analysis did not produce song, state, and transition tables."))
  }
  read_one <- function(path) {
    tryCatch(
      readr::read_csv(
        path,
        show_col_types = FALSE,
        na = c("", "NA", "NaN", "None"),
        guess_max = Inf
      ),
      error = function(e) NULL
    )
  }
  song <- read_one(song_path)
  states <- read_one(states_path)
  transitions <- read_one(trans_path)
  if (is.null(song) || is.null(states) || is.null(transitions)) {
    return(fail("The derived tables could not be read."))
  }
  if (nrow(song) != 1) {
    return(fail("The song summary must be exactly one row."))
  }
  if (nrow(states) < 1 || nrow(transitions) < 1) {
    return(fail("This MIDI does not have enough notes for local state analysis."))
  }
  states <- coerce_validation_flags(states)
  transitions <- coerce_validation_flags(transitions)
  song_id <- if ("song_id" %in% names(song) && !is.na(song$song_id[[1]]) && nzchar(as.character(song$song_id[[1]]))) {
    as.character(song$song_id[[1]])
  } else if (!is.null(manifest$song_id)) {
    as.character(manifest$song_id)
  } else {
    "upload"
  }
  display_name <- if (!is.null(manifest$input_filename) && nzchar(as.character(manifest$input_filename))) {
    as.character(manifest$input_filename)[[1]]
  } else if ("title" %in% names(song) && !is.na(song$title[[1]]) && nzchar(as.character(song$title[[1]]))) {
    as.character(song$title[[1]])
  } else {
    "Uploaded MIDI"
  }
  list(
    ok = TRUE,
    message = NULL,
    song = song,
    states = states,
    transitions = transitions,
    manifest = manifest,
    song_id = song_id,
    display_name = display_name,
    dir = dir
  )
}

`%||%` <- function(x, y) if (is.null(x)) y else x

researcher_download_tables <- function(bundle) {
  if (is.null(bundle) || !isTRUE(bundle$ok)) return(NULL)
  list(
    song = bundle$song,
    states = bundle$states,
    transitions = bundle$transitions
  )
}

copy_derived_table <- function(dir, name, dest) {
  src <- file.path(dir, name)
  if (!file.exists(src)) stop("The derived table is not available.")
  ok <- file.copy(src, dest, overwrite = TRUE)
  if (!isTRUE(ok)) stop("Could not write the download.")
  invisible(dest)
}

write_researcher_zip <- function(dir, dest) {
  missing <- RESEARCHER_EXPORT_FILES[!file.exists(file.path(dir, RESEARCHER_EXPORT_FILES))]
  if (length(missing)) {
    stop("The bundle is missing ", paste(missing, collapse = ", "), ".")
  }
  if (file.exists(dest)) unlink(dest)
  old <- setwd(dir)
  on.exit(setwd(old), add = TRUE)
  utils::zip(zipfile = dest, files = RESEARCHER_EXPORT_FILES, flags = "-q")
  if (!file.exists(dest)) stop("Could not create the zip bundle.")
  invisible(dest)
}

uploaded_overlay_point <- function(song, x, y, label = "Uploaded MIDI") {
  if (is.null(song) || !is.data.frame(song) || nrow(song) != 1) return(NULL)
  if (length(x) != 1 || length(y) != 1 || is.null(x) || is.null(y)) return(NULL)
  if (!nzchar(x) || !nzchar(y)) return(NULL)
  if (!all(c(x, y) %in% names(song))) return(NULL)
  xv <- suppressWarnings(as.numeric(song[[x]][[1]]))
  yv <- suppressWarnings(as.numeric(song[[y]][[1]]))
  if (!is.finite(xv) || !is.finite(yv)) return(NULL)
  list(x = xv, y = yv, label = as.character(label)[[1]])
}

# Corpus statistics ignore the uploaded row. The overlay is drawn separately.
corpus_association_ignoring_overlay <- function(corpus, upload_song, x, y) {
  structural_association(corpus, x, y)
}

module1_file_context <- function(display_name, song, manifest, window_row,
                                 origin = NULL, timing_source = NULL) {
  value_of <- function(frame, key) {
    if (is.null(frame) || !is.data.frame(frame) || !(key %in% names(frame))) return(NA)
    frame[[key]][[1]]
  }
  beats <- value_of(song, "beats_per_bar")
  if (is.na(beats) && !is.null(manifest$beats_per_bar)) beats <- manifest$beats_per_bar
  n_notes <- value_of(song, "n_notes")
  if (is.na(n_notes) && !is.null(manifest$n_notes)) n_notes <- manifest$n_notes
  n_pitched <- value_of(song, "n_pitched")
  if (is.na(n_pitched) && !is.null(manifest$n_pitched)) n_pitched <- manifest$n_pitched
  start <- value_of(window_row, "start_time")
  end <- value_of(window_row, "end_time")
  window <- value_of(window_row, "window_index")
  fmt <- function(x, digits = 3) {
    num <- suppressWarnings(as.numeric(x))
    if (length(num) != 1 || !is.finite(num)) return("—")
    formatC(num, format = "f", digits = digits)
  }
  heading <- if (identical(origin, "imported")) {
    "Imported analysis"
  } else if (identical(origin, "cached")) {
    "Cached analysis"
  } else if (identical(origin, "reference")) {
    "Reference analysis"
  } else if (identical(origin, "newly_processed")) {
    "Newly processed analysis"
  } else {
    "Uploaded file"
  }
  tags$div(
    id = "uploaded-file-context",
    p(tags$strong(heading), br(), display_upload_name(display_name)),
    tags$ul(
      class = "upload-note",
      if (!is.null(origin) && nzchar(origin)) tags$li(paste("Result:", origin)),
      if (!is.null(timing_source) && nzchar(timing_source) && !is.na(timing_source)) {
        tags$li(paste("Timing source:", timing_source))
      },
      if (identical(timing_source, "assumed-default")) {
        tags$li("Tempo and meter are an assumed default, not a recovered tempo or meter. Beat and bar readings are restricted.")
      },
      tags$li(sprintf("beats_per_bar: %s", fmt(beats, 3))),
      tags$li(sprintf("notes: %s", fmt(n_notes, 0))),
      tags$li(sprintf("pitched notes: %s", fmt(n_pitched, 0))),
      tags$li(sprintf(
        "window %s: %s – %s",
        if (length(window) == 1 && !is.na(window)) as.character(window) else "—",
        fmt(start, 3),
        fmt(end, 3)
      ))
    )
  )
}

uploaded_summary_card <- function(song, display_name, x = NULL, y = NULL) {
  if (is.null(song) || !is.data.frame(song) || nrow(song) != 1) return(NULL)
  keys <- unique(c(
    "n_notes", "n_pitched", "n_drum", "beats_per_bar", "tempo_bpm",
    "duration_beats", "duration_seconds",
    "R_s", "P_s", "R_b", "P_b",
    "rhythmic_rotational_symmetry", "pitch_transpositional_symmetry",
    x, y
  ))
  keys <- keys[!is.na(keys) & nzchar(keys) & keys %in% names(song)]
  rows <- lapply(keys, function(key) {
    val <- song[[key]][[1]]
    shown <- if (is.numeric(val) && is.finite(val)) formatC(val, format = "fg", digits = 6) else {
      if (is.na(val) || !nzchar(as.character(val))) "—" else as.character(val)
    }
    tags$tr(tags$td(tags$code(key)), tags$td(shown))
  })
  tags$div(
    id = "uploaded-song-summary",
    p(
      tags$strong(upload_point_label(display_name)),
      " is a contextual overlay. It is not included in corpus N, Pearson r, or Spearman rho, ",
      "and it is not a member of the corpus. The corpus is not a normative population."
    ),
    tags$table(class = "table table-sm", tags$tbody(rows))
  )
}

import_midi_batch <- function(info, session_dir, upload_state) {
  if (nrow(info) > MIDI_UPLOAD_MAX_FILES) {
    upload_state$midi_batch_lines <- sprintf("Choose at most %d MIDI files.", MIDI_UPLOAD_MAX_FILES)
    return()
  }
  root <- file.path(session_dir, paste0("midi-batch-", as.integer(Sys.time())))
  dir.create(root, recursive = TRUE, showWarnings = FALSE)
  lines <- character()
  items <- list()
  for (i in seq_len(nrow(info))) {
    name <- as.character(info$name[[i]])
    path <- as.character(info$datapath[[i]])
    upload_state$midi_batch_lines <- sprintf("Processing %d of %d: %s", i, nrow(info), name)
    err <- validate_midi_upload(path, name)
    item_id <- safe_song_id(name)
    if (!is.null(err)) {
      lines <- c(lines, sprintf("%s — Failed: %s", name, err))
      next
    }
    dest <- file.path(root, item_id)
    result <- run_state_export(path, dest, item_id, display_upload_name(name))
    if (!isTRUE(result$ok)) {
      lines <- c(lines, sprintf("%s — Failed: %s", name, result$message %||% "The MIDI file could not be analyzed."))
      next
    }
    lines <- c(lines, sprintf("%s — Ready", name))
    items[[length(items) + 1L]] <- list(
      item_id = item_id,
      display_name = display_upload_name(name),
      directory = item_id
    )
  }
  upload_state$midi_batch_lines <- paste(lines, collapse = "\n")
  if (!length(items)) return()
  manifest <- list(
    collection_id = "session-midi",
    items = lapply(items, function(item) {
      list(
        item_id = item$item_id,
        source_id = item$item_id,
        directory = item$directory,
        status = "ok",
        error = "",
        display_name = item$display_name,
        group = "Upload",
        result_origin = "newly_processed",
        timing_source = "supplied",
        timing_note = "Uploaded MIDI. Analyzed for this session. No verified reference match.",
        transcription_method = "",
        transcription_version = "",
        model_id = "",
        input_kind = "midi",
        attribution = "",
        velocity_policy = "midi_velocity",
        input_sha256 = "",
        alignment_eligible = FALSE,
        alignment_note = "No verified reference match"
      )
    })
  )
  jsonlite::write_json(
    manifest,
    file.path(root, "collection_manifest.json"),
    auto_unbox = TRUE,
    pretty = TRUE
  )
  handler <- getOption("midi_symmetry.import_collection", NULL)
  if (is.function(handler)) handler(root)
}

register_researcher_upload <- function(input, output, session) {
  output$on_shinyapps <- reactive(running_on_shinyapps())
  outputOptions(output, "on_shinyapps", suspendWhenHidden = FALSE)
  upload_state <- reactiveValues(
    status = "idle",
    message = NULL,
    song = NULL,
    states = NULL,
    transitions = NULL,
    manifest = NULL,
    display_name = NULL,
    song_id = NULL,
    dir = NULL,
    origin = NULL,
    generation = 0L,
    fixture_loaded = FALSE
  )
  session_dir <- tempfile("midi-symmetry-session-")
  dir.create(session_dir, recursive = TRUE, showWarnings = FALSE)
  session$onSessionEnded(function() {
    unlink(session_dir, recursive = TRUE, force = TRUE)
  })

  clear_upload_tables <- function() {
    upload_state$song <- NULL
    upload_state$states <- NULL
    upload_state$transitions <- NULL
    upload_state$manifest <- NULL
    upload_state$song_id <- NULL
    upload_state$dir <- NULL
    upload_state$generation <- upload_state$generation + 1L
  }

  apply_bundle <- function(bundle, dir) {
    upload_state$status <- "ok"
    upload_state$message <- NULL
    upload_state$song <- bundle$song
    upload_state$states <- bundle$states
    upload_state$transitions <- bundle$transitions
    upload_state$manifest <- bundle$manifest
    upload_state$display_name <- bundle$display_name
    upload_state$song_id <- bundle$song_id
    upload_state$dir <- dir
    upload_state$origin <- "newly_processed"
    upload_state$generation <- upload_state$generation + 1L
  }

  apply_failure <- function(message) {
    upload_state$status <- "error"
    upload_state$message <- if (is.null(message) || !nzchar(message)) {
      "The MIDI file could not be analyzed."
    } else {
      message
    }
    clear_upload_tables()
  }

  observe({
    fixture <- getOption("midi_symmetry.test_upload_dir", default = NULL)
    if (is.null(fixture) || !nzchar(as.character(fixture))) return()
    if (isTRUE(upload_state$fixture_loaded)) return()
    upload_state$fixture_loaded <- TRUE
    bundle <- tryCatch(load_researcher_bundle(fixture), error = function(e) {
      list(ok = FALSE, message = "The analysis result could not be read.")
    })
    if (!isTRUE(bundle$ok)) {
      apply_failure(bundle$message)
      return()
    }
    apply_bundle(bundle, fixture)
  }, priority = 100)

  observeEvent(input$midi_file, {
    info <- input$midi_file
    if (is.null(info)) return()
    if (nrow(info) > 1) {
      import_midi_batch(info, session_dir, upload_state)
      return()
    }
    updateRadioButtons(session, "data_source", selected = "upload")
    err <- validate_midi_upload(info$datapath, info$name)
    if (!is.null(err)) {
      apply_failure(err)
      return()
    }
    tryCatch({
      midi_copy <- file.path(session_dir, paste0("upload.", tolower(tools::file_ext(info$name))))
      copied <- file.copy(info$datapath, midi_copy, overwrite = TRUE)
      if (!isTRUE(copied)) {
        apply_failure("The uploaded file could not be stored for this session.")
        return()
      }
      out_dir <- file.path(session_dir, "out")
      shown <- display_upload_name(info$name)
      result <- run_state_export(midi_copy, out_dir, safe_song_id(info$name), shown)
      if (!isTRUE(result$ok)) {
        apply_failure(result$message)
        return()
      }
      apply_bundle(result$bundle, out_dir)
    }, error = function(e) {
      apply_failure("The MIDI file could not be analyzed in this session.")
    })
  }, ignoreInit = TRUE)

  using_upload <- reactive({
    identical(input$data_source, "upload") && identical(upload_state$status, "ok")
  })

  output$engine_availability_note <- renderUI({
    status <- tryCatch(check_engine_once(), error = function(e) {
      list(ok = FALSE, reason = conditionMessage(e))
    })
    if (isTRUE(status$ok)) return(NULL)
    p(
      id = "midi-engine-status",
      class = "caveat",
      engine_unavailable_message(status$reason)
    )
  })

  output$midi_batch_status <- renderUI({
    text <- upload_state$midi_batch_lines
    if (is.null(text) || !nzchar(text %||% "")) return(NULL)
    tags$ul(
      id = "midi-batch-status",
      class = "upload-note",
      lapply(strsplit(text, "\n", fixed = TRUE)[[1]], tags$li)
    )
  })

  output$upload_status <- renderUI({
    if (!identical(input$data_source, "upload")) return(NULL)
    if (identical(upload_state$status, "error")) {
      return(div(
        id = "upload-error",
        class = "caveat",
        role = "alert",
        p(tags$strong("Could not analyze this file."), " ", upload_state$message)
      ))
    }
    if (identical(upload_state$status, "ok")) {
      return(div(
        id = "upload-ok",
        class = "upload-note",
        p(
          tags$strong("Analyzed for this session:"),
          " ",
          display_upload_name(upload_state$display_name),
          ". Thresholds are the documented defaults and were not fitted to this file."
        )
      ))
    }
    p(class = "upload-note", "Choose one or more .mid or .midi files. Nothing is uploaded yet.")
  })

  output$download_panel <- renderUI({
    if (!isTRUE(using_upload())) return(NULL)
    tagList(
      p(class = "upload-note mb-1", "Download the derived tables for this session."),
      downloadButton("dl_song", "uploaded_song_summary.csv"),
      downloadButton("dl_states", "uploaded_symmetry_states.csv"),
      downloadButton("dl_transitions", "uploaded_symmetry_transitions.csv"),
      downloadButton("dl_zip", "ZIP (tables + manifest.json)")
    )
  })

  output$dl_song <- downloadHandler(
    filename = function() "uploaded_song_summary.csv",
    content = function(file) {
      req(using_upload(), upload_state$dir)
      copy_derived_table(upload_state$dir, "song.csv", file)
    }
  )
  output$dl_states <- downloadHandler(
    filename = function() "uploaded_symmetry_states.csv",
    content = function(file) {
      req(using_upload(), upload_state$dir)
      copy_derived_table(upload_state$dir, "states.csv", file)
    }
  )
  output$dl_transitions <- downloadHandler(
    filename = function() "uploaded_symmetry_transitions.csv",
    content = function(file) {
      req(using_upload(), upload_state$dir)
      copy_derived_table(upload_state$dir, "transitions.csv", file)
    }
  )
  output$dl_zip <- downloadHandler(
    filename = function() "uploaded_symmetry_bundle.zip",
    content = function(file) {
      req(using_upload(), upload_state$dir)
      write_researcher_zip(upload_state$dir, file)
    }
  )

  list(
    using_upload = using_upload,
    upload_state = upload_state
  )
}
