# Module 3 question presets. Display only: these functions do not rescore,
# impute unsupported states, or compare window numbers across pieces.

PRESET_CHOICES <- c(
  "How are the scores spread across groups?" = "distribution",
  "Which pieces sit at opposite ends of length and density?" = "contrasts",
  "What local histories are actually stored?" = "histories",
  "Where do transcriptions of one recording disagree?" = "transcriptions",
  "How do two measurements move together?" = "relationships",
  "What do the listening proxies show?" = "listening"
)

LISTENING_FIELDS <- c(
  song_hotttnesss = "hotttnesss",
  play_count = "play_count",
  n_listeners = "n_listeners"
)

preset_ids <- function(rows) {
  if (is.null(rows) || !nrow(rows) || !"item_id" %in% names(rows)) return(character())
  as.character(rows$item_id)
}

same_context <- function(result) {
  if (is.null(result) || !isTRUE(result$ok)) return(FALSE)
  identical(result$plot_ids, result$table_ids) &&
    identical(result$table_ids, result$download_ids)
}

preset_export_frame <- function(result) {
  if (!isTRUE(result$ok)) return(tibble::tibble())
  if (!is.null(result$records)) return(result$records)
  if (is.null(result$rows)) return(tibble::tibble())
  result$rows
}

# Piece ids the selector, side-by-side, analysis files, and Open action may use.
# Pair tables name those pieces in item_id_a and item_id_b, including every
# version when a method is ambiguous.
preset_selector_ids <- function(result) {
  rows <- preset_export_frame(result)
  if (is.null(rows) || !nrow(rows)) return(character())
  if ("item_id_a" %in% names(rows)) {
    raw <- c(as.character(rows$item_id_a), as.character(rows$item_id_b))
    parts <- unlist(strsplit(raw, ";", fixed = TRUE), use.names = FALSE)
    parts <- trimws(parts)
    parts <- parts[!is.na(parts) & nzchar(parts)]
    return(unique(parts))
  }
  as.character(rows$item_id)
}

finite_num <- function(x) {
  vals <- suppressWarnings(as.numeric(x))
  vals[is.finite(vals)]
}

distribution_context <- function(df, measurement, group_a, group_b,
                                text = "", inspection_ids = character()) {
  view <- comparison_view(df, measurement, group_a, group_b, text, inspection_ids)
  if (!isTRUE(view$ok)) return(view)
  ids <- preset_ids(view$records)
  spread <- tapply(view$records$value, view$records$group_label, function(vals) {
    if (length(vals) < 2) return(NA_real_)
    stats::IQR(vals)
  })
  view$plot_ids <- ids
  view$table_ids <- ids
  view$download_ids <- preset_ids(view$download)
  view$spread <- spread
  view$question <- "How are these scores spread, and how do the groups differ?"
  view$guidance <- paste(
    "Each point is one piece in the active dataset after the text filter and the selected groups.",
    "The count is how many pieces have a finite value. The median is the middle of those values.",
    "Spread is the interquartile range, the width of the middle half. It is unknown when a group has fewer than two values.",
    "The empirical cumulative distribution shows the fraction of pieces at or below each score.",
    "Nothing is filled in for a missing score. A single group is a summary, not a comparison of a group with itself.",
    "The scored reference extract has 2481 track rows and 2307 distinct MIDI hashes. Those counts are the extract, not a preference study."
  )
  view
}

distribution_ecdf_plot <- function(records) {
  if (is.null(records) || !nrow(records)) {
    return(ggplot2::ggplot() + ggplot2::theme_void())
  }
  ggplot2::ggplot(records, ggplot2::aes(x = value, color = group_label, group = group_label)) +
    ggplot2::stat_ecdf(linewidth = 1) +
    ggplot2::labs(
      x = "Score",
      y = "Fraction of pieces at or below this score",
      color = "Group"
    ) +
    ggplot2::theme_minimal(base_size = 13)
}

