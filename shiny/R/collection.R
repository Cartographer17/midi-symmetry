# Collection import and Module 3 comparison.
# These helpers do not rescore, re-threshold, or change reference-corpus values.
# Live audio transcription in the hosted app stays off. Installing a
# transcription package is not evidence that a hosted run succeeded.

HOSTED_AUDIO_ENABLED <- FALSE

hosted_audio_enabled <- function() {
  evidence <- isTRUE(getOption("midi_symmetry.hosted_transcription_evidence", FALSE))
  isTRUE(HOSTED_AUDIO_ENABLED) && evidence
}

# Scores that use beat-class position inside the bar, or an aggregate that
# includes those scores. A uniform tempo mistake moves notes in beat space
# relative to the bar, so these are not interpreted when the grid is only
# an assumed default. Pitch-class distributions, sequential melodic scores,
# and equal-time chroma form are not in this set.
BEAT_GRID_MEASUREMENTS <- c(
  "rhythmic_rotational_symmetry",
  "rhythmic_reflection_symmetry",
  "overall_rhythmic_symmetry",
  "R_s",
  "R_b",
  "rhythmic_symmetry_breaking",
  "combined_rhythm_pitch_breaking",
  "average_breaking_strength",
  "maximum_breaking_strength",
  "variance_breaking_strength",
  "n_major_breaking_events",
  "mean_rhythm_window_symmetry"
)

WINDOW_ALIGNMENT_TOLERANCE_S <- 0.05

measurement_kind <- function(key) {
  if (key %in% c(
    "pitch_transpositional_symmetry", "pitch_inversion_symmetry",
    "pitch_class_transposition_distribution_similarity",
    "pitch_class_inversion_distribution_similarity"
  )) {
    return("pitch-class distribution")
  }
  if (key %in% c(
    "melodic_transposition_symmetry", "melodic_inversion_symmetry",
    "sequential_contour_symmetry"
  )) {
    return("sequential melody")
  }
  if (key %in% c("temporal_phrase_reflection_symmetry", "repetition_self_similarity")) {
    return("equal-time form")
  }
  if (key %in% BEAT_GRID_MEASUREMENTS) return("beat or bar grid")
  "song-level aggregate"
}

measurement_catalog <- local({
  cached <- NULL
  function() {
    if (!is.null(cached)) return(cached)
    rows <- list()
    add <- function(key, title, definition, range, direction) {
      rows[[length(rows) + 1]] <<- tibble::tibble(
        key = key,
        title = title,
        definition = definition,
        range = range,
        direction = direction,
        kind = measurement_kind(key),
        beat_dependent = key %in% BEAT_GRID_MEASUREMENTS
      )
    }
    for (i in seq_len(nrow(METRIC_CATALOG))) {
      add(
        METRIC_CATALOG$key[[i]],
        METRIC_CATALOG$title[[i]],
        METRIC_CATALOG$definition[[i]],
        METRIC_CATALOG$range[[i]],
        METRIC_CATALOG$direction[[i]]
      )
      alias <- METRIC_CATALOG$canonical[[i]]
      if (!identical(alias, METRIC_CATALOG$key[[i]])) {
        add(
          alias,
          paste0(METRIC_CATALOG$title[[i]], " (alias ", alias, ")"),
          paste0(
            "Stored alias of ", METRIC_CATALOG$key[[i]], ". ",
            METRIC_CATALOG$definition[[i]]
          ),
          METRIC_CATALOG$range[[i]],
          METRIC_CATALOG$direction[[i]]
        )
      }
    }
    if (exists("SEQUENTIAL_CATALOG", inherits = TRUE)) {
      for (i in seq_len(nrow(SEQUENTIAL_CATALOG))) {
        add(
          SEQUENTIAL_CATALOG$key[[i]],
          SEQUENTIAL_CATALOG$title[[i]],
          SEQUENTIAL_CATALOG$definition[[i]],
          SEQUENTIAL_CATALOG$range[[i]],
          SEQUENTIAL_CATALOG$direction[[i]]
        )
      }
    }
    add(
      "ioi_palindrome_symmetry",
      "Inter-onset palindrome",
      paste(
        "Symmetry of the inter-onset interval sequence against its reverse.",
        "A uniform change of tempo scales every interval and does not by itself change this score.",
        "It is not a pitch-class distribution and not a sequential melodic transposition."
      ),
      "[0, 1]",
      "Higher = more symmetric"
    )
    add(
      "sequential_contour_symmetry",
      "Sequential contour symmetry",
      paste(
        "Ordered melodic contour compared with its retrograde.",
        "This is a sequential shape, not a pitch-class histogram."
      ),
      "[0, 1]",
      "Higher = more symmetric"
    )
    cached <<- dplyr::bind_rows(rows)
    cached
  }
})

measurement_info <- function(key) {
  catalog <- measurement_catalog()
  hit <- catalog[catalog$key == key, , drop = FALSE]
  if (nrow(hit) == 0) {
    return(list(
      key = key,
      title = key,
      definition = "No gloss is stored for this column.",
      range = "",
      direction = "",
      kind = measurement_kind(key),
      beat_dependent = key %in% BEAT_GRID_MEASUREMENTS
    ))
  }
  as.list(hit[1, ])
}

offered_measurement_keys <- function(df) {
  if (is.null(df) || !ncol(df)) return(character())
  unique(intersect(measurement_catalog()$key, names(df)))
}

