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

# Shown instead of a beat or bar plot when any piece in the question uses an assumed grid.
RESTRICTED_GRID_MESSAGE <- "Beat and bar comparison restricted for an assumed default grid."

timing_qualification <- function(df, keys) {
  keys <- unique(as.character(keys %||% character()))
  keys <- keys[!is.na(keys) & nzchar(keys)]
  beat <- length(keys) > 0 && any(vapply(keys, function(key) {
    isTRUE(measurement_info(key)$beat_dependent)
  }, logical(1)))
  assumed <- is.data.frame(df) && nrow(df) > 0 && "timing_source" %in% names(df) &&
    any(df$timing_source == "assumed-default", na.rm = TRUE)
  restricted <- isTRUE(beat) && isTRUE(assumed)
  list(
    interpret = !restricted,
    restriction = if (restricted) RESTRICTED_GRID_MESSAGE else NULL
  )
}

distribution_plot_gate <- function(view) {
  if (!isTRUE(view$ok)) return("No active comparison.")
  if (!isTRUE(view$interpret)) return(RESTRICTED_GRID_MESSAGE)
  if (is.null(view$records) || !nrow(view$records)) return("No finite values in the selected groups.")
  "show"
}

measurement_view_gate <- function(result) {
  if (!isTRUE(result$ok)) return(result$message %||% "No active comparison.")
  if (isFALSE(result$interpret)) return(RESTRICTED_GRID_MESSAGE)
  "show"
}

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
  hit <- catalog[rows_where(catalog$key == key), , drop = FALSE]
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
  df[rows_where(hit), , drop = FALSE]
}

named_item_choices <- function(ids, labels = NULL) {
  ids <- as.character(ids %||% character())
  ok <- !is.na(ids) & nzchar(ids)
  ids <- ids[ok]
  if (!length(ids)) return(stats::setNames(character(), character()))
  if (is.null(labels)) {
    labels <- ids
  } else {
    labels <- as.character(labels)
    if (length(labels) != length(ok)) labels <- ids else labels <- labels[ok]
  }
  if (length(labels) != length(ids)) labels <- ids
  blank <- is.na(labels) | !nzchar(labels)
  labels[blank] <- ids[blank]
  stats::setNames(ids, labels)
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
  single_group <- nzchar(group_a) && identical(group_a, group_b)
  in_groups <- if (single_group) !is.na(groups) & groups == group_a else groups %in% c(group_a, group_b)
  grouped <- filtered[rows_where(in_groups), , drop = FALSE]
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
    vals <- records$value[rows_where(as.character(records[[group_col]]) == label)]
    list(n = length(vals), median = if (length(vals)) stats::median(vals) else NA_real_)
  }
  part_a <- stats_for(group_a)
  part_b <- if (single_group) list(n = 0L, median = NA_real_) else stats_for(group_b)
  difference <- if (!single_group && is.finite(part_a$median) && is.finite(part_b$median)) {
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
      interpret = interpret,
      single_group = single_group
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

safe_item_id <- function(item_id) {
  if (is.null(item_id) || length(item_id) != 1 || is.na(item_id)) return(FALSE)
  grepl("^[A-Za-z0-9][A-Za-z0-9._-]{0,79}$", as.character(item_id))
}

scalar_manifest_value <- function(value) {
  if (is.null(value)) return(list(ok = TRUE, value = NA))
  if (is.list(value) && !is.data.frame(value)) {
    if (length(value) != 1) return(list(ok = FALSE, value = NA))
    value <- value[[1]]
  }
  if (length(value) != 1) return(list(ok = FALSE, value = NA))
  list(ok = TRUE, value = value)
}

path_is_inside <- function(root, candidate) {
  root <- normalizePath(root, mustWork = TRUE)
  candidate <- normalizePath(candidate, mustWork = FALSE)
  if (identical(candidate, root)) return(FALSE)
  startsWith(paste0(candidate, .Platform$file.sep), paste0(root, .Platform$file.sep))
}

resolve_collection_item_dir <- function(root, directory) {
  if (is.null(directory) || length(directory) != 1 || is.na(directory) || !nzchar(as.character(directory))) {
    return(list(ok = FALSE, message = "The item directory is missing from the manifest."))
  }
  raw <- as.character(directory)
  if (grepl("^[/\\\\]", raw) || grepl("^[A-Za-z]:", raw)) {
    return(list(ok = FALSE, message = "The item directory must be a relative path inside the collection."))
  }
  if (grepl("(^|[\\\\/])\\.\\.(?:[\\\\/]|$)", raw)) {
    return(list(ok = FALSE, message = "The item directory must not contain '..'."))
  }
  root <- normalizePath(root, mustWork = TRUE)
  parts <- strsplit(raw, "[/\\\\]")[[1]]
  parts <- parts[nzchar(parts) & parts != "."]
  current <- root
  for (part in parts) {
    current <- file.path(current, part)
    link <- tryCatch(Sys.readlink(current), error = function(e) "")
    if (!is.na(link) && nzchar(link)) {
      target <- if (grepl("^[/\\\\]", link) || grepl("^[A-Za-z]:", link)) {
        link
      } else {
        file.path(dirname(current), link)
      }
      target <- normalizePath(target, mustWork = FALSE)
      if (!path_is_inside(root, target)) {
        return(list(ok = FALSE, message = "The item directory uses a link that leaves the collection."))
      }
      current <- target
    }
  }
  resolved <- normalizePath(current, mustWork = FALSE)
  if (!path_is_inside(root, resolved)) {
    return(list(ok = FALSE, message = "The item directory leaves the collection."))
  }
  list(ok = TRUE, path = resolved)
}

stage_export_dir <- function(stage, item_id) {
  if (!safe_item_id(item_id)) return(NULL)
  stage <- normalizePath(stage, mustWork = TRUE)
  target <- file.path(stage, as.character(item_id))
  parent <- normalizePath(dirname(target), mustWork = FALSE)
  if (!identical(parent, stage)) return(NULL)
  target
}

item_song_ids <- function(dir) {
  read_ids <- function(path, min_rows) {
    frame <- tryCatch(
      readr::read_csv(path, show_col_types = FALSE, na = c("", "NA", "NaN", "None"), guess_max = Inf),
      error = function(e) NULL
    )
    if (is.null(frame)) return(list(ok = FALSE, message = paste("Could not read", basename(path))))
    if (!"song_id" %in% names(frame)) {
      return(list(ok = FALSE, message = paste(basename(path), "has no song_id.")))
    }
    if (nrow(frame) < min_rows) {
      return(list(ok = FALSE, message = paste(basename(path), "does not have the required rows.")))
    }
    ids <- as.character(frame$song_id)
    if (any(is.na(ids) | !nzchar(ids))) {
      return(list(ok = FALSE, message = paste(basename(path), "has a row without song_id.")))
    }
    if (length(unique(ids)) != 1) {
      return(list(ok = FALSE, message = paste(basename(path), "has conflicting song_id values.")))
    }
    list(ok = TRUE, ids = unique(ids), nrow = nrow(frame))
  }
  song <- read_ids(file.path(dir, "song.csv"), 1L)
  if (!isTRUE(song$ok)) return(song)
  if (!identical(song$nrow, 1L)) {
    return(list(ok = FALSE, message = "song.csv must contain exactly one row."))
  }
  states <- read_ids(file.path(dir, "states.csv"), 1L)
  if (!isTRUE(states$ok)) return(states)
  transitions <- read_ids(file.path(dir, "transitions.csv"), 1L)
  if (!isTRUE(transitions$ok)) return(transitions)
  manifest <- tryCatch(
    jsonlite::fromJSON(file.path(dir, "manifest.json"), simplifyVector = TRUE),
    error = function(e) NULL
  )
  manifest_id <- scalar_manifest_value(if (is.null(manifest)) NULL else manifest$song_id)
  if (!isTRUE(manifest_id$ok) || is.null(manifest_id$value) || length(manifest_id$value) != 1 ||
      is.na(manifest_id$value) || !nzchar(as.character(manifest_id$value))) {
    return(list(ok = FALSE, message = "manifest.json has no song_id."))
  }
  ids <- unique(c(song$ids, states$ids, transitions$ids, as.character(manifest_id$value)))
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
    id_value <- scalar_manifest_value(row$item_id)
    item_id <- if (isTRUE(id_value$ok)) null_chr(id_value$value) else NA_character_
    directory <- null_chr(row$directory)
    status <- null_chr(row$status)
    located <- resolve_collection_item_dir(root, directory)
    entry <- list(
      item_id = item_id,
      source_id = null_chr(row$source_id),
      directory = directory,
      dir = if (isTRUE(located$ok)) located$path else NA_character_,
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
      alignment_eligible = if ("alignment_eligible" %in% names(row)) isTRUE(row$alignment_eligible[[1]]) else FALSE,
      alignment_note = if ("alignment_note" %in% names(row)) null_chr(row$alignment_note) else NA_character_,
      ready = FALSE,
      problem = NA_character_,
      song_id = NA_character_
    )
    if (!isTRUE(id_value$ok) || !safe_item_id(item_id)) {
      entry$problem <- "The item id must be one safe value with no path characters."
      return(entry)
    }
    if (!identical(status, "ok")) {
      entry$problem <- if (!is.na(entry$error)) entry$error else "This item failed during processing."
      return(entry)
    }
    if (!isTRUE(located$ok)) {
      entry$problem <- located$message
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
  ids <- vapply(parsed, function(item) {
    value <- item$item_id
    if (is.null(value) || length(value) != 1 || is.na(value)) "" else as.character(value)
  }, character(1))
  dupes <- unique(ids[nzchar(ids) & duplicated(ids)])
  if (length(dupes)) {
    parsed <- lapply(parsed, function(item) {
      if (!is.na(item$item_id) && item$item_id %in% dupes) {
        item$ready <- FALSE
        item$problem <- "The item id is not unique in this collection."
      }
      item
    })
  }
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
    label <- item$group
    if (is.na(label) || !nzchar(trimws(as.character(label)))) label <- "Ungrouped"
    song$group_label <- label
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
    song$alignment_eligible <- if (is.null(item$alignment_eligible)) FALSE else isTRUE(item$alignment_eligible)
    song$alignment_note <- item$alignment_note
    song
  })
  dplyr::bind_rows(rows)
}

PER_GROUP_B_COLUMNS <- c(
  B_rotation = "B rotation mean (per-group B_g,t)",
  B_reflection = "B reflection mean (per-group B_g,t)",
  B_repetition = "B repetition mean (per-group B_g,t)",
  B_transposition = "B transposition mean (per-group B_g,t)",
  B_inversion = "B inversion mean (per-group B_g,t)",
  B_max = "B max mean (summary of per-group B_g,t)"
)

mean_stored_number <- function(x) {
  vals <- suppressWarnings(as.numeric(x))
  if (!any(is.finite(vals))) NA_real_ else mean(vals[is.finite(vals)])
}

transform_means_for_bundle <- function(dir) {
  keys <- paste0(names(PER_GROUP_B_COLUMNS), "_mean")
  out <- stats::setNames(rep(NA_real_, length(keys)), keys)
  if (length(dir) != 1 || is.na(dir) || !nzchar(dir) || !dir.exists(dir)) return(out)
  path <- file.path(dir, "transitions.csv")
  if (!file.exists(path)) return(out)
  tr <- tryCatch(
    readr::read_csv(path, show_col_types = FALSE, progress = FALSE),
    error = function(e) NULL
  )
  if (is.null(tr)) return(out)
  for (col in names(PER_GROUP_B_COLUMNS)) {
    if (col %in% names(tr)) out[[paste0(col, "_mean")]] <- mean_stored_number(tr[[col]])
  }
  out
}

safe_numeric_column <- function(x, n = NULL) {
  if (is.null(n)) n <- if (is.null(x)) 0L else length(x)
  n <- as.integer(n)
  if (n < 0) n <- 0L
  blank <- rep(NA_real_, n)
  if (is.null(x)) return(blank)
  if (is.list(x) && !is.atomic(x)) {
    x <- vapply(x, function(v) {
      if (is.null(v) || !length(v)) return(NA_character_)
      as.character(v[[1]])
    }, character(1))
  }
  out <- suppressWarnings(as.numeric(x))
  if (length(out) != n) return(blank)
  out
}

finite_measurement_keys <- function(df) {
  keys <- offered_measurement_keys(df)
  if (!length(keys) || is.null(df) || !nrow(df)) return(character())
  keys[vapply(keys, function(key) {
    any(is.finite(safe_numeric_column(df[[key]], nrow(df))))
  }, logical(1))]
}

relationship_availability_message <- function(df) {
  if (length(finite_measurement_keys(df)) < 2) {
    "This saved analysis stores only one measurement, so no pair can be compared."
  } else {
    NULL
  }
}

listening_availability_message <- function(df) {
  if (is.null(df) || !nrow(df)) return("No rows are loaded for this dataset.")
  hot <- if ("song_hotttnesss" %in% names(df)) safe_numeric_column(df$song_hotttnesss, nrow(df)) else numeric()
  plays <- if ("play_count" %in% names(df)) safe_numeric_column(df$play_count, nrow(df)) else numeric()
  if (!any(is.finite(hot)) && !any(is.finite(plays))) {
    "No listening metadata stored for this saved analysis."
  } else {
    NULL
  }
}

saved_analysis_is_none <- function(value) {
  value <- value %||% ""
  !is.character(value) || length(value) != 1 || !nzchar(value) || identical(value, "none")
}

item_display_name <- function(frame, id) {
  id <- as.character(id %||% "")
  if (length(id) != 1 || is.na(id) || !nzchar(id)) return("")
  if (is.null(frame) || !nrow(frame) || !"item_id" %in% names(frame)) return(id)
  hit <- which(as.character(frame$item_id) == id)
  if (length(hit) != 1) return(id)
  name <- if ("display_name" %in% names(frame)) as.character(frame$display_name[[hit]]) else id
  if (length(name) != 1 || is.na(name) || !nzchar(name)) id else name
}

exact_song_label_score <- I("function(search){var score=this.getScoreFunction(search);return function(item){var label=String(item.label==null?'':item.label);var q=String(search==null?'':search);if(q&&label===q)return 1;if(q&&label.indexOf(q)===0&&label.length>q.length)return 0;return score(item);};}")