contrast_context <- function(df, measurement, length_col = "duration_seconds",
                             density_col = "note_density_per_beat",
                             length_cut = NULL, density_cut = NULL,
                             k = 8, text = "") {
  filtered <- apply_text_filter(df, text)
  fail <- function(message) {
    list(ok = FALSE, message = message, rows = tibble::tibble(),
         plot_ids = character(), table_ids = character(), download_ids = character())
  }
  if (is.null(filtered) || !nrow(filtered)) return(fail("No rows are loaded for this dataset."))
  if (!measurement %in% names(filtered)) return(fail("That measurement is not on this dataset."))
  if (!length_col %in% names(filtered) || !density_col %in% names(filtered)) {
    return(fail("This dataset has no length or density column for that control."))
  }
  length_vals <- suppressWarnings(as.numeric(filtered[[length_col]]))
  density_vals <- suppressWarnings(as.numeric(filtered[[density_col]]))
  score <- suppressWarnings(as.numeric(filtered[[measurement]]))
  if (is.null(length_cut) || !is.finite(length_cut)) length_cut <- stats::median(finite_num(length_vals))
  if (is.null(density_cut) || !is.finite(density_cut)) density_cut <- stats::median(finite_num(density_vals))
  k <- suppressWarnings(as.integer(k))
  if (length(k) != 1 || is.na(k) || k < 1) k <- 8L
  if (!is.finite(length_cut) || !is.finite(density_cut)) {
    empty <- filtered[0, , drop = FALSE]
    return(list(
      ok = TRUE,
      message = NULL,
      question = "Which pieces are short and sparse, which are long and dense, and how do their scores differ?",
      guidance = "No finite length or density is available, so no cutoff is invented and no piece is placed on either list.",
      rows = empty,
      plot_ids = character(),
      table_ids = character(),
      download_ids = character(),
      length_cut = NA_real_,
      density_cut = NA_real_,
      n_short = 0L,
      n_long = 0L,
      n_missing = nrow(filtered),
      median_short = NA_real_,
      median_long = NA_real_
    ))
  }
  known <- is.finite(length_vals) & is.finite(density_vals)
  short <- known & length_vals <= length_cut & density_vals <= density_cut
  long <- known & length_vals >= length_cut & density_vals >= density_cut
  # A piece on both cutoffs exactly is listed once, with the long side, so the shortlist is not double-counted.
  short <- short & !long
  take <- function(index, descending) {
    if (!any(index)) return(integer())
    ord <- order(length_vals[index], decreasing = descending)
    which(index)[ord][seq_len(min(k, sum(index)))]
  }
  keep <- c(take(short, FALSE), take(long, TRUE))
  rows <- filtered[keep, , drop = FALSE]
  rows$length_value <- length_vals[keep]
  rows$density_value <- density_vals[keep]
  rows$score <- score[keep]
  rows$contrast_side <- ifelse(keep %in% which(short), "shorter and less dense", "longer and denser")
  rows$length_control <- length_col
  rows$density_control <- density_col
  ids <- preset_ids(rows)
  qual <- timing_qualification(filtered, measurement)
  list(
    ok = TRUE,
    message = NULL,
    question = "Which pieces are short and sparse, which are long and dense, and how do their scores differ?",
    guidance = paste(
      sprintf("Length is %s. Density is %s.", length_col, density_col),
      sprintf("The length cutoff is %s and the density cutoff is %s. Both are explicit.",
              formatC(length_cut, format = "fg", digits = 4),
              formatC(density_cut, format = "fg", digits = 4)),
      "A missing length or density stays out of both lists. It is not filled in.",
      sprintf("%d pieces are shorter and less dense, %d are longer and denser, and %d lack a length or density.",
              sum(short), sum(long), sum(!known)),
      sprintf("The shortlist keeps up to %d extremes on each side, ordered by length.", k),
      "The table, the plot, and the download are this shortlist.",
      "Length and density are not beat or bar scores.",
      if (!is.null(qual$restriction)) paste(qual$restriction, "The score comparison is withheld.") else "A beat or bar score on this shortlist is withheld when any piece uses an assumed default grid."
    ),
    rows = rows,
    plot_ids = ids,
    table_ids = ids,
    download_ids = ids,
    length_cut = length_cut,
    density_cut = density_cut,
    n_short = sum(short),
    n_long = sum(long),
    n_missing = sum(!known),
    median_short = if (any(short & is.finite(score))) stats::median(score[short & is.finite(score)]) else NA_real_,
    median_long = if (any(long & is.finite(score))) stats::median(score[long & is.finite(score)]) else NA_real_,
    interpret = qual$interpret,
    restriction = qual$restriction
  )
}

