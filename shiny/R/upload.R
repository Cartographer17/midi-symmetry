# Researcher-use upload helpers.
# These functions load tables produced by `midi-symmetry state-export`.
# They do not rescore, re-threshold, or rewrite Step 10 / Step 11 fields.
#
# The app uses the bundled engine when present, or the installed local engine.
# MIDI_SYMMETRY_BIN can name an explicit state-export executable.

running_on_shinyapps <- function() {
  if (isTRUE(getOption("midi_symmetry.on_shinyapps", FALSE))) return(TRUE)
  if (nzchar(Sys.getenv("SHINY_SERVER_VERSION", ""))) return(TRUE)
  flag <- Sys.getenv("SHINYAPPS", "")
  nzchar(flag) && !identical(tolower(flag), "false")
}

RESEARCHER_EXPORT_FILES <- c(
  "song.csv", "states.csv", "transitions.csv", "manifest.json"
)
MIDI_UPLOAD_MAX_BYTES <- 5L * 1024L^2L
MIDI_UPLOAD_MAX_FILES <- 5L
MIDI_UPLOAD_TIMEOUT <- 15L
MIDI_UPLOAD_BATCH_TIMEOUT <- 30L
MIDI_UPLOAD_UNAVAILABLE <- "MIDI analysis is unavailable here. Import a prepared collection ZIP."
MIDI_EXAMPLE_FILES <- c("symmetric.mid", "asymmetric.mid")

researcher_privacy_note <- function() {
  paste(
    "The MIDI is analyzed for the current Shiny session.",
    "The app does not add it to the committed research corpus.",
    "Session-generated analysis is separate from the built-in examples."
  )
}