viewer_column_groups <- function(frame) {
  if (is_reference_corpus(frame)) return(reference_viewer_groups(frame))
  if (is.null(frame) || !ncol(frame)) {
    return(list(Metadata = character(), "Structural measurements" = character(), "Transform results" = character(), Provenance = character()))
  }
  present <- function(cols) intersect(cols, names(frame))
  metadata <- present(c("display_name", "artist", "title", "group_label", "source_id", "item_id", "song_id", "transcription_method"))
  structural <- present(unique(c(offered_measurement_keys(frame), "duration_seconds", "duration_beats", "n_notes", "note_density_per_beat")))
  transform <- present(paste0(names(PER_GROUP_B_COLUMNS), "_mean"))
  provenance <- present(c("result_origin", "timing_source", "timing_note", "input_kind", "input_sha256"))
  label_one <- function(col) {
    if (col %in% paste0(names(PER_GROUP_B_COLUMNS), "_mean")) {
      return(unname(PER_GROUP_B_COLUMNS[[sub("_mean$", "", col)]]))
    }
    gsub("_", " ", col)
  }
  label_vec <- function(cols) if (length(cols)) stats::setNames(cols, vapply(cols, label_one, character(1))) else character()
  list(
    Metadata = label_vec(metadata),
    "Structural measurements" = label_vec(structural),
    "Transform results" = label_vec(transform),
    Provenance = label_vec(provenance)
  )
}

attach_transform_means <- function(frame) {
  if (is.null(frame) || !nrow(frame)) return(frame)
  means <- lapply(seq_len(nrow(frame)), function(i) {
    dir <- if ("bundle_dir" %in% names(frame)) frame$bundle_dir[[i]] else NA_character_
    transform_means_for_bundle(dir)
  })
  extra <- dplyr::bind_rows(means)
  dplyr::bind_cols(frame, extra)
}

comparison_group_selection <- function(labels, dataset = "reference", current_a = NULL, current_b = NULL) {
  labels <- unique(as.character(labels))
  labels <- labels[!is.na(labels) & nzchar(labels)]
  labels <- sort(labels)
  if (!length(labels)) {
    return(list(choices = character(), group_a = NULL, group_b = NULL, single = TRUE))
  }
  if (identical(dataset, "collection")) {
    group_a <- labels[[1]]
    group_b <- if (length(labels) >= 2) labels[[2]] else labels[[1]]
  } else {
    group_a <- if ("Rock" %in% labels) "Rock" else labels[[1]]
    group_b <- if ("Pop" %in% labels) "Pop" else labels[[min(2L, length(labels))]]
  }
  if (!is.null(current_a) && length(current_a) == 1 && current_a %in% labels) group_a <- current_a
  if (!is.null(current_b) && length(current_b) == 1 && current_b %in% labels) group_b <- current_b
  list(
    choices = labels,
    group_a = group_a,
    group_b = group_b,
    single = length(labels) == 1 || identical(group_a, group_b)
  )
}

apply_collection_report <- function(current, report) {
  unchanged <- "The collection already on screen is unchanged."
  if (!isTRUE(report$ok)) {
    message <- report$message
    if (is.null(message) || !nzchar(message %||% "")) {
      message <- "This import could not be used."
    }
    if (!grepl("unchanged", message, fixed = TRUE)) {
      message <- paste(message, unchanged)
    }
    return(list(
      replaced = FALSE,
      report = current$report,
      opened = isTRUE(current$opened),
      generation = current$generation %||% 0L,
      song_id = current$song_id,
      import_message = message,
      rejected_lines = collection_status_lines(report)
    ))
  }
  list(
    replaced = TRUE,
    report = report,
    opened = FALSE,
    generation = (current$generation %||% 0L) + 1L,
    song_id = NULL,
    import_message = report$message,
    rejected_lines = character()
  )
}

comparison_boxplot <- function(records, y_title = "Value") {
  plot_df <- tibble::tibble(
    group_label = as.character(records$group_label),
    value = as.numeric(records$value),
    hover = if ("hover" %in% names(records)) as.character(records$hover) else as.character(records$display_name)
  )
  ggplot2::ggplot(plot_df, ggplot2::aes(x = group_label, y = value)) +
    ggplot2::geom_boxplot(
      ggplot2::aes(group = group_label),
      outlier.shape = NA,
      width = 0.55,
      fill = "#d4e6f1"
    ) +
    ggplot2::geom_jitter(
      ggplot2::aes(text = hover),
      width = 0.12,
      height = 0,
      alpha = 0.45,
      size = 1.3,
      color = "#1b4f72"
    ) +
    ggplot2::labs(x = "Group", y = y_title) +
    ggplot2::theme_minimal(base_size = 13)
}