history_metrics <- function(states, transitions) {
  out <- list(
    n_windows = if (is.null(states)) NA_integer_ else nrow(states),
    n_transitions = if (is.null(transitions)) NA_integer_ else nrow(transitions),
    coverage = NA_real_,
    coverage_note = "unknown",
    active_proportion = NA_real_,
    active_known = NA_integer_,
    active_unknown = NA_integer_,
    longest_confirmed_run = NA_integer_,
    membership_changes = NA_integer_,
    membership_note = "unknown"
  )
  if (is.null(states) || !nrow(states)) return(out)
  if ("n_notes" %in% names(states)) {
    notes <- suppressWarnings(as.numeric(states$n_notes))
    known <- is.finite(notes)
    out$coverage_note <- sprintf(
      "%d windows have a note count; %d do not and stay unknown.",
      sum(known), sum(!known)
    )
    if (any(known)) out$coverage <- mean(notes[known] > 0)
  }
  if ("n_active" %in% names(states)) {
    active <- suppressWarnings(as.numeric(states$n_active))
    known <- is.finite(active)
    out$active_known <- sum(known)
    out$active_unknown <- sum(!known)
    if ("dominant_g" %in% names(states) && any(known)) {
      group <- as.character(states$dominant_g)
      supported <- !is.na(group) & nzchar(group) & !group %in% c("none", "unobserved", "unknown")
      contains <- known & active > 0 & supported
      out$active_proportion <- mean(contains[known])
    }
  }
  if (all(c("window_index", "n_active", "dominant_g") %in% names(states))) {
    ord <- order(suppressWarnings(as.integer(states$window_index)))
    block <- states[ord, , drop = FALSE]
    run <- 0L
    best <- 0L
    prev_i <- NA_integer_
    prev_g <- NA_character_
    for (i in seq_len(nrow(block))) {
      idx <- suppressWarnings(as.integer(block$window_index[[i]]))
      group <- as.character(block$dominant_g[[i]])
      nact <- suppressWarnings(as.numeric(block$n_active[[i]]))
      confirmed <- length(idx) == 1 && !is.na(idx) && is.finite(nact) && nact > 0 &&
        !is.na(group) && nzchar(group) && !group %in% c("none", "unobserved", "unknown")
      continues <- confirmed && length(prev_i) == 1 && !is.na(prev_i) &&
        idx == prev_i + 1L && identical(group, prev_g)
      if (continues) {
        run <- run + 1L
      } else if (confirmed) {
        run <- 1L
      } else {
        run <- 0L
      }
      if (run > best) best <- run
      if (confirmed) {
        prev_i <- idx
        prev_g <- group
      } else {
        prev_i <- NA_integer_
        prev_g <- NA_character_
      }
    }
    out$longest_confirmed_run <- best
  }
  if (!is.null(transitions) && "occupy_membership_change" %in% names(transitions)) {
    change <- as.character(transitions$occupy_membership_change)
    known <- !is.na(change) & nzchar(change)
    out$membership_changes <- sum(change %in% c(
      "expanded", "contracted", "partial_reconfiguration", "total_reconfiguration"
    ))
    out$membership_note <- sprintf(
      "Occupy membership changes. Counted only for expanded, contracted, partial, and total membership changes. %d transition rows have no membership label and stay unknown. Window numbers are not compared across pieces.",
      sum(!known)
    )
  }
  out
}

transform_peak_scores <- function(states) {
  peaks <- setNames(rep(NA_real_, length(B_G_KEYS)), paste0("peak_", B_G_KEYS))
  if (is.null(states) || !nrow(states) || !"window_index" %in% names(states)) return(peaks)
  observed <- which(is.finite(states$window_index) & states$window_index > min(states$window_index, na.rm = TRUE))
  for (key in intersect(B_G_KEYS, names(states))) {
    scores <- as.numeric(states[[key]][observed])
    scores <- scores[is.finite(scores)]
    if (length(scores)) peaks[[paste0("peak_", key)]] <- max(scores)
  }
  peaks
}

history_rows_template <- function(rows) {
  ids <- as.character(rows$item_id)
  display <- as.character(rows$display_name)
  unnamed <- is.na(display) | !nzchar(display)
  display[unnamed] <- ids[unnamed]
  base <- tibble::tibble(
    item_id = ids,
    display_name = display,
    source_id = as.character(rows$source_id),
    history_status = "No state history is stored for this piece.",
    n_windows = NA_integer_,
    coverage = NA_real_,
    coverage_note = "unknown",
    active_proportion = NA_real_,
    active_known = NA_integer_,
    active_unknown = NA_integer_,
    longest_confirmed_run = NA_integer_,
    membership_changes = NA_integer_,
    membership_note = "unknown",
    timing_source = if ("timing_source" %in% names(rows)) as.character(rows$timing_source) else NA_character_
  )
  bind_cols(base, as_tibble_row(transform_peak_scores(NULL)), tibble::tibble(n_transitions = NA_integer_))
}

