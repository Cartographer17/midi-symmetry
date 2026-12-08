AUDIO_TRANSCRIPTION_MODELS <- c("MT3 (Magenta)" = "mt3", "Onsets and Frames (Magenta)" = "onsets_and_frames")
AUDIO_UPLOAD_SUFFIXES <- c("wav", "mp3", "flac", "m4a", "ogg", "aiff", "aif")
AUDIO_UPLOAD_MAX_FILES <- 5L
AUDIO_UPLOAD_MAX_FILE_BYTES <- 50L * 1024L^2L
AUDIO_UPLOAD_MAX_BATCH_BYTES <- 100L * 1024L^2L
AUDIO_TRANSCRIPTION_TIMEOUT_MINUTES <- 45L

audio_model_labels <- function(keys) {
  labels <- setNames(names(AUDIO_TRANSCRIPTION_MODELS), unname(AUDIO_TRANSCRIPTION_MODELS))
  coalesce(unname(labels[keys]), as.character(keys))
}

audio_transcription_command <- function() {
  executable <- Sys.getenv("MIDI_SYMMETRY_AUDIO_BIN", "")
  if (nzchar(executable)) return(list(cmd = executable, prefix = character()))
  spec <- midi_symmetry_command()
  if (!is.null(spec)) spec$prefix <- spec$process_prefix %||% spec$prefix
  spec
}

audio_transcription_capabilities <- function(text = NULL) {
  capabilities <- tryCatch(jsonlite::fromJSON(text), error = function(e) NULL)
  if (!is.list(capabilities)) capabilities <- NULL
  seconds <- capabilities$max_audio_seconds
  if (!is.numeric(seconds) || length(seconds) != 1L || !is.finite(seconds) || seconds <= 0) seconds <- 300
  list(models = intersect(unname(AUDIO_TRANSCRIPTION_MODELS), capabilities$models), max_audio_seconds = seconds)
}

stage_audio_uploads <- function(files, directory) {
  problems <- character()
  jobs <- lapply(seq_len(nrow(files)), function(i) {
    name <- files$name[[i]]
    display <- if (is.na(name) || !nzchar(name)) "Unnamed recording" else display_upload_name(name)
    suffix <- tolower(tools::file_ext(name))
    path <- files$datapath[[i]]
    info <- file.info(path)
    problem <- if (!suffix %in% AUDIO_UPLOAD_SUFFIXES) {
      "Choose WAV, MP3, FLAC, M4A, OGG, or AIFF audio."
    } else if (is.na(info$size) || isTRUE(info$isdir) || info$size == 0) {
      "The uploaded recording is empty or unavailable."
    } else if (info$size > AUDIO_UPLOAD_MAX_FILE_BYTES) {
      "This recording exceeds 50 MiB."
    }
    if (is.null(problem)) {
      staged <- file.path(directory, sprintf("recording-%d.%s", i, suffix))
      if (isTRUE(file.copy(path, staged))) return(data.frame(path = staged, display_name = display))
      problem <- "The recording could not be stored for this session."
    }
    problems <<- c(problems, paste(display, problem, sep = " — "))
    NULL
  })
  jobs <- dplyr::bind_rows(jobs)
  if (nrow(jobs)) jobs$source_id <- make.unique(paste0("audio-", unname(tools::md5sum(jobs$path))))
  list(jobs = jobs, problems = problems)
}

write_audio_collection_zip <- function(report, dest) {
  item_files <- c(RESEARCHER_EXPORT_FILES, "provenance.json", "transcribed.mid")
  files <- c("collection_manifest.json", unlist(lapply(report$items, function(item) {
    if (!safe_item_id(item$item_id)) return(character())
    file.path("items", item$item_id, item_files)
  }), use.names = FALSE))
  if (file.exists(dest)) unlink(dest)
  old <- setwd(report$root)
  on.exit(setwd(old), add = TRUE)
  utils::zip(dest, files[file.exists(files)], flags = "-q")
  if (!file.exists(dest)) stop("The prepared collection ZIP could not be written.")
}

audio_progress_status <- function(job) {
  lines <- if (file.exists(job$progress_file)) readLines(job$progress_file, warn = FALSE) else character()
  latest <- if (length(lines)) tryCatch(jsonlite::fromJSON(tail(lines, 1L)), error = function(e) NULL)
  detail <- if (is.list(latest)) switch(latest$stage %||% "",
    decoding = sprintf("Reading recording %s of %s.", latest$recording, latest$total),
    transcribing = sprintf("Running %s.", audio_model_labels(latest$model)),
    analyzing = "Analyzing the transcribed MIDI."
  )
  if (length(detail)) return(detail)
  sprintf("Transcribing %d %s. You can browse the app while this runs.", job$n, if (job$n == 1L) "recording" else "recordings")
}