measurement_choice_labels <- function(keys) {
  catalog <- measurement_catalog()
  titles <- catalog$title[match(keys, catalog$key)]
  titles[is.na(titles)] <- keys[is.na(titles)]
  stats::setNames(keys, paste0(titles, " (", keys, ")"))
}

reference_comparison_frame <- function(songs) {
  if (is.null(songs) || !nrow(songs)) return(songs)
  out <- songs
  song_id <- if ("song_id" %in% names(out)) as.character(out$song_id) else as.character(seq_len(nrow(out)))
  out$item_id <- song_id
  track <- if ("msd_track_id" %in% names(out)) as.character(out$msd_track_id) else rep(NA_character_, nrow(out))
  out$source_id <- ifelse(!is.na(track) & nzchar(track), track, song_id)
  genre <- if ("genre" %in% names(out)) as.character(out$genre) else rep(NA_character_, nrow(out))
  out$group_label <- ifelse(is.na(genre), "", genre)
  out$result_origin <- "reference"
  out$timing_source <- "supplied"
  out$timing_note <- paste(
    "Research extract. Each score uses the MIDI timing stored for that file.",
    "This view does not re-estimate tempo."
  )
  out$transcription_method <- NA_character_
  out$input_kind <- "reference_extract"
  title <- if ("title" %in% names(out)) as.character(out$title) else rep(NA_character_, nrow(out))
  out$display_name <- ifelse(!is.na(title) & nzchar(title), title, song_id)
  out$bundle_dir <- NA_character_
  out$velocity_policy <- "midi_velocity"
  out$attribution <- NA_character_
  out
}

apply_text_filter <- function(df, text) {
  query <- trimws(as.character(text %||% ""))
  if (!nzchar(query) || identical(query, "NA")) return(df)
  if (is.null(df) || !nrow(df)) return(df)
  needle <- tolower(query)
  cols <- intersect(
    c("artist", "title", "song_id", "item_id", "source_id", "display_name", "group_label", "transcription_method"),
    names(df)
  )
  if (!length(cols)) return(df[0, , drop = FALSE])
  hit <- rep(FALSE, nrow(df))
  for (col in cols) {
    values <- tolower(as.character(df[[col]]))
    values[is.na(values)] <- ""
    hit <- hit | grepl(needle, values, fixed = TRUE)
  }
  df[hit, , drop = FALSE]
}

comparison_view <- function(df, measurement, group_a, group_b,
                            text = "", inspection_ids = character(),
                            group_col = "group_label", id_col = "item_id") {
  empty_stats <- list(
    group_a = as.character(group_a %||% ""),
    group_b = as.character(group_b %||% ""),
    n_a = 0L,
    n_b = 0L,
    median_a = NA_real_,
    median_b = NA_real_,
    difference = NA_real_,
    interpret = TRUE
  )
  fail <- function(message) {
    list(
      ok = FALSE,
      message = message,
      stats = empty_stats,
      records = tibble::tibble(),
      download = tibble::tibble(),
      side = tibble::tibble(),
      info = NULL,
      interpret = TRUE,
      restriction = NULL
    )
  }
  if (is.null(df) || !nrow(df)) return(fail("No rows are loaded for this dataset."))
  if (length(measurement) != 1 || is.null(measurement) || !nzchar(measurement %||% "")) {
    return(fail("Choose a measurement."))
  }
  if (!measurement %in% names(df)) return(fail("That measurement is not on this dataset."))
  if (!group_col %in% names(df) || !id_col %in% names(df)) {
    return(fail("This dataset has no group or item id column."))
  }
  info <- measurement_info(measurement)
  filtered <- apply_text_filter(df, text)
  groups <- as.character(filtered[[group_col]])
  groups[is.na(groups)] <- ""
  group_a <- as.character(group_a %||% "")
  group_b <- as.character(group_b %||% "")
  in_groups <- groups %in% c(group_a, group_b)
  grouped <- filtered[in_groups, , drop = FALSE]
  values <- suppressWarnings(as.numeric(grouped[[measurement]]))
  finite <- is.finite(values)
  records <- grouped[finite, , drop = FALSE]
  records$value <- values[finite]
  assumed <- "timing_source" %in% names(grouped) &&
    any(grouped$timing_source == "assumed-default", na.rm = TRUE)
  interpret <- !(isTRUE(info$beat_dependent) && assumed)
  restriction <- if (!interpret) {
    paste(
      "This measurement uses the bar grid. At least one piece in the selected groups",
      "has an assumed default tempo or meter, which is not a recovered tempo or meter.",
      "The medians are withheld from interpretation. Pitch-class distributions,",
      "sequential melodic scores, and equal-time form scores are not restricted by this rule."
    )
  } else {
    NULL
  }
  records$comparison_note <- if (interpret) {
    "Included in the active comparison."
  } else {
    "Beat or bar comparison restricted because timing is an assumed default."
  }
  stats_for <- function(label) {
    vals <- records$value[as.character(records[[group_col]]) == label]
    list(n = length(vals), median = if (length(vals)) stats::median(vals) else NA_real_)
  }
  part_a <- stats_for(group_a)
  part_b <- stats_for(group_b)
  difference <- if (is.finite(part_a$median) && is.finite(part_b$median)) {
    part_b$median - part_a$median
  } else {
    NA_real_
  }
  inspection_ids <- as.character(inspection_ids %||% character())
  inspection_ids <- inspection_ids[!is.na(inspection_ids) & nzchar(inspection_ids)]
  side <- records[as.character(records[[id_col]]) %in% inspection_ids, , drop = FALSE]
  list(
    ok = TRUE,
    message = NULL,
    info = info,
    interpret = interpret,
    restriction = restriction,
    stats = list(
      group_a = group_a,
      group_b = group_b,
      n_a = as.integer(part_a$n),
      n_b = as.integer(part_b$n),
      median_a = part_a$median,
      median_b = part_b$median,
      difference = difference,
      interpret = interpret
    ),
    records = records,
    download = records,
    side = side
  )
}