history_measurements <- function(states, transitions, timing_source) {
  metrics <- history_metrics(states, transitions)
  peaks <- transform_peak_scores(states)
  if (identical(timing_source, "assumed-default")) {
    peaks[c("peak_B_rotation", "peak_B_reflection")] <- NA_real_
  }
  c(list(history_status = "stored"), metrics, as.list(peaks))
}

history_for_row <- function(row) {
  base <- history_rows_template(row)
  dir <- row[["bundle_dir"]][[1]] %||% NA_character_
  if (length(dir) != 1 || is.na(dir) || !nzchar(dir) || !dir.exists(dir)) return(base)
  states <- tryCatch(readr::read_csv(file.path(dir, "states.csv"), show_col_types = FALSE), error = function(e) NULL)
  if (!NROW(states)) {
    base$history_status <- "The analysis directory has no readable state table."
    return(base)
  }
  transitions <- tryCatch(readr::read_csv(file.path(dir, "transitions.csv"), show_col_types = FALSE), error = function(e) NULL)
  metrics <- history_measurements(states, transitions, base$timing_source[[1]])
  base[names(metrics)] <- metrics
  base
}

reference_history_summaries <- function(reference_history) {
  lookup <- reference_history$lookup
  cache <- new.env(hash = TRUE, parent = emptyenv(), size = max(29L, NROW(reference_history$index)))
  function(hash) {
    if (exists(hash, envir = cache, inherits = FALSE)) return(cache[[hash]])
    bundle <- if (is.function(lookup)) tryCatch(lookup(hash), error = function(e) {
      list(status = "unavailable", note = "The newer history could not be read.")
    })
    status <- bundle$status %||% "unavailable"
    timing <- bundle$timing_source %||% NA_character_
    available <- isTRUE(bundle$ok) && NROW(bundle$states) > 0L
    metrics <- if (available) {
      history_measurements(bundle$states, bundle$transitions, timing)
    } else {
      list(history_status = switch(status,
        missing = "Matched MIDI file missing",
        failed = "Newer analysis failed",
        "Newer history unavailable"
      ))
    }
    summary <- c(metrics, list(
      backfill_status = if (available) status else if (identical(status, "ready")) "unavailable" else status,
      history_detail = bundle$note %||% NA_character_,
      timing_source = timing,
      history_timing_note = bundle$timing_note %||% NA_character_
    ))
    cache[[hash]] <- summary
    summary
  }
}

history_context <- function(df, text = "", legacy_windows = NULL, reference_summary = NULL) {
  filtered <- apply_text_filter(df, text)
  if (is.null(filtered) || !nrow(filtered)) {
    return(list(ok = FALSE, message = "No rows are loaded for this dataset.",
                rows = tibble::tibble(), plot_ids = character(),
                table_ids = character(), download_ids = character()))
  }
  if (!"source_id" %in% names(filtered)) filtered$source_id <- NA_character_
  if (!"display_name" %in% names(filtered)) filtered$display_name <- filtered$item_id
  if (!"bundle_dir" %in% names(filtered)) filtered$bundle_dir <- NA_character_
  rows <- history_rows_template(filtered)
  measurement_columns <- names(rows)
  if (!is.null(legacy_windows)) rows$legacy_windows <- reference_window_counts(legacy_windows, filtered)
  if (is.function(reference_summary)) {
    ids <- intersect(c("msd_track_id", "msd_song_id", "midi_md5"), names(filtered))
    rows <- bind_cols(rows, filtered[ids])
    rows$history_status <- "Newer history unavailable"
    rows$backfill_status <- "unavailable"
    rows$history_detail <- rows$history_timing_note <- NA_character_
    rows$timing_source <- NA_character_
    hashes <- tolower(as.character(filtered[["midi_md5"]]))
    unique_hashes <- unique(hashes[!is.na(hashes) & nzchar(hashes)])
    if (length(unique_hashes)) {
      summaries <- bind_rows(lapply(unique_hashes, reference_summary))
      matched <- match(hashes, unique_hashes)
      rows[!is.na(matched), names(summaries)] <- summaries[matched[!is.na(matched)], , drop = FALSE]
    }
  } else {
    has_bundle <- which(!is.na(filtered$bundle_dir) & nzchar(filtered$bundle_dir))
    for (i in has_bundle) rows[i, measurement_columns] <- history_for_row(filtered[i, , drop = FALSE])
  }
  ids <- preset_ids(rows)
  list(
    ok = TRUE,
    message = NULL,
    question = "What local symmetry histories are actually stored for these pieces?",
    guidance = paste(
      "Coverage is the share of windows with a recorded note count that contain at least one note.",
      "Active proportion is the share of windows with a recorded count that contain any supported active group.",
      "A missing count stays unknown. It is not treated as zero. A count without a supported group label stays out of the share.",
      "Longest unchanged dominant label, in windows. That is consecutive window numbers, within this piece only, where the recorded dominant label does not change.",
      "Eight windows divide each piece's own first-to-last-note span. The same window number on two pieces is not the same moment.",
      "Occupy membership changes. They use the factorized occupy membership field. They are not the legacy transition label and not the generic B_t baseline.",
      "Peak B uses the largest stored breaking score for each transform after the initial window.",
      "Beat-dependent peaks are withheld for assumed-default grids.",
      sprintf("%d pieces in this filter have a stored state history. %d have no state history.",
              sum(rows$history_status == "stored"), sum(rows$history_status != "stored"))
    ),
    interpret = TRUE,
    rows = rows,
    plot_ids = ids,
    table_ids = ids,
    download_ids = ids
  )
}