register_audio_upload <- function(input, output, session) {
  spec <- reactive(audio_transcription_command())
  capabilities <- reactiveVal(NULL)
  probe <- reactiveVal(NULL)
  process <- reactiveVal(NULL)
  report <- reactiveVal(NULL)
  last_attempt <- reactiveVal(NULL)
  notice <- reactiveVal(NULL)
  session_dir <- tempfile("midi-symmetry-audio-")
  dir.create(session_dir, mode = "0700")
  session$onSessionEnded(function() {
    for (job in isolate(list(process(), probe()))) {
      if (!is.null(job) && job$child$is_alive()) job$child$kill_tree()
    }
    unlink(session_dir, recursive = TRUE, force = TRUE)
  })

  output$backup_audio_available <- renderText(as.character(length(capabilities()$models) > 0L))
  outputOptions(output, "backup_audio_available", suspendWhenHidden = FALSE)

  observeEvent(input$data_source, {
    if (!identical(input$data_source, "audio") || !is.null(capabilities()) || !is.null(probe())) return()
    command <- spec()
    child <- if (!is.null(command)) {
      tryCatch(processx::process$new(command$cmd, c(command$prefix, "transcribe-batch", "--capabilities"),
        stdout = "|", stderr = file.path(session_dir, "probe-error.log"), cleanup_tree = TRUE
      ), error = function(e) NULL)
    }
    if (is.null(child)) {
      capabilities(audio_transcription_capabilities())
    } else {
      probe(list(child = child, deadline = proc.time()[["elapsed"]] + 20L))
    }
  })

  observe({
    check <- probe()
    if (is.null(check)) return()
    if (check$child$is_alive()) {
      if (proc.time()[["elapsed"]] < check$deadline) {
        invalidateLater(250, session)
        return()
      }
      check$child$kill_tree()
    }
    response <- if (identical(check$child$get_exit_status(), 0L)) check$child$read_all_output()
    capabilities(audio_transcription_capabilities(response))
    probe(NULL)
  })

  output$backup_audio_controls <- renderUI({
    req(identical(input$data_source, "audio"))
    capability <- capabilities()
    if (is.null(capability)) return(p(class = "backup-note", role = "status", "Checking which transcription models are available…"))
    models <- AUDIO_TRANSCRIPTION_MODELS[AUDIO_TRANSCRIPTION_MODELS %in% capability$models]
    if (!length(models)) {
      return(p(class = "backup-note", role = "status",
        "No live audio transcription models are configured on this installation. You can still import a prepared collection ZIP or analyze MIDI files."))
    }
    tagList(
      fileInput("backup_audio_files", "Choose audio recordings",
        accept = paste0(".", AUDIO_UPLOAD_SUFFIXES), multiple = TRUE
      ),
      checkboxGroupInput("backup_audio_models", "Transcription models", choices = models, selected = unname(models)),
      p(class = "backup-note", sprintf(
        "Choose up to %d WAV, MP3, FLAC, M4A, OGG, or AIFF files, %g minutes and 50 MiB each, up to 100 MiB total. Onsets and Frames is a piano model. A batch can take several minutes.",
        AUDIO_UPLOAD_MAX_FILES, capability$max_audio_seconds / 60
      )),
      uiOutput("backup_audio_action")
    )
  })

  output$backup_audio_action <- renderUI({
    if (is.null(process())) {
      return(actionButton("backup_audio_start", "Transcribe and analyze", class = "btn-primary",
        disabled = !NROW(input$backup_audio_files)
      ))
    }
    actionButton("backup_audio_cancel", "Cancel transcription")
  })

  observeEvent(input$backup_audio_start, {
    if (!identical(input$data_source, "audio") || !is.null(process())) return()
    notice(NULL)
    last_attempt(NULL)
    models <- intersect(capabilities()$models, input$backup_audio_models)
    if (!length(models)) {
      notice("Choose at least one available transcription model.")
      return()
    }
    files <- input$backup_audio_files
    if (!is.data.frame(files) || !NROW(files) || !all(c("name", "datapath") %in% names(files))) {
      notice("Choose audio recordings first.")
      return()
    }
    if (NROW(files) > AUDIO_UPLOAD_MAX_FILES || sum(file.size(files$datapath), na.rm = TRUE) > AUDIO_UPLOAD_MAX_BATCH_BYTES) {
      notice(sprintf("Choose up to %d recordings and 100 MiB per batch.", AUDIO_UPLOAD_MAX_FILES))
      return()
    }
    settings <- backup_state_settings(input)
    if (!isTRUE(settings$ok)) {
      notice(settings$message)
      return()
    }
    directory <- tempfile("batch-", tmpdir = session_dir)
    dir.create(directory, mode = "0700")
    staged <- stage_audio_uploads(files, directory)
    if (!nrow(staged$jobs)) {
      last_attempt(list(problems = staged$problems))
      unlink(directory, recursive = TRUE, force = TRUE)
      return()
    }
    jobs_file <- file.path(directory, "jobs.csv")
    readr::write_csv(staged$jobs[, c("path", "source_id", "display_name")], jobs_file)
    result_dir <- file.path(directory, "collection")
    progress_file <- file.path(directory, "output.log")
    command <- spec()
    child <- tryCatch(processx::process$new(command$cmd,
      c(command$prefix, "transcribe-batch", "--jobs", jobs_file, "--out-dir", result_dir,
        "--models", paste(models, collapse = ","), settings$args),
      stdout = progress_file, stderr = file.path(directory, "error.log"),
      env = c("current", TMPDIR = directory, TEMP = directory, TMP = directory), cleanup_tree = TRUE
    ), error = function(e) NULL)
    if (is.null(child)) {
      notice("The transcription worker could not start. Try again or import a prepared collection.")
      last_attempt(list(problems = staged$problems))
      unlink(directory, recursive = TRUE, force = TRUE)
      return()
    }
    process(list(child = child, dir = directory, result_dir = result_dir, inputs = staged$jobs$path,
      jobs_file = jobs_file, progress_file = progress_file, problems = staged$problems, n = nrow(staged$jobs),
      deadline = proc.time()[["elapsed"]] + AUDIO_TRANSCRIPTION_TIMEOUT_MINUTES * 60L))
  })

  stop_batch <- function(job, message) {
    if (job$child$is_alive()) job$child$kill_tree()
    process(NULL)
    last_attempt(list(problems = job$problems))
    notice(message)
    unlink(job$dir, recursive = TRUE, force = TRUE)
  }

  observeEvent(input$backup_audio_cancel, {
    job <- process()
    if (!is.null(job)) stop_batch(job, "Transcription cancelled. Earlier results are still available.")
  })

  observe({
    job <- process()
    if (is.null(job)) return()
    if (job$child$is_alive()) {
      if (proc.time()[["elapsed"]] >= job$deadline) {
        stop_batch(job, sprintf("This batch reached the %d-minute limit. Try fewer or shorter recordings.", AUDIO_TRANSCRIPTION_TIMEOUT_MINUTES))
      } else {
        invalidateLater(500, session)
      }
      return()
    }
    if (identical(job$child$get_exit_status(), 75L)) {
      stop_batch(job, "The audio worker is busy with another batch. Try again in a few minutes.")
      return()
    }
    process(NULL)
    result <- tryCatch(validate_collection_dir(job$result_dir), error = function(e) list(ok = FALSE))
    labels <- result
    rejected <- Filter(function(item) !isTRUE(item$ready), result$items)
    labels$items <- lapply(rejected, function(item) {
      if (length(item$transcription_method) && !is.na(item$transcription_method) && !is.na(item$display_name)) {
        item$display_name <- paste(item$display_name, audio_model_labels(item$transcription_method), sep = " · ")
      }
      item
    })
    lines <- collection_status_lines(labels)
    last_attempt(list(problems = job$problems, lines = gsub(paste0(job$dir, .Platform$file.sep), "", lines, fixed = TRUE)))
    if (!isTRUE(result$ok)) {
      notice("This batch produced no ready analyses. Earlier results are still available.")
      unlink(job$dir, recursive = TRUE, force = TRUE)
      return()
    }
    previous <- isolate(report())
    report(result)
    unlink(c(job$inputs, job$jobs_file))
    if (!is.null(previous)) unlink(dirname(previous$root), recursive = TRUE, force = TRUE)
    ready <- sum(vapply(result$items, function(item) isTRUE(item$ready), logical(1)))
    notice(sprintf("%d %s ready. Select a result or open Analyzer Kit to compare methods.", ready,
      if (ready == 1L) "analysis" else "analyses"))
  })

  catalog <- reactive({
    rows <- collection_song_table(report())
    if (!NROW(rows)) return(rows)
    rows$display_name <- paste(rows$display_name, audio_model_labels(rows$transcription_method), sep = " · ")
    rows
  })

  output$backup_audio_status <- renderUI({
    req(identical(input$data_source, "audio"))
    job <- process()
    attempt <- last_attempt()
    lines <- c(attempt$problems, attempt$lines)
    if (!is.null(job)) invalidateLater(500, session)
    tagList(
      if (!is.null(job)) p(class = "backup-note", role = "status", audio_progress_status(job)),
      if (!is.null(notice())) p(class = "backup-note", role = "status", notice()),
      if (length(lines)) tags$ul(class = "backup-note", lapply(lines, tags$li)),
      if (!is.null(report())) downloadButton("backup_audio_zip", "Download prepared collection ZIP")
    )
  })

  output$backup_audio_zip <- downloadHandler(
    filename = function() "audio-analysis-collection.zip",
    content = function(file) {
      req(report())
      write_audio_collection_zip(report(), file)
    }
  )

  list(catalog = catalog)
}
