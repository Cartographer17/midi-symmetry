# Precomputed state and transition histories for the reference extract.
# windows.csv stays the older production-window product.
# These tables are optional until the offline batch has written them.

reference_histories <- new.env(parent = emptyenv())

reference_history_dir <- function() {
  override <- getOption("midi_symmetry.reference_histories", default = NULL)
  if (!is.null(override) && nzchar(as.character(override))) return(as.character(override))
  candidates <- c(
    file.path("data", "reference_histories"),
    file.path("shiny", "data", "reference_histories")
  )
  hit <- candidates[file.exists(file.path(candidates, "states.csv.gz"))]
  if (!length(hit)) return(NA_character_)
  hit[[1]]
}

ensure_reference_histories <- function() {
  if (isTRUE(reference_histories$loaded)) return(invisible(reference_histories))
  reference_histories$loaded <- TRUE
  reference_histories$ids <- character()
  reference_histories$failures <- tibble::tibble(
    song_id = character(), midi_md5 = character(), title = character(), reason = character()
  )
  reference_histories$states <- NULL
  reference_histories$transitions <- NULL
  reference_histories$provenance <- NULL
  root <- reference_history_dir()
  if (is.na(root) || !file.exists(file.path(root, "states.csv.gz"))) return(invisible(reference_histories))
  reference_histories$states <- readr::read_csv(
    file.path(root, "states.csv.gz"), show_col_types = FALSE,
    na = c("", "NA", "NaN", "None"), guess_max = Inf
  )
  trans_path <- file.path(root, "transitions.csv.gz")
  if (file.exists(trans_path)) {
    reference_histories$transitions <- readr::read_csv(
      trans_path, show_col_types = FALSE,
      na = c("", "NA", "NaN", "None"), guess_max = Inf
    )
  }
  fail_path <- file.path(root, "failures.csv")
  if (file.exists(fail_path)) {
    reference_histories$failures <- readr::read_csv(fail_path, show_col_types = FALSE)
  }
  prov_path <- file.path(root, "provenance.json")
  if (file.exists(prov_path)) {
    reference_histories$provenance <- jsonlite::fromJSON(prov_path)
  }
  if (!is.null(reference_histories$states) && "song_id" %in% names(reference_histories$states)) {
    reference_histories$ids <- unique(as.character(reference_histories$states$song_id))
  }
  invisible(reference_histories)
}

reference_history_status <- function(song_id) {
  ensure_reference_histories()
  song_id <- as.character(song_id %||% "")
  if (length(song_id) != 1 || !nzchar(song_id)) return(list(kind = "absent", reason = NA_character_))
  fails <- reference_histories$failures
  if (!is.null(fails) && nrow(fails) && song_id %in% as.character(fails$song_id)) {
    reason <- as.character(fails$reason[match(song_id, as.character(fails$song_id))])
    return(list(kind = "failed", reason = reason[[1]]))
  }
  if (song_id %in% reference_histories$ids) return(list(kind = "ready", reason = NA_character_))
  list(kind = "absent", reason = NA_character_)
}

reference_history_bundle <- function(song_id) {
  ensure_reference_histories()
  song_id <- as.character(song_id)
  states <- reference_histories$states
  transitions <- reference_histories$transitions
  if (is.null(states)) return(NULL)
  states <- states[as.character(states$song_id) == song_id, , drop = FALSE]
  if (!nrow(states)) return(NULL)
  if (!is.null(transitions)) {
    transitions <- transitions[as.character(transitions$song_id) == song_id, , drop = FALSE]
  }
  list(states = states, transitions = transitions)
}

reference_history_summary <- function() {
  ensure_reference_histories()
  prov <- reference_histories$provenance
  if (is.null(prov)) return(NULL)
  prov
}