method_label <- function(x) {
  label <- as.character(x %||% "")
  ifelse(is.na(label) | !nzchar(label), "original MIDI", label)
}

transcription_context <- function(df, measurement, text = "") {
  filtered <- apply_text_filter(df, text)
  if (is.null(filtered) || !nrow(filtered)) {
    return(list(ok = FALSE, message = "No rows are loaded for this dataset.",
                rows = tibble::tibble(), plot_ids = character(),
                table_ids = character(), download_ids = character()))
  }
  if (!"source_id" %in% names(filtered)) {
    return(list(ok = FALSE, message = "This dataset has no source recording id.",
                rows = tibble::tibble(), plot_ids = character(),
                table_ids = character(), download_ids = character()))
  }
  if (!measurement %in% names(filtered)) {
    return(list(ok = FALSE, message = "That measurement is not on this dataset.",
                rows = tibble::tibble(), plot_ids = character(),
                table_ids = character(), download_ids = character()))
  }
  filtered$pair_method <- method_label(if ("transcription_method" %in% names(filtered)) filtered$transcription_method else NA)
  filtered$pair_score <- suppressWarnings(as.numeric(filtered[[measurement]]))
  qual <- timing_qualification(filtered, measurement)
  source_ids <- as.character(filtered$source_id)
  sources <- unique(source_ids)
  source_rows <- split(seq_len(nrow(filtered)), match(source_ids, sources))
  source_rows <- unname(source_rows[as.character(seq_along(sources))])
  source_rows[is.na(sources)] <- list(integer())
  methods_by_source <- lapply(source_rows, function(indices) unique(filtered$pair_method[indices]))
  solo <- lengths(methods_by_source) < 2L
  rows_without_pair <- if (any(solo)) tibble::tibble(
    item_id = paste0("pair-", sources[solo]),
    source_id = sources[solo],
    piece_a = vapply(source_rows[solo], function(indices) paste(filtered$display_name[indices], collapse = "; "), character(1)),
    piece_b = NA_character_,
    method_a = vapply(methods_by_source[solo], paste, character(1), collapse = "; "),
    method_b = NA_character_,
    difference = NA_real_,
    pair_status = "No second transcription method is available for this recording.",
    item_id_a = vapply(source_rows[solo], function(indices) paste(filtered$item_id[indices], collapse = "; "), character(1)),
    item_id_b = NA_character_,
    open_a = NA_character_,
    open_b = NA_character_
  ) else NULL
  pair_rows <- lapply(which(!solo), function(source_index) {
    source_id <- sources[[source_index]]
    block <- filtered[source_rows[[source_index]], , drop = FALSE]
    methods <- methods_by_source[[source_index]]
    methods <- sort(methods)
    pairs <- list()
    for (i in seq_along(methods)) {
      for (j in seq_along(methods)) {
        if (j <= i) next
        a_rows <- block[block$pair_method == methods[[i]], , drop = FALSE]
        b_rows <- block[block$pair_method == methods[[j]], , drop = FALSE]
        ambiguous <- nrow(a_rows) != 1L || nrow(b_rows) != 1L
        diff <- NA_real_
        if (!ambiguous && isTRUE(qual$interpret)) {
          diff <- b_rows$pair_score[[1]] - a_rows$pair_score[[1]]
          if (!is.finite(diff)) diff <- NA_real_
        }
        status <- if (ambiguous) {
          "Ambiguous: more than one item uses this method. Choose the exact items before a difference is reported."
        } else if (!isTRUE(qual$interpret)) {
          paste(RESTRICTED_GRID_MESSAGE, "The difference is withheld. Window numbers are not compared.")
        } else if (is.finite(diff)) {
          "Difference is method B minus method A. Window numbers are not compared."
        } else {
          "The difference is unavailable because one or both scores are missing."
        }
        pairs[[length(pairs) + 1L]] <- tibble::tibble(
          item_id = paste(source_id, methods[[i]], methods[[j]], sep = "__"),
          source_id = source_id,
          piece_a = paste(as.character(a_rows$display_name), collapse = "; "),
          piece_b = paste(as.character(b_rows$display_name), collapse = "; "),
          method_a = methods[[i]],
          method_b = methods[[j]],
          difference = diff,
          pair_status = status,
          item_id_a = paste(as.character(a_rows$item_id), collapse = "; "),
          item_id_b = paste(as.character(b_rows$item_id), collapse = "; "),
          open_a = if (ambiguous) NA_character_ else as.character(a_rows$item_id[[1]]),
          open_b = if (ambiguous) NA_character_ else as.character(b_rows$item_id[[1]])
        )
      }
    }
    dplyr::bind_rows(pairs)
  })
  rows <- dplyr::bind_rows(rows_without_pair, pair_rows)
  rows <- rows[order(match(rows$source_id, sources)), , drop = FALSE]
  ids <- preset_ids(rows)
  list(
    ok = TRUE,
    message = NULL,
    question = "Where do different transcriptions of the same recording disagree?",
    guidance = paste(
      "A pair needs one source recording id and two different method labels, and exactly one item for each method.",
      "A recording with only one method is listed as unavailable. It is not given a zero difference.",
      "If a method has more than one item, the pair is ambiguous and requires a choice. The export keeps every compared item id. It does not pick the first row.",
      "The difference uses the selected song-level measurement. It does not line up window numbers.",
      "Eight windows are each version's own span. Disagreement is disagreement, not a ground-truth error.",
      "An assumed tempo is not a recovered tempo, and a file that changes tempo is not placed on one shared clock.",
      if (!is.null(qual$restriction)) qual$restriction else "A beat or bar score is withheld when any piece in this question uses an assumed default grid."
    ),
    interpret = qual$interpret,
    restriction = qual$restriction,
    rows = rows,
    plot_ids = ids,
    table_ids = ids,
    download_ids = ids
  )
}

