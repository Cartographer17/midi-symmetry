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

REFERENCE_COMPARISON_FIELDS <- c(
  "song_hotttnesss", "artist_hotttnesss", "artist_familiarity", "play_count", "n_listeners"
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

offered_measurement_keys <- function(df, reference = FALSE) {
  if (is.null(df) || !ncol(df)) return(character())
  keys <- measurement_catalog()$key
  if (reference) keys <- c(keys, REFERENCE_COMPARISON_FIELDS)
  intersect(keys, names(df))
}

comparison_measurement_titles <- function(keys) {
  catalog <- measurement_catalog()
  labels <- catalog$title[match(keys, catalog$key)]
  known <- c(
    pitch_transpositional_symmetry = "Pitch-class distribution transposition",
    pitch_inversion_symmetry = "Pitch-class distribution inversion",
    pitch_class_transposition_distribution_similarity = "Pitch-class distribution transposition (stored alias)",
    pitch_class_inversion_distribution_similarity = "Pitch-class distribution inversion (stored alias)",
    melodic_transposition_symmetry = "Sequential melodic transposition",
    melodic_inversion_symmetry = "Sequential melodic inversion",
    overall_rhythmic_symmetry = "Overall rhythm symmetry (legacy)",
    overall_pitch_symmetry = "Overall pitch symmetry (legacy)",
    R_s = "Overall rhythm symmetry (stored alias)",
    P_s = "Overall pitch symmetry (stored alias)",
    R_b = "Rhythm breaking (stored alias)",
    P_b = "Pitch breaking (stored alias)",
    duration_seconds = "Note span (estimated seconds)",
    duration_beats = "Note span (quarter-note beats)",
    tempo_bpm = "Analysis tempo (beats per minute)",
    n_notes = "MIDI note count",
    n_pitched = "Pitched notes",
    n_drum = "Drum notes",
    note_density_per_beat = "Note density (notes per beat)",
    pitched_density_per_beat = "Pitched-note density (notes per beat)",
    beats_per_bar = "Bar length (quarter-note beats)",
    window_span_beats = "Total window span (quarter-note beats)"
  )
  custom <- keys %in% names(known)
  labels[custom] <- unname(known[keys[custom]])
  research_labels <- research_measurement_labels(keys)
  sourced <- !is.na(research_labels)
  labels[sourced] <- research_labels[sourced]
  labels[is.na(labels)] <- tools::toTitleCase(gsub("_", " ", keys[is.na(labels)], fixed = TRUE))
  labels
}

measurement_choice_labels <- function(keys) {
  stats::setNames(keys, comparison_measurement_titles(keys))
}

comparison_field_sources <- function(keys) {
  sources <- research_field_sources(keys)
  sources[is.na(sources)] <- REFERENCE_SOURCE_NAMES[["lmd"]]
  sources
}

comparison_axis_titles <- function(keys, reference) {
  labels <- comparison_measurement_titles(keys)
  if (!reference) return(labels)
  lmd <- comparison_field_sources(keys) == REFERENCE_SOURCE_NAMES[["lmd"]]
  labels[lmd] <- paste0(labels[lmd], " (LMD)")
  labels
}

comparison_measurement_meaning <- function(key) {
  canonical <- METRIC_CATALOG$canonical[match(key, METRIC_CATALOG$key)]
  key <- if (!is.na(canonical)) canonical else key
  summary_kind <- sub("^(rhythm_|pitch_)?contextual_breaking_", "", key)
  if (!identical(summary_kind, key)) {
    feature <- if (startsWith(key, "rhythm_")) "the timing of note starts" else if (startsWith(key, "pitch_")) "the mix of note names" else "the combination of note timing and note names"
    detail <- switch(summary_kind,
      mean = "This is the average score across windows, on a scale of 0 to 1.",
      median = "This is the middle score across windows, on a scale of 0 to 1.",
      max = "This is the highest window score, on a scale of 0 to 1.",
      variance = "Higher values mean the scores vary more from window to window. The range is 0 to 0.25.",
      n_events = "Counts consecutive runs of windows where the score meets the cutoff.",
      breaking_duration_proportion = "Share of the note span where the score meets the cutoff. Zero means none of the span, and one means all of it.",
      strongest_event_location = "Position of the highest-scoring window. Zero is the start of the note span, and one is the end.",
      mean_event_spacing = "Average gap between starts of consecutive above-cutoff runs, in quarter-note beats. Requires at least two runs.",
      min_event_spacing = "Shortest gap between starts of consecutive above-cutoff runs, in quarter-note beats. Requires at least two runs.",
      NULL
    )
    if (!is.null(detail)) return(paste0("The older contextual score rises when ", feature, " differs from a pattern established in earlier windows. ", detail))
  }
  switch(key,
    rhythmic_rotational_symmetry = "How closely the pattern of note starts matches itself after moving forward within a bar (a group of beats) and wrapping around its end. A score closer to 1 means a closer match.",
    rhythmic_reflection_symmetry = "How closely the timing of note starts in a bar matches when mirrored around a point in that bar. A score closer to 1 means a closer match.",
    pitch_class_transposition_distribution_similarity = "Compares the song’s mix of note names before and after shifting all notes up or down. High and low Cs count together, and note order is ignored. Scores run from 0 to 1, with 1 a perfect match.",
    pitch_class_inversion_distribution_similarity = "Compares the song’s mix of note names with its mirror image. High and low Cs count together, and note order is ignored. Scores run from 0 to 1, with 1 a perfect match.",
    melodic_transposition_symmetry = "How closely parts of the highest melody match after moving every note up or down by the same amount. Note order matters. A score closer to 1 means a closer match.",
    melodic_inversion_symmetry = "How closely parts of the highest melody match after mirroring pitches so rises become falls. Note order matters. A score closer to 1 means a closer match.",
    ioi_palindrome_symmetry = "How closely the gaps between note starts match the same gaps in reverse order. Scores range from 0 to 1. A higher score means a closer match.",
    sequential_contour_symmetry = "How closely the ordered shape of the melody matches when read backward or backward and inverted. Scores range from 0 to 1. A higher score means a closer match.",
    temporal_phrase_reflection_symmetry = "Compares the mix of note names in equally sized passages, pairing the first with the last and so on. A score closer to 1 means the paired passages are more alike.",
    repetition_self_similarity = "Looks for parts of the song with a similar mix of note names, such as the first and second halves. A score closer to 1 means more similar material recurs.",
    z_rhythm_symmetry = , R_s = "Average of timing scores for shifting note starts around the bar, mirroring those starts, and reading the gaps backward. This older whole-song score ranges from 0 to 1.",
    z_pitch_symmetry = , P_s = "Average of scores for shifting and mirroring the overall mix of note names and reading the melody shape backward. This older whole-song score ranges from 0 to 1.",
    rhythmic_symmetry_breaking = , z_rhythm_breaking = , R_b = "One minus the overall rhythm symmetry score on the 0 to 1 scale. A higher value means lower overall symmetry.",
    pitch_symmetry_breaking = , z_pitch_breaking = , P_b = "One minus the overall pitch symmetry score on the 0 to 1 scale. A higher value means lower overall symmetry.",
    combined_rhythm_pitch_breaking = "Average of the rhythm and pitch breaking scores on the 0 to 1 scale. Each is one minus its whole-song symmetry score.",
    average_breaking_strength = "Average of the older local breaking scores across windows, on a 0 to 1 scale. Higher scores reflect internal irregularity and a weaker match to a repeating or mirrored passage.",
    maximum_breaking_strength = "Largest older local breaking score in any window, on a 0 to 1 scale. Higher scores reflect internal irregularity and a weaker match to a repeating or mirrored passage.",
    variance_breaking_strength = "How much the older local breaking scores vary across windows. Higher values mean more variation. The range is 0 to 0.25.",
    n_major_breaking_events = "Count of consecutive runs where the older local breaking score reaches at least 0.50.",
    duration_seconds = "Time from the first note start to the last note ending, estimated in seconds using the file’s single analysis tempo.",
    duration_beats = "Time from the first note start to the last note ending, in quarter-note beats.",
    tempo_bpm = "The single tempo used to convert beats to estimated seconds for this analysis, in quarter-note beats per minute.",
    n_notes = "Count of MIDI note events, including pitched notes and drums.",
    n_pitched = "Count of MIDI note events outside the drum channel.",
    n_drum = "Count of MIDI drum note events.",
    note_density_per_beat = "MIDI note events divided by the note span in quarter-note beats. Simultaneous notes count individually.",
    pitched_density_per_beat = "Pitched MIDI note events divided by the note span in quarter-note beats. Simultaneous notes count individually.",
    beats_per_bar = "Length of a bar on the analysis grid, measured in quarter-note beats.",
    window_span_beats = "Total span covered by all the older analysis windows, in quarter-note beats.",
    n_windows = "Number of windows stored for this song-level analysis.",
    contextual_event_threshold = "The cutoff used to count runs of breaking windows in the older contextual analysis.",
    mean_established_pattern_confidence = "Average evidence that earlier passages established a consistent pattern. Scores range from 0 to 1, with higher numbers indicating more consistency.",
    mean_rhythm_window_symmetry = "Average symmetry in the timing of note starts within the older windows, on a 0 to 1 scale.",
    mean_pitch_window_symmetry = "Average symmetry in the mix of note names within the older windows, on a 0 to 1 scale.",
    song_hotttnesss = "Echo Nest’s historical estimate of attention to the song. The score runs from 0 to 1. A higher value indicates a stronger popularity signal.",
    artist_hotttnesss = "Echo Nest’s historical popularity estimate for the artist, on a 0 to 1 scale. Tracks by the same artist repeat this artist-level value.",
    artist_familiarity = "Echo Nest’s historical estimate of how familiar the artist is, on a 0 to 1 scale. This is an artist-level value.",
    play_count = "Total plays recorded for the song in the released Echo Nest Taste Profile training data. Units are plays.",
    n_listeners = "Number of distinct listeners recorded for the song in the released Echo Nest Taste Profile training data. Units are listeners.",
    year = "Recorded release year from MSD. Records with an unknown year are excluded when year is part of the analysis.",
    {
      info <- measurement_info(key)
      if (nzchar(info$range)) paste(info$definition, info$range, info$direction) else "A stored numeric field. The app has no documented unit or scoring rule for this field."
    }
  )
}

comparison_measurement_help <- function(keys, reference, axes = FALSE) {
  keys <- keys[!is.na(keys) & nzchar(keys)]
  if (!length(keys)) return(NULL)
  labels <- comparison_axis_titles(keys, reference)
  if (axes && length(labels) == 2L) labels <- paste(c("X", "Y"), labels, sep = " · ")
  meanings <- vapply(keys, comparison_measurement_meaning, character(1))
  tagList(
    lapply(seq_along(keys), function(i) p(class = "backup-note", strong(labels[[i]]), meanings[[i]])),
    if (any(keys %in% BEAT_GRID_MEASUREMENTS)) {
      p(class = "backup-note", "Beat-grid comparisons are withheld when a piece in the analysis has assumed timing.")
    }
  )
}

comparison_equivalent <- function(x, y) {
  keys <- c(x, y)
  canonical <- dplyr::coalesce(METRIC_CATALOG$canonical[match(keys, METRIC_CATALOG$key)], keys)
  identical(canonical[[1]], canonical[[2]])
}

comparison_identity_ui <- function(x, y, feature_correlations = NULL) {
  if (comparison_equivalent(x, y)) {
    return(div(class = "caveat", role = "status", p(strong("Both axes show the same measurement."))))
  }
  note <- algebraic_identity_note(x, y, feature_correlations)
  if (is.null(note)) return(NULL)
  div(class = "caveat", role = "status", p(
    strong("These scores have a fixed relationship by definition."), tags$code(note$formula)
  ))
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
    matched_a = 0L,
    matched_b = 0L,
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
  in_groups <- if (single_group) groups == group_a else groups %in% c(group_a, group_b)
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
    list(
      n = length(vals),
      matched = sum(groups == label),
      median = if (length(vals)) stats::median(vals) else NA_real_
    )
  }
  part_a <- stats_for(group_a)
  part_b <- if (single_group) list(n = 0L, matched = 0L, median = NA_real_) else stats_for(group_b)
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
    missing_groups = sum(!nzchar(trimws(groups))),
    stats = list(
      group_a = group_a,
      group_b = group_b,
      n_a = as.integer(part_a$n),
      n_b = as.integer(part_b$n),
      matched_a = as.integer(part_a$matched),
      matched_b = as.integer(part_b$matched),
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

comparison_group_selection <- function(labels, dataset = "reference", current_a = NULL, current_b = NULL) {
  labels <- unique(as.character(labels))
  labels <- labels[!is.na(labels) & nzchar(labels)]
  labels <- sort(labels)
  if (!length(labels)) {
    return(list(choices = character(), group_a = NULL, group_b = NULL, single = TRUE))
  }
  if (dataset %in% c("collection", "audio")) {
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

refuse_empty_download <- function(file) {
  info <- if (file.exists(file)) file.info(file)$size else 0
  if (!is.finite(info) || info < 1) {
    if (file.exists(file)) unlink(file)
    shiny::validate(shiny::need(FALSE, "No file was produced because the selection was empty."))
  }
  invisible(file)
}

comparison_view_choices <- function(preset) {
  if (identical(preset, "distribution")) {
    c("Box plot" = "chart", "Cumulative curve" = "cumulative", "Table" = "table", "Selected pieces" = "selected")
  } else {
    c("Chart" = "chart", "Table" = "table")
  }
}

collection_comparison_ui <- function(analysis, compact = FALSE) {
  frame <- reference_comparison_frame(analysis$songs)
  keys <- offered_measurement_keys(frame, reference = TRUE)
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
  distribution <- "!input.cmp_preset || input.cmp_preset == 'distribution'"
  result_available <- "input.cmp_preset != 'listening' || input.cmp_dataset == 'reference'"
  download_available <- paste0("(", result_available, ") && ",
    "((input.cmp_preset != 'regression' && input.cmp_preset != 'correlations') || output.cmp_stats_ready == 'TRUE')")
  show_in_view <- function(view, content) {
    if (!compact) return(content)
    condition <- switch(
      view,
      chart = "!input.cmp_view || input.cmp_view == 'chart'",
      preset_chart = "input.cmp_view != 'table'",
      sprintf("input.cmp_view == '%s'", view)
    )
    conditionalPanel(condition, content)
  }
  choices <- if (compact) {
    c(
      "Group distributions" = "distribution",
      "Length and density contrasts" = "contrasts",
      "Stored histories" = "histories",
      "Transcription comparisons" = "transcriptions",
      "Measurement relationships" = "relationships",
      "Listening proxies" = "listening",
      "Linear regression" = "regression",
      "Correlation matrix" = "correlations"
    )
  } else {
    PRESET_CHOICES
  }

  tagList(
    div(id = "collection-comparison", if (!compact) h2("Choose a question")),
    bslib::layout_sidebar(
      sidebar = sidebar(
        width = 350,
        selectInput("cmp_preset", "Question", choices = choices, selected = "distribution"),
        radioButtons(
          "cmp_dataset",
          "Active dataset",
          choices = c("Reference corpus" = "reference", "Imported collection" = "collection",
            if (compact) c("Uploaded MIDI (session)" = "upload", "Transcribed audio (session)" = "audio")),
          selected = "reference"
        ),
        if (compact) conditionalPanel(
          "input.cmp_dataset == 'reference'",
          tags$details(tags$summary("Filter reference cohort"),
            selectInput("cmp_ref_genre", "Tagtraum genre", choices = c(
              "All assignments" = "", "Any recorded genre" = "__recorded__", stats::setNames(groups, groups)
            )),
            checkboxInput("cmp_ref_listening", "Has recorded Taste Profile play and listener counts", FALSE),
            checkboxInput("cmp_ref_popularity", "Has recorded MSD song popularity", FALSE),
            numericInput("cmp_ref_year_min", "Year from (optional)", value = NA),
            numericInput("cmp_ref_year_max", "Year to (optional)", value = NA)
          ),
          tags$details(tags$summary("Start from a research question"),
            selectInput("cmp_research_example", "Research question", choices = c(
              "Choose a question" = "", stats::setNames(names(ANALYZER_EXAMPLES), vapply(ANALYZER_EXAMPLES, `[[`, "", "label"))
            )),
            actionButton("cmp_apply_example", "Use this example")
          )
        ),
        conditionalPanel(
          condition = "!input.cmp_preset || input.cmp_preset == 'distribution' || input.cmp_preset == 'contrasts' || input.cmp_preset == 'transcriptions'",
          selectInput("cmp_measurement", "Measurement", choices = measurement_choice_labels(keys), selected = selected)
        ),
        conditionalPanel(
          condition = distribution,
          selectInput("cmp_group_a", "Tagtraum genre A", choices = groups, selected = group_a),
          selectInput("cmp_group_b", "Tagtraum genre B", choices = groups, selected = group_b)
        ),
        conditionalPanel(
          condition = "input.cmp_preset == 'listening' && input.cmp_dataset == 'reference'",
          selectInput("cmp_listening_measure", "Listening measure",
            choices = measurement_choice_labels(names(LISTENING_FIELDS)), selected = "song_hotttnesss")
        ),
        conditionalPanel(
          condition = "input.cmp_preset == 'contrasts'",
          numericInput("cmp_length_cut", "Duration cutoff (seconds)", value = NA),
          numericInput("cmp_density_cut", "Density cutoff (notes per beat)", value = NA),
          p(class = "backup-note", "Blank cutoffs use the median."),
          numericInput("cmp_shortlist_k", "Shortlist size on each side", value = 8, min = 1, max = 24)
        ),
        conditionalPanel(
          condition = "input.cmp_preset == 'relationships'",
          selectInput("cmp_x", "X measurement", choices = NULL),
          selectInput("cmp_y", "Y measurement", choices = NULL)
        ),
        if (compact) conditionalPanel(
          "input.cmp_preset == 'regression'",
          selectInput("cmp_reg_outcome", "Outcome", choices = NULL),
          selectizeInput("cmp_reg_predictors", "Predictors (1–4)", choices = NULL, multiple = TRUE, options = list(maxItems = 4)),
          selectInput("cmp_reg_scale", "Outcome scale", c("Original units" = "raw", "Natural log of (1 + outcome)" = "log1p"))
        ),
        if (compact) conditionalPanel(
          "input.cmp_preset == 'correlations'",
          selectizeInput("cmp_matrix_fields", "Measurements (2–6)", choices = NULL, multiple = TRUE, options = list(maxItems = 6)),
          selectInput("cmp_matrix_method", "Correlation", c("Pearson (values)" = "pearson", "Spearman (ranks)" = "spearman"))
        ),
        textInput("cmp_query", "Filter pieces", placeholder = "Artist, title, group, or ID"),
        selectizeInput(
          "cmp_inspect",
          if (compact) "Pieces to inspect" else "Pieces for side-by-side comparison",
          choices = NULL,
          multiple = TRUE,
          options = list(closeAfterSelect = TRUE)
        ),
        actionButton("cmp_open", "Open selected piece"),
        uiOutput("cmp_open_message"),
        hr(),
        conditionalPanel(
          download_available,
          downloadButton("cmp_dl_measurements", "Download measurement table"),
          if (!compact) downloadButton("preset_dl", "Download this question's table")
        ),
        if (compact) conditionalPanel("output.cmp_stats_ready == 'TRUE'",
          downloadButton("cmp_dl_fit_rows", "Download cohort rows")
        ),
        conditionalPanel(
          condition = "output.cmp_side_ready == 'TRUE'",
          downloadButton("cmp_dl_side", "Download side-by-side rows")
        ),
        if (!compact) conditionalPanel(
          condition = "output.cmp_side_ready != 'TRUE'",
          p(class = "upload-note", "Select one or more pieces before downloading the side-by-side rows.")
        ),
        conditionalPanel(
          condition = "output.cmp_bundle_ready == 'TRUE'",
          downloadButton("cmp_dl_bundles", "Download analysis files")
        ),
        if (!compact) conditionalPanel(
          condition = "output.cmp_bundle_ready != 'TRUE'",
          p(class = "upload-note", "Select a piece that has analysis files before downloading them.")
        )
      ),
      tagList(
        if (compact) tagList(
          uiOutput("cmp_context"),
          uiOutput("cmp_research_context"),
          uiOutput("cmp_definition"),
          conditionalPanel("input.cmp_preset == 'regression' || input.cmp_preset == 'correlations'",
            tags$details(class = "backup-note", tags$summary("What these measurements mean"),
              uiOutput("cmp_stats_measurement_meanings"))
          ),
          conditionalPanel(result_available,
            selectInput("cmp_view", "View", choices = comparison_view_choices("distribution"), selected = "chart"))
        ),
        conditionalPanel(
          condition = distribution,
          if (!compact) uiOutput("cmp_definition"),
          uiOutput("cmp_summary"),
          show_in_view("chart", plotly::plotlyOutput("cmp_plot", height = "360px")),
          show_in_view("cumulative", plotly::plotlyOutput("cmp_ecdf", height = "360px")),
          show_in_view("table", DT::DTOutput("cmp_table")),
          show_in_view("selected", tagList(
            uiOutput("cmp_side"),
            uiOutput("cmp_versions"),
            if (!compact) uiOutput("cmp_open_buttons")
          ))
        ),
        conditionalPanel(
          condition = "input.cmp_preset == 'contrasts'",
          uiOutput("preset_contrasts"),
          show_in_view("preset_chart", plotly::plotlyOutput("preset_contrast_plot", height = "360px")),
          show_in_view("table", DT::DTOutput("preset_contrast_table"))
        ),
        conditionalPanel(
          condition = "input.cmp_preset == 'histories'",
          uiOutput("preset_histories"),
          show_in_view("preset_chart", plotly::plotlyOutput("preset_history_plot", height = "360px")),
          show_in_view("table", DT::DTOutput("preset_history_table"))
        ),
        conditionalPanel(
          condition = "input.cmp_preset == 'transcriptions'",
          uiOutput("preset_transcriptions"),
          show_in_view("preset_chart", plotly::plotlyOutput("preset_transcription_plot", height = "360px")),
          show_in_view("table", DT::DTOutput("preset_transcription_table"))
        ),
        conditionalPanel(
          condition = "input.cmp_preset == 'relationships'",
          uiOutput("preset_relationships"),
          show_in_view("preset_chart", plotly::plotlyOutput("preset_relationship_plot", height = "360px")),
          show_in_view("table", DT::DTOutput("preset_relationship_table"))
        ),
        conditionalPanel(
          condition = "input.cmp_preset == 'listening'",
          uiOutput("preset_listening"),
          conditionalPanel(
            "input.cmp_dataset == 'reference'",
            show_in_view("preset_chart", plotly::plotlyOutput("preset_listening_plot", height = "360px")),
            show_in_view("table", DT::DTOutput("preset_listening_table"))
          )
        ),
        if (compact) conditionalPanel(
          "input.cmp_preset == 'regression' || input.cmp_preset == 'correlations'",
          uiOutput("cmp_stats_summary"),
          conditionalPanel("output.cmp_stats_ready == 'TRUE'",
            show_in_view("preset_chart", plotly::plotlyOutput("cmp_stats_plot", height = "430px")),
            show_in_view("table", DT::DTOutput("cmp_stats_table"))
          )
        )
      )
    )
  )
}

register_collection <- function(input, output, session, analysis, uploads = NULL, audio = NULL) {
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
    generation = 0L,
    loaded_token = 0L,
    fixture_loaded = FALSE
  )
  backup_selection <- reactiveVal(list(serial = 0L))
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

  import_zip <- function(path) {
    dest <- tempfile("import-", tmpdir = session_dir)
    report <- tryCatch(
      read_collection_zip(path, dest),
      error = function(e) list(ok = FALSE, message = "The ZIP could not be read.", items = list(), root = NULL)
    )
    apply_report(report)
    if (!identical(collection_state$root, report$root) || is.null(report$root)) {
      unlink(dest, recursive = TRUE, force = TRUE)
      return()
    }
    updateRadioButtons(session, "cmp_dataset", selected = "collection")
  }

  observeEvent(input$collection_zip, {
    import_zip(input$collection_zip$datapath)
  }, ignoreInit = TRUE)

  observeEvent(input$backup_demo, {
    import_zip(file.path("www", "examples", "grouped-demo.zip"))
  }, ignoreInit = TRUE)

  dataset_frame <- reactive({
    dataset <- input$cmp_dataset %||% "reference"
    if (identical(dataset, "collection")) return(collection_state$table)
    if (identical(dataset, "upload")) return(if (!is.null(uploads)) uploads$catalog())
    if (identical(dataset, "audio")) return(if (!is.null(audio)) audio$catalog())
    reference_comparison_frame(analysis$songs)
  })
  active_frame <- reactive({
    frame <- dataset_frame()
    if (!identical(input$cmp_dataset %||% "reference", "reference") || !NROW(frame)) return(frame)
    filter_reference_cohort(frame, input$cmp_ref_genre, input$cmp_ref_listening, input$cmp_ref_popularity,
      input$cmp_ref_year_min, input$cmp_ref_year_max)
  })

  observeEvent(dataset_frame(), {
    frame <- dataset_frame()
    reference <- identical(input$cmp_dataset %||% "reference", "reference")
    keys <- offered_measurement_keys(frame, reference = reference)
    selected <- input$cmp_measurement
    if (is.null(selected) || !selected %in% keys) {
      selected <- if ("pitch_transpositional_symmetry" %in% keys) "pitch_transpositional_symmetry" else head(keys, 1)
    }
    updateSelectInput(session, "cmp_measurement", choices = measurement_choice_labels(keys), selected = selected)
    pair_keys <- structural_numeric_columns(frame)
    if (reference) pair_keys <- c(pair_keys, intersect(REFERENCE_COMPARISON_FIELDS, names(frame)))
    pair_labels <- stats::setNames(pair_keys, comparison_axis_titles(pair_keys, reference))
    default_x <- if ("rhythmic_rotational_symmetry" %in% pair_keys) "rhythmic_rotational_symmetry" else head(pair_keys, 1)
    default_y <- if ("pitch_transpositional_symmetry" %in% pair_keys) "pitch_transpositional_symmetry" else head(tail(pair_keys, -1), 1)
    chosen_x <- if (length(input$cmp_x) && input$cmp_x %in% pair_keys) input$cmp_x else default_x
    chosen_y <- if (length(input$cmp_y) && input$cmp_y %in% pair_keys) input$cmp_y else default_y
    updateSelectInput(session, "cmp_x", choices = pair_labels, selected = chosen_x)
    updateSelectInput(session, "cmp_y", choices = pair_labels, selected = chosen_y)
    labels <- if (!is.null(frame) && "group_label" %in% names(frame)) frame$group_label else character()
    picked <- comparison_group_selection(
      labels,
      input$cmp_dataset %||% "reference",
      input$cmp_group_a,
      input$cmp_group_b
    )
    group_prefix <- if (reference) "Tagtraum genre" else "Group"
    updateSelectInput(session, "cmp_group_a", label = paste(group_prefix, "A"),
      choices = picked$choices, selected = picked$group_a %||% character())
    updateSelectInput(session, "cmp_group_b", label = paste(group_prefix, "B"),
      choices = picked$choices, selected = picked$group_b %||% character())
  }, ignoreInit = FALSE, ignoreNULL = FALSE)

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
    if (identical(dataset, "upload") && !NROW(frame)) {
      return(list(ok = FALSE, message = "Analyze MIDI files in Song List to use the uploaded dataset."))
    }
    if (identical(dataset, "audio") && !NROW(frame)) {
      return(list(ok = FALSE, message = "Transcribe audio recordings in Song List to compare their analyses here."))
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

  inspect_choices <- reactiveVal(character())
  stats_question <- reactive(preset_name() %in% c("regression", "correlations"))
  inspection_ids <- reactive({
    if (stats_question()) preset_ids(filtered_rows()) else preset_selector_ids(preset_state())
  })
  action_signature <- reactive(paste(c(preset_name(), inspection_ids()), collapse = "\n"))
  piece_frame <- reactive({
    if (stats_question()) return(filtered_rows())
    result <- preset_state()
    ids <- preset_selector_ids(result)
    exported <- preset_export_frame(result)
    if (!is.null(exported) && nrow(exported) && "bundle_dir" %in% names(exported) &&
        !"item_id_a" %in% names(exported) && "item_id" %in% names(exported)) {
      return(exported[as.character(exported$item_id) %in% ids, , drop = FALSE])
    }
    base <- filtered_rows()
    if (is.null(base) || !nrow(base) || !"item_id" %in% names(base)) return(tibble::tibble())
    base[as.character(base$item_id) %in% ids, , drop = FALSE]
  })
  selected_pieces <- reactive({
    frame <- piece_frame()
    if (is.null(frame) || !nrow(frame) || !"item_id" %in% names(frame)) return(tibble::tibble())
    ids <- intersect(as.character(input$cmp_inspect %||% character()), inspection_ids())
    frame[as.character(frame$item_id) %in% ids, , drop = FALSE]
  })

  observeEvent(action_signature(), {
    result <- preset_state()
    ids <- inspection_ids()
    labels <- ids
    named_from <- function(frame) {
      if (is.null(frame) || !nrow(frame) || !"display_name" %in% names(frame) || !"item_id" %in% names(frame)) {
        return(NULL)
      }
      stats::setNames(as.character(frame$display_name), as.character(frame$item_id))
    }
    exported <- preset_export_frame(result)
    lookup <- if (stats_question() || "item_id_a" %in% names(exported)) named_from(filtered_rows()) else named_from(exported)
    if (!is.null(lookup)) {
      hit <- lookup[ids]
      hit <- as.character(hit)
      missing <- is.na(hit) | !nzchar(hit)
      hit[missing] <- ids[missing]
      labels <- hit
    }
    inspect_choices(ids)
    selected <- intersect(as.character(input$cmp_inspect %||% character()), ids)
    updateSelectizeInput(
      session, "cmp_inspect",
      choices = stats::setNames(ids, labels),
      selected = selected,
      server = TRUE
    )
  }, ignoreInit = FALSE)

  observeEvent(input$backup_nav, {
    if (!identical(input$backup_nav, "analyzer")) return()
    id <- input$backup_piece
    choices <- inspect_choices()
    if (length(id) == 1L && id %in% choices && !length(input$cmp_inspect)) {
      updateSelectizeInput(session, "cmp_inspect", selected = id)
    }
  })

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

  output$cmp_context <- renderUI({
    label <- switch(input$cmp_dataset %||% "reference", reference = "Reference corpus",
      collection = "Imported collection", upload = "Uploaded MIDI (session)", audio = "Transcribed audio (session)")
    n <- nrow(selected_pieces())
    count <- NROW(filtered_rows())
    div(class = "backup-context", strong(label), span(sprintf("%s in cohort", format(count, big.mark = ","))),
      span(sprintf("%d %s selected", n, if (n == 1) "piece" else "pieces")))
  })

  output$cmp_definition <- renderUI({
    preset <- input$cmp_preset %||% "distribution"
    reference <- identical(input$cmp_dataset %||% "reference", "reference")
    keys <- switch(preset,
      relationships = c(input$cmp_x %||% input$struct_x, input$cmp_y %||% input$struct_y),
      listening = if (reference) input$cmp_listening_measure %||% "song_hotttnesss",
      histories = NULL,
      regression = NULL,
      correlations = NULL,
      input$cmp_measurement
    )
    comparison_measurement_help(keys, reference, axes = identical(preset, "relationships"))
  })

  output$cmp_stats_measurement_meanings <- renderUI({
    preset <- input$cmp_preset %||% "distribution"
    reference <- identical(input$cmp_dataset %||% "reference", "reference")
    keys <- switch(preset,
      regression = c(input$cmp_reg_outcome, input$cmp_reg_predictors),
      correlations = input$cmp_matrix_fields,
      NULL
    )
    comparison_measurement_help(unique(keys), reference)
  })

  output$cmp_summary <- renderUI({
    dataset <- input$cmp_dataset %||% "reference"
    dataset_label <- switch(dataset, reference = "reference corpus", collection = "imported collection", upload = "uploaded MIDI",
      audio = "transcribed audio")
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
    if (!is.null(input$cmp_view)) {
      if (!isTRUE(view$interpret)) {
        if (input$cmp_view %in% c("table", "selected")) {
          return(p(class = "caveat", "Group statistics are unavailable because at least one piece uses an assumed beat grid."))
        }
        return(NULL)
      }
      groups <- unique(c(stats$group_a, stats$group_b))
      counts <- c(stats$n_a, stats$n_b)
      matched <- c(stats$matched_a, stats$matched_b)
      medians <- c(stats$median_a, stats$median_b)
      return(tagList(
        tags$ul(lapply(seq_along(groups), function(i) {
          spread <- unname(spreads[groups[[i]]])
          tags$li(sprintf(
            "Usable observations in %s: %d of %d. Median %s · Interquartile range %s",
            groups[[i]], counts[[i]], matched[[i]], fmt_num(medians[[i]]), fmt_num(spread)
          ))
        })),
        if (!isTRUE(stats$single_group) && is.finite(stats$difference)) p(sprintf("Median difference (B − A) %s", fmt_num(stats$difference))),
        if (identical(dataset, "reference") && view$missing_groups > 0) {
          p(class = "backup-note", sprintf("%s matched tracks have no Tagtraum genre.", format(view$missing_groups, big.mark = ",")))
        }
      ))
    }
    spread_lines <- lapply(names(spreads), function(label) {
      tags$li(sprintf(
        "Spread (interquartile range) in %s: %s.",
        label, fmt_num(unname(spreads[[label]]))
      ))
    })
    count_lines <- if (isTRUE(stats$single_group)) {
      list(
        tags$li(sprintf(
          "One group (%s): %d usable observations. Median: %s.",
          stats$group_a, stats$n_a, fmt_num(stats$median_a)
        ))
      )
    } else {
      list(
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
      )
    }
    tagList(
      if (is.null(input$cmp_view)) p(
        id = "cmp-active-dataset",
        tags$strong("Active dataset: "), dataset_label,
        ". Text filter: ", filter_label,
        ". Groups: ", stats$group_a, " and ", stats$group_b, "."
      ),
      tags$ul(c(count_lines, spread_lines)),
      if (!is.null(view$restriction)) div(class = "caveat", p(view$restriction))
    )
  })

  output$cmp_plot <- plotly::renderPlotly({
    view <- current_view()
    gate <- distribution_plot_gate(view)
    shiny::validate(shiny::need(identical(gate, "show"), gate))
    records <- view$records
    records$hover <- paste0(
      records$display_name, "<br>",
      "group ", records$group_label, "<br>",
      fmt_num(records$value), "<br>",
      records$result_origin
    )
    reference <- identical(input$cmp_dataset %||% "reference", "reference")
    plotly::ggplotly(comparison_boxplot(records, comparison_axis_titles(view$info$key, reference)), tooltip = "text")
  })

  output$cmp_ecdf <- plotly::renderPlotly({
    view <- current_view()
    gate <- distribution_plot_gate(view)
    shiny::validate(shiny::need(identical(gate, "show"), gate))
    reference <- identical(input$cmp_dataset %||% "reference", "reference")
    plotly::ggplotly(
      distribution_ecdf_plot(view$records) + ggplot2::labs(x = comparison_axis_titles(view$info$key, reference))
    )
  })

  output$cmp_table <- DT::renderDT({
    view <- current_view()
    shiny::validate(shiny::need(isTRUE(view$ok), view$message %||% "No active comparison."))
    show <- view$records
    shiny::validate(shiny::need(nrow(show) > 0, "No pieces have this measurement in the selected groups."))
    reference <- identical(input$cmp_dataset %||% "reference", "reference")
    columns <- c(
      display_name = "Piece",
      artist = "Artist",
      group_label = if (reference) "Tagtraum genre" else "Group",
      value = comparison_axis_titles(view$info$key, reference),
      result_origin = "Analysis source",
      timing_source = "Beat grid",
      transcription_method = "Transcription method"
    )
    if (is.null(input$cmp_view)) {
      columns <- c(columns, item_id = "Piece ID", source_id = "Recording ID", input_kind = "Input", comparison_note = "Note")
    }
    show <- show[, intersect(names(columns), names(show)), drop = FALSE]
    backup_table(show, labels = columns)
  })

  output$cmp_side <- renderUI({
    view <- current_view()
    picked <- selected_pieces()
    if (is.null(picked) || !nrow(picked)) {
      return(p("Select pieces to see their measurements together."))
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
    reference <- identical(input$cmp_dataset %||% "reference", "reference")
    tagList(
      if (is.null(input$cmp_view)) p(tags$strong(view$info$title), " for the selected pieces."),
      tags$table(
        class = "table table-sm",
        tags$thead(tags$tr(
          tags$th("Piece"), tags$th(if (reference) "Tagtraum genre" else "Group"), tags$th("Analysis source"),
          tags$th("Beat grid"), tags$th(comparison_axis_titles(view$info$key, reference))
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
    if (is.null(input$cmp_view)) {
      tags$div(tags$p(tags$strong("Same-recording versions")), tags$ul(notes))
    } else {
      tags$details(tags$summary("Same-recording versions"), tags$ul(notes))
    }
  })

  write_view_csv <- function(frame, file, result) {
    if (is.null(frame) || !nrow(frame)) {
      readr::write_csv(tibble::tibble(), file)
      return()
    }
    keep <- frame[, setdiff(names(frame), "bundle_dir"), drop = FALSE]
    if (identical(input$cmp_dataset %||% "reference", "reference")) {
      measurement <- result$info$key %||% result$measurement
      if (!is.null(measurement)) {
        keep$measurement <- measurement
        keep$measurement_source <- comparison_field_sources(measurement)
      } else if (!is.null(result$x) && !is.null(result$y)) {
        keep$x_measurement <- result$x
        keep$x_source <- comparison_field_sources(result$x)
        keep$y_measurement <- result$y
        keep$y_source <- comparison_field_sources(result$y)
      }
    }
    readr::write_csv(keep, file)
  }

  output$cmp_dl_measurements <- downloadHandler(
    filename = function() switch(preset_name(), regression = "regression_coefficients.csv",
      correlations = "correlation_matrix.csv", "comparison_measurements.csv"),
    content = function(file) {
      result <- preset_state()
      show <- if (stats_question()) result$table else preset_export_frame(result)
      shiny::validate(shiny::need(
        isTRUE(result$ok) && !is.null(show) && nrow(show) > 0,
        result$message %||% "This question has no rows to download."
      ))
      atomic <- vapply(show, is.atomic, logical(1))
      write_view_csv(show[, atomic, drop = FALSE], file, result)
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
      result <- preset_state()
      ready <- side_export_ready(list(ok = isTRUE(result$ok), side = selected_pieces()))
      shiny::validate(shiny::need(isTRUE(ready$ok), ready$message))
      write_view_csv(ready$rows, file, result)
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
    apply_text_filter(active_frame(), input$cmp_query %||% "")
  })
  preset_name <- reactive(input$cmp_preset %||% "distribution")
  stats_api <- register_analyzer_stats(input, output, session, dataset_frame, filtered_rows, preset_name)
  available_views <- reactiveVal(comparison_view_choices("distribution"))
  observeEvent(preset_name(), {
    if (is.null(input$cmp_view)) return()
    choices <- comparison_view_choices(preset_name())
    if (identical(choices, available_views())) return()
    available_views(choices)
    selected <- if (input$cmp_view %in% choices) input$cmp_view else "chart"
    updateSelectInput(session, "cmp_view", choices = choices, selected = selected)
  })
  contrast_state <- reactive({
    length_cut <- suppressWarnings(as.numeric(input$cmp_length_cut))
    density_cut <- suppressWarnings(as.numeric(input$cmp_density_cut))
    contrast_context(
      active_frame(),
      input$cmp_measurement %||% "pitch_transpositional_symmetry",
      length_cut = if (length(length_cut) == 1 && is.finite(length_cut)) length_cut else NULL,
      density_cut = if (length(density_cut) == 1 && is.finite(density_cut)) density_cut else NULL,
      k = input$cmp_shortlist_k %||% 8,
      text = input$cmp_query %||% ""
    )
  })
  reference_history_summary <- reactive(reference_history_summaries(analysis$reference_history))
  history_state <- reactive({
    shiny::req(identical(preset_name(), "histories"))
    reference <- identical(input$cmp_dataset %||% "reference", "reference")
    history_context(active_frame(), input$cmp_query %||% "",
      legacy_windows = if (reference) analysis$windows,
      reference_summary = if (reference) reference_history_summary()
    )
  })
  transcription_state <- reactive({
    transcription_context(
      active_frame(),
      input$cmp_measurement %||% "pitch_transpositional_symmetry",
      input$cmp_query %||% ""
    )
  })
  relationship_state <- reactive({
    relationship_context(
      active_frame(),
      input$cmp_x %||% input$struct_x %||% "rhythmic_rotational_symmetry",
      input$cmp_y %||% input$struct_y %||% "pitch_transpositional_symmetry",
      input$cmp_query %||% ""
    )
  })
  listening_state <- reactive({
    if (!identical(input$cmp_dataset %||% "reference", "reference")) {
      return(list(
        ok = FALSE,
        message = "Choose Reference corpus for MSD and Taste Profile measurements.",
        rows = tibble::tibble()
      ))
    }
    listening_context(active_frame(), input$cmp_query %||% "", input$cmp_listening_measure %||% "song_hotttnesss")
  })
  preset_state <- reactive({
    switch(
      preset_name(),
      contrasts = contrast_state(),
      histories = history_state(),
      transcriptions = transcription_state(),
      relationships = relationship_state(),
      listening = listening_state(),
      regression = stats_api$result(),
      correlations = stats_api$result(),
      distribution_context(
        active_frame(),
        input$cmp_measurement,
        input$cmp_group_a,
        input$cmp_group_b,
        input$cmp_query %||% ""
      )
    )
  })

  preset_table_ui <- function(result) {
    if (!isTRUE(result$ok)) return(div(class = "caveat", p(result$message %||% "This question has no rows.")))
    show <- result$rows
    full <- is.null(input$cmp_view)
    show_stats <- full || !isFALSE(result$interpret)
    labels <- if ("display_name" %in% names(show)) as.character(show$display_name) else result$table_ids
    piece_table <- any(c("contrast_side", "history_status", "hotttnesss_status", "rel_x") %in% names(show))
    open_ids <- if (isTRUE(piece_table)) result$table_ids else character()
    if ("open_a" %in% names(show)) {
      open_ids <- unique(c(as.character(show$open_a), as.character(show$open_b)))
      open_ids <- open_ids[!is.na(open_ids) & nzchar(open_ids)]
      labels <- open_ids
    }
    tagList(
      if (full) tagList(h3(result$question), p(result$guidance)),
      if (!is.null(result$x) && !is.null(result$y)) {
        comparison_identity_ui(
          result$x, result$y,
          if (identical(input$cmp_dataset %||% "reference", "reference")) analysis$feature_correlations
        )
      },
      if (show_stats && !is.null(result$pearson)) {
        tags$ul(
          tags$li(sprintf("Usable pairs: %s of %s matching rows. Supporting Pearson r: %s.",
            format(result$n_both, big.mark = ","), format(nrow(show), big.mark = ","), fmt_num(result$pearson))),
          tags$li(sprintf("Supporting Spearman rho, on those same pieces: %s.", fmt_num(result$spearman)))
        )
      },
      if (show_stats && !is.null(result$median_short)) {
        tags$ul(
          tags$li(sprintf("Shorter and less dense pieces passing the cutoff: %d. Median score among them: %s.", result$n_short, fmt_num(result$median_short))),
          tags$li(sprintf("Longer and denser pieces passing the cutoff: %d. Median score among them: %s.", result$n_long, fmt_num(result$median_long))),
          tags$li(sprintf("Pieces missing length or density: %d. They are not given a score.", result$n_missing))
        )
      },
      if (!is.null(result$n_recorded)) {
        p(
          strong(comparison_measurement_titles(result$measurement)),
          sprintf("%s of %s matching rows recorded.", format(result$n_recorded, big.mark = ","), format(nrow(show), big.mark = ",")),
          if (is.finite(result$median_value)) {
            median <- if (identical(result$measurement, "song_hotttnesss")) fmt_num(result$median_value) else
              format(result$median_value, big.mark = ",", trim = TRUE, scientific = FALSE)
            sprintf("Median %s.", median)
          }
        )
      },
      if ((full || identical(input$cmp_view, "table")) && !is.null(result$restriction)) div(class = "caveat", p(result$restriction)),
      if (!is.null(result$rows) && "history_status" %in% names(result$rows)) {
        states <- sum(show$history_status == "stored")
        transitions <- sum(show$history_status == "stored" & show$n_transitions > 0, na.rm = TRUE)
        coverage <- sum(is.finite(show$coverage))
        hashes <- show[["midi_md5"]][which(show$history_status == "stored" & show$n_transitions > 0)]
        files <- length(unique(hashes[!is.na(hashes) & nzchar(hashes)]))
        tagList(
          if (full) p(sprintf(
            "%d pieces have no stored state history.",
            nrow(show) - states
          )),
          if (!full) p(
            if (files > 0L && files < transitions) {
              sprintf("Newer state and transition histories for %s track assignments from %s MIDI files.",
                format(transitions, big.mark = ","), format(files, big.mark = ","))
            } else {
              sprintf("Newer state and transition histories for %s pieces.", format(transitions, big.mark = ","))
            },
            if (states > transitions) sprintf("%d additional pieces have states.", states - transitions),
            if ("legacy_windows" %in% names(show)) sprintf(
              "Older window trajectories for %s pieces.",
              format(sum(show$legacy_windows > 0, na.rm = TRUE), big.mark = ",")
            )
          ),
          if (coverage > 0L && coverage < nrow(show) && identical(input$cmp_view, "chart")) p(class = "backup-note",
            sprintf("%d of %d pieces have newer window coverage to plot.", coverage, nrow(show)))
        )
      },
      if (!is.null(result$rows) && "method_a" %in% names(result$rows)) {
        tagList(
          p(sprintf(
            "%d recordings have no second transcription method.",
            sum(grepl("No second transcription", result$rows$pair_status))
          )),
          {
            paired <- result$rows[!grepl("No second transcription", result$rows$pair_status), , drop = FALSE]
            if (nrow(paired) && full) {
              names <- unique(c(as.character(paired$piece_a), as.character(paired$piece_b)))
              names <- names[!is.na(names) & nzchar(names)]
              p(paste("Paired pieces:", paste(names, collapse = ", ")))
            }
          }
        )
      },
      if (full) preset_open_buttons(open_ids, labels)
    )
  }

  preset_dt <- function(result) {
    shiny::validate(shiny::need(isTRUE(result$ok), result$message %||% "This question has no rows."))
    show <- result$rows
    shiny::validate(shiny::need(nrow(show) > 0, "No pieces meet the current filters."))
    reference <- identical(input$cmp_dataset %||% "reference", "reference")
    columns <- c(
      display_name = "Piece", artist = "Artist", group_label = if (reference) "Tagtraum genre" else "Group",
      contrast_side = "Shortlist", length_value = comparison_measurement_titles("duration_seconds"),
      density_value = comparison_measurement_titles("note_density_per_beat"), score = comparison_measurement_titles(input$cmp_measurement %||% "score"),
      history_status = "Newer state history", n_windows = "State windows", n_transitions = "Transition rows",
      legacy_windows = "Older windows",
      coverage = "Coverage (fraction)", active_proportion = "Active windows (fraction)",
      longest_confirmed_run = "Longest run (windows)", membership_changes = "Occupation changes",
      peak_B_rotation = "Peak rotation breaking", peak_B_reflection = "Peak reflection breaking",
      peak_B_repetition = "Peak repetition breaking", peak_B_transposition = "Peak transposition breaking",
      peak_B_inversion = "Peak inversion breaking", timing_source = "Beat grid",
      piece_a = "Piece A", piece_b = "Piece B", method_a = "Method A", method_b = "Method B",
      difference = "Score difference (B − A)", pair_status = "Status",
      rel_x = paste("X", comparison_axis_titles(result$x %||% "measurement", reference), sep = " · "),
      rel_y = paste("Y", comparison_axis_titles(result$y %||% "measurement", reference), sep = " · "),
      hotttnesss_value = comparison_measurement_titles("song_hotttnesss"), hotttnesss_status = "Song popularity availability",
      play_count_value = comparison_measurement_titles("play_count"), play_count_status = "Play count availability",
      n_listeners_value = comparison_measurement_titles("n_listeners"), n_listeners_status = "Listener count availability",
      year_status = "Year status"
    )
    if ("history_detail" %in% names(show) && any(!is.na(show$history_detail) & nzchar(show$history_detail))) {
      columns <- c(columns, history_detail = "Backfill detail")
    }
    if (is.null(input$cmp_view)) {
      columns <- c(columns, item_id = "Piece ID", source_id = "Recording ID",
        item_id_a = "Compared item A", item_id_b = "Compared item B")
    }
    show <- show[, intersect(names(columns), names(show)), drop = FALSE]
    backup_table(show, labels = columns)
  }
  output$preset_contrast_table <- DT::renderDT(preset_dt(contrast_state()))
  output$preset_history_table <- DT::renderDT(preset_dt(history_state()))
  output$preset_transcription_table <- DT::renderDT(preset_dt(transcription_state()))
  output$preset_relationship_table <- DT::renderDT(preset_dt(relationship_state()))
  output$preset_listening_table <- DT::renderDT(preset_dt(listening_state()))

  render_preset_plot <- function(result, plot_fun, fields, empty_message, qualify = FALSE, ...) {
    shiny::validate(shiny::need(isTRUE(result$ok), result$message %||% "This question has no rows."))
    if (isTRUE(qualify)) {
      gate <- measurement_view_gate(result)
      shiny::validate(shiny::need(identical(gate, "show"), gate))
    }
    rows <- result$rows
    has_values <- all(fields %in% names(rows)) && any(Reduce("&", lapply(rows[fields], is.finite)))
    shiny::validate(shiny::need(has_values, empty_message))
    plotly::ggplotly(plot_fun(rows) + ggplot2::labs(title = NULL, ...))
  }
  output$preset_contrast_plot <- plotly::renderPlotly(render_preset_plot(
    contrast_state(), contrast_plot, "score", "No pieces with scores meet these cutoffs.", qualify = TRUE,
    y = comparison_measurement_titles(input$cmp_measurement %||% "pitch_transpositional_symmetry")
  ))
  output$preset_history_plot <- plotly::renderPlotly(render_preset_plot(
    history_state(), history_plot, "coverage", "No newer state coverage is available. See Table for available window histories."
  ))
  output$preset_transcription_plot <- plotly::renderPlotly(render_preset_plot(
    transcription_state(), transcription_plot, "difference", "No paired transcription scores are available.", qualify = TRUE,
    y = "Score difference (B − A)"
  ))
  output$preset_relationship_plot <- plotly::renderPlotly({
    result <- relationship_state()
    reference <- identical(input$cmp_dataset %||% "reference", "reference")
    render_preset_plot(result, relationship_plot, c("rel_x", "rel_y"), "No pieces have both measurements.", qualify = TRUE,
      x = comparison_axis_titles(result$x %||% "X measurement", reference),
      y = comparison_axis_titles(result$y %||% "Y measurement", reference))
  })
  output$preset_listening_plot <- plotly::renderPlotly({
    result <- listening_state()
    render_preset_plot(
      result, function(rows) listening_plot(rows, result$measurement), result$value_key,
      "No values are recorded for the selected listening measure.",
      x = comparison_measurement_titles(result$measurement %||% "song_hotttnesss")
    )
  })

  output$preset_contrasts <- renderUI(preset_table_ui(contrast_state()))
  output$preset_histories <- renderUI(preset_table_ui(history_state()))
  output$preset_transcriptions <- renderUI(preset_table_ui(transcription_state()))
  output$preset_relationships <- renderUI(preset_table_ui(relationship_state()))
  output$preset_listening <- renderUI(preset_table_ui(listening_state()))
  output$cmp_open_buttons <- renderUI({
    view <- current_view()
    if (!isTRUE(view$ok) || !nrow(view$side)) {
      return(p("Select pieces to give each one an Open button. The group summary does not change."))
    }
    preset_open_buttons(as.character(view$side$item_id), as.character(view$side$display_name))
  })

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
    row <- frame[as.character(frame$item_id) == id, , drop = FALSE]
    if (!nrow(row)) {
      collection_state$open_message <- "That piece is not in the current filtered set."
      return()
    }
    if (!is.null(input$backup_nav) && (input$cmp_dataset %||% "") %in% c("upload", "audio")) {
      backup_selection(list(serial = backup_selection()$serial + 1L, source = input$cmp_dataset, id = id))
      updateRadioButtons(session, "data_source", selected = input$cmp_dataset)
      bslib::nav_select("backup_nav", "transforms", session = session)
      collection_state$open_message <- NULL
      return()
    }
    dir <- if ("bundle_dir" %in% names(row)) as.character(row$bundle_dir[[1]]) else NA_character_
    if (length(dir) != 1 || is.na(dir) || !nzchar(dir) || !dir.exists(dir)) {
      if (!is.null(input$backup_nav) && identical(input$cmp_dataset, "reference")) {
        backup_selection(list(serial = backup_selection()$serial + 1L, source = "builtin", id = id))
        updateRadioButtons(session, "data_source", selected = "builtin")
        updateRadioButtons(session, "backup_catalog", selected = "reference")
        bslib::nav_select("backup_nav", "combined", session = session)
        collection_state$open_message <- NULL
        return()
      }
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
    collection_state$display_name <- bundle$display_name
    collection_state$song_id <- bundle$song_id
    collection_state$dir <- dir
    collection_state$origin <- if ("result_origin" %in% names(row)) as.character(row$result_origin[[1]]) else NA_character_
    collection_state$timing_source <- if ("timing_source" %in% names(row)) as.character(row$timing_source[[1]]) else NA_character_
    collection_state$generation <- collection_state$generation + 1L
    collection_state$open_message <- NULL
    updateRadioButtons(session, "data_source", selected = "collection")
    if (!is.null(input$backup_nav)) {
      backup_selection(list(serial = backup_selection()$serial + 1L, source = "collection", id = id))
      bslib::nav_select("backup_nav", "transforms", session = session)
    }
  }

  observeEvent(input$cmp_open, {
    ids <- as.character(input$cmp_inspect %||% character())
    ids <- ids[nzchar(ids)]
    ids <- intersect(ids, inspection_ids())
    if (length(ids) != 1) {
      collection_state$open_message <- "Select one piece from the active question to open it."
      return()
    }
    open_piece_id(ids, piece_frame())
  }, ignoreInit = TRUE)

  observeEvent(input$preset_open_piece, {
    id <- as.character(input$preset_open_piece)
    if (!id %in% inspection_ids()) {
      collection_state$open_message <- "That piece is not in the active question."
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
    inspect_choices = inspect_choices,
    backup_selection = backup_selection
  )
}