match_window_bounds <- function(rows_a, rows_b, seconds_per_beat_a, seconds_per_beat_b,
                                tolerance_s = WINDOW_ALIGNMENT_TOLERANCE_S) {
  if (!is.finite(seconds_per_beat_a) || !is.finite(seconds_per_beat_b) ||
      seconds_per_beat_a <= 0 || seconds_per_beat_b <= 0) {
    stop("seconds_per_beat must be positive")
  }
  spans_b <- lapply(seq_len(nrow(rows_b)), function(i) {
    list(
      index = as.integer(rows_b$window_index[[i]]),
      start = as.numeric(rows_b$start_time[[i]]) * seconds_per_beat_b,
      end = as.numeric(rows_b$end_time[[i]]) * seconds_per_beat_b
    )
  })
  matches <- list()
  unmatched_a <- integer()
  used <- rep(FALSE, length(spans_b))
  if (nrow(rows_a)) {
    for (i in seq_len(nrow(rows_a))) {
      index_a <- as.integer(rows_a$window_index[[i]])
      start_a <- as.numeric(rows_a$start_time[[i]]) * seconds_per_beat_a
      end_a <- as.numeric(rows_a$end_time[[i]]) * seconds_per_beat_a
      found <- NA_integer_
      if (length(spans_b)) {
        for (j in seq_along(spans_b)) {
          if (used[[j]]) next
          if (abs(start_a - spans_b[[j]]$start) <= tolerance_s &&
              abs(end_a - spans_b[[j]]$end) <= tolerance_s) {
            found <- j
            break
          }
        }
      }
      if (is.na(found)) {
        unmatched_a <- c(unmatched_a, index_a)
      } else {
        used[[found]] <- TRUE
        matches[[length(matches) + 1]] <- list(
          window_a = index_a,
          window_b = spans_b[[found]]$index,
          start_seconds = start_a,
          end_seconds = end_a,
          same_index = identical(index_a, spans_b[[found]]$index)
        )
      }
    }
  }
  unmatched_b <- integer()
  if (length(spans_b)) {
    for (j in seq_along(spans_b)) {
      if (!used[[j]]) unmatched_b <- c(unmatched_b, spans_b[[j]]$index)
    }
  }
  list(
    matches = matches,
    unmatched_a = unmatched_a,
    unmatched_b = unmatched_b,
    tolerance_seconds = tolerance_s,
    note = paste(
      "Window indexes are not matched to each other.",
      "A pair is included only when both boundaries agree in seconds.",
      "Method disagreement on a matched window is disagreement, not a ground-truth error.",
      "Eight windows is the analyzer setting for each item's own span, not a claim that eight is optimal."
    )
  )
}

null_chr <- function(x) {
  if (is.null(x) || length(x) == 0) return(NA_character_)
  value <- x[[1]]
  if (is.null(value) || length(value) == 0 || is.na(value)) return(NA_character_)
  text <- as.character(value)
  if (!nzchar(text) || identical(text, "NULL")) return(NA_character_)
  text
}

item_song_ids <- function(dir) {
  read_ids <- function(path, column_required = TRUE) {
    frame <- tryCatch(
      readr::read_csv(path, show_col_types = FALSE, na = c("", "NA", "NaN", "None"), guess_max = Inf),
      error = function(e) NULL
    )
    if (is.null(frame)) return(list(ok = FALSE, message = paste("Could not read", basename(path))))
    if (!"song_id" %in% names(frame)) {
      if (column_required) return(list(ok = FALSE, message = paste(basename(path), "has no song_id.")))
      return(list(ok = TRUE, ids = character()))
    }
    ids <- as.character(frame$song_id)
    ids <- ids[!is.na(ids) & nzchar(ids)]
    list(ok = TRUE, ids = unique(ids), nrow = nrow(frame))
  }
  song <- read_ids(file.path(dir, "song.csv"))
  if (!isTRUE(song$ok)) return(song)
  if (!identical(song$nrow, 1L)) {
    return(list(ok = FALSE, message = "song.csv must contain exactly one row."))
  }
  states <- read_ids(file.path(dir, "states.csv"))
  if (!isTRUE(states$ok)) return(states)
  transitions <- read_ids(file.path(dir, "transitions.csv"))
  if (!isTRUE(transitions$ok)) return(transitions)
  manifest <- tryCatch(
    jsonlite::fromJSON(file.path(dir, "manifest.json"), simplifyVector = TRUE),
    error = function(e) NULL
  )
  if (is.null(manifest) || is.null(manifest$song_id) || !nzchar(as.character(manifest$song_id))) {
    return(list(ok = FALSE, message = "manifest.json has no song_id."))
  }
  ids <- unique(c(song$ids, states$ids, transitions$ids, as.character(manifest$song_id)))
  if (length(ids) != 1) {
    return(list(
      ok = FALSE,
      message = "song.csv, states.csv, transitions.csv, and manifest.json do not refer to the same item."
    ))
  }
  list(ok = TRUE, song_id = ids[[1]])
}