relationship_context <- function(df, x, y, text = "") {
  filtered <- apply_text_filter(df, text)
  if (is.null(filtered) || !nrow(filtered)) {
    return(list(ok = FALSE, message = "No rows are loaded for this dataset.",
                rows = tibble::tibble(), plot_ids = character(),
                table_ids = character(), download_ids = character()))
  }
  if (!all(c(x, y) %in% names(filtered))) {
    return(list(ok = FALSE, message = "Choose two measurements that exist on this dataset.",
                rows = tibble::tibble(), plot_ids = character(),
                table_ids = character(), download_ids = character()))
  }
  rows <- filtered
  rows$rel_x <- suppressWarnings(as.numeric(rows[[x]]))
  rows$rel_y <- suppressWarnings(as.numeric(rows[[y]]))
  rows$pair_status <- ifelse(is.finite(rows$rel_x) & is.finite(rows$rel_y), "both recorded", "unavailable")
  ids <- preset_ids(rows)
  finite <- rows[rows$pair_status == "both recorded", , drop = FALSE]
  qual <- timing_qualification(filtered, c(x, y))
  assoc <- if (isTRUE(qual$interpret)) {
    structural_association(tibble::tibble(x = finite$rel_x, y = finite$rel_y), "x", "y")
  } else {
    list(n = nrow(finite), pearson = NA_real_, spearman = NA_real_)
  }
  list(
    ok = TRUE,
    message = NULL,
    question = "How do these two measurements move together in the active set?",
    guidance = paste(
      "Pearson r and Spearman rho are supporting summaries of the pieces that have both values.",
      "They are not the headline, and they are not a discovery by themselves.",
      sprintf("%d pieces have both values. %d are missing at least one and stay in the table as unavailable.",
              nrow(finite), sum(rows$pair_status != "both recorded")),
      "Missing values are not imputed. The full reference scatter, when you are on that extract, remains the 2481-row association and is separate from this filtered summary.",
      "An uploaded overlay is not added to the reference association.",
      if (!is.null(qual$restriction)) {
        paste(qual$restriction, "Pearson r and Spearman rho are withheld, as are the boxes and the cumulative curve for a beat or bar score.")
      } else {
        "A beat or bar score is withheld when any piece in this question uses an assumed default grid. Pitch-class, sequential melodic, and equal-time scores stay available."
      }
    ),
    interpret = qual$interpret,
    restriction = qual$restriction,
    rows = rows,
    plot_ids = ids,
    table_ids = ids,
    download_ids = ids,
    n_both = assoc$n,
    pearson = assoc$pearson,
    spearman = assoc$spearman,
    x = x,
    y = y
  )
}