version_alignment_text <- function(rows) {
  eligible <- FALSE
  if ("alignment_eligible" %in% names(rows)) {
    vals <- rows$alignment_eligible
    if (is.character(vals)) vals <- tolower(vals) %in% c("true", "yes", "1")
    eligible <- length(vals) > 0 && all(vals %in% TRUE) && !any(is.na(rows$alignment_eligible))
  }
  if (!isTRUE(eligible)) {
    return(paste(
      "Alignment is not claimed.",
      "A shared source id is not evidence that the versions are the same excerpt,",
      "and a file that changes tempo is not placed on one seconds-per-beat line."
    ))
  }
  paste(
    "Each file has one recorded tempo, so boundaries can be compared in seconds under that tempo.",
    "That comparison does not show the versions are the same excerpt.",
    "Disagreement between methods is not an error."
  )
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

side_export_ready <- function(view) {
  if (!isTRUE(view$ok) || is.null(view$side) || !nrow(view$side)) {
    return(list(
      ok = FALSE,
      rows = tibble::tibble(),
      message = "Select one or more pieces in the active comparison before downloading side-by-side rows."
    ))
  }
  list(ok = TRUE, rows = view$side, message = NULL)
}

bundle_export_ready <- function(view) {
  if (!isTRUE(view$ok) || is.null(view$side) || !nrow(view$side)) {
    return(list(
      ok = FALSE,
      dirs = character(),
      message = "Select pieces that have analysis files before downloading them."
    ))
  }
  dirs <- unique(as.character(view$side$bundle_dir))
  dirs <- dirs[!is.na(dirs) & nzchar(dirs) & dir.exists(dirs)]
  if (!length(dirs)) {
    return(list(
      ok = FALSE,
      dirs = character(),
      message = "The selected pieces do not have state and transition files."
    ))
  }
  list(ok = TRUE, dirs = dirs, message = NULL)
}

write_subset_collection <- function(dest, pieces) {
  dir.create(dest, recursive = TRUE, showWarnings = FALSE)
  items <- list()
  if (is.null(pieces) || !nrow(pieces) || !"item_id" %in% names(pieces)) {
    return(list(ok = FALSE, message = "Select pieces before saving a collection.", dest = dest, n_ready = 0L))
  }
  for (i in seq_len(nrow(pieces))) {
    row <- pieces[i, , drop = FALSE]
    id <- as.character(row$item_id[[1]])
    if (!safe_item_id(id)) next
    src <- if ("bundle_dir" %in% names(row)) as.character(row$bundle_dir[[1]]) else NA_character_
    rel <- file.path("items", id)
    ready <- FALSE
    problem <- "No state and transition files are stored for this piece."
    if (length(src) == 1 && !is.na(src) && nzchar(src) && dir.exists(src)) {
      target <- file.path(dest, rel)
      dir.create(target, recursive = TRUE, showWarnings = FALSE)
      for (name in c("song.csv", "states.csv", "transitions.csv", "manifest.json", "provenance.json")) {
        from <- file.path(src, name)
        if (file.exists(from)) file.copy(from, file.path(target, name), overwrite = TRUE)
      }
      needed <- c("song.csv", "states.csv", "transitions.csv", "manifest.json")
      ready <- all(file.exists(file.path(target, needed)))
      if (!ready) problem <- "The copied analysis files were incomplete."
    }
    group <- if ("group_label" %in% names(row)) null_chr(row$group_label) else NULL
    items[[length(items) + 1L]] <- list(
      item_id = id,
      source_id = if ("source_id" %in% names(row)) null_chr(row$source_id) else NULL,
      directory = rel,
      status = if (ready) "ok" else "error",
      error = if (ready) NULL else problem,
      display_name = if ("display_name" %in% names(row)) null_chr(row$display_name) else id,
      group = group,
      result_origin = if ("result_origin" %in% names(row)) null_chr(row$result_origin) else "imported",
      timing_source = if ("timing_source" %in% names(row)) null_chr(row$timing_source) else NULL,
      timing_note = if ("timing_note" %in% names(row)) null_chr(row$timing_note) else NULL,
      transcription_method = if ("transcription_method" %in% names(row)) null_chr(row$transcription_method) else NULL,
      input_kind = if ("input_kind" %in% names(row)) null_chr(row$input_kind) else NULL,
      attribution = if ("attribution" %in% names(row)) null_chr(row$attribution) else NULL,
      velocity_policy = if ("velocity_policy" %in% names(row)) null_chr(row$velocity_policy) else NULL
    )
  }
  if (!length(items)) {
    return(list(ok = FALSE, message = "None of the selected pieces have a safe item id.", dest = dest, n_ready = 0L))
  }
  jsonlite::write_json(
    list(
      format_version = 1L,
      collection_id = "saved-subset",
      concatenated_song_csv = FALSE,
      items = items
    ),
    file.path(dest, "collection_manifest.json"),
    auto_unbox = TRUE,
    pretty = TRUE,
    null = "null"
  )
  list(
    ok = TRUE,
    dest = dest,
    n_ready = sum(vapply(items, function(item) identical(item$status, "ok"), logical(1))),
    n = length(items)
  )
}

refuse_empty_download <- function(file) {
  info <- if (file.exists(file)) file.info(file)$size else 0
  if (!is.finite(info) || info < 1) {
    if (file.exists(file)) unlink(file)
    shiny::validate(shiny::need(FALSE, "No file was produced because the selection was empty."))
  }
  invisible(file)
}

blank_number_input <- function(inputId, label, min = NA, max = NA, step = NA) {
  # numericInput(value = NA) renders value="NA", which the browser rejects.
  tag <- shiny::numericInput(inputId, label, value = NA, min = min, max = max, step = step)
  tag$children[[2]]$attribs$value <- NULL
  tag
}

normalize_genre_choice <- function(value) {
  value <- as.character(value %||% "")
  if (length(value) != 1 || is.na(value) || !nzchar(value) || identical(value, "all")) return("")
  value
}

saved_analysis_choices <- function() {
  dirs <- c(
    "data/collections",
    file.path("shiny", "data", "collections"),
    file.path("..", "examples", "collections"),
    file.path("examples", "collections")
  )
  files <- character()
  labels <- character()
  for (dir in dirs) {
    if (!dir.exists(dir)) next
    zips <- list.files(dir, pattern = "demo\\.zip$", full.names = TRUE)
    for (zip in zips) {
      label <- switch(
        basename(zip),
        "grouped-demo.zip" = "Grouped demo",
        "ungrouped-demo.zip" = "Ungrouped demo",
        gsub("-", " ", sub("\\.zip$", "", basename(zip)))
      )
      if (label %in% labels) next
      files <- c(files, normalizePath(zip, mustWork = TRUE))
      labels <- c(labels, label)
    }
  }
  if (!length(files)) return(character())
  stats::setNames(files, labels)
}

collection_comparison_ui <- function(analysis) {
  struct_frame <- structural_song_frame(analysis)
  tagList(
    div(
      id = "collection-comparison",
      h2("Song list & import"),
      p("The song list follows the active dataset and the text filter. Choosing a question in Analyzer kit does not change this list or the selected songs."),
      p(class = "text-muted", corpus_unit_note(struct_frame)),
      p("Saved analyses are prepared collections bundled with the app. A prepared ZIP is an import. Uploaded MIDI accepts .mid and .midi files. Audio is not processed.")
    ),
    bslib::layout_sidebar(
      sidebar = sidebar(
        width = 320,
        researcher_source_ui(),
        selectInput(
          "saved_analysis",
          "Saved analyses",
          choices = list(
            "Reference corpus: LMD + MSD + Tagtraum CD2 + Echo Nest Taste Profile (2,481 track assignments, 2,307 unique MIDI hashes)" = c("None (reference corpus)" = "none"),
            "Demonstration collections (not part of the four-source corpus)" = saved_analysis_choices()
          ),
          selected = "none"
        ),
        p(class = "upload-note", "This menu changes the song list. It does not change Data source."),
        tags$div(
          style = "display:none;",
          radioButtons(
            "cmp_dataset",
            NULL,
            choices = c("Reference corpus" = "reference", "Imported collection" = "collection"),
            selected = "reference"
          )
        ),
        textInput("cmp_query", "Filter pieces", placeholder = "Artist, title, or id"),
        tags$div(style = "display:none;", shiny::textOutput("source_filters_enabled")),
        uiOutput("source_filter_status"),
        conditionalPanel(
          condition = "output.source_filters_enabled == 'yes'",
          selectInput("cmp_genre", "Genre (Tagtraum)", choices = c("All genres" = "all"), selected = "all"),
          checkboxInput("cmp_has_listening", "Has Taste Profile listening data", value = FALSE),
          checkboxInput("cmp_has_hotttnesss", "Has MSD song_hotttnesss", value = FALSE),
          blank_number_input("cmp_year_min", "Year from (MSD, blank skips)"),
          blank_number_input("cmp_year_max", "Year to (MSD, blank skips)"),
          actionButton("cmp_clear_filters", "Clear filters")
        ),
        uiOutput("reference_sources"),
        selectizeInput(
          "cmp_inspect",
          "Selected pieces",
          choices = NULL,
          multiple = TRUE,
          options = list(score = exact_song_label_score)
        ),
        selectizeInput(
          "cmp_open_which",
          "Open this song",
          choices = c("No song selected" = ""),
          options = list(score = exact_song_label_score)
        ),
        actionButton("cmp_open_history", "Open occupation"),
        p(class = "upload-note", "Open occupation sets Data source to Prepared collection so Occupation and Continuation read that song."),
        actionButton("cmp_clear_selection", "Clear selection"),
        uiOutput("history_availability"),
        uiOutput("cmp_open_message"),
        p(class = "upload-note", "Click a row to add or remove that song. Open occupation opens the song named above. Continuation follows that song. Analyzer kit and Combined data viewer use every selected song.")
      ),
      tagList(
        p("Each row is one song in the active dataset. Click a row to add or remove it. History says whether a state and transition history is stored, or only an older window trajectory."),
        uiOutput("selection_dataset_note"),
        uiOutput("catalogue_import_note"),
        DT::DTOutput("question_table")
      )
    )
  )
}

analyzer_kit_ui <- function(analysis) {
  frame <- reference_comparison_frame(analysis$songs)
  keys <- offered_measurement_keys(frame)
  selected <- if ("pitch_transpositional_symmetry" %in% keys) keys[keys == "pitch_transpositional_symmetry"][[1]] else if (length(keys)) keys[[1]] else NULL
  groups <- character()
  if (!is.null(frame) && "group_label" %in% names(frame)) {
    groups <- sort(unique(frame$group_label))
    groups <- groups[!is.na(groups) & nzchar(groups)]
  }
  group_a <- if ("Rock" %in% groups) "Rock" else if (length(groups)) groups[[1]] else NULL
  group_b <- if ("Pop" %in% groups) "Pop" else if (length(groups) >= 2) groups[[2]] else group_a
  struct_frame <- structural_song_frame(analysis)
  struct_cols <- structural_numeric_columns(struct_frame)
  struct_choices <- structural_choice_labels(struct_cols)
  x_sel <- if ("rhythmic_rotational_symmetry" %in% struct_cols) "rhythmic_rotational_symmetry" else if (length(struct_cols)) struct_cols[[1]] else NULL
  y_sel <- if ("pitch_transpositional_symmetry" %in% struct_cols) "pitch_transpositional_symmetry" else if (length(struct_cols) >= 2) struct_cols[[2]] else x_sel
  tagList(
    h3("Analyzer kit"),
    p("Charts answer one question about the active dataset. The comparison lists the songs selected in Song list & import against that dataset. Changing the question does not change which songs are selected."),
    uiOutput("selected_vs_dataset"),
    radioButtons("cmp_preset", "Question", choices = PRESET_CHOICES, selected = "distribution"),
    uiOutput("question_brief"),
    checkboxInput("one_row_per_hash", "One row per MIDI hash", value = FALSE),
    p(class = "text-muted", "Repeated MIDI hashes are not independent. When this is on, the chart, the summary, and the export keep the first row of each hash."),
    conditionalPanel(
      condition = "!input.cmp_preset || input.cmp_preset == 'distribution' || input.cmp_preset == 'contrasts' || input.cmp_preset == 'transcriptions' || input.cmp_preset == 'tagtraum' || input.cmp_preset == 'msd_hot' || input.cmp_preset == 'taste' || input.cmp_preset == 'association' || input.cmp_preset == 'adjusted' || input.cmp_preset == 'tools'",
      selectInput("cmp_measurement", "Measurement", choices = measurement_choice_labels(keys), selected = selected)
    ),
    conditionalPanel(
      condition = "!input.cmp_preset || input.cmp_preset == 'distribution' || input.cmp_preset == 'tools'",
      selectInput("cmp_group_a", "Group A", choices = groups, selected = group_a),
      selectInput("cmp_group_b", "Group B", choices = groups, selected = group_b)
    ),
    conditionalPanel(
      condition = "input.cmp_preset == 'association'",
      radioButtons(
        "assoc_outcome", "Listening or popularity",
        choices = c(
          "log10 play count" = "log_play",
          "play count" = "play_count",
          "song_hotttnesss" = "hotttnesss",
          "listener count" = "listeners"
        ),
        selected = "log_play"
      )
    ),
    conditionalPanel(
      condition = "input.cmp_preset == 'adjusted' || input.cmp_preset == 'tools'",
      selectInput(
        "adjust_x", "First predictor",
        choices = c("play count" = "play_count", "log10 play count" = "log_play_count", "song_hotttnesss" = "song_hotttnesss", "year" = "year"),
        selected = "play_count"
      ),
      selectInput(
        "adjust_z", "Second predictor",
        choices = c("None" = "", "song_hotttnesss" = "song_hotttnesss", "year" = "year", "play count" = "play_count"),
        selected = ""
      )
    ),
    conditionalPanel(
      condition = "input.cmp_preset == 'relationships' || input.cmp_preset == 'tools'",
      checkboxInput("pca_scale", "Scale measurements before principal components", value = TRUE)
    ),
    conditionalPanel(
      condition = "input.cmp_preset == 'tools'",
      selectInput(
        "stats_tool", "Tool",
        choices = c(
          "Two groups: Welch and Wilcoxon" = "two_group",
          "Several groups: Kruskal-Wallis and ANOVA" = "multi_group",
          "Correlation with intervals" = "correlation",
          "Linear model" = "linear",
          "Bootstrap interval for a difference" = "bootstrap",
          "Permutation test for a mean difference" = "permutation",
          "Principal components" = "pca",
          "Chi-square: group by high or low score" = "chi_square",
          "Descriptive summary" = "summary"
        ),
        selected = "two_group"
      ),
      radioButtons(
        "bootstrap_stat", "Bootstrap statistic",
        choices = c("Median difference" = "median", "Mean difference" = "mean"),
        selected = "median", inline = TRUE
      )
    ),
    conditionalPanel(
      condition = "input.cmp_preset == 'contrasts'",
      blank_number_input("cmp_length_cut", "Length cutoff (blank uses the median)"),
      blank_number_input("cmp_density_cut", "Density cutoff (blank uses the median)"),
      numericInput("cmp_shortlist_k", "Shortlist size on each side", value = 8, min = 1, max = 24)
    ),
    conditionalPanel(
      condition = "input.cmp_preset == 'relationships'",
      if (length(struct_cols) == 0) {
        p(class = "text-muted", "No numeric measurements were loaded.")
      } else {
        tagList(
          selectInput("struct_x", "X measurement", choices = struct_choices, selected = x_sel),
          selectInput("struct_y", "Y measurement", choices = struct_choices, selected = y_sel)
        )
      }
    ),
    conditionalPanel(
      condition = "!input.cmp_preset || input.cmp_preset == 'distribution'",
      uiOutput("cmp_definition"),
      uiOutput("cmp_summary"),
      radioButtons(
        "cmp_chart", NULL,
        choices = c("Boxplot" = "box", "Cumulative distribution" = "ecdf"),
        selected = "box", inline = TRUE
      ),
      conditionalPanel("!input.cmp_chart || input.cmp_chart == 'box'", plotly::plotlyOutput("cmp_plot", height = "360px")),
      conditionalPanel("input.cmp_chart == 'ecdf'", plotly::plotlyOutput("cmp_ecdf", height = "280px"))
    ),
    conditionalPanel(
      condition = "input.cmp_preset == 'contrasts'",
      plotly::plotlyOutput("preset_contrast_plot", height = "360px"),
      tags$details(tags$summary("How to read this result"), uiOutput("preset_contrasts"))
    ),
    conditionalPanel(
      condition = "input.cmp_preset == 'histories'",
      plotly::plotlyOutput("preset_history_plot", height = "360px"),
      tags$details(tags$summary("How to read this result"), uiOutput("preset_histories"))
    ),
    conditionalPanel(
      condition = "input.cmp_preset == 'transcriptions'",
      plotly::plotlyOutput("preset_transcription_plot", height = "320px"),
      uiOutput("paired_summary"),
      tags$details(tags$summary("How to read this result"), uiOutput("preset_transcriptions"))
    ),
    conditionalPanel(
      condition = "input.cmp_preset == 'relationships'",
      plotly::plotlyOutput("preset_relationship_plot", height = "360px"),
      tags$details(
        tags$summary("How to read this result"),
        uiOutput("preset_relationships"),
        uiOutput("struct_identity_warning"),
        uiOutput("struct_overlay_note"),
        uiOutput("uploaded_song_summary"),
        p(
          "Algebraic identities, including ",
          tags$code("rhythmic_symmetry_breaking = 1 - overall_rhythmic_symmetry"),
          ", are the same measurement written twice."
        ),
        p(class = "text-muted", "Scope: active filters. This scatter uses the same songs as the song list. It is not the unfiltered reference corpus."),
        textOutput("struct_n"),
        plotly::plotlyOutput("struct_scatter", height = "320px")
      )
    ),
    conditionalPanel(
      condition = "input.cmp_preset == 'listening'",
      plotly::plotlyOutput("preset_listening_plot", height = "320px"),
      tags$details(tags$summary("How to read this result"), uiOutput("preset_listening"))
    ),
    conditionalPanel(
      condition = "input.cmp_preset == 'tagtraum'",
      plotly::plotlyOutput("preset_tagtraum_plot", height = "360px"),
      tags$details(tags$summary("How to read this result"), uiOutput("preset_tagtraum"))
    ),
    conditionalPanel(
      condition = "input.cmp_preset == 'msd_hot'",
      plotly::plotlyOutput("preset_msd_plot", height = "360px"),
      tags$details(tags$summary("How to read this result"), uiOutput("preset_msd"))
    ),
    conditionalPanel(
      condition = "input.cmp_preset == 'taste'",
      plotly::plotlyOutput("preset_taste_plot", height = "360px"),
      tags$details(tags$summary("How to read this result"), uiOutput("preset_taste"))
    ),
    uiOutput("stats_block"),
    plotly::plotlyOutput("stats_plot", height = "320px"),
    plotly::plotlyOutput("stats_plot_extra", height = "280px"),
    downloadButton("cmp_dl_measurements", "Export the songs in this chart (CSV)"),
    downloadButton("stats_dl", "Export this statistical result (CSV)")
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
    import_message = NULL,
    rejected_lines = character(),
    open_message = NULL,
    trajectory = NULL,
    trajectory_name = NULL,
    history_focus = "example",
    generation = 0L,
    loaded_token = 0L,
    fixture_loaded = FALSE
  )
  session_dir <- tempfile("midi-symmetry-collection-")
  dir.create(session_dir, recursive = TRUE, showWarnings = FALSE)
  session$onSessionEnded(function() {
    unlink(session_dir, recursive = TRUE, force = TRUE)
  })

  clear_opened_piece <- function() {
    collection_state$opened <- FALSE
    collection_state$song <- NULL
    collection_state$states <- NULL
    collection_state$transitions <- NULL
    collection_state$manifest <- NULL
    collection_state$opened_item_id <- NULL
    collection_state$display_name <- NULL
    collection_state$song_id <- NULL
    collection_state$dir <- NULL
    collection_state$origin <- NULL
    collection_state$timing_source <- NULL
  }

  apply_report <- function(report) {
    decision <- apply_collection_report(
      list(
        report = collection_state$report,
        opened = collection_state$opened,
        generation = collection_state$generation,
        song_id = collection_state$song_id
      ),
      report
    )
    collection_state$import_message <- decision$import_message
    collection_state$rejected_lines <- decision$rejected_lines
    if (!isTRUE(decision$replaced)) return()
    clear_opened_piece()
    collection_state$report <- decision$report
    collection_state$root <- report$root
    collection_state$table <- collection_song_table(report)
    collection_state$generation <- decision$generation
    collection_state$loaded_token <- collection_state$loaded_token + 1L
    collection_state$open_message <- NULL
  }

  observe({
    fixture <- getOption("midi_symmetry.test_collection_dir", default = NULL)
    if (is.null(fixture) || !nzchar(as.character(fixture))) return()
    if (isTRUE(collection_state$fixture_loaded)) return()
    collection_state$fixture_loaded <- TRUE
    apply_report(validate_collection_dir(fixture))
  }, priority = 90)

  dataset_choice <- reactiveVal("reference")
  saved_menu <- reactiveVal("")
  last_dataset <- reactiveVal(NULL)
  dataset_note_hold <- reactiveVal(FALSE)
  last_clicked_id <- reactiveVal("")
  pending_open_id <- reactiveVal("")
  source_filter_state <- reactiveValues(
    genre = "",
    has_listening = FALSE,
    has_hotttnesss = FALSE,
    year_min = NA_real_,
    year_max = NA_real_
  )
  text_query <- reactiveVal("")

  reset_source_filters <- function() {
    source_filter_state$genre <- ""
    source_filter_state$has_listening <- FALSE
    source_filter_state$has_hotttnesss <- FALSE
    source_filter_state$year_min <- NA_real_
    source_filter_state$year_max <- NA_real_
    updateSelectInput(session, "cmp_genre", selected = "all")
    updateCheckboxInput(session, "cmp_has_listening", value = FALSE)
    updateCheckboxInput(session, "cmp_has_hotttnesss", value = FALSE)
    updateNumericInput(session, "cmp_year_min", value = NA)
    updateNumericInput(session, "cmp_year_max", value = NA)
    text_query("")
    updateTextInput(session, "cmp_query", value = "")
  }

  observeEvent(input$cmp_query, {
    text_query(as.character(input$cmp_query %||% ""))
  }, ignoreInit = FALSE)

  copy_source_filters_from_input <- function() {
    if (!identical(dataset_choice(), "reference")) return()
    source_filter_state$genre <- normalize_genre_choice(input$cmp_genre)
    source_filter_state$has_listening <- isTRUE(input$cmp_has_listening)
    source_filter_state$has_hotttnesss <- isTRUE(input$cmp_has_hotttnesss)
    source_filter_state$year_min <- input$cmp_year_min
    source_filter_state$year_max <- input$cmp_year_max
  }

  observeEvent(dataset_choice(), {
    reset_source_filters()
  }, ignoreInit = TRUE, priority = 100)

  observeEvent(input$cmp_genre, copy_source_filters_from_input(), ignoreInit = TRUE, ignoreNULL = FALSE)
  observeEvent(input$cmp_clear_filters, reset_source_filters(), ignoreInit = TRUE)
  observeEvent(input$cmp_has_listening, copy_source_filters_from_input(), ignoreInit = TRUE)
  observeEvent(input$cmp_has_hotttnesss, copy_source_filters_from_input(), ignoreInit = TRUE)
  observeEvent(input$cmp_year_min, copy_source_filters_from_input(), ignoreInit = TRUE)
  observeEvent(input$cmp_year_max, copy_source_filters_from_input(), ignoreInit = TRUE)

  observeEvent(input$data_source, {
    if (identical(input$data_source, "collection")) {
      dataset_choice("collection")
      updateRadioButtons(session, "cmp_dataset", selected = "collection")
      return()
    }
    dataset_choice("reference")
    updateRadioButtons(session, "cmp_dataset", selected = "reference")
    if (!identical(saved_menu(), "")) {
      saved_menu("")
      updateSelectInput(session, "saved_analysis", selected = "none")
    }
  }, ignoreInit = FALSE)

  observeEvent(input$cmp_dataset, {
    dataset_choice(if (identical(input$cmp_dataset, "collection")) "collection" else "reference")
  }, ignoreInit = FALSE)

  observeEvent(input$collection_zip, {
    info <- input$collection_zip
    if (is.null(info)) return()
    dest <- file.path(session_dir, paste0("import-", collection_state$loaded_token + 1L))
    report <- tryCatch(
      read_collection_zip(info$datapath, dest),
      error = function(e) list(ok = FALSE, message = "The ZIP could not be read.", items = list(), root = NULL)
    )
    apply_report(report)
    dataset_choice("collection")
    updateRadioButtons(session, "cmp_dataset", selected = "collection")
  }, ignoreInit = TRUE)

  options(midi_symmetry.import_collection = function(root) {
    report <- validate_collection_dir(root)
    apply_report(report)
    dataset_choice("collection")
    updateRadioButtons(session, "cmp_dataset", selected = "collection")
  })

  observeEvent(input$saved_analysis, {
    path <- input$saved_analysis %||% ""
    if (saved_analysis_is_none(path) || !file.exists(path)) {
      saved_menu("")
      dataset_choice("reference")
      updateRadioButtons(session, "data_source", selected = "builtin")
      updateRadioButtons(session, "cmp_dataset", selected = "reference")
      return()
    }
    saved_menu(path)
    dest <- file.path(session_dir, paste0("saved-", collection_state$loaded_token + 1L))
    report <- tryCatch(
      read_collection_zip(path, dest),
      error = function(e) list(ok = FALSE, message = "The saved analysis could not be opened.", items = list(), root = NULL)
    )
    apply_report(report)
    dataset_choice("collection")
    updateRadioButtons(session, "cmp_dataset", selected = "collection")
  }, ignoreInit = TRUE)

  active_frame <- reactive({
    if (identical(dataset_choice(), "collection")) return(collection_state$table)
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
    labels <- if (!is.null(frame) && "group_label" %in% names(frame)) frame$group_label else character()
    picked <- comparison_group_selection(
      labels,
      input$cmp_dataset %||% "reference",
      input$cmp_group_a,
      input$cmp_group_b
    )
    if (!length(picked$choices)) return()
    updateSelectInput(session, "cmp_group_a", choices = picked$choices, selected = picked$group_a)
    updateSelectInput(session, "cmp_group_b", choices = picked$choices, selected = picked$group_b)
    pair_cols <- structural_numeric_columns(frame)
    nonbeat <- setdiff(pair_cols, BEAT_GRID_MEASUREMENTS)
    pool <- if (length(nonbeat) >= 2) nonbeat else pair_cols
    if (length(pool) >= 1) {
      x <- input$struct_x
      y <- input$struct_y
      if (is.null(x) || length(x) != 1 || !x %in% pool) {
        x <- if ("pitch_transpositional_symmetry" %in% pool) "pitch_transpositional_symmetry" else pool[[1]]
      }
      if (is.null(y) || length(y) != 1 || !y %in% pool || identical(y, x)) {
        other <- pool[pool != x]
        y <- if ("pitch_inversion_symmetry" %in% other) "pitch_inversion_symmetry" else if (length(other)) other[[1]] else x
      }
      updateSelectInput(session, "struct_x", choices = structural_choice_labels(pool), selected = x)
      updateSelectInput(session, "struct_y", choices = structural_choice_labels(pool), selected = y)
    }
    genres <- if (!is.null(frame) && "genre" %in% names(frame)) {
      vals <- sort(unique(as.character(frame$genre)))
      vals <- vals[!is.na(vals) & nzchar(vals)]
      vals
    } else {
      character()
    }
    current_genre <- normalize_genre_choice(input$cmp_genre)
    if (!nzchar(current_genre) || !current_genre %in% genres) current_genre <- "all"
    updateSelectInput(
      session, "cmp_genre",
      choices = c("All genres" = "all", stats::setNames(genres, genres)),
      selected = current_genre
    )
  }, ignoreInit = FALSE)

  current_view <- reactive({
    dataset <- dataset_choice()
    base <- active_frame()
    if (identical(dataset, "collection") && (is.null(base) || !nrow(base))) {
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
      analyzer_rows(),
      input$cmp_measurement,
      input$cmp_group_a,
      input$cmp_group_b,
      text = "",
      inspection_ids = input$cmp_inspect %||% character()
    )
  })

  inspect_choices <- reactiveVal(character())
  pinned_selection <- reactiveVal(character())
  catalogue_ids <- reactive({
    rows <- filtered_rows()
    if (is.null(rows) || !nrow(rows) || !"item_id" %in% names(rows)) return(character())
    ids <- as.character(rows$item_id)
    ids <- ids[!is.na(ids) & nzchar(ids)]
    ids
  })
  catalogue_signature <- reactive(paste(catalogue_ids(), collapse = "\n"))
  piece_frame <- reactive({
    rows <- filtered_rows()
    if (is.null(rows) || !nrow(rows)) return(tibble::tibble())
    rows
  })
  selected_pieces <- reactive({
    frame <- piece_frame()
    if (is.null(frame) || !nrow(frame) || !"item_id" %in% names(frame)) return(tibble::tibble())
    ids <- pinned_selection()
    frame[as.character(frame$item_id) %in% ids, , drop = FALSE]
  })

  observeEvent(catalogue_signature(), {
    ids <- catalogue_ids()
    frame <- filtered_rows()
    labels <- ids
    if (!is.null(frame) && nrow(frame) && "display_name" %in% names(frame) && "item_id" %in% names(frame)) {
      named <- stats::setNames(as.character(frame$display_name), as.character(frame$item_id))
      labels <- as.character(named[ids])
    }
    choices <- named_item_choices(ids, labels)
    ids <- unname(choices)
    inspect_choices(ids)
    previous <- pinned_selection()
    previous <- previous[!is.na(previous) & nzchar(previous)]
    keep <- intersect(previous, ids)
    dataset_now <- dataset_choice()
    switched <- !is.null(last_dataset()) && !identical(last_dataset(), dataset_now)
    if (switched && length(previous) > 0 && length(keep) == 0) {
      collection_state$selection_note <- "Selection cleared because the dataset changed."
      dataset_note_hold(TRUE)
    } else if (switched) {
      collection_state$selection_note <- NULL
      dataset_note_hold(FALSE)
    }
    last_dataset(dataset_now)
    if (!identical(keep, previous)) pinned_selection(keep)
    updateSelectizeInput(
      session, "cmp_inspect",
      choices = choices,
      selected = keep,
      server = TRUE
    )
  }, ignoreInit = FALSE)

  output$collection_import_status <- renderUI({
    if (!identical(input$data_source, "collection")) return(NULL)
    lines <- collection_status_lines(collection_state$report)
    rejected <- collection_state$rejected_lines
    notice <- collection_state$import_message
    if (!length(lines) && !length(rejected) && (is.null(notice) || !nzchar(notice %||% "")) && is.null(collection_state$report)) {
      return(p(class = "upload-note", "No collection is imported yet."))
    }
    tagList(
      if (!is.null(notice) && nzchar(notice %||% "")) p(class = "caveat", notice),
      if (length(rejected)) tags$ul(class = "upload-note", lapply(rejected, tags$li)),
      if (length(lines)) {
        tagList(
          p(class = "upload-note", "Each line is one item in the collection on screen. A failed item stays listed. Ready items can be compared and opened."),
          tags$ul(class = "upload-note", lapply(lines, tags$li))
        )
      }
    )
  })

  output$cmp_open_message <- renderUI({
    note <- collection_state$open_message
    if (is.null(note) || !nzchar(note %||% "")) return(NULL)
    p(class = "caveat", note)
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
    dataset <- dataset_choice()
    dataset_label <- if (identical(dataset, "collection")) "imported collection" else "reference corpus"
    view <- current_view()
    if (!isTRUE(view$ok)) {
      return(div(class = "caveat", p(view$message)))
    }
    stats <- view$stats
    query <- trimws(input$cmp_query %||% "")
    filter_label <- if (nzchar(query)) query else "(none)"
    spreads <- tapply(view$records$value, view$records$group_label, function(vals) {
      if (length(vals) < 2) return(NA_real_)
      stats::IQR(vals)
    })
    spread_lines <- lapply(names(spreads), function(label) {
      tags$li(sprintf(
        "Spread (interquartile range) in %s: %s. That is the width of the middle half of the scores. It stays unknown when a group has fewer than two scores.",
        label, fmt_num(unname(spreads[[label]]))
      ))
    })
    count_lines <- if (isTRUE(stats$single_group)) {
      list(
        tags$li(sprintf(
          "One group (%s): %d usable observations. The count is how many pieces have a finite score. Median: %s.",
          stats$group_a, stats$n_a, fmt_num(stats$median_a)
        )),
        tags$li("This is a summary of that group, not a comparison of two groups.")
      )
    } else {
      list(
        tags$li(sprintf(
          "Usable observations in %s: %d. The count is how many pieces have a finite score. Median: %s.",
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
      )
    }
    tagList(
      p(id = "cmp-scope", cohort_scope_text(analyzer_rows())),
      p(
        id = "cmp-measurement",
        sprintf("Measurement: %s (%s).", view$info$title %||% "", view$info$key %||% "")
      ),
      p(
        id = "cmp-active-dataset",
        tags$strong("Active dataset: "), dataset_label,
        ". Text filter: ", filter_label,
        ". Groups: ", stats$group_a, " and ", stats$group_b, "."
      ),
      tags$ul(c(count_lines, spread_lines)),
      if (!is.null(view$restriction)) div(class = "caveat", p(view$restriction)),
      p(class = "text-muted", "The boxes, the cumulative curve, the piece table, and the measurement download use these same rows. A missing score is left out of the count. It is not filled in."),
      if (is_reference_corpus(active_frame())) p("These structural scores come from the Lakh MIDI Dataset. On this extract the groups are Tagtraum CD2 genres.")
    )
  })

  output$cmp_plot <- plotly::renderPlotly({
    view <- current_view()
    gate <- distribution_plot_gate(view)
    if (!identical(gate, "show")) return(empty_plot(gate))
    records <- view$records
    records$hover <- paste0(
      records$display_name, "<br>",
      "group ", records$group_label, "<br>",
      fmt_num(records$value), "<br>",
      records$result_origin
    )
    plotly::ggplotly(comparison_boxplot(records, view$info$title), tooltip = "text")
  })

  output$cmp_ecdf <- plotly::renderPlotly({
    view <- current_view()
    gate <- distribution_plot_gate(view)
    if (!identical(gate, "show")) return(empty_plot(gate))
    plotly::ggplotly(distribution_ecdf_plot(view$records))
  })

  viewer_display <- reactive({
    picked <- attach_transform_means(selected_pieces())
    if (is.null(picked) || !nrow(picked)) return(tibble::tibble())
    groups <- viewer_column_groups(picked)
    cols <- unlist(groups, use.names = FALSE)
    cols <- cols[cols %in% names(picked)]
    if (!length(cols)) return(tibble::tibble())
    show <- picked[, cols, drop = FALSE]
    reference <- is_reference_corpus(picked)
    for (col in names(show)) {
      missing <- field_missing_text(picked, col)
      if (is.numeric(show[[col]]) || col == "year") {
        vals <- safe_numeric_column(show[[col]], nrow(show))
        ok <- is.finite(vals) & if (identical(col, "year")) vals > 0 else TRUE
        show[[col]] <- ifelse(ok, format(vals, digits = 4, trim = TRUE), missing)
      } else {
        vals <- as.character(show[[col]])
        blank <- is.na(vals) | !nzchar(vals)
        vals[blank] <- missing[blank]
        show[[col]] <- vals
      }
    }
    labels <- stats::setNames(names(show), names(show))
    for (group in groups) {
      if (!length(group)) next
      hit <- intersect(unname(group), names(show))
      labels[hit] <- names(group)[match(hit, unname(group))]
    }
    attr(show, "viewer_labels") <- labels
    attr(show, "viewer_groups") <- groups
    show
  })

  viewer_checked <- reactive({
    c(
      as.character(input$viewer_lmd %||% character()),
      as.character(input$viewer_msd %||% character()),
      as.character(input$viewer_tagtraum %||% character()),
      as.character(input$viewer_taste %||% character()),
      as.character(input$viewer_meta %||% character()),
      as.character(input$viewer_struct %||% character()),
      as.character(input$viewer_transform %||% character()),
      as.character(input$viewer_prov %||% character())
    )
  })

  observe({
    rows <- filtered_rows()
    if (is.null(rows) || !ncol(rows)) return()
    for (key in paste0(names(PER_GROUP_B_COLUMNS), "_mean")) rows[[key]] <- NA_real_
    groups <- viewer_column_groups(rows)
    update_group <- function(input_id, group) {
      group <- group %||% character()
      current <- intersect(as.character(isolate(input[[input_id]]) %||% character()), unname(group))
      updateCheckboxGroupInput(
        session, input_id,
        choices = if (length(group)) group else character(0),
        selected = if (length(current)) current else unname(group)
      )
    }
    update_group("viewer_lmd", groups[["LMD structural"]])
    update_group("viewer_msd", groups[["MSD metadata"]])
    update_group("viewer_tagtraum", groups[["Tagtraum genre"]])
    update_group("viewer_taste", groups[["Taste Profile listening"]])
    update_group("viewer_transform", groups[["Transform results"]])
    update_group("viewer_prov", groups$Provenance)
  })

  output$viewer_optional_groups <- renderUI({
    rows <- filtered_rows()
    if (is.null(rows) || !nrow(rows)) return(NULL)
    groups <- viewer_column_groups(rows)
    meta <- groups$Metadata %||% character()
    struct <- groups[["Structural measurements"]] %||% character()
    parts <- list()
    if (length(meta)) {
      parts <- c(parts, list(checkboxGroupInput("viewer_meta", "Metadata", choices = meta, selected = unname(meta))))
    }
    if (length(struct)) {
      parts <- c(parts, list(checkboxGroupInput(
        "viewer_struct", "Structural measurements", choices = struct, selected = unname(struct)
      )))
    }
    if (!length(parts)) return(NULL)
    tagList(parts)
  })

  output$viewer_table <- DT::renderDT({
    show <- viewer_display()
    shiny::validate(shiny::need(nrow(show) > 0, "Select songs in Song list & import."))
    labels <- attr(show, "viewer_labels")
    chosen <- intersect(viewer_checked(), names(show))
    if (length(chosen)) show <- show[, chosen, drop = FALSE]
    if (!is.null(labels)) {
      names(show) <- ifelse(names(show) %in% names(labels), unname(labels[names(show)]), names(show))
    }
    DT::datatable(show, rownames = FALSE, options = list(pageLength = 8, scrollX = TRUE, searching = FALSE))
  })

  output$viewer_export <- renderUI({
    if (length(pinned_selection()) < 1) {
      return(p(class = "upload-note", "Select one or more songs before exporting."))
    }
    tagList(
      downloadButton("viewer_csv", "Export table (CSV)"),
      downloadButton("cmp_export", "Export collection (ZIP)"),
      p(class = "upload-note", "Export table (CSV) writes the columns on screen. Export collection (ZIP) writes the selected songs. When those songs have stored files, reopen that ZIP with Prepared collection import.")
    )
  })

  output$viewer_csv <- downloadHandler(
    filename = function() "selected-songs.csv",
    content = function(file) {
      show <- viewer_display()
      shiny::validate(shiny::need(nrow(show) > 0, "Select one or more songs before exporting."))
      labels <- attr(show, "viewer_labels")
      chosen <- intersect(viewer_checked(), names(show))
      if (length(chosen)) show <- show[, chosen, drop = FALSE]
      if (!is.null(labels)) {
        names(show) <- ifelse(names(show) %in% names(labels), unname(labels[names(show)]), names(show))
      }
      readr::write_csv(show, file)
      refuse_empty_download(file)
    }
  )

  output$transform_song <- renderUI({
    if (identical(collection_state$history_focus, "trajectory")) {
      return(p("Not available. This song has an older stored window trajectory, not per-group B_g,t = C·D."))
    }
    if (!isTRUE(collection_state$opened) || is.null(collection_state$transitions) || !nrow(collection_state$transitions)) {
      return(p("Not available. Open a song that has state and transition files. The generic whole-song B_t baseline is a different series and is not shown here."))
    }
    tr <- collection_state$transitions
    groups <- intersect(c("B_rotation", "B_reflection", "B_repetition", "B_transposition", "B_inversion"), names(tr))
    if (!length(groups)) {
      return(p("Per-group B_g,t = C·D is not stored for this piece. The legacy transition label is not a substitute."))
    }
    means <- vapply(groups, function(col) {
      vals <- suppressWarnings(as.numeric(tr[[col]]))
      if (!any(is.finite(vals))) "not stored for this piece" else sprintf("%.3f", mean(vals[is.finite(vals)]))
    }, character(1))
    tagList(
      p(strong(collection_state$display_name)),
      p("Per-group B_g,t = C·D, mean over this song's windows. This is not the generic whole-song B_t baseline and not the legacy transition label."),
      tags$ul(lapply(names(means), function(nm) tags$li(paste(gsub("_", " ", nm), means[[nm]]))))
    )
  })

  question_table_data <- reactive({
    rows <- filtered_rows()
    if (is.null(rows) || !nrow(rows)) return(tibble::tibble())
    base <- compact_question_table(list(ok = TRUE, rows = rows))
    tagged <- catalogue_source_columns(rows)
    if (!is.null(tagged) && nrow(tagged) == nrow(base)) {
      base[["Genre (Tagtraum)"]] <- tagged$genre_tagtraum
      base[["song hotttnesss (MSD)"]] <- tagged$hotttnesss_msd
      base[["play count (Taste Profile)"]] <- tagged$play_taste
      base[["listeners (Taste Profile)"]] <- tagged$listeners_taste
    }
    base
  })

  output$question_table <- DT::renderDT({
    show <- question_table_data()
    shiny::validate(shiny::need(nrow(show) > 0, "No songs match the active dataset and text filter."))
    rows <- filtered_rows()
    chosen <- isolate(pinned_selection())
    selected <- if (!is.null(rows) && nrow(rows) && "item_id" %in% names(rows)) which(as.character(rows$item_id) %in% chosen) else integer()
    DT::datatable(
      show,
      rownames = FALSE,
      selection = list(mode = "multiple", selected = selected, target = "row"),
      filter = "none",
      options = list(pageLength = 8, scrollX = TRUE, searching = FALSE)
    )
  })

  catalogue_choice_labels <- function(ids, rows) {
    labels <- vapply(ids, function(id) {
      if (length(id) != 1 || is.na(id) || !nzchar(id)) return("")
      item_display_name(rows, id)
    }, character(1))
    named_item_choices(ids, labels)
  }

  clicked_row_id <- function(rows) {
    last_index <- suppressWarnings(as.integer(isolate(input$question_table_row_last_clicked)))
    if (length(last_index) != 1 || is.na(last_index) || is.null(rows) || !nrow(rows)) return(NA_character_)
    if (last_index < 1 || last_index > nrow(rows) || !"item_id" %in% names(rows)) return(NA_character_)
    as.character(rows$item_id[[last_index]])
  }

  resolve_open_id <- function(ids) {
    ids <- as.character(ids %||% character())
    ids <- ids[!is.na(ids) & nzchar(ids)]
    clicked <- as.character(last_clicked_id() %||% "")
    if (length(clicked) == 1 && nzchar(clicked) && clicked %in% ids) return(clicked)
    chosen <- as.character(isolate(input$cmp_open_which) %||% "")
    if (length(chosen) == 1 && nzchar(chosen) && chosen %in% ids) return(chosen)
    if (length(ids)) ids[[length(ids)]] else ""
  }

  sync_open_chooser <- function(ids) {
    rows <- isolate(filtered_rows())
    ids <- as.character(ids %||% character())
    ids <- ids[!is.na(ids) & nzchar(ids)]
    last_id <- clicked_row_id(rows)
    if (length(last_id) == 1 && !is.na(last_id) && nzchar(last_id) && last_id %in% ids) {
      last_clicked_id(last_id)
      pending_open_id(last_id)
    }
    selected <- resolve_open_id(ids)
    updateSelectInput(
      session, "cmp_open_which",
      choices = if (length(ids)) catalogue_choice_labels(ids, rows) else c("No song selected" = ""),
      selected = selected
    )
    selected
  }

  observeEvent(input$question_table_rows_selected, {
    index <- input$question_table_rows_selected
    rows <- isolate(filtered_rows())
    if (is.null(index) || !length(index) || all(is.na(index))) {
      # A dataset change rebuilds the table and the browser reports no rows.
      # That report is not a user clear, so the note above the table stays.
      if (isTRUE(dataset_note_hold())) return()
      collection_state$selection_note <- NULL
      if (length(pinned_selection())) pinned_selection(character())
      sync_open_chooser(character())
      return()
    }
    if (is.null(rows) || !nrow(rows) || !"item_id" %in% names(rows)) return()
    index <- index[!is.na(index) & index >= 1 & index <= nrow(rows)]
    if (!length(index)) return()
    ids <- unique(as.character(rows$item_id[index]))
    ids <- ids[!is.na(ids) & nzchar(ids)]
    if (length(ids)) {
      collection_state$selection_note <- NULL
      dataset_note_hold(FALSE)
    }
    if (!identical(sort(ids), sort(pinned_selection()))) {
      pinned_selection(ids)
      choices <- unique(c(isolate(inspect_choices()), ids))
      updateSelectizeInput(
        session, "cmp_inspect",
        choices = catalogue_choice_labels(choices, rows),
        selected = ids,
        server = TRUE
      )
    }
    sync_open_chooser(ids)
  }, ignoreInit = TRUE, ignoreNULL = FALSE)

  observeEvent(input$cmp_open_which, {
    id <- as.character(input$cmp_open_which %||% "")
    if (length(id) != 1 || !nzchar(id) || !id %in% isolate(catalogue_ids())) return()
    pending <- as.character(pending_open_id() %||% "")
    if (nzchar(pending) && !identical(id, pending)) {
      pending_open_id("")
      return()
    }
    pending_open_id("")
    last_clicked_id(id)
  }, ignoreInit = TRUE)

  observeEvent(input$cmp_inspect, {
    ids <- as.character(input$cmp_inspect %||% character())
    ids <- unique(ids[!is.na(ids) & nzchar(ids)])
    ids <- intersect(ids, catalogue_ids())
    if (length(ids)) {
      collection_state$selection_note <- NULL
      dataset_note_hold(FALSE)
    }
    if (!identical(sort(ids), sort(pinned_selection()))) pinned_selection(ids)
    rows <- isolate(filtered_rows())
    index <- integer()
    if (!is.null(rows) && nrow(rows) && "item_id" %in% names(rows) && length(ids)) {
      index <- unlist(lapply(ids, function(id) which(as.character(rows$item_id) == id)[1]), use.names = FALSE)
      index <- index[!is.na(index)]
    }
    DT::selectRows(DT::dataTableProxy("question_table"), if (length(index)) index else NULL)
    sync_open_chooser(ids)
  }, ignoreInit = FALSE, ignoreNULL = FALSE)

  observeEvent(input$cmp_clear_selection, {
    collection_state$selection_note <- NULL
    dataset_note_hold(FALSE)
    pinned_selection(character())
    ids <- catalogue_ids()
    frame <- filtered_rows()
    labels <- ids
    if (!is.null(frame) && nrow(frame) && "display_name" %in% names(frame) && "item_id" %in% names(frame)) {
      named <- stats::setNames(as.character(frame$display_name), as.character(frame$item_id))
      labels <- as.character(named[ids])
    }
    updateSelectizeInput(
      session, "cmp_inspect",
      choices = named_item_choices(ids, labels),
      selected = character(),
      server = TRUE
    )
    DT::selectRows(DT::dataTableProxy("question_table"), NULL)
  }, ignoreInit = TRUE)

  output$history_focus <- renderText({
    focus <- collection_state$history_focus %||% "example"
    if (is.null(focus) || !nzchar(focus)) "example" else focus
  })
  outputOptions(output, "history_focus", suspendWhenHidden = FALSE)

  output$continuation_banner <- renderUI({
    if (identical(collection_state$history_focus, "trajectory")) {
      return(div(
        class = "caveat",
        p(
          paste0("Continuation is unavailable for ", trimws(collection_state$trajectory_name %||% ""), "."),
          "This song has an older stored window trajectory, not state and transition files. ",
          "A state history would leave continuation unobserved at the first window."
        )
      ))
    }
    if (isTRUE(collection_state$opened)) return(p(paste("Opened piece:", collection_state$display_name)))
    p("Example timeline. Open a song from Song list & import to inspect that song instead.")
  })

  output$opened_song_announcement <- renderUI({
    name <- collection_state$trajectory_name %||% ""
    if (!nzchar(name)) name <- collection_state$display_name %||% ""
    if (!nzchar(name)) return(NULL)
    tags$p(
      id = "opened-song-announcement",
      class = "visually-hidden",
      role = "status",
      `aria-live` = "polite",
      `aria-atomic` = "true",
      trimws(name)
    )
  })

  output$history_banner <- renderUI({
    if (identical(collection_state$history_focus, "trajectory")) {
      return(tagList(
        p(strong(collection_state$trajectory_name)),
        p("Older stored window trajectory only; no state/transition history. Time is quarter-note beats.")
      ))
    }
    if (isTRUE(collection_state$opened)) {
      return(p(
        paste("Opened piece:", collection_state$display_name),
        tags$span(class = "visually-hidden", collection_state$opened_item_id)
      ))
    }
    p("Example timeline. Open a piece from Song list & import to inspect that piece instead.")
  })

  output$trajectory_plot <- plotly::renderPlotly({
    rows <- collection_state$trajectory
    if (is.null(rows) || !nrow(rows)) return(empty_plot("No stored window trajectory is open."))
    plotly::ggplotly(trajectory_plot(rows))
  })

  output$trajectory_note <- renderUI({
    rows <- collection_state$trajectory
    if (is.null(rows) || !nrow(rows)) return(NULL)
    flagged <- if ("onset_note" %in% names(rows)) sum(grepl("without supporting", rows$onset_note)) else 0L
    p(sprintf("%d windows. %d have a symmetry reading without supporting note onsets.", nrow(rows), flagged))
  })

  output$selected_vs_dataset <- renderUI({
    dataset <- filtered_rows()
    n <- if (is.null(dataset)) 0L else nrow(dataset)
    picked <- selected_pieces()
    if (is.null(picked) || !nrow(picked)) {
      return(p(
        "No songs are selected. Charts on this page describe the active dataset (",
        n, " songs). Select songs in Song list & import to compare them with that dataset."
      ))
    }
    key <- input$cmp_measurement %||% ""
    info <- if (nzchar(key)) tryCatch(measurement_info(key), error = function(e) NULL) else NULL
    title <- if (!is.null(info)) info$title else "Selected measurement"
    dataset_vals <- if (!is.null(dataset) && nzchar(key) && key %in% names(dataset)) {
      safe_numeric_column(dataset[[key]], nrow(dataset))
    } else {
      numeric()
    }
    finite_ds <- dataset_vals[is.finite(dataset_vals)]
    med <- if (length(finite_ds)) stats::median(finite_ds) else NA_real_
    items <- lapply(seq_len(nrow(picked)), function(i) {
      row <- picked[i, , drop = FALSE]
      id <- as.character(row$item_id[[1]])
      name <- if ("display_name" %in% names(row)) as.character(row$display_name[[1]]) else id
      if (is.na(name) || !nzchar(name)) name <- id
      if (!nzchar(key) || !key %in% names(row)) {
        return(tags$li(sprintf("%s (%s): not stored for this piece.", name, id)))
      }
      val <- suppressWarnings(as.numeric(row[[key]][[1]]))
      if (!is.finite(val)) {
        return(tags$li(sprintf("%s (%s): not stored for this piece.", name, id)))
      }
      place <- if (!is.finite(med)) {
        "The dataset median is not available."
      } else if (val > med) {
        sprintf("Above the dataset median (%s).", fmt_num(med))
      } else if (val < med) {
        sprintf("Below the dataset median (%s).", fmt_num(med))
      } else {
        sprintf("At the dataset median (%s).", fmt_num(med))
      }
      tags$li(sprintf("%s (%s): %s is %s. %s", name, id, title, fmt_num(val), place))
    })
    tagList(
      p(strong("Selected songs compared with the active dataset.")),
      p(sprintf(
        "%d selected song(s), %d songs in the active dataset after the text filter. Changing the question keeps this selection.",
        nrow(picked), n
      )),
      tags$ul(items)
    )
  })

  output$selection_dataset_note <- renderUI({
    note <- collection_state$selection_note
    if (is.null(note) || !nzchar(note %||% "")) return(NULL)
    div(id = "selection-dataset-note", class = "caveat", p(note))
  })
  outputOptions(output, "selection_dataset_note", suspendWhenHidden = FALSE)

  output$source_filters_enabled <- renderText({
    if (identical(dataset_choice(), "reference")) "yes" else "no"
  })
  outputOptions(output, "source_filters_enabled", suspendWhenHidden = FALSE)

  output$source_filter_status <- renderUI({
    if (identical(dataset_choice(), "reference")) return(NULL)
    p(
      id = "source-filters-unavailable",
      class = "upload-note",
      "Genre, listening, popularity, and year filters are not available for this dataset."
    )
  })

  output$catalogue_import_note <- renderUI({
    if (!identical(dataset_choice(), "collection")) return(NULL)
    report <- collection_state$report
    if (is.null(report) || !length(report$items)) return(NULL)
    failed <- Filter(function(item) !isTRUE(item$ready), report$items)
    n <- length(failed)
    if (!n) return(NULL)
    names <- vapply(failed, function(item) {
      nm <- item$display_name
      if (is.null(nm) || length(nm) != 1 || is.na(nm) || !nzchar(nm)) as.character(item$item_id) else as.character(nm)
    }, character(1))
    p(
      class = "caveat",
      sprintf(
        "%d %s failed to import and %s not in this table: %s.",
        n,
        if (n == 1) "item" else "items",
        if (n == 1) "is" else "are",
        paste(names, collapse = ", ")
      )
    )
  })

  output$history_availability <- renderUI({
    ids <- pinned_selection()
    if (!length(ids)) ids <- as.character(input$cmp_inspect %||% character())
    ids <- ids[!is.na(ids) & nzchar(ids)]
    ids <- intersect(ids, catalogue_ids())
    if (!length(ids)) {
      return(p(class = "upload-note", "Select one or more songs. Open occupation opens the song named in Open this song."))
    }
    chosen <- resolve_open_id(ids)
    frame <- piece_frame()
    row <- frame[rows_where(as.character(frame$item_id) == chosen), , drop = FALSE]
    label <- if (nrow(row)) history_availability_label(row) else "No history stored"
    hist <- reference_history_status(chosen)
    if (identical(hist$kind, "ready")) label <- "State and transition history"
    if (identical(hist$kind, "failed")) label <- paste("not processed:", hist$reason)
    name <- if (nrow(row) && "display_name" %in% names(row) && nzchar(as.character(row$display_name[[1]]) %||% "")) {
      as.character(row$display_name[[1]])
    } else {
      chosen
    }
    p(
      class = "upload-note",
      sprintf(
        "Opening %s. %s %d selected song%s stay available in Analyzer kit and Combined data viewer.",
        name, label[[1]], length(ids), if (length(ids) == 1) "" else "s"
      )
    )
  })

  output$cmp_table <- DT::renderDT({
    view <- current_view()
    shiny::validate(shiny::need(isTRUE(view$ok), view$message %||% "No active comparison."))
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
    picked <- selected_pieces()
    if (is.null(picked) || !nrow(picked)) {
      return(p("Select pieces from the active question to put them side by side. The question's other rows stay as they are."))
    }
    rows <- lapply(seq_len(nrow(picked)), function(i) {
      row <- picked[i, ]
      value <- if ("value" %in% names(row)) row$value else NA_real_
      group <- if ("group_label" %in% names(row)) row$group_label else ""
      origin <- if ("result_origin" %in% names(row)) row$result_origin else ""
      timing <- if ("timing_source" %in% names(row)) row$timing_source else ""
      tags$tr(
        tags$td(row$display_name),
        tags$td(group),
        tags$td(origin),
        tags$td(timing),
        tags$td(fmt_num(value))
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
      rows <- view$records[rows_where(as.character(view$records$source_id) == source_id), , drop = FALSE]
      names <- paste(unique(rows$display_name), collapse = ", ")
      alignment <- version_alignment_text(rows)
      eligible <- !startsWith(alignment, "Alignment is not claimed")
      if (isTRUE(eligible) && nrow(rows) >= 2 && all(!is.na(rows$bundle_dir)) && all(nzchar(rows$bundle_dir))) {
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
            length(matched$matches), " window pair(s) share boundaries under each file's single tempo. ",
            length(matched$unmatched_a), " and ", length(matched$unmatched_b),
            " windows are unmatched. ",
            if (assumed) "An assumed default tempo is not a recovered tempo. " else "",
            alignment
          )
        }
      }
      tags$li(
        tags$strong(source_id), " has ", nrow(rows), " versions in this comparison (", names, "). ",
        "They stay separate pieces. Window numbers are equal divisions of each version's own note span, not a shared audio interval. ",
        alignment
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
      result <- preset_state()
      show <- preset_export_frame(result)
      shiny::validate(shiny::need(
        isTRUE(result$ok) && !is.null(show) && nrow(show) > 0,
        result$message %||% "This question has no rows to download."
      ))
      atomic <- vapply(show, is.atomic, logical(1))
      write_view_csv(show[, atomic, drop = FALSE], file)
      refuse_empty_download(file)
    }
  )
  output$export_ready <- renderText({
    if (length(pinned_selection()) > 0) "TRUE" else "FALSE"
  })
  outputOptions(output, "export_ready", suspendWhenHidden = FALSE)

  output$cmp_export <- downloadHandler(
    filename = function() "question-export.zip",
    content = function(file) {
      picked <- selected_pieces()
      shiny::validate(shiny::need(
        !is.null(picked) && nrow(picked) > 0,
        "Select one or more songs before exporting."
      ))
      show <- picked
      stage <- tempfile("question-export-")
      dir.create(stage)
      on.exit(unlink(stage, recursive = TRUE, force = TRUE), add = TRUE)
      atomic <- vapply(show, is.atomic, logical(1))
      readr::write_csv(show[, atomic, drop = FALSE], file.path(stage, "question.csv"))
      picked <- selected_pieces()
      if (!is.null(picked) && nrow(picked)) {
        side_atomic <- vapply(picked, is.atomic, logical(1))
        readr::write_csv(picked[, side_atomic, drop = FALSE], file.path(stage, "selected_pieces.csv"))
        saved <- write_subset_collection(stage, picked)
        if (!isTRUE(saved$ok)) stop(saved$message %||% "The collection ZIP could not be written.")
      }
      if (file.exists(file)) unlink(file)
      old <- setwd(stage)
      on.exit(setwd(old), add = TRUE)
      utils::zip(zipfile = file, files = list.files(stage, recursive = TRUE), flags = "-qr")
      refuse_empty_download(file)
    }
  )

  output$cmp_side_ready <- renderText({
    if (isTRUE(side_export_ready(list(ok = isTRUE(preset_state()$ok), side = selected_pieces()))$ok)) "TRUE" else "FALSE"
  })
  output$cmp_bundle_ready <- renderText({
    if (isTRUE(bundle_export_ready(list(ok = isTRUE(preset_state()$ok), side = selected_pieces()))$ok)) "TRUE" else "FALSE"
  })
  outputOptions(output, "cmp_side_ready", suspendWhenHidden = FALSE)
  outputOptions(output, "cmp_bundle_ready", suspendWhenHidden = FALSE)

  output$cmp_dl_side <- downloadHandler(
    filename = function() "side_by_side_measurements.csv",
    content = function(file) {
      ready <- side_export_ready(list(ok = isTRUE(preset_state()$ok), side = selected_pieces()))
      shiny::validate(shiny::need(isTRUE(ready$ok), ready$message))
      write_view_csv(ready$rows, file)
      refuse_empty_download(file)
    }
  )
  output$cmp_dl_bundles <- downloadHandler(
    filename = function() "selected_analysis.zip",
    content = function(file) {
      picked <- selected_pieces()
      ready <- bundle_export_ready(list(ok = isTRUE(preset_state()$ok), side = picked))
      shiny::validate(shiny::need(isTRUE(ready$ok), ready$message))
      dirs <- ready$dirs
      stage <- tempfile("analysis-zip-")
      dir.create(stage)
      on.exit(unlink(stage, recursive = TRUE, force = TRUE), add = TRUE)
      for (dir in dirs) {
        item_id <- picked$item_id[match(dir, picked$bundle_dir)][[1]]
        target <- stage_export_dir(stage, item_id)
        if (is.null(target)) stop("An item id is not safe to export.")
        dir.create(target, recursive = TRUE, showWarnings = FALSE)
        for (name in c("song.csv", "states.csv", "transitions.csv", "manifest.json", "provenance.json")) {
          src <- file.path(dir, name)
          if (file.exists(src)) file.copy(src, file.path(target, name))
        }
      }
      if (file.exists(file)) unlink(file)
      old <- setwd(stage)
      on.exit(setwd(old), add = TRUE)
      utils::zip(zipfile = file, files = list.files(stage), flags = "-qr")
      refuse_empty_download(file)
    }
  )

  filtered_rows <- reactive({
    apply_source_filters(
      apply_text_filter(active_frame(), text_query() %||% ""),
      genre = source_filter_state$genre %||% "",
      has_listening = isTRUE(source_filter_state$has_listening),
      has_hotttnesss = isTRUE(source_filter_state$has_hotttnesss),
      year_min = source_filter_state$year_min,
      year_max = source_filter_state$year_max
    )
  })
  analyzer_prep <- reactive({
    one_row_per_midi_hash(filtered_rows(), isTRUE(input$one_row_per_hash))
  })
  analyzer_rows <- reactive(analyzer_prep()$rows)
  output$question_brief <- renderUI(question_brief_ui(preset_name()))
  active_stats <- reactive({
    rows <- analyzer_rows()
    preset <- preset_name()
    measure <- input$cmp_measurement %||% "pitch_transpositional_symmetry"
    groups <- if (!is.null(rows) && "group_label" %in% names(rows)) as.character(rows$group_label) else character()
    values <- if (!is.null(rows) && measure %in% names(rows)) rows[[measure]] else numeric()
    scale <- !identical(input$pca_scale, FALSE)
    predictors <- c(input$adjust_x %||% "play_count", input$adjust_z %||% "")
    predictors <- predictors[nzchar(predictors)]
    if (identical(preset, "tagtraum")) return(multi_group_tests(values, if ("genre" %in% names(rows)) rows$genre else groups, min_n = 5))
    if (identical(preset, "association")) {
      outcome <- input$assoc_outcome %||% "log_play"
      vec <- association_vectors(rows, measure, outcome)
      return(with_scatter(
        correlation_with_ci(vec$score, vec$outcome),
        vec$score, vec$outcome, measure, association_outcome_label(outcome)
      ))
    }
    if (identical(preset, "relationships")) {
      return(joint_structure(rows, c(input$struct_x %||% "", input$struct_y %||% ""), scale))
    }
    if (identical(preset, "adjusted")) return(linear_model_fit(rows, measure, predictors))
    if (identical(preset, "distribution")) {
      return(two_group_tests(values, groups, input$cmp_group_a, input$cmp_group_b))
    }
    if (!identical(preset, "tools")) return(list(ok = FALSE, reason = NULL))
    tool <- input$stats_tool %||% "two_group"
    if (identical(tool, "two_group")) return(two_group_tests(values, groups, input$cmp_group_a, input$cmp_group_b))
    if (identical(tool, "multi_group")) return(multi_group_tests(values, groups, min_n = 5))
    if (identical(tool, "correlation")) {
      return(with_scatter(
        correlation_with_ci(rows[[input$struct_x]], rows[[input$struct_y]]),
        suppressWarnings(as.numeric(rows[[input$struct_x]])),
        suppressWarnings(as.numeric(rows[[input$struct_y]])),
        input$struct_x, input$struct_y
      ))
    }
    if (identical(tool, "linear")) return(linear_model_fit(rows, measure, predictors))
    if (identical(tool, "bootstrap")) {
      return(bootstrap_difference(values, groups, input$cmp_group_a, input$cmp_group_b, input$bootstrap_stat %||% "median", 500L))
    }
    if (identical(tool, "permutation")) {
      return(permutation_difference(values, groups, input$cmp_group_a, input$cmp_group_b, 500L))
    }
    if (identical(tool, "pca")) return(pca_explore(rows, head(structural_numeric_columns(rows), 8), scale))
    if (identical(tool, "chi_square")) return(chi_square_symmetry(values, groups))
    descriptive_summary(rows, head(c(measure, structural_numeric_columns(rows)), 8))
  })
  preset_name <- reactive(input$cmp_preset %||% "distribution")
  contrast_state <- reactive({
    length_cut <- suppressWarnings(as.numeric(input$cmp_length_cut))
    density_cut <- suppressWarnings(as.numeric(input$cmp_density_cut))
    contrast_context(
      analyzer_rows(),
      input$cmp_measurement %||% "pitch_transpositional_symmetry",
      length_cut = if (length(length_cut) == 1 && is.finite(length_cut)) length_cut else NULL,
      density_cut = if (length(density_cut) == 1 && is.finite(density_cut)) density_cut else NULL,
      k = input$cmp_shortlist_k %||% 8,
      text = ""
    )
  })
  history_state <- reactive(history_context(analyzer_rows(), ""))
  transcription_state <- reactive({
    transcription_context(
      analyzer_rows(),
      input$cmp_measurement %||% "pitch_transpositional_symmetry",
      ""
    )
  })
  relationship_state <- reactive({
    relationship_context(
      analyzer_rows(),
      input$struct_x %||% "rhythmic_rotational_symmetry",
      input$struct_y %||% "pitch_transpositional_symmetry",
      ""
    )
  })
  listening_state <- reactive(listening_context(analyzer_rows(), ""))
  tagtraum_state <- reactive(tagtraum_context(analyzer_rows(), input$cmp_measurement %||% "pitch_transpositional_symmetry"))
  msd_hot_state <- reactive(msd_hot_context(analyzer_rows(), input$cmp_measurement %||% "pitch_transpositional_symmetry"))
  taste_state <- reactive(taste_context(analyzer_rows(), input$cmp_measurement %||% "pitch_transpositional_symmetry"))
  preset_state <- reactive({
    switch(
      preset_name(),
      contrasts = contrast_state(),
      histories = history_state(),
      transcriptions = transcription_state(),
      relationships = relationship_state(),
      listening = listening_state(),
      tagtraum = tagtraum_state(),
      msd_hot = msd_hot_state(),
      taste = taste_state(),
      association = cohort_preset(analyzer_rows(), "Does a structural score move with historical listening or popularity?"),
      adjusted = cohort_preset(analyzer_rows(), "How does a relationship change when I account for another variable?"),
      tools = cohort_preset(analyzer_rows(), "Statistical tools"),
      distribution_context(
        analyzer_rows(),
        input$cmp_measurement,
        input$cmp_group_a,
        input$cmp_group_b,
        "",
        character()
      )
    )
  })

  preset_table_ui <- function(result) {
    if (!isTRUE(result$ok)) return(div(class = "caveat", p(result$message %||% "This question has no rows.")))
    show <- result$rows
    labels <- if ("display_name" %in% names(show)) as.character(show$display_name) else result$table_ids
    piece_table <- any(c("contrast_side", "history_status", "hotttnesss_status", "rel_x") %in% names(show))
    open_ids <- if (isTRUE(piece_table)) result$table_ids else character()
    if ("open_a" %in% names(show)) {
      open_ids <- unique(c(as.character(show$open_a), as.character(show$open_b)))
      open_ids <- open_ids[!is.na(open_ids) & nzchar(open_ids)]
      labels <- open_ids
    }
    tagList(
      h3(result$question),
      p(result$guidance),
      if (!is.null(result$pearson)) {
        tags$ul(
          tags$li(sprintf("Supporting Pearson r, on pieces with both values: %s (N = %s).", fmt_num(result$pearson), result$n_both)),
          tags$li(sprintf("Supporting Spearman rho, on those same pieces: %s.", fmt_num(result$spearman)))
        )
      },
      if (!is.null(result$median_short)) {
        tags$ul(
          tags$li(sprintf("Shorter and less dense pieces passing the cutoff: %d. Median score among them: %s.", result$n_short, fmt_num(result$median_short))),
          tags$li(sprintf("Longer and denser pieces passing the cutoff: %d. Median score among them: %s.", result$n_long, fmt_num(result$median_long))),
          tags$li(sprintf("Pieces missing length or density: %d. They are not given a score.", result$n_missing))
        )
      },
      if (!is.null(result$median_hotttnesss)) {
        tags$ul(
          tags$li(sprintf("Median recorded hotttnesss: %s. The median uses recorded values only.", fmt_num(result$median_hotttnesss))),
          tags$li(sprintf("Median recorded play count: %s.", fmt_num(result$median_play_count)))
        )
      },
      if (!is.null(result$restriction)) div(class = "caveat", p(result$restriction)),
      if (!is.null(result$rows) && "history_status" %in% names(result$rows)) {
        tagList(
          p("Active proportion is the share of windows with a recorded count that contain any supported active group."),
          p("Longest unchanged dominant label, in windows."),
          p("Occupy membership changes."),
          p(sprintf(
            "%d pieces have no stored state history. Their coverage, active proportion, and longest unchanged dominant label stay unknown.",
            sum(result$rows$history_status != "stored")
          ))
        )
      },
      if (!is.null(result$rows) && "method_a" %in% names(result$rows)) {
        tagList(
          p(sprintf(
            "%d recordings have no second transcription method. Their difference stays unavailable.",
            sum(grepl("No second transcription", result$rows$pair_status))
          )),
          {
            paired <- result$rows[!grepl("No second transcription", result$rows$pair_status), , drop = FALSE]
            if (nrow(paired)) {
              names <- unique(c(as.character(paired$piece_a), as.character(paired$piece_b)))
              names <- names[!is.na(names) & nzchar(names)]
              p(paste("Paired pieces:", paste(names, collapse = ", ")))
            }
          }
        )
      },
      p("Each button opens that piece's own stored windows. Window numbers are not lined up across pieces. A piece with no stored history cannot be opened as a local analysis."),
      preset_open_buttons(open_ids, labels)
    )
  }

  preset_dt <- function(result) {
    shiny::validate(shiny::need(isTRUE(result$ok), result$message %||% "This question has no rows."))
    show <- result$rows
    keep <- intersect(names(show), c(
      "item_id", "display_name", "source_id", "group_label", "contrast_side",
      "length_value", "density_value", "score", "history_status", "n_windows",
      "coverage", "active_proportion", "longest_confirmed_run", "membership_changes",
      "piece_a", "piece_b", "method_a", "method_b", "difference", "pair_status",
      "item_id_a", "item_id_b",
      "hotttnesss_status", "play_count_status", "hotttnesss_value", "play_count_value",
      "year_status", "rel_x", "rel_y"
    ))
    shown <- show[, keep, drop = FALSE]
    names(shown)[names(shown) == "active_proportion"] <- "Active proportion"
    names(shown)[names(shown) == "longest_confirmed_run"] <- "Longest unchanged dominant label, in windows."
    names(shown)[names(shown) == "membership_changes"] <- "Occupy membership changes."
    names(shown)[names(shown) == "item_id_a"] <- "Compared item A"
    names(shown)[names(shown) == "item_id_b"] <- "Compared item B"
    DT::datatable(shown, rownames = FALSE, options = list(pageLength = 8, scrollX = TRUE, searching = FALSE))
  }
  guarded_question <- function(expr, fallback = "This question could not be drawn.") {
    tryCatch(expr, error = function(e) list(ok = FALSE, message = fallback))
  }
  output$preset_contrast_table <- DT::renderDT(preset_dt(guarded_question(contrast_state())))
  output$preset_history_table <- DT::renderDT(preset_dt(guarded_question(history_state())))
  output$preset_transcription_table <- DT::renderDT(preset_dt(guarded_question(transcription_state())))
  output$preset_relationship_table <- DT::renderDT(preset_dt(guarded_question(relationship_state(), "This saved analysis stores only one measurement, so no pair can be compared.")))
  output$preset_listening_table <- DT::renderDT(preset_dt(guarded_question(listening_state(), "No listening metadata stored for this saved analysis.")))

  safe_question <- function(expr) {
    tryCatch(expr, error = function(e) list(ok = FALSE, message = "This question could not be drawn."))
  }
  render_preset_plot <- function(result, plot_fun, qualify = FALSE) {
    shiny::validate(shiny::need(isTRUE(result$ok), result$message %||% "This question has no rows."))
    if (isTRUE(qualify)) {
      gate <- measurement_view_gate(result)
      if (!identical(gate, "show")) return(empty_plot(gate))
    }
    plotted <- tryCatch(plotly::ggplotly(plot_fun(result$rows)), error = function(e) NULL)
    if (is.null(plotted)) return(empty_plot("This question could not be drawn."))
    plotted
  }
  output$preset_contrast_plot <- plotly::renderPlotly({
    tryCatch(
      render_preset_plot(safe_question(contrast_state()), contrast_plot, qualify = TRUE),
      error = function(e) empty_plot("This question could not be drawn.")
    )
  })
  output$preset_history_plot <- plotly::renderPlotly({
    tryCatch(
      render_preset_plot(safe_question(history_state()), history_plot),
      error = function(e) empty_plot("This question could not be drawn.")
    )
  })
  output$preset_transcription_plot <- plotly::renderPlotly({
    tryCatch(
      render_preset_plot(safe_question(transcription_state()), transcription_plot, qualify = TRUE),
      error = function(e) empty_plot("This question could not be drawn.")
    )
  })
  output$preset_relationship_plot <- plotly::renderPlotly({
    blocked <- tryCatch(
      relationship_availability_message(active_frame()),
      error = function(e) "This saved analysis stores only one measurement, so no pair can be compared."
    )
    shiny::validate(shiny::need(is.null(blocked), blocked %||% "This saved analysis stores only one measurement, so no pair can be compared."))
    result <- safe_question(relationship_state())
    shiny::validate(shiny::need(isTRUE(result$ok), result$message %||% "This question could not be drawn."))
    if (identical(result$x, result$y)) {
      shiny::validate(shiny::need(FALSE, "This saved analysis stores only one measurement, so no pair can be compared."))
    }
    both <- if (!is.null(result$rows) && all(c("rel_x", "rel_y") %in% names(result$rows))) {
      sum(is.finite(result$rows$rel_x) & is.finite(result$rows$rel_y))
    } else {
      0L
    }
    shiny::validate(shiny::need(both >= 2L, "This saved analysis stores only one measurement, so no pair can be compared."))
    plotted <- tryCatch(render_preset_plot(result, relationship_plot, qualify = TRUE), error = function(e) NULL)
    shiny::validate(shiny::need(!is.null(plotted), "This question could not be drawn."))
    plotted
  })
  output$preset_listening_plot <- plotly::renderPlotly({
    blocked <- tryCatch(
      listening_availability_message(active_frame()),
      error = function(e) "No listening metadata stored for this saved analysis."
    )
    shiny::validate(shiny::need(
      is.null(blocked),
      blocked %||% "No listening metadata stored for this saved analysis."
    ))
    result <- safe_question(listening_state())
    shiny::validate(shiny::need(
      isTRUE(result$ok),
      result$message %||% "No listening metadata stored for this saved analysis."
    ))
    plotted <- tryCatch(plotly::ggplotly(listening_plot(result$rows)), error = function(e) NULL)
    shiny::validate(shiny::need(!is.null(plotted), "No listening metadata stored for this saved analysis."))
    plotted
  })

  output$preset_contrasts <- renderUI({
    tryCatch(preset_table_ui(safe_question(contrast_state())), error = function(e) div(class = "caveat", p("This question could not be drawn.")))
  })
  output$preset_histories <- renderUI({
    tryCatch(preset_table_ui(safe_question(history_state())), error = function(e) div(class = "caveat", p("This question could not be drawn.")))
  })
  output$preset_transcriptions <- renderUI({
    tryCatch(preset_table_ui(safe_question(transcription_state())), error = function(e) div(class = "caveat", p("This question could not be drawn.")))
  })
  output$preset_relationships <- renderUI({
    blocked <- tryCatch(
      relationship_availability_message(active_frame()),
      error = function(e) "This saved analysis stores only one measurement, so no pair can be compared."
    )
    if (!is.null(blocked)) return(div(class = "caveat", p(blocked)))
    tryCatch(
      tagList(
        p(id = "relationship-scope", cohort_scope_text(analyzer_rows())),
        preset_table_ui(safe_question(relationship_state()))
      ),
      error = function(e) div(class = "caveat", p("This question could not be drawn."))
    )
  })
  output$preset_listening <- renderUI({
    blocked <- tryCatch(
      listening_availability_message(active_frame()),
      error = function(e) "No listening metadata stored for this saved analysis."
    )
    if (!is.null(blocked)) return(div(class = "caveat", p(blocked)))
    tryCatch(
      preset_table_ui(safe_question(listening_state())),
      error = function(e) div(class = "caveat", p("No listening metadata stored for this saved analysis."))
    )
  })

  output$reference_sources <- renderUI({
    frame <- active_frame()
    if (!is_reference_corpus(frame)) {
      return(p(
        class = "upload-note",
        "Prepared example collection. This workflow is occupation, continuation, transform results, and transcription comparisons. MSD metadata, Tagtraum genres, and Taste Profile listening are not available for this dataset. Group labels such as Example or Piano are collection groups, not Tagtraum genres."
      ))
    }
    inv <- source_inventory(frame)
    tags$div(
      class = "upload-note",
      p(tags$strong("Data sources")),
      p("Reference corpus. LMD-matched MIDI is the base. Structural scores are derived from those MIDI files. MSD supplies track identity, recording metadata, and available popularity measures. Taste Profile listening and Tagtraum genre are optional joins on MSD identifiers. They are not required for every analysis."),
      p("The presentation describes an LMD-matched subset of 45,129 files. This app does not process that subset."),
      p(sprintf(
        "songs.csv: %s MSD track records and %s distinct MIDI hashes. A repeated hash shares the MIDI-derived features and can carry different MSD metadata. windows.csv: 29,748 older window observations on these songs, in quarter-note beats. %s",
        format(inv$n_tracks, big.mark = ","), format(inv$n_midi, big.mark = ","),
        local({
          prov <- reference_history_summary()
          if (is.null(prov)) {
            "Those windows are not symmetry_states.csv or symmetry_transitions.csv. The newer state and transition files in this app are 104 records each across 13 example timelines. A reference song has an older stored window trajectory only; no state/transition history."
          } else {
            sprintf(
              "Reference state histories cover %s processed MIDI hashes and %s failed hashes (%s state rows, %s transition rows). windows.csv remains the older product.",
              format(prov$n_processed_hashes, big.mark = ","),
              format(prov$n_failed_hashes, big.mark = ","),
              format(prov$n_state_rows, big.mark = ","),
              format(prov$n_transition_rows, big.mark = ",")
            )
          }
        })
      )),
      tags$ul(
        tags$li(sprintf("Lakh MIDI Dataset (LMD): MIDI files and structural scores such as pitch_transpositional_symmetry and rhythmic_rotational_symmetry. %s of %s rows.", inv$n_tracks, inv$n_tracks)),
        tags$li(sprintf("Million Song Dataset (MSD): artist, title, year, msd_track_id, and song_hotttnesss. Hotttnesss is present for %s of %s. Recorded year (year > 0) for %s of %s. A missing value reads not matched in MSD.", inv$n_hotttnesss, inv$n_tracks, inv$n_year, inv$n_tracks)),
        tags$li(sprintf("Tagtraum CD2: genre and genre_source. %s of %s rows have a genre match. A missing genre reads not matched in Tagtraum.", inv$n_genre, inv$n_tracks)),
        tags$li(sprintf("Echo Nest Taste Profile: play_count, n_listeners, and log_play_count. %s of %s rows have a listening match. A missing count reads not matched in Taste Profile.", inv$n_taste, inv$n_tracks))
      )
    )
  })

  source_plot <- function(result, plot_fun, read_ui) {
    shiny::validate(shiny::need(isTRUE(result$ok), result$message %||% SOURCE_NOT_AVAILABLE))
    plotted <- tryCatch(plotly::ggplotly(plot_fun(result)), error = function(e) NULL)
    shiny::validate(shiny::need(!is.null(plotted), "This question could not be drawn."))
    plotted
  }
  output$preset_tagtraum_plot <- plotly::renderPlotly(source_plot(tryCatch(tagtraum_state(), error = function(e) list(ok = FALSE, message = SOURCE_NOT_AVAILABLE)), tagtraum_plot))
  output$preset_msd_plot <- plotly::renderPlotly(source_plot(tryCatch(msd_hot_state(), error = function(e) list(ok = FALSE, message = SOURCE_NOT_AVAILABLE)), msd_hot_plot))
  output$preset_taste_plot <- plotly::renderPlotly(source_plot(tryCatch(taste_state(), error = function(e) list(ok = FALSE, message = SOURCE_NOT_AVAILABLE)), taste_plot))
  output$preset_tagtraum <- renderUI({
    result <- tryCatch(tagtraum_state(), error = function(e) list(ok = FALSE, message = SOURCE_NOT_AVAILABLE))
    if (!isTRUE(result$ok)) return(p(result$message %||% SOURCE_NOT_AVAILABLE))
    counts <- sort(table(as.character(result$rows$genre)), decreasing = TRUE)
    tagList(
      p(id = "tagtraum-scope", cohort_scope_text(analyzer_rows())),
      p(sprintf(
        "Tagtraum CD2 genres and an LMD structural score. %d of %d track assignments in the active filters have a genre match. Groups with fewer than %d songs stay out of the boxes. This is a description of the matched rows, not a claim about every track.",
        result$n_matched, result$n_tracks, result$min_n
      )),
      p(id = "tagtraum-counts", paste(sprintf("%s (n=%d)", names(counts), as.integer(counts)), collapse = ", ")),
      genre_median_table(result$rows),
      if (length(result$small_genres)) p(paste("Small genres left off the boxes:", paste(result$small_genres, collapse = ", ")))
    )
  })
  output$preset_msd <- renderUI({
    result <- tryCatch(msd_hot_state(), error = function(e) list(ok = FALSE, message = SOURCE_NOT_AVAILABLE))
    if (!isTRUE(result$ok)) return(p(result$message %||% SOURCE_NOT_AVAILABLE))
    tagList(
    p(id = "msd-scope", cohort_scope_text(analyzer_rows())),
    p(sprintf(
      "MSD song_hotttnesss against an LMD score. %d of %d tracks in the active filters have hotttnesss. Pearson r is %s and Spearman rho is %s on %d tracks with both values (%s distinct MIDI hashes). Missing hotttnesss is not zero. Rows that share a MIDI hash are not independent. These summaries are not a cause and not a preference.",
      result$n_hot, result$n_tracks, fmt_num(result$pearson), fmt_num(result$spearman), result$n_both,
      if (is.na(result$n_hashes)) "an unknown number of" else as.character(result$n_hashes)
    ))
    )
  })
  output$preset_taste <- renderUI({
    result <- tryCatch(taste_state(), error = function(e) list(ok = FALSE, message = SOURCE_NOT_AVAILABLE))
    if (!isTRUE(result$ok)) return(p(result$message %||% SOURCE_NOT_AVAILABLE))
    tagList(
    p(id = "taste-scope", cohort_scope_text(analyzer_rows())),
    p(sprintf(
      "Echo Nest Taste Profile play_count, on a log10 scale, against an LMD score. %d of %d tracks in the active filters have a play count. Pearson r is %s and Spearman rho is %s on %d tracks with both values (%s distinct MIDI hashes). Listener counts use the same match. Missing counts are not zero. Play count is historical listening activity, not preference, and not a cause. Rows that share a MIDI hash are not independent.",
      result$n_play, result$n_tracks, fmt_num(result$pearson), fmt_num(result$spearman), result$n_both,
      if (is.na(result$n_hashes)) "an unknown number of" else as.character(result$n_hashes)
    ))
    )
  })
  output$cmp_open_buttons <- renderUI({
    view <- current_view()
    if (!isTRUE(view$ok) || !nrow(view$side)) {
      return(p("Select pieces to give each one an Open button. The group summary does not change."))
    }
    preset_open_buttons(as.character(view$side$item_id), as.character(view$side$display_name))
  })

  output$stats_block <- renderUI({
    if (!preset_name() %in% c("tagtraum", "association", "relationships", "adjusted", "distribution", "tools")) return(NULL)
    result <- tryCatch(active_stats(), error = function(e) list(ok = FALSE, reason = "This comparison could not be computed."))
    scope <- cohort_scope_text(analyzer_rows())
    note <- hash_note(analyzer_prep())
    if (!is.null(result$correlations)) {
      return(tagList(
        p(id = "stats-scope", scope),
        p(id = "stats-hash", note),
        p(class = "text-muted", STATS_HONESTY),
        p("Each pair in the correlation matrix uses the rows where both measures are finite. Principal components use complete rows only."),
        if (isTRUE(result$correlations$ok) && nrow(result$correlations$pairs)) {
          DT::datatable(result$correlations$pairs, rownames = FALSE, options = list(pageLength = 6, scrollX = TRUE, dom = "t"))
        },
        stats_result_ui(result$pca, NULL, NULL)
      ))
    }
    stats_result_ui(result, scope, note)
  })
  output$paired_summary <- renderUI({
    if (!identical(preset_name(), "transcriptions")) return(NULL)
    result <- tryCatch(transcription_state(), error = function(e) NULL)
    if (!isTRUE(result$ok) || is.null(result$rows)) return(NULL)
    diffs <- result$rows$difference
    used <- sum(is.finite(diffs))
    unavailable <- sum(!is.finite(diffs))
    p(
      id = "paired-summary",
      sprintf(
        "Pairs used: %d. Pairs unavailable: %d. Mean difference for this measurement: %s. Median difference for this measurement: %s.",
        used,
        unavailable,
        if (used) fmt_num(mean(diffs[is.finite(diffs)])) else "unavailable",
        if (used) fmt_num(stats::median(diffs[is.finite(diffs)])) else "unavailable"
      )
    )
  })
  render_stats_plotly <- function(plot) {
    plotted <- tryCatch(plotly::ggplotly(plot), error = function(e) NULL)
    shiny::validate(shiny::need(!is.null(plotted), "This plot could not be drawn."))
    plotted
  }
  output$stats_plot <- plotly::renderPlotly({
    result <- tryCatch(active_stats(), error = function(e) NULL)
    preset <- preset_name()
    plot <- if (!is.null(result$scatter_x)) {
      association_scatter_plot(result)
    } else if (identical(preset, "adjusted") || (identical(preset, "tools") && identical(input$stats_tool, "linear"))) {
      residual_plot(result)
    } else if (identical(preset, "relationships") || (identical(preset, "tools") && identical(input$stats_tool, "pca"))) {
      biplot_plot(if (!is.null(result$pca)) result$pca else result)
    } else {
      return(NULL)
    }
    render_stats_plotly(plot)
  })
  output$stats_plot_extra <- plotly::renderPlotly({
    result <- tryCatch(active_stats(), error = function(e) NULL)
    preset <- preset_name()
    plot <- if (identical(preset, "adjusted") || (identical(preset, "tools") && identical(input$stats_tool, "linear"))) {
      qq_plot(result)
    } else if (identical(preset, "relationships") || (identical(preset, "tools") && identical(input$stats_tool, "pca"))) {
      scree_plot(if (!is.null(result$pca)) result$pca else result)
    } else {
      return(NULL)
    }
    plotted <- tryCatch(plotly::ggplotly(plot), error = function(e) NULL)
    shiny::validate(shiny::need(!is.null(plotted), "This plot could not be drawn."))
    plotted
  })
  output$stats_dl <- downloadHandler(
    filename = function() paste0("stats-", preset_name(), ".csv"),
    content = function(file) {
      result <- tryCatch(active_stats(), error = function(e) list(ok = FALSE, reason = "This comparison could not be computed."))
      table <- if (!is.null(result$correlations) && isTRUE(result$correlations$ok)) {
        result$correlations$pairs
      } else {
        stats_result_table(result)
      }
      if (is.null(table) || !nrow(table)) {
        table <- tibble::tibble(note = result$reason %||% "No statistical table for this question.")
      }
      readr::write_csv(table, file)
      refuse_empty_download(file)
    }
  )

  output$preset_dl <- downloadHandler(
    filename = function() paste0("preset-", preset_name(), ".csv"),
    content = function(file) {
      result <- preset_state()
      show <- result$rows
      if (!is.null(result$records) && nrow(result$records)) show <- result$records
      shiny::validate(shiny::need(
        isTRUE(result$ok) && !is.null(show) && nrow(show) > 0,
        result$message %||% "This question has no rows to download."
      ))
      atomic <- vapply(show, is.atomic, logical(1))
      show <- show[, atomic, drop = FALSE]
      readr::write_csv(show, file)
      refuse_empty_download(file)
    }
  )

  open_piece_id <- function(id, frame) {
    if (length(id) != 1 || is.na(id) || !nzchar(id)) {
      collection_state$open_message <- "Select exactly one piece to open in Symmetry state and Transitions."
      return()
    }
    if (is.null(frame) || !nrow(frame) || !"item_id" %in% names(frame)) {
      collection_state$open_message <- "That piece is not in the current filtered set."
      return()
    }
    row <- frame[rows_where(as.character(frame$item_id) == id), , drop = FALSE]
    if (!nrow(row)) {
      collection_state$open_message <- "That piece is not in the current filtered set."
      return()
    }
    dir <- if ("bundle_dir" %in% names(row)) as.character(row$bundle_dir[[1]]) else NA_character_
    if (length(dir) != 1 || is.na(dir) || !nzchar(dir) || !dir.exists(dir)) {
      collection_state$open_message <- paste(
        "This piece has no stored state and transition files.",
        "Reference-corpus rows work that way. Open a ready collection item, or use a built-in example."
      )
      return()
    }
    bundle <- tryCatch(load_researcher_bundle(dir), error = function(e) {
      list(ok = FALSE, message = "The analysis result could not be read.")
    })
    if (!isTRUE(bundle$ok)) {
      collection_state$open_message <- bundle$message
      return()
    }
    collection_state$opened <- TRUE
    collection_state$song <- bundle$song
    collection_state$states <- bundle$states
    collection_state$transitions <- bundle$transitions
    collection_state$manifest <- bundle$manifest
    collection_state$opened_item_id <- id
    collection_state$display_name <- item_display_name(frame, id)
    if (!nzchar(collection_state$display_name) || identical(collection_state$display_name, id)) {
      collection_state$display_name <- bundle$display_name
    }
    collection_state$trajectory_name <- NULL
    collection_state$song_id <- bundle$song_id
    collection_state$dir <- dir
    collection_state$origin <- if ("result_origin" %in% names(row)) as.character(row$result_origin[[1]]) else NA_character_
    collection_state$timing_source <- if ("timing_source" %in% names(row)) as.character(row$timing_source[[1]]) else NA_character_
    collection_state$generation <- collection_state$generation + 1L
    collection_state$open_message <- NULL
    updateRadioButtons(session, "data_source", selected = "collection")
  }

  observeEvent(input$cmp_open_history, {
    ids <- pinned_selection()
    if (!length(ids)) ids <- as.character(input$cmp_inspect %||% character())
    ids <- ids[!is.na(ids) & nzchar(ids)]
    ids <- intersect(ids, catalogue_ids())
    if (!length(ids)) {
      collection_state$open_message <- "Select one or more songs to open."
      return()
    }
    chosen <- resolve_open_id(ids)
    ids <- chosen
    frame <- piece_frame()
    row <- frame[rows_where(as.character(frame$item_id) == ids), , drop = FALSE]
    label <- if (nrow(row)) history_availability_label(row) else "No history stored"
    hist <- reference_history_status(ids)
    if (identical(hist$kind, "failed")) {
      collection_state$trajectory <- NULL
      collection_state$history_focus <- "example"
      collection_state$open_message <- paste("not processed:", hist$reason)
      return()
    }
    if (identical(hist$kind, "ready")) {
      bundle <- reference_history_bundle(ids)
      clear_opened_piece()
      collection_state$opened <- TRUE
      collection_state$states <- bundle$states
      collection_state$transitions <- bundle$transitions
      collection_state$song <- if (nrow(row)) row else NULL
      collection_state$opened_item_id <- ids
      collection_state$display_name <- item_display_name(frame, ids)
      collection_state$trajectory <- NULL
      collection_state$trajectory_name <- NULL
      collection_state$song_id <- ids
      collection_state$origin <- "reference"
      collection_state$history_focus <- "states"
      collection_state$generation <- collection_state$generation + 1L
      collection_state$open_message <- NULL
      updateRadioButtons(session, "data_source", selected = "collection")
      updateNavbarPage(session, "main_nav", selected = "Occupation analysis")
      return()
    }
    if (identical(label, "No history stored")) {
      collection_state$trajectory <- NULL
      collection_state$history_focus <- "example"
      collection_state$open_message <- "No song history is stored for this piece."
      return()
    }
    if (identical(label, "Stored window trajectory")) {
      clear_opened_piece()
      collection_state$opened_item_id <- ids
      collection_state$trajectory <- trajectory_flags(trajectory_for_song(reference_windows(), ids))
      collection_state$trajectory_name <- item_display_name(frame, ids)
      collection_state$history_focus <- "trajectory"
      collection_state$open_message <- NULL
      updateNavbarPage(session, "main_nav", selected = "Occupation analysis")
      return()
    }
    collection_state$trajectory <- NULL
    collection_state$history_focus <- "states"
    open_piece_id(ids, frame)
    updateNavbarPage(session, "main_nav", selected = "Occupation analysis")
  }, ignoreInit = TRUE)

  observeEvent(input$cmp_open, {
    ids <- as.character(input$cmp_inspect %||% character())
    ids <- ids[nzchar(ids)]
    ids <- intersect(ids, catalogue_ids())
    if (length(ids) != 1) {
      collection_state$open_message <- "Select exactly one piece from the song list."
      return()
    }
    open_piece_id(ids, piece_frame())
  }, ignoreInit = TRUE)

  observeEvent(input$preset_open_piece, {
    id <- as.character(input$preset_open_piece)
    if (!id %in% catalogue_ids()) {
      collection_state$open_message <- "That piece is not in the song list."
      return()
    }
    open_piece_id(id, piece_frame())
  }, ignoreInit = TRUE)

  using_item <- reactive({
    identical(input$data_source, "collection") && isTRUE(collection_state$opened)
  })

  list(
    collection_state = collection_state,
    using_item = using_item,
    current_view = current_view,
    preset_state = preset_state,
    filtered_rows = filtered_rows,
    analyzer_rows = analyzer_rows,
    inspect_choices = inspect_choices,
    question_table_data = question_table_data,
    pinned_selection = pinned_selection,
    saved_menu = saved_menu,
    dataset_choice = dataset_choice,
    source_filter_state = source_filter_state
  )
}