validate_collection_dir <- function(root) {
  root <- tryCatch(normalizePath(root, mustWork = TRUE), error = function(e) "")
  if (!nzchar(root)) {
    return(list(ok = FALSE, message = "The collection directory is not available.", items = list(), root = NULL))
  }
  manifest_path <- file.path(root, "collection_manifest.json")
  if (!file.exists(manifest_path)) {
    return(list(
      ok = FALSE,
      message = "The archive has no collection_manifest.json.",
      items = list(),
      root = root
    ))
  }
  manifest <- tryCatch(
    jsonlite::fromJSON(manifest_path, simplifyVector = TRUE),
    error = function(e) NULL
  )
  items_df <- if (is.null(manifest)) NULL else manifest$items
  if (is.null(items_df) || !nrow(items_df)) {
    return(list(ok = FALSE, message = "The collection manifest has no items.", items = list(), root = root))
  }
  parsed <- lapply(seq_len(nrow(items_df)), function(i) {
    row <- items_df[i, , drop = FALSE]
    item_id <- null_chr(row$item_id)
    directory <- null_chr(row$directory)
    status <- null_chr(row$status)
    entry <- list(
      item_id = item_id,
      source_id = null_chr(row$source_id),
      directory = directory,
      dir = if (is.na(directory)) NA_character_ else file.path(root, directory),
      status = status,
      error = null_chr(row$error),
      display_name = null_chr(row$display_name),
      group = null_chr(row$group),
      result_origin = null_chr(row$result_origin),
      timing_source = null_chr(row$timing_source),
      timing_note = null_chr(row$timing_note),
      transcription_method = null_chr(row$transcription_method),
      transcription_version = null_chr(row$transcription_version),
      model_id = null_chr(row$model_id),
      input_kind = null_chr(row$input_kind),
      attribution = null_chr(row$attribution),
      velocity_policy = null_chr(row$velocity_policy),
      input_sha256 = null_chr(row$input_sha256),
      ready = FALSE,
      problem = NA_character_,
      song_id = NA_character_
    )
    if (!identical(status, "ok")) {
      entry$problem <- if (!is.na(entry$error)) entry$error else "This item failed during processing."
      return(entry)
    }
    if (is.na(entry$dir) || !dir.exists(entry$dir)) {
      entry$problem <- "The item directory is missing."
      return(entry)
    }
    needed <- c("song.csv", "states.csv", "transitions.csv", "manifest.json")
    missing <- needed[!file.exists(file.path(entry$dir, needed))]
    if (length(missing)) {
      entry$problem <- paste("Missing", paste(missing, collapse = ", "))
      return(entry)
    }
    ids <- item_song_ids(entry$dir)
    if (!isTRUE(ids$ok)) {
      entry$problem <- ids$message
      return(entry)
    }
    if (!identical(ids$song_id, item_id)) {
      entry$problem <- "The analysis files refer to a different id than the collection manifest."
      return(entry)
    }
    entry$ready <- TRUE
    entry$song_id <- ids$song_id
    entry
  })
  list(
    ok = any(vapply(parsed, function(item) isTRUE(item$ready), logical(1))),
    message = NULL,
    items = parsed,
    root = root,
    collection_id = null_chr(manifest$collection_id)
  )
}

find_collection_root <- function(dest) {
  direct <- file.path(dest, "collection_manifest.json")
  if (file.exists(direct)) return(normalizePath(dest))
  children <- list.dirs(dest, recursive = FALSE, full.names = TRUE)
  for (child in children) {
    if (file.exists(file.path(child, "collection_manifest.json"))) return(normalizePath(child))
  }
  NULL
}

read_collection_zip <- function(zip_path, dest) {
  dir.create(dest, recursive = TRUE, showWarnings = FALSE)
  unzipped <- tryCatch(utils::unzip(zip_path, exdir = dest), error = function(e) NULL)
  if (is.null(unzipped)) {
    return(list(ok = FALSE, message = "The ZIP could not be opened.", items = list(), root = NULL))
  }
  root <- find_collection_root(dest)
  if (is.null(root)) {
    return(list(ok = FALSE, message = "The ZIP has no collection_manifest.json.", items = list(), root = NULL))
  }
  validate_collection_dir(root)
}

collection_song_table <- function(report) {
  ready <- Filter(function(item) isTRUE(item$ready), report$items)
  if (!length(ready)) return(tibble::tibble())
  rows <- lapply(ready, function(item) {
    song <- readr::read_csv(
      file.path(item$dir, "song.csv"),
      show_col_types = FALSE,
      na = c("", "NA", "NaN", "None"),
      guess_max = Inf
    )
    song$item_id <- item$item_id
    song$source_id <- item$source_id
    song$group_label <- if (is.na(item$group)) "" else item$group
    song$result_origin <- item$result_origin
    song$timing_source <- item$timing_source
    song$timing_note <- item$timing_note
    song$transcription_method <- item$transcription_method
    song$transcription_version <- item$transcription_version
    song$model_id <- item$model_id
    song$input_kind <- item$input_kind
    song$display_name <- if (is.na(item$display_name)) item$item_id else item$display_name
    song$bundle_dir <- item$dir
    song$attribution <- item$attribution
    song$velocity_policy <- item$velocity_policy
    song$input_sha256 <- item$input_sha256
    song
  })
  dplyr::bind_rows(rows)
}