listening_context <- function(df, text = "", measurement = "song_hotttnesss") {
  filtered <- apply_text_filter(df, text)
  if (is.null(filtered) || !nrow(filtered)) {
    return(list(ok = FALSE, message = "No rows are loaded for this dataset.",
                rows = tibble::tibble(), plot_ids = character(),
                table_ids = character(), download_ids = character()))
  }
  if (!measurement %in% names(LISTENING_FIELDS)) measurement <- "song_hotttnesss"
  rows <- filtered
  for (field in names(LISTENING_FIELDS)) {
    stem <- LISTENING_FIELDS[[field]]
    values <- if (field %in% names(rows)) suppressWarnings(as.numeric(rows[[field]])) else rep(NA_real_, nrow(rows))
    recorded <- is.finite(values)
    values[!recorded] <- NA_real_
    rows[[paste0(stem, "_value")]] <- values
    rows[[paste0(stem, "_status")]] <- ifelse(recorded, "recorded", "unknown")
  }
  year <- if ("year" %in% names(rows)) suppressWarnings(as.numeric(rows$year)) else rep(NA_real_, nrow(rows))
  rows$year_status <- ifelse(is.finite(year) & year > 0, "recorded", "unknown")
  value_key <- paste0(LISTENING_FIELDS[[measurement]], "_value")
  values <- rows[[value_key]]
  ids <- preset_ids(rows)
  list(
    ok = TRUE,
    message = NULL,
    question = "What do the historical listening proxies show?",
    guidance = paste(
      "MSD song popularity and the Echo Nest Taste Profile play and listener counts are historical proxies.",
      "They describe different aspects of the sample and are not individual preference.",
      "Unmatched values remain unavailable. Imported pieces do not automatically inherit this metadata."
    ),
    interpret = TRUE,
    rows = rows,
    plot_ids = ids,
    table_ids = ids,
    download_ids = ids,
    measurement = measurement,
    value_key = value_key,
    n_recorded = sum(is.finite(values)),
    median_value = if (any(is.finite(values))) stats::median(values, na.rm = TRUE) else NA_real_
  )
}

open_piece_button <- function(item_id, label) {
  if (!grepl("^[A-Za-z0-9][A-Za-z0-9._-]{0,79}$", item_id)) return(NULL)
  tags$button(
    type = "button",
    class = "btn btn-sm btn-outline-primary me-2 mb-2",
    onclick = sprintf("Shiny.setInputValue('preset_open_piece', '%s', {priority: 'event'})", item_id),
    paste("Open", label, "in Modules 1 and 2")
  )
}

preset_plot_base <- function(rows) {
  if (is.null(rows) || !nrow(rows)) {
    return(ggplot2::ggplot() + ggplot2::labs(title = "No rows in this result.") + ggplot2::theme_void())
  }
  NULL
}

contrast_plot <- function(rows) {
  empty <- preset_plot_base(rows)
  if (!is.null(empty)) return(empty)
  label <- if ("display_name" %in% names(rows)) as.character(rows$display_name) else as.character(rows$item_id)
  rows$piece <- label
  ggplot2::ggplot(rows, ggplot2::aes(x = stats::reorder(piece, score), y = score, fill = contrast_side)) +
    ggplot2::geom_col() +
    ggplot2::coord_flip() +
    ggplot2::labs(
      title = "Shortlist scores. A missing score is not drawn as zero.",
      x = NULL, y = "Score", fill = "Side"
    ) +
    ggplot2::theme_minimal(base_size = 12)
}