researcher_limitations <- function() {
  c(
    "The engine processes one uploaded MIDI at a time and keeps each result separately.",
    "Local analysis defaults to eight equal windows over the item's note span. Analysis settings in Song List can change the window layout and rhythm bins.",
    "The current parser exposes one beats_per_bar value for the performance. Changing time signatures are not modeled as a time-varying meter in this MVP.",
    "No listener or perceptual validation is implied. The 23/23 synthetic oracle is not a perceptual-validation claim.",
    "The default activation fit is 0.70 and the default melodic exact-match minimum is 0.50. Analysis settings can change them.",
    "Upload analysis does not join MSD popularity, Taste Profile, or tagtraum metadata.",
    "The Module 3 overlay compares the uploaded structural summary with the existing corpus. It does not turn the uploaded file into a corpus member, and the corpus is not a normative population.",
    "A prepared collection ZIP imports per-item analysis. It is not a single combined song.csv.",
    "Live audio transcription is off in this app. An installed transcription package does not enable it.",
    "The same Python analysis engine was verified locally. Hosted MIDI upload requires an available engine on the server."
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
        "Uploaded MIDI applies to Symmetry state, Transitions, and Across songs."
      ),
      conditionalPanel(
        condition = "input.data_source == 'upload' && output.midi_upload_available",
        fileInput(
          "midi_file",
          "MIDI files (.mid or .midi)",
          accept = c(".mid", ".midi", "audio/midi", "audio/x-midi"),
          multiple = TRUE
        ),
        p(class = "upload-note", researcher_privacy_note()),
        uiOutput("upload_status"),
        uiOutput("download_panel"),
        tags$details(
          class = "upload-limits",
          tags$summary("Upload assumptions and limitations"),
          tags$ul(lapply(researcher_limitations(), tags$li))
        )
      ),
      conditionalPanel(
        condition = "input.data_source == 'upload' && output.midi_upload_available === false",
        p(class = "upload-note", MIDI_UPLOAD_UNAVAILABLE)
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
  if (length(filename) != 1L || is.na(filename) ||
      !tolower(tools::file_ext(filename)) %in% c("mid", "midi")) {
    return("Choose one .mid or .midi file.")
  }
  if (length(datapath) != 1L || is.na(datapath) || !nzchar(datapath)) {
    return("Choose one .mid or .midi file.")
  }
  info <- file.info(datapath)
  if (is.na(info$size) || isTRUE(info$isdir)) {
    return("The uploaded file is not available. Choose it again.")
  }
  if (info$size > MIDI_UPLOAD_MAX_BYTES) return("The MIDI file exceeds the 5 MB limit.")
  NULL
}

friendly_python_error <- function(text) {
  raw <- paste(as.character(text), collapse = "\n")
  lines <- strsplit(raw, "\n", fixed = TRUE)[[1]]
  lines <- trimws(lines)
  lines <- lines[nzchar(lines)]
  err <- lines[grepl("^error:", lines, ignore.case = TRUE)]
  if (length(err)) {
    msg <- sub("^[Ee]rror:\\s*", "", err[[length(err)]])
    msg <- trimws(msg)
    if (nzchar(msg)) return(msg)
  }
  kept <- lines[!grepl("Traceback|File \"|^Error", lines)]
  if (!length(kept)) {
    return("The MIDI file could not be analyzed.")
  }
  paste(utils::head(kept, 2), collapse = " ")
}

probe_midi_command <- function(spec) {
  if (is.null(spec)) return(list(ok = FALSE, detail = "Executable not found."))
  tryCatch({
    result <- suppressWarnings(system2(spec$cmd,
      args = c(spec$prefix, "state-export", "--help"),
      stdout = TRUE, stderr = TRUE, timeout = 12L
    ))
    status <- attr(result, "status")
    if (is.null(status) || isTRUE(status == 0L)) return(list(ok = TRUE, detail = ""))
    list(ok = FALSE, detail = paste("Exit", status, paste(utils::head(result, 2L), collapse = " ")))
  }, error = function(e) list(ok = FALSE, detail = conditionMessage(e)))
}

bundled_midi_command <- local({
  checked <- new.env(parent = emptyenv())
  function(root) {
    root <- normalizePath(root, mustWork = TRUE)
    if (exists(root, envir = checked, inherits = FALSE)) return(get(root, envir = checked))
    specification <- function(directory) {
      list(cmd = file.path(directory, "bin", "python3.12"), prefix = c("-I", "-B", "-m", "midi_symmetry"))
    }
    spec <- specification(root)
    test <- probe_midi_command(spec)
    if (!test$ok && file.exists(spec$cmd) && file.access(spec$cmd, mode = 1L) != 0L) {
      # Some app packagers install bundled files without their execute modes.
      # Restore the interpreter's mode on a private copy owned by this worker.
      stage <- tempfile("midi-runtime-")
      dir.create(stage, mode = "0700")
      if (isTRUE(file.copy(root, stage, recursive = TRUE))) {
        spec <- specification(file.path(stage, basename(root)))
        Sys.chmod(spec$cmd, mode = "0700", use_umask = FALSE)
        test <- probe_midi_command(spec)
        if (test$ok) message("The bundled MIDI runtime started from a worker-private copy.")
      }
      if (!test$ok) unlink(stage, recursive = TRUE)
    }
    system_python <- unname(Sys.which("python3"))
    if (!test$ok && nzchar(system_python)) {
      entry <- paste(
        "import sys;",
        "sys.path.insert(0, sys.argv.pop(1));",
        "from midi_symmetry.cli import main; raise SystemExit(main())"
      )
      system_spec <- list(cmd = system_python, prefix = c("-I", "-B", "-c", shQuote(entry),
        shQuote(file.path(root, "lib", "python3.12", "site-packages"))),
        process_prefix = c("-I", "-B", "-c", entry, file.path(root, "lib", "python3.12", "site-packages")))
      system_test <- probe_midi_command(system_spec)
      if (system_test$ok) {
        message("The bundled MIDI engine started with the system Python interpreter.")
        spec <- system_spec
        test <- system_test
      } else {
        test$detail <- paste(test$detail, "System Python check:", system_test$detail)
      }
    }
    if (test$ok) {
      spec$verified <- TRUE
    } else {
      message("Bundled MIDI interpreter failed its startup check. ", test$detail)
      spec <- NULL
    }
    assign(root, spec, envir = checked)
    spec
  }
})

midi_symmetry_command <- function() {
  override <- Sys.getenv("MIDI_SYMMETRY_BIN", unset = "")
  if (nzchar(override)) {
    return(list(cmd = override, prefix = character()))
  }
  roots <- file.path(c(getwd(), file.path(getwd(), "shiny")), "engine")
  bundled <- roots[file.exists(file.path(roots, "lib", "python3.12", "site-packages", "midi_symmetry", "__init__.py"))]
  if (length(bundled)) return(bundled_midi_command(bundled[[1]]))
  found <- Sys.which("midi-symmetry")
  if (nzchar(found)) {
    return(list(cmd = unname(found), prefix = character()))
  }
  py <- Sys.which("python3")
  if (!nzchar(py)) py <- Sys.which("python")
  if (!nzchar(py)) return(NULL)
  list(cmd = unname(py), prefix = c("-m", "midi_symmetry"))
}

midi_symmetry_can_export <- function() {
  spec <- midi_symmetry_command()
  isTRUE(spec$verified) || isTRUE(probe_midi_command(spec)$ok)
}

backup_state_settings <- function(input) {
  invalid <- function(message) list(ok = FALSE, message = message)
  in_range <- function(value, min, max) {
    is.numeric(value) && length(value) == 1L && is.finite(value) && value >= min && value <= max
  }
  number <- function(value) format(value, scientific = FALSE, trim = TRUE, decimal.mark = ".")
  mode <- input$backup_window_mode %||% "count"
  count <- input$backup_window_count %||% 8L
  beats <- input$backup_window_beats %||% 8
  bins <- input$backup_rhythm_bins %||% "16"
  activation <- input$backup_active_min %||% 0.70
  exact_matches <- input$backup_melodic_min %||% 0.50
  if (length(mode) != 1L || !mode %in% c("count", "beats")) return(invalid("Choose a window layout."))
  args <- switch(mode,
    beats = {
      if (!in_range(beats, 0, Inf) || beats == 0) return(invalid("Enter a window length greater than zero beats."))
      c("--window-beats", number(beats))
    },
    count = {
      if (!in_range(count, 2, 128) || count != floor(count)) {
        return(invalid("Enter a whole number from 2 to 128 for the window count."))
      }
      if (count != 8L) c("--n-windows", number(count))
    }
  )
  if (length(bins) != 1L || !bins %in% c("16", "48")) return(invalid("Choose 16 or 48 rhythm bins."))
  if (!in_range(activation, 0, 1)) return(invalid("Enter an activation fit from 0 to 1."))
  if (!in_range(exact_matches, 0, 1)) return(invalid("Enter a melodic exact-match fraction from 0 to 1."))
  list(ok = TRUE, args = c(character(), args,
    if (bins != "16") c("--rhythm-bins", bins),
    if (activation != 0.70) c("--active-min", number(activation)),
    if (exact_matches != 0.50) c("--melodic-confidence-min", number(exact_matches))
  ))
}

# system2() quotes only the executable, then joins args with spaces.
# Quote paths and values as complete arguments. The joined display-name
# option also keeps a leading dash in a filename from becoming an option.
state_export_args <- function(prefix, midi_path, out_dir, song_id, display_name) {
  c(
    prefix,
    "state-export",
    shQuote(as.character(midi_path)[[1]]),
    "--out-dir",
    shQuote(as.character(out_dir)[[1]]),
    "--song-id",
    shQuote(as.character(song_id)[[1]]),
    shQuote(paste0("--display-name=", as.character(display_name)[[1]]))
  )
}

run_state_export <- function(midi_path, out_dir, song_id, display_name, timeout = MIDI_UPLOAD_TIMEOUT,
                             analysis_args = character()) {
  spec <- midi_symmetry_command()
  if (is.null(spec)) {
    return(list(
      ok = FALSE,
      message = paste(
        "The midi-symmetry command was not found.",
        "Install it locally with pip install -e . or import a prepared collection ZIP."
      )
    ))
  }
  dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)
  args <- c(state_export_args(spec$prefix, midi_path, out_dir, song_id, display_name), shQuote(analysis_args))
  out <- tryCatch(
    suppressWarnings(
      system2(spec$cmd, args = args, stdout = TRUE, stderr = TRUE, wait = TRUE, timeout = timeout)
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
  if (identical(as.integer(status), 124L)) {
    return(list(ok = FALSE, message = "Analysis reached its time limit. Try a shorter MIDI or import a prepared collection."))
  }
  if (!identical(as.integer(status), 0L)) {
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

register_researcher_upload <- function(input, output, session) {
  output$on_shinyapps <- shiny::createRenderFunction(running_on_shinyapps)
  outputOptions(output, "on_shinyapps", suspendWhenHidden = FALSE)
  engine_available <- reactive(midi_symmetry_can_export())
  output$midi_upload_available <- shiny::createRenderFunction(engine_available)
  outputOptions(output, "midi_upload_available", suspendWhenHidden = FALSE)

  entries <- reactiveVal(list())
  failures <- reactiveVal(character())
  updated <- reactiveVal(NULL)
  upload_number <- 0L
  session_dir <- tempfile("midi-symmetry-session-")
  dir.create(session_dir, mode = "0700")
  session$onSessionEnded(function() {
    unlink(session_dir, recursive = TRUE, force = TRUE)
  })

  catalog <- reactive({
    songs <- entries()
    bind_rows(lapply(names(songs), function(id) {
      bundle <- songs[[id]]
      mutate(bundle$song,
        item_id = id,
        source_id = id,
        display_name = bundle$display_name,
        group_label = "Uploaded MIDI",
        result_origin = "direct_upload",
        input_kind = "original_midi",
        midi_md5 = as.character(bundle$song[["midi_md5"]] %||% NA_character_),
        timing_source = as.character(bundle$manifest$timing_source %||% NA_character_),
        timing_note = as.character(bundle$manifest$timing_note %||% NA_character_),
        bundle_dir = bundle$dir
      )
    }))
  })
  latest_id <- reactive(tail(names(entries()), 1L))
  piece <- function(id) {
    songs <- entries()
    if (length(id) == 1L && id %in% names(songs)) songs[[id]]
  }
  active <- reactive(piece(input$backup_piece) %||% piece(latest_id()))
  using_upload <- reactive({
    identical(input$data_source, "upload") && !is.null(active())
  })

  # Older app panels consume this single-song snapshot. Song List and its tabs
  # use the catalog and a lookup by selected item ID.
  upload_state <- reactiveValues(generation = 0L)
  observeEvent(list(active(), failures()), {
    bundle <- active()
    upload_state$status <- if (!is.null(bundle)) "ok" else if (length(failures())) "error" else "idle"
    upload_state$message <- if (length(failures())) paste(failures(), collapse = " ")
    upload_state$song <- bundle$song
    upload_state$states <- bundle$states
    upload_state$transitions <- bundle$transitions
    upload_state$manifest <- bundle$manifest
    upload_state$display_name <- bundle$display_name
    upload_state$song_id <- bundle$song_id
    upload_state$dir <- bundle$dir
    upload_state$origin <- if (!is.null(bundle)) "newly_processed"
    upload_state$generation <- upload_state$generation + 1L
  })

  observe({
    fixture <- getOption("midi_symmetry.test_upload_dir", default = NULL)
    if (is.null(fixture) || !nzchar(as.character(fixture))) return()
    bundle <- tryCatch(load_researcher_bundle(fixture), error = function(e) {
      list(ok = FALSE, message = "The analysis result could not be read.")
    })
    if (isTRUE(bundle$ok)) {
      entries(stats::setNames(list(bundle), bundle$song_id))
    } else {
      failures(bundle$message)
    }
  }, priority = 100)

  analyze_upload <- function(datapath, filename, id, timeout, analysis_args) {
    fail <- function(message) list(ok = FALSE, message = message)
    validation_error <- validate_midi_upload(datapath, filename)
    if (!is.null(validation_error)) return(fail(validation_error))
    item_dir <- file.path(session_dir, id)
    if (!dir.create(item_dir, showWarnings = FALSE, mode = "0700")) {
      return(fail("The uploaded file could not be stored for this session."))
    }
    midi_copy <- file.path(item_dir, paste0("input.", tolower(tools::file_ext(filename))))
    keep <- FALSE
    on.exit({
      if (!keep) unlink(item_dir, recursive = TRUE, force = TRUE)
    }, add = TRUE)
    if (!isTRUE(file.copy(datapath, midi_copy))) {
      return(fail("The uploaded file could not be stored for this session."))
    }

    result <- run_state_export(
      midi_copy, file.path(item_dir, "analysis"), id, display_upload_name(filename),
      timeout = timeout, analysis_args = analysis_args
    )
    keep <- isTRUE(result$ok)
    if (keep) result$bundle$midi_path <- midi_copy
    result
  }

  analyze_files <- function(info) {
    if (!is.data.frame(info) || !NROW(info) || !all(c("name", "datapath") %in% names(info))) return()
    updateRadioButtons(session, "data_source", selected = "upload")
    updated(NULL)
    if (!isTRUE(engine_available())) {
      failures(MIDI_UPLOAD_UNAVAILABLE)
      return()
    }
    if (nrow(info) > MIDI_UPLOAD_MAX_FILES) {
      failures(sprintf("Choose up to %d MIDI files at a time.", MIDI_UPLOAD_MAX_FILES))
      return()
    }
    settings <- backup_state_settings(input)
    if (!settings$ok) {
      failures(paste(settings$message, "Then start the analysis again."))
      return()
    }

    songs <- entries()
    errors <- character()
    deadline <- proc.time()[["elapsed"]] + MIDI_UPLOAD_BATCH_TIMEOUT
    withProgress(message = "Analyzing MIDI", value = 0, {
      for (i in seq_len(nrow(info))) {
        filename <- info$name[[i]]
        shown <- display_upload_name(if (is.na(filename)) NULL else filename)
        setProgress(value = (i - 1L) / nrow(info), detail = shown)
        upload_number <<- upload_number + 1L
        id <- paste0("upload-", upload_number)
        time_left <- deadline - proc.time()[["elapsed"]]
        if (time_left <= 0) {
          errors <- c(errors, paste0(shown, ": The batch reached its time limit. Upload this file again."))
          next
        }
        result <- tryCatch({
          analyze_upload(info$datapath[[i]], filename, id, ceiling(min(time_left, MIDI_UPLOAD_TIMEOUT)), settings$args)
        }, error = function(e) {
          list(ok = FALSE, message = "The MIDI file could not be analyzed in this session.")
        })
        if (isTRUE(result$ok)) {
          songs[[id]] <- result$bundle
        } else {
          errors <- c(errors, paste0(shown, ": ", result$message))
        }
      }
      setProgress(value = 1)
    })
    entries(songs)
    failures(errors)
  }

  observeEvent(input$midi_file, analyze_files(input$midi_file), ignoreInit = TRUE)

  observeEvent(input$backup_analyze_example, {
    filename <- input$backup_midi_example
    req(identical(input$data_source, "upload"), length(filename) == 1L, filename %in% MIDI_EXAMPLE_FILES)
    analyze_files(data.frame(name = filename, datapath = file.path("www", "examples", filename)))
  }, ignoreInit = TRUE)

  output$backup_reanalysis_action <- renderUI({
    bundle <- piece(input$backup_piece)
    if (identical(input$data_source, "upload") && length(bundle$midi_path) && file.exists(bundle$midi_path)) {
      actionButton("backup_rerun_midi", "Reanalyze selected MIDI")
    }
  })

  observeEvent(input$backup_rerun_midi, {
    bundle <- piece(input$backup_piece)
    req(identical(input$data_source, "upload"), length(bundle$midi_path), file.exists(bundle$midi_path))
    updated(NULL)
    settings <- backup_state_settings(input)
    if (!settings$ok) {
      failures(settings$message)
      return()
    }
    dest <- tempfile("analysis-", tmpdir = dirname(bundle$midi_path))
    result <- withProgress(message = "Reanalyzing MIDI", detail = bundle$display_name, {
      run_state_export(bundle$midi_path, dest, bundle$song_id, bundle$display_name, analysis_args = settings$args)
    })
    if (!isTRUE(result$ok)) {
      unlink(dest, recursive = TRUE)
      failures(result$message)
      return()
    }
    songs <- entries()
    result$bundle$midi_path <- bundle$midi_path
    songs[[bundle$song_id]] <- result$bundle
    entries(songs)
    failures(character())
    updated(sprintf("Updated the analysis for %s.", bundle$display_name))
    unlink(bundle$dir, recursive = TRUE)
  })

  output$upload_status <- renderUI({
    if (!identical(input$data_source, "upload")) return(NULL)
    count <- length(entries())
    problems <- failures()
    tagList(
      if (length(updated())) p(class = "upload-note", role = "status", updated()),
      if (count) {
        p(id = "upload-ok", class = "upload-note", role = "status",
          sprintf("%d %s ready in this session.", count, if (count == 1L) "song" else "songs"))
      },
      if (length(problems)) {
        div(id = "upload-error", class = "caveat", role = "alert",
          p(tags$strong("Could not analyze some uploads.")),
          tags$ul(lapply(problems, tags$li)))
      },
      if (!count && !length(problems)) {
        p(class = "upload-note", sprintf("Choose up to %d .mid or .midi files to analyze in this session.", MIDI_UPLOAD_MAX_FILES))
      }
    )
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
      req(using_upload())
      copy_derived_table(active()$dir, "song.csv", file)
    }
  )
  output$dl_states <- downloadHandler(
    filename = function() "uploaded_symmetry_states.csv",
    content = function(file) {
      req(using_upload())
      copy_derived_table(active()$dir, "states.csv", file)
    }
  )
  output$dl_transitions <- downloadHandler(
    filename = function() "uploaded_symmetry_transitions.csv",
    content = function(file) {
      req(using_upload())
      copy_derived_table(active()$dir, "transitions.csv", file)
    }
  )
  output$dl_zip <- downloadHandler(
    filename = function() "uploaded_symmetry_bundle.zip",
    content = function(file) {
      req(using_upload())
      write_researcher_zip(active()$dir, file)
    }
  )

  list(
    using_upload = using_upload,
    upload_state = upload_state,
    catalog = catalog,
    piece = piece,
    latest_id = latest_id
  )
}