collection_status_lines <- function(report) {
  if (is.null(report) || !length(report$items)) return(character())
  vapply(report$items, function(item) {
    label <- item$display_name
    if (is.na(label) || !nzchar(label)) label <- item$item_id
    state <- if (isTRUE(item$ready)) "ready" else "failed"
    detail <- item$problem
    if (is.na(detail) || !nzchar(detail)) detail <- ""
    paste0(label, ": ", state, if (nzchar(detail)) paste0(" — ", detail) else "")
  }, character(1))
}

collection_comparison_ui <- function(analysis) {
  frame <- reference_comparison_frame(analysis$songs)
  keys <- offered_measurement_keys(frame)
  selected <- if ("pitch_transpositional_symmetry" %in% keys) {
    "pitch_transpositional_symmetry"
  } else if (length(keys)) {
    keys[[1]]
  } else {
    NULL
  }
  groups <- character()
  if (!is.null(frame) && "group_label" %in% names(frame)) {
    groups <- sort(unique(frame$group_label))
    groups <- groups[!is.na(groups) & nzchar(groups)]
  }
  group_a <- if ("Rock" %in% groups) "Rock" else if (length(groups)) groups[[1]] else NULL
  group_b <- if ("Pop" %in% groups) "Pop" else if (length(groups) >= 2) groups[[2]] else group_a
  tagList(
    div(
      id = "collection-comparison",
      class = "mt-4",
      h2("Compare a dataset"),
      p(
        class = "ms-prose",
        "Choose the reference corpus or an imported collection. Plots, the median summary,",
        " the piece table, and the measurement download all use that dataset after the text filter",
        " and the two selected groups. Choosing pieces for a side-by-side comparison, or opening",
        " one piece in Symmetry state and Transitions, does not change those groups."
      ),
      p(
        class = "ms-prose",
        "Pitch-class distribution scores describe a histogram of pitch classes.",
        " Sequential melodic transposition and inversion describe an ordered melody.",
        " They are different measurements. Eight windows is how each item's own note span",
        " is divided. It is not a claim that eight windows is optimal, and the same window",
        " number on two transcriptions is not automatically the same audio interval."
      )
    ),
    bslib::layout_sidebar(
      sidebar = sidebar(
        width = 320,
        radioButtons(
          "cmp_dataset",
          "Active dataset",
          choices = c("Reference corpus" = "reference", "Imported collection" = "collection"),
          selected = "reference"
        ),
        selectInput("cmp_measurement", "Measurement", choices = measurement_choice_labels(keys), selected = selected),
        selectInput("cmp_group_a", "Group A", choices = groups, selected = group_a),
        selectInput("cmp_group_b", "Group B", choices = groups, selected = group_b),
        textInput("cmp_query", "Filter pieces", placeholder = "Artist, title, or id"),
        selectizeInput(
          "cmp_inspect",
          "Pieces for side-by-side comparison",
          choices = NULL,
          multiple = TRUE
        ),
        actionButton("cmp_open", "Open one selected piece in Symmetry state and Transitions"),
        hr(),
        downloadButton("cmp_dl_measurements", "Download measurement table"),
        downloadButton("cmp_dl_side", "Download side-by-side rows"),
        downloadButton("cmp_dl_bundles", "Download analysis files")
      ),
      tagList(
        uiOutput("cmp_definition"),
        uiOutput("cmp_summary"),
        bslib::card(
          class = "mt-3",
          full_screen = TRUE,
          bslib::card_header("Group distributions"),
          bslib::card_body(plotly::plotlyOutput("cmp_plot", height = "420px"))
        ),
        bslib::card(
          class = "mt-3",
          bslib::card_header("Pieces behind the comparison"),
          bslib::card_body(DT::DTOutput("cmp_table"))
        ),
        bslib::card(
          class = "mt-3 mb-4",
          bslib::card_header("Side-by-side and same-recording versions"),
          bslib::card_body(tagList(uiOutput("cmp_side"), uiOutput("cmp_versions")))
        )
      )
    )
  )
}