history_plot <- function(rows) {
  empty <- preset_plot_base(rows)
  if (!is.null(empty)) return(empty)
  if (nrow(rows) > 40L) {
    shown <- rows[is.finite(rows$coverage), , drop = FALSE]
    levels <- sort(unique(shown$coverage))
    shown$window_coverage <- factor(shown$coverage, levels = levels, labels = scales::percent(levels))
    return(ggplot2::ggplot(shown, ggplot2::aes(x = window_coverage)) +
      ggplot2::geom_bar(fill = "#136b5c") +
      ggplot2::labs(x = "Share of measured windows containing notes",
        y = if ("backfill_status" %in% names(rows)) "Track assignments" else "Pieces") +
      ggplot2::theme_minimal(base_size = 12))
  }
  label <- if ("display_name" %in% names(rows)) as.character(rows$display_name) else as.character(rows$item_id)
  rows$piece <- label
  drawn <- rows[is.finite(rows$coverage), , drop = FALSE]
  missing <- sum(rows$history_status != "stored")
  plot <- ggplot2::ggplot(rows, ggplot2::aes(x = piece, y = coverage, color = history_status)) +
    ggplot2::labs(
      title = sprintf("Coverage where a state file recorded it. %d other pieces stay in the table and are not drawn as zero.", missing),
      x = NULL, y = "Window coverage (fraction)", color = "History"
    ) +
    ggplot2::theme_minimal(base_size = 12)
  if (nrow(drawn)) plot <- plot + ggplot2::geom_point(data = drawn, size = 2) + ggplot2::coord_flip()
  plot
}

transcription_plot <- function(rows) {
  empty <- preset_plot_base(rows)
  if (!is.null(empty)) return(empty)
  rows$pair <- paste(rows$method_a, rows$method_b, sep = " vs ")
  drawn <- rows[is.finite(rows$difference), , drop = FALSE]
  missing <- sum(!is.finite(rows$difference))
  plot <- ggplot2::ggplot(rows, ggplot2::aes(x = pair, y = difference, fill = source_id)) +
    ggplot2::labs(
      title = sprintf("Song-level difference. %d unavailable pairs stay in the table and are not drawn as zero.", missing),
      x = NULL, y = "Method B minus method A", fill = "Recording"
    ) +
    ggplot2::theme_minimal(base_size = 12)
  if (nrow(drawn)) plot <- plot + ggplot2::geom_col(data = drawn, position = "dodge") + ggplot2::coord_flip()
  plot
}

relationship_plot <- function(rows) {
  empty <- preset_plot_base(rows)
  if (!is.null(empty)) return(empty)
  drawn <- rows[is.finite(rows$rel_x) & is.finite(rows$rel_y), , drop = FALSE]
  missing <- nrow(rows) - nrow(drawn)
  plot <- ggplot2::ggplot(rows, ggplot2::aes(x = rel_x, y = rel_y)) +
    ggplot2::labs(
      title = sprintf("Supporting scatter. %d pieces are missing a value and stay in the table.", missing),
      x = "X measurement", y = "Y measurement"
    ) +
    ggplot2::theme_minimal(base_size = 12)
  if (nrow(drawn)) plot <- plot + ggplot2::geom_point(data = drawn, alpha = 0.45)
  plot
}

listening_plot <- function(rows, measurement = "song_hotttnesss") {
  empty <- preset_plot_base(rows)
  if (!is.null(empty)) return(empty)
  key <- paste0(LISTENING_FIELDS[[measurement]], "_value")
  drawn <- rows[is.finite(rows[[key]]), , drop = FALSE]
  plot <- ggplot2::ggplot(rows, ggplot2::aes(x = .data[[key]])) +
    ggplot2::labs(x = comparison_measurement_titles(measurement), y = "Pieces") +
    ggplot2::theme_minimal(base_size = 12)
  if (nrow(drawn)) plot <- plot + ggplot2::geom_histogram(data = drawn, bins = 20)
  plot
}

preset_open_buttons <- function(ids, labels) {
  if (!length(ids)) return(p("No pieces are available to open in this result."))
  if (length(ids) > 24) {
    ids <- ids[seq_len(24)]
    labels <- labels[seq_len(24)]
  }
  tagList(lapply(seq_along(ids), function(i) open_piece_button(ids[[i]], labels[[i]])))
}
