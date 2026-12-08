load_reference_history <- function(data_dir) {
  filename <- "reference-history-index.csv"
  index_path <- find_existing(file.path(c(data_dir, "data", file.path("shiny", "data")), filename))
  index <- tibble::tibble(midi_md5 = character(), status = character())
  if (!is.null(index_path)) {
    index <- readr::read_csv(index_path, col_types = readr::cols(
      .default = readr::col_character(), n_states = readr::col_integer(), n_transitions = readr::col_integer()
    ))
  }

  # Read the two larger tables only when a reference piece or cohort needs them.
  tables <- NULL
  read_windows <- function(name) {
    file <- file.path(dirname(index_path), name)
    if (!file.exists(file)) return(list(rows = tibble::tibble(), groups = list()))
    rows <- readr::read_csv(file, show_col_types = FALSE, guess_max = Inf,
      col_types = readr::cols(midi_md5 = readr::col_character(), song_id = readr::col_character()),
      na = c("", "NA", "NaN", "None"))
    list(rows = coerce_validation_flags(rows), groups = split(seq_len(nrow(rows)), rows$midi_md5))
  }

  lookup <- function(hash) {
    empty <- list(ok = FALSE, status = "unavailable", note = NULL, timing_source = NA_character_,
      timing_note = NA_character_, states = tibble::tibble(), transitions = tibble::tibble())
    if (length(hash) != 1L || is.na(hash) || !NROW(index)) return(empty)
    key <- match(hash, index$midi_md5)
    if (is.na(key)) return(empty)
    entry <- index[key, , drop = FALSE]
    if (!identical(entry$status[[1]], "ready")) {
      empty$status <- entry$status[[1]]
      empty$note <- if (identical(empty$status, "missing")) {
        "The matched MIDI was unavailable for the newer analysis."
      } else {
        detail <- entry$detail[[1]]
        if (!is.na(detail) && nzchar(detail)) detail else "The matched MIDI could not be analyzed."
      }
      return(empty)
    }

    if (is.null(tables)) {
      tables <<- list(states = read_windows("reference-states.csv.gz"),
        transitions = read_windows("reference-transitions.csv.gz"))
    }
    states <- tables$states$rows[tables$states$groups[[hash]], , drop = FALSE]
    transitions <- tables$transitions$rows[tables$transitions$groups[[hash]], , drop = FALSE]
    if (!NROW(states) || !NROW(transitions) || NROW(states) != entry$n_states[[1]] ||
        NROW(transitions) != entry$n_transitions[[1]]) {
      empty$note <- "The newer state and transition tables are incomplete for this file."
      return(empty)
    }
    list(ok = TRUE, status = "ready", note = NULL, timing_source = entry$timing_source[[1]],
      timing_note = entry$timing_note[[1]], states = states, transitions = transitions)
  }

  list(index = index, lookup = lookup)
}

reference_history_coverage <- function(history, songs) {
  index <- history$index
  ready <- index$midi_md5[index$status %in% "ready"]
  c(files = length(ready), tracks = sum(songs$midi_md5 %in% ready))
}