register_collection <- function(input, output, session, analysis) {
  collection_state <- reactiveValues(
    root = NULL,
    report = NULL,
    table = NULL,
    opened = FALSE,
    song = NULL,
    states = NULL,
    transitions = NULL,
    manifest = NULL,
    display_name = NULL,
    song_id = NULL,
    dir = NULL,
    origin = NULL,
    timing_source = NULL,
    message = NULL,
    generation = 0L,
    loaded_token = 0L,
    fixture_loaded = FALSE
  )
  session_dir <- tempfile("midi-symmetry-collection-")
  dir.create(session_dir, recursive = TRUE, showWarnings = FALSE)
  session$onSessionEnded(function() {
    unlink(session_dir, recursive = TRUE, force = TRUE)
  })

  apply_report <- function(report) {
    collection_state$report <- report
    collection_state$root <- report$root
    collection_state$table <- if (isTRUE(report$ok)) collection_song_table(report) else tibble::tibble()
    collection_state$loaded_token <- collection_state$loaded_token + 1L
    collection_state$message <- NULL
  }

  observe({
    fixture <- getOption("midi_symmetry.test_collection_dir", default = NULL)
    if (is.null(fixture) || !nzchar(as.character(fixture))) return()
    if (isTRUE(collection_state$fixture_loaded)) return()
    collection_state$fixture_loaded <- TRUE
    apply_report(validate_collection_dir(fixture))
  }, priority = 90)

  observeEvent(input$collection_zip, {
    info <- input$collection_zip
    if (is.null(info)) return()
    dest <- file.path(session_dir, paste0("import-", collection_state$loaded_token + 1L))
    report <- tryCatch(
      read_collection_zip(info$datapath, dest),
      error = function(e) list(ok = FALSE, message = "The ZIP could not be read.", items = list(), root = NULL)
    )
    apply_report(report)
    updateRadioButtons(session, "cmp_dataset", selected = "collection")
  }, ignoreInit = TRUE)

  active_frame <- reactive({
    dataset <- input$cmp_dataset %||% "reference"
    if (identical(dataset, "collection")) return(collection_state$table)
    reference_comparison_frame(analysis$songs)
  })

  observeEvent(list(input$cmp_dataset, collection_state$loaded_token), {
    frame <- active_frame()
    keys <- offered_measurement_keys(frame)
    if (length(keys)) {
      selected <- input$cmp_measurement
      if (is.null(selected) || !selected %in% keys) {
        selected <- if ("pitch_transpositional_symmetry" %in% keys) {
          "pitch_transpositional_symmetry"
        } else {
          keys[[1]]
        }
      }
      updateSelectInput(session, "cmp_measurement", choices = measurement_choice_labels(keys), selected = selected)
    }
    labels <- character()
    if (!is.null(frame) && "group_label" %in% names(frame)) {
      labels <- sort(unique(as.character(frame$group_label)))
      labels <- labels[!is.na(labels) & nzchar(labels)]
    }
    if (!length(labels)) return()
    if (identical(input$cmp_dataset, "collection")) {
      group_a <- labels[[1]]
      group_b <- labels[[min(2L, length(labels))]]
    } else {
      group_a <- if ("Rock" %in% labels) "Rock" else labels[[1]]
      group_b <- if ("Pop" %in% labels) "Pop" else labels[[min(2L, length(labels))]]
    }
    if (!is.null(input$cmp_group_a) && input$cmp_group_a %in% labels) group_a <- input$cmp_group_a
    if (!is.null(input$cmp_group_b) && input$cmp_group_b %in% labels) group_b <- input$cmp_group_b
    updateSelectInput(session, "cmp_group_a", choices = labels, selected = group_a)
    updateSelectInput(session, "cmp_group_b", choices = labels, selected = group_b)
  }, ignoreInit = FALSE)

  current_view <- reactive({
    dataset <- input$cmp_dataset %||% "reference"
    frame <- active_frame()
    if (identical(dataset, "collection") && (is.null(frame) || !nrow(frame))) {
      message <- "Import a prepared collection ZIP. The reference corpus is a separate dataset."
      if (!is.null(collection_state$report) && length(collection_state$report$items)) {
        failed <- collection_status_lines(collection_state$report)
        if (length(failed)) message <- paste(c(message, failed), collapse = " ")
      }
      missed <- comparison_view(tibble::tibble(), input$cmp_measurement, input$cmp_group_a, input$cmp_group_b)
      missed$message <- message
      return(missed)
    }
    comparison_view(
      frame,
      input$cmp_measurement,
      input$cmp_group_a,
      input$cmp_group_b,
      text = input$cmp_query %||% "",
      inspection_ids = input$cmp_inspect %||% character()
    )
  })

  record_signature <- reactive({
    view <- current_view()
    if (!isTRUE(view$ok) || !nrow(view$records)) return("")
    paste(view$records$item_id, collapse = "\n")
  })

  observeEvent(record_signature(), {
    view <- current_view()
    if (!isTRUE(view$ok)) return()
    ids <- as.character(view$records$item_id)
    labels <- as.character(view$records$display_name)
    labels[is.na(labels) | !nzchar(labels)] <- ids[is.na(labels) | !nzchar(labels)]
    selected <- intersect(as.character(input$cmp_inspect %||% character()), ids)
    updateSelectizeInput(session, "cmp_inspect", choices = stats::setNames(ids, labels), selected = selected)
  }, ignoreInit = TRUE)

  output$collection_import_status <- renderUI({
    if (!identical(input$data_source, "collection")) return(NULL)
    lines <- collection_status_lines(collection_state$report)
    if (!length(lines) && is.null(collection_state$report)) {
      return(p(class = "upload-note", "No collection is imported yet."))
    }
    tagList(
      p(class = "upload-note", "Each line is one item. A failed item stays listed. Ready items can be compared and opened."),
      tags$ul(class = "upload-note", lapply(lines, tags$li)),
      if (!is.null(collection_state$message) && nzchar(collection_state$message)) {
        p(class = "caveat", collection_state$message)
      }
    )
  })

  output$cmp_definition <- renderUI({
    key <- input$cmp_measurement
    if (is.null(key) || !nzchar(key)) return(NULL)
    info <- measurement_info(key)
    div(
      class = "ms-prose",
      p(tags$strong(info$title), " ", tags$code(info$key)),
      p(info$definition),
      p(
        "Kind: ", info$kind, ". ",
        if (nzchar(info$range %||% "")) paste0("Range: ", info$range, ". ") else "",
        info$direction %||% ""
      ),
      if (identical(info$kind, "pitch-class distribution")) {
        p("This is a distribution of pitch classes, not a sequential melodic transformation.")
      },
      if (identical(info$kind, "sequential melody")) {
        p("This is a sequential melodic transformation, not a pitch-class distribution.")
      }
    )
  })

  output$cmp_summary <- renderUI({
    dataset <- input$cmp_dataset %||% "reference"
    dataset_label <- if (identical(dataset, "collection")) "imported collection" else "reference corpus"
    view <- current_view()
    if (!isTRUE(view$ok)) {
      return(div(class = "caveat", p(view$message)))
    }
    stats <- view$stats
    query <- trimws(input$cmp_query %||% "")
    filter_label <- if (nzchar(query)) query else "(none)"
    tagList(
      p(
        id = "cmp-active-dataset",
        tags$strong("Active dataset: "), dataset_label,
        ". Text filter: ", filter_label,
        ". Groups: ", stats$group_a, " and ", stats$group_b, "."
      ),
      tags$ul(
        tags$li(sprintf(
          "Usable observations in %s: %d. Median: %s.",
          stats$group_a, stats$n_a, fmt_num(stats$median_a)
        )),
        tags$li(sprintf(
          "Usable observations in %s: %d. Median: %s.",
          stats$group_b, stats$n_b, fmt_num(stats$median_b)
        )),
        tags$li(sprintf(
          "Median difference (group B minus group A): %s.",
          fmt_num(stats$difference)
        ))
      ),
      if (!is.null(view$restriction)) div(class = "caveat", p(view$restriction)),
      p(class = "text-muted", "The piece table and the measurement download use these same rows.")
    )
  })

  output$cmp_plot <- plotly::renderPlotly({
    view <- current_view()
    if (!isTRUE(view$ok)) return(empty_plot("No active comparison."))
    if (!isTRUE(view$interpret)) {
      return(empty_plot("Beat and bar comparison restricted for an assumed default grid."))
    }
    records <- view$records
    if (!nrow(records)) return(empty_plot("No finite values in the selected groups."))
    hover <- paste0(
      records$display_name, "<br>",
      "group ", records$group_label, "<br>",
      fmt_num(records$value), "<br>",
      records$result_origin
    )
    plot_df <- tibble::tibble(
      group_label = as.character(records$group_label),
      value = records$value,
      hover = hover
    )
    chart <- ggplot2::ggplot(plot_df, ggplot2::aes(x = group_label, y = value, text = hover)) +
      ggplot2::geom_boxplot(outlier.shape = NA, width = 0.55, fill = "#d4e6f1") +
      ggplot2::geom_jitter(width = 0.12, height = 0, alpha = 0.45, size = 1.3, color = "#1b4f72") +
      ggplot2::labs(
        x = "Group",
        y = view$info$title,
        title = NULL
      ) +
      ggplot2::theme_minimal(base_size = 13)
    plotly::ggplotly(chart, tooltip = "text")
  })

  output$cmp_table <- DT::renderDT({
    view <- current_view()
    validate(need(isTRUE(view$ok), view$message %||% "No active comparison."))
    show <- view$records
    keep <- intersect(
      c(
        "item_id", "source_id", "display_name", "artist", "title", "group_label",
        "result_origin", "timing_source", "transcription_method", "input_kind",
        "value", "comparison_note"
      ),
      names(show)
    )
    DT::datatable(
      show[, keep, drop = FALSE],
      rownames = FALSE,
      filter = "none",
      options = list(pageLength = 8, scrollX = TRUE, searching = FALSE)
    )
  })

  output$cmp_side <- renderUI({
    view <- current_view()
    if (!isTRUE(view$ok)) return(NULL)
    if (!nrow(view$side)) {
      return(p("Select pieces from the filtered comparison to put their measurement side by side. The group medians stay as they are."))
    }
    rows <- lapply(seq_len(nrow(view$side)), function(i) {
      row <- view$side[i, ]
      tags$tr(
        tags$td(row$display_name),
        tags$td(row$group_label),
        tags$td(row$result_origin),
        tags$td(row$timing_source),
        tags$td(fmt_num(row$value))
      )
    })
    tagList(
      p(tags$strong(view$info$title), " for the selected pieces."),
      tags$table(
        class = "table table-sm",
        tags$thead(tags$tr(
          tags$th("Piece"), tags$th("Group"), tags$th("Result"), tags$th("Timing"), tags$th("Value")
        )),
        tags$tbody(rows)
      )
    )
  })

  output$cmp_versions <- renderUI({
    view <- current_view()
    if (!isTRUE(view$ok) || !nrow(view$records) || !"source_id" %in% names(view$records)) return(NULL)
    counts <- table(view$records$source_id)
    shared <- names(counts)[counts > 1]
    if (!length(shared)) return(NULL)
    notes <- lapply(shared, function(source_id) {
      rows <- view$records[view$records$source_id == source_id, , drop = FALSE]
      names <- paste(unique(rows$display_name), collapse = ", ")
      alignment <- NULL
      if (nrow(rows) >= 2 && all(!is.na(rows$bundle_dir)) && all(nzchar(rows$bundle_dir))) {
        tempo_a <- suppressWarnings(as.numeric(rows$tempo_bpm[[1]]))
        tempo_b <- suppressWarnings(as.numeric(rows$tempo_bpm[[2]]))
        states_a <- tryCatch(
          readr::read_csv(file.path(rows$bundle_dir[[1]], "states.csv"), show_col_types = FALSE),
          error = function(e) NULL
        )
        states_b <- tryCatch(
          readr::read_csv(file.path(rows$bundle_dir[[2]], "states.csv"), show_col_types = FALSE),
          error = function(e) NULL
        )
        if (!is.null(states_a) && !is.null(states_b) && is.finite(tempo_a) && is.finite(tempo_b) && tempo_a > 0 && tempo_b > 0) {
          matched <- match_window_bounds(states_a, states_b, 60 / tempo_a, 60 / tempo_b)
          assumed <- any(rows$timing_source == "assumed-default", na.rm = TRUE)
          alignment <- paste0(
            length(matched$matches), " window pair(s) share boundaries in seconds. ",
            length(matched$unmatched_a), " and ", length(matched$unmatched_b),
            " windows are unmatched. ",
            if (assumed) "Those seconds use the tempo recorded on each file, including an assumed default. " else "",
            "Disagreement between methods is not treated as an error."
          )
        }
      }
      tags$li(
        tags$strong(source_id), " has ", nrow(rows), " versions in this comparison (", names, "). ",
        "They stay separate pieces. Window numbers are equal divisions of each version's own note span, not a shared audio interval. ",
        alignment %||% ""
      )
    })
    tags$div(tags$p(tags$strong("Same-recording versions")), tags$ul(notes))
  })

  write_view_csv <- function(frame, file) {
    if (is.null(frame) || !nrow(frame)) {
      readr::write_csv(tibble::tibble(), file)
      return()
    }
    keep <- frame
    drop <- intersect(c("bundle_dir"), names(keep))
    if (length(drop)) keep <- keep[, setdiff(names(keep), drop), drop = FALSE]
    readr::write_csv(keep, file)
  }

  output$cmp_dl_measurements <- downloadHandler(
    filename = function() "comparison_measurements.csv",
    content = function(file) {
      view <- current_view()
      validate(need(isTRUE(view$ok), "No active comparison."))
      write_view_csv(view$download, file)
    }
  )
  output$cmp_dl_side <- downloadHandler(
    filename = function() "side_by_side_measurements.csv",
    content = function(file) {
      view <- current_view()
      validate(need(isTRUE(view$ok), "No active comparison."))
      write_view_csv(view$side, file)
    }
  )
  output$cmp_dl_bundles <- downloadHandler(
    filename = function() "selected_analysis.zip",
    content = function(file) {
      view <- current_view()
      validate(need(isTRUE(view$ok) && nrow(view$side) > 0, "Select pieces that have analysis files."))
      dirs <- unique(as.character(view$side$bundle_dir))
      dirs <- dirs[!is.na(dirs) & nzchar(dirs) & dir.exists(dirs)]
      validate(need(length(dirs) > 0, "The selected pieces do not have state and transition files."))
      stage <- tempfile("analysis-zip-")
      dir.create(stage)
      on.exit(unlink(stage, recursive = TRUE, force = TRUE), add = TRUE)
      for (dir in dirs) {
        item_id <- view$side$item_id[match(dir, view$side$bundle_dir)][[1]]
        target <- file.path(stage, item_id)
        dir.create(target, recursive = TRUE)
        for (name in c("song.csv", "states.csv", "transitions.csv", "manifest.json", "provenance.json")) {
          src <- file.path(dir, name)
          if (file.exists(src)) file.copy(src, file.path(target, name))
        }
      }
      if (file.exists(file)) unlink(file)
      old <- setwd(stage)
      on.exit(setwd(old), add = TRUE)
      utils::zip(zipfile = file, files = list.files(stage), flags = "-qr")
    }
  )

  observeEvent(input$cmp_open, {
    view <- current_view()
    ids <- as.character(input$cmp_inspect %||% character())
    ids <- ids[nzchar(ids)]
    if (length(ids) != 1) {
      collection_state$message <- "Select exactly one piece to open in Symmetry state and Transitions."
      return()
    }
    if (!isTRUE(view$ok)) {
      collection_state$message <- view$message
      return()
    }
    row <- view$records[as.character(view$records$item_id) == ids, , drop = FALSE]
    if (!nrow(row)) {
      collection_state$message <- "That piece is not in the current filtered comparison."
      return()
    }
    dir <- as.character(row$bundle_dir[[1]])
    if (is.na(dir) || !nzchar(dir) || !dir.exists(dir)) {
      collection_state$message <- paste(
        "This row is a summary without state and transition files.",
        "Reference-corpus rows work that way. Open a ready collection item, or use a built-in example."
      )
      return()
    }
    bundle <- tryCatch(load_researcher_bundle(dir), error = function(e) {
      list(ok = FALSE, message = "The analysis result could not be read.")
    })
    if (!isTRUE(bundle$ok)) {
      collection_state$message <- bundle$message
      return()
    }
    collection_state$opened <- TRUE
    collection_state$song <- bundle$song
    collection_state$states <- bundle$states
    collection_state$transitions <- bundle$transitions
    collection_state$manifest <- bundle$manifest
    collection_state$display_name <- bundle$display_name
    collection_state$song_id <- bundle$song_id
    collection_state$dir <- dir
    collection_state$origin <- as.character(row$result_origin[[1]])
    collection_state$timing_source <- as.character(row$timing_source[[1]])
    collection_state$generation <- collection_state$generation + 1L
    collection_state$message <- NULL
    updateRadioButtons(session, "data_source", selected = "collection")
  }, ignoreInit = TRUE)

  using_item <- reactive({
    identical(input$data_source, "collection") && isTRUE(collection_state$opened)
  })

  list(
    collection_state = collection_state,
    using_item = using_item,
    current_view = current_view
  )
}
