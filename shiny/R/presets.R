# Module 3 question presets. Display only: these functions do not rescore,
# impute unsupported states, or compare window numbers across pieces.

PRESET_CHOICES <- c(
  "How does a structural score vary across Tagtraum genres?" = "tagtraum",
  "Does a structural score move with historical listening or popularity?" = "association",
  "Where do two transcriptions of the same recording differ?" = "transcriptions",
  "Which structural measures vary together?" = "relationships",
  "How does a relationship change when I account for another variable?" = "adjusted",
  "How are the scores spread across groups?" = "distribution",
  "Which pieces sit at opposite ends of length and density?" = "contrasts",
  "What local histories are actually stored?" = "histories",
  "What do the listening proxies show?" = "listening",
  "How does MSD hotttnesss sit with a structural score?" = "msd_hot",
  "How do Taste Profile counts sit with a structural score?" = "taste",
  "Statistical tools" = "tools"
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
history_availability_label <- function(rows, trajectory_ids = NULL) {
  if (is.null(rows) || !nrow(rows)) return(character())
  has_bundle <- if ("bundle_dir" %in% names(rows)) {
    dirs <- as.character(rows$bundle_dir)
    !is.na(dirs) & nzchar(dirs)
  } else {
    rep(FALSE, nrow(rows))
  }
  if (is.null(trajectory_ids)) {
    origin <- if ("result_origin" %in% names(rows)) as.character(rows$result_origin) else rep("", nrow(rows))
    has_traj <- !has_bundle & origin == "reference"
  } else {
    ids <- if ("item_id" %in% names(rows)) as.character(rows$item_id) else rep(NA_character_, nrow(rows))
    has_traj <- ids %in% trajectory_ids
  }
  ifelse(
    has_bundle,
    "State and transition history",
    ifelse(has_traj, "Stored window trajectory", "No history stored")
  )
}

compact_question_table <- function(result, trajectory_ids = NULL) {
  rows <- preset_export_frame(result)
  if (is.null(rows) || !nrow(rows)) return(tibble::tibble())
  if ("method_a" %in% names(rows)) {
    return(tibble::tibble(
      Recording = rows$source_id,
      `Piece A` = rows$piece_a,
      `Piece B` = rows$piece_b,
      `Method A` = rows$method_a,
      `Method B` = rows$method_b,
      Difference = rows$difference,
      Status = rows$pair_status
    ))
  }
  piece <- if ("display_name" %in% names(rows)) as.character(rows$display_name) else as.character(rows$item_id)
  artist <- if ("artist" %in% names(rows)) as.character(rows$artist) else rep(NA_character_, nrow(rows))
  group <- if ("group_label" %in% names(rows)) as.character(rows$group_label) else rep(NA_character_, nrow(rows))
  measure <- if ("value" %in% names(rows)) rows$value else if ("score" %in% names(rows)) rows$score else if ("rel_y" %in% names(rows)) rows$rel_y else rep(NA_real_, nrow(rows))
  out <- tibble::tibble(
    Piece = piece,
    Artist = artist,
    Group = group,
    Measurement = measure,
    History = history_availability_label(rows, trajectory_ids)
  )
  if ("longest_confirmed_run" %in% names(rows)) {
    out[["Longest unchanged dominant label, in windows"]] <- rows$longest_confirmed_run
    out[["Occupy membership changes"]] <- rows$membership_changes
    out[["Active proportion"]] <- rows$active_proportion
  }
  out
}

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

history_for_row <- function(row) {
  item_id <- as.character(row$item_id[[1]])
  display <- row$display_name[[1]]
  if (is.null(display) || length(display) == 0 || is.na(display) || !nzchar(display)) display <- item_id
  base <- tibble::tibble(
    item_id = item_id,
    display_name = as.character(display),
    source_id = as.character(row$source_id[[1]] %||% NA_character_),
    history_status = "No state history is stored for this piece.",
    n_windows = NA_integer_,
    coverage = NA_real_,
    coverage_note = "unknown",
    active_proportion = NA_real_,
    active_known = NA_integer_,
    active_unknown = NA_integer_,
    longest_confirmed_run = NA_integer_,
    membership_changes = NA_integer_,
    membership_note = "unknown"
  )
  dir <- row$bundle_dir[[1]] %||% NA_character_
  if (length(dir) != 1 || is.na(dir) || !nzchar(dir) || !dir.exists(dir)) return(base)
  states <- tryCatch(
    readr::read_csv(file.path(dir, "states.csv"), show_col_types = FALSE),
    error = function(e) NULL
  )
  transitions <- tryCatch(
    readr::read_csv(file.path(dir, "transitions.csv"), show_col_types = FALSE),
    error = function(e) NULL
  )
  if (is.null(states) || !nrow(states)) {
    base$history_status <- "The analysis directory has no readable state table."
    return(base)
  }
  metrics <- history_metrics(states, transitions)
  base$history_status <- "stored"
  base$n_windows <- metrics$n_windows
  base$coverage <- metrics$coverage
  base$coverage_note <- metrics$coverage_note
  base$active_proportion <- metrics$active_proportion
  base$active_known <- metrics$active_known
  base$active_unknown <- metrics$active_unknown
  base$longest_confirmed_run <- metrics$longest_confirmed_run
  base$membership_changes <- metrics$membership_changes
  base$membership_note <- metrics$membership_note
  base
}

history_context <- function(df, text = "") {
  filtered <- apply_text_filter(df, text)
  if (is.null(filtered) || !nrow(filtered)) {
    return(list(ok = FALSE, message = "No rows are loaded for this dataset.",
                rows = tibble::tibble(), plot_ids = character(),
                table_ids = character(), download_ids = character()))
  }
  if (!"source_id" %in% names(filtered)) filtered$source_id <- NA_character_
  if (!"display_name" %in% names(filtered)) filtered$display_name <- filtered$item_id
  if (!"bundle_dir" %in% names(filtered)) filtered$bundle_dir <- NA_character_
  dirs <- as.character(filtered$bundle_dir)
  has_file <- !is.na(dirs) & nzchar(dirs)
  if (!any(has_file) && nrow(filtered) > 40L) {
    metrics <- tryCatch(reference_song_metrics(), error = function(e) tibble::tibble())
    ids <- as.character(filtered$item_id)
    if (is.null(metrics) || !nrow(metrics) || !any(ids %in% metrics$song_id)) {
      return(list(
        ok = TRUE,
        message = NULL,
        no_stored_history = TRUE,
        question = "What local symmetry histories are actually stored for these pieces?",
        guidance = paste(
          "There is no stored state history for this dataset.",
          "Choose a saved analysis to inspect stored histories.",
          "An older window trajectory, when present, is a different record and is not computed here."
        ),
        rows = tibble::tibble(),
        plot_ids = character(),
        table_ids = character(),
        download_ids = character(),
        interpret = TRUE
      ))
    }
    hit <- metrics[match(ids, metrics$song_id), , drop = FALSE]
    failed <- vapply(ids, function(id) {
      status <- reference_history_status(id)
      if (identical(status$kind, "failed")) paste0("not processed: ", status$reason) else NA_character_
    }, character(1))
    status <- ifelse(!is.na(failed), failed, ifelse(is.na(hit$song_id), "No history stored", "stored"))
    rows <- tibble::tibble(
      item_id = ids,
      display_name = as.character(filtered$display_name),
      source_id = as.character(filtered$source_id),
      history_status = status,
      n_windows = hit$n_windows,
      coverage = hit$coverage,
      coverage_note = hit$coverage_note,
      active_proportion = hit$active_proportion,
      active_known = hit$active_known,
      active_unknown = hit$active_unknown,
      longest_confirmed_run = hit$longest_confirmed_run,
      membership_changes = hit$membership_changes,
      membership_note = hit$membership_note
    )
    n_stored <- sum(rows$history_status == "stored")
    return(list(
      ok = TRUE,
      message = NULL,
      no_stored_history = FALSE,
      question = "What local symmetry histories are actually stored for these pieces?",
      guidance = paste(
        "Reference state and transition histories are stored for the processed MIDI hashes.",
        "Coverage is the share of windows with a recorded note count that contain at least one note.",
        "A missing count stays unknown. It is not treated as zero.",
        "A hash that could not be processed is labeled not processed, with the reason.",
        "windows.csv remains the older window product. These rows are the state and transition histories.",
        sprintf("%d pieces in this filter have a stored history. %d do not.", n_stored, nrow(rows) - n_stored)
      ),
      interpret = TRUE,
      rows = rows,
      plot_ids = ids,
      table_ids = ids,
      download_ids = ids
    ))
  }
  rows <- dplyr::bind_rows(lapply(seq_len(nrow(filtered)), function(i) {
    if (!isTRUE(has_file[[i]])) {
      skipped <- filtered[i, , drop = FALSE]
      skipped$bundle_dir <- NA_character_
      return(history_for_row(skipped))
    }
    history_for_row(filtered[i, , drop = FALSE])
  }))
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
      "These history counts are not beat or bar scores. An assumed tempo does not rewrite them.",
      sprintf("%d pieces in this filter have a stored history. %d do not, and the table says so.",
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
  sources <- unique(as.character(filtered$source_id))
  pair_rows <- lapply(sources, function(source_id) {
    block <- filtered[rows_where(!is.na(filtered$source_id) & as.character(filtered$source_id) == source_id), , drop = FALSE]
    methods <- unique(block$pair_method)
    if (nrow(block) < 2 || length(methods) < 2) {
      return(tibble::tibble(
        item_id = paste0("pair-", source_id),
        source_id = source_id,
        piece_a = paste(block$display_name, collapse = "; "),
        piece_b = NA_character_,
        method_a = paste(unique(block$pair_method), collapse = "; "),
        method_b = NA_character_,
        difference = NA_real_,
        pair_status = "No second transcription method is available for this recording.",
        item_id_a = paste(as.character(block$item_id), collapse = "; "),
        item_id_b = NA_character_,
        open_a = NA_character_,
        open_b = NA_character_
      ))
    }
    methods <- sort(methods)
    pairs <- list()
    for (i in seq_along(methods)) {
      for (j in seq_along(methods)) {
        if (j <= i) next
        a_rows <- block[rows_where(!is.na(block$pair_method) & block$pair_method == methods[[i]]), , drop = FALSE]
        b_rows <- block[rows_where(!is.na(block$pair_method) & block$pair_method == methods[[j]]), , drop = FALSE]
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
  rows <- dplyr::bind_rows(pair_rows)
  ids <- preset_ids(rows)
  diffs <- rows$difference[is.finite(rows$difference)]
  paired <- NULL
  if (length(diffs) >= 2) {
    paired_t <- stats::t.test(diffs)
    paired_w <- stats::wilcox.test(diffs, exact = FALSE)
    paired <- list(
      n = length(diffs),
      mean = mean(diffs),
      t_p = unname(paired_t$p.value),
      t_low = unname(paired_t$conf.int[[1]]),
      t_high = unname(paired_t$conf.int[[2]]),
      wilcox_p = unname(paired_w$p.value)
    )
  }
  list(
    ok = TRUE,
    message = NULL,
    question = "Where do different transcriptions of the same recording disagree?",
    guidance = paste(
      "A pair needs one source recording id and two different method labels, and exactly one item for each method.",
      "A recording with only one method is listed as unavailable. It is not given a zero difference.",
      "If a method has more than one item, the pair is ambiguous and requires a choice. The export keeps every compared item id. It does not pick the first row.",
      "The difference is the selected measurement, method B minus method A, for that recording. It does not line up window numbers.",
      if (is.null(paired)) {
        "This active dataset has no paired transcriptions with two finite scores, so no paired test is reported."
      } else {
        sprintf(
          "Paired summary on %d finite differences: mean %s, paired t interval [%s, %s], Wilcoxon p %s. This is disagreement, not a ground-truth error.",
          paired$n, fmt_num(paired$mean), fmt_num(paired$t_low), fmt_num(paired$t_high), fmt_num(paired$wilcox_p)
        )
      },
      "Eight windows are each version's own span. Disagreement is disagreement, not a ground-truth error.",
      "An assumed tempo is not a recovered tempo, and a file that changes tempo is not placed on one shared clock.",
      if (!is.null(qual$restriction)) qual$restriction else "A beat or bar score is withheld when any piece in this question uses an assumed default grid."
    ),
    interpret = qual$interpret,
    restriction = qual$restriction,
    rows = rows,
    plot_ids = ids,
    table_ids = ids,
    download_ids = ids,
    paired = paired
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
  finite <- rows[rows_where(!is.na(rows$pair_status) & rows$pair_status == "both recorded"), , drop = FALSE]
  qual <- timing_qualification(filtered, c(x, y))
  assoc <- if (isTRUE(qual$interpret)) {
    structural_association(tibble::tibble(x = finite$rel_x, y = finite$rel_y), "x", "y")
  } else {
    list(n = nrow(finite), pearson = NA_real_, spearman = NA_real_)
  }
  list(
    ok = TRUE,
    message = NULL,
    question = "Which structural measures vary together?",
    guidance = paste(
      "Pearson r and Spearman rho are supporting summaries of the pieces that have both values.",
      "They are not the headline, and they are not a discovery by themselves.",
      sprintf("%d pieces have both values. %d are missing at least one and stay in the table as unavailable.",
              nrow(finite), sum(rows$pair_status != "both recorded")),
      "Missing values are not imputed. The scatter, the summaries, and the export use this same filtered cohort.",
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

listening_context <- function(df, text = "") {
  filtered <- apply_text_filter(df, text)
  if (is.null(filtered) || !nrow(filtered)) {
    return(list(ok = FALSE, message = "No rows are loaded for this dataset.",
                rows = tibble::tibble(), plot_ids = character(),
                table_ids = character(), download_ids = character()))
  }
  rows <- filtered
  hot <- if ("song_hotttnesss" %in% names(rows)) safe_numeric_column(rows$song_hotttnesss, nrow(rows)) else rep(NA_real_, nrow(rows))
  plays <- if ("play_count" %in% names(rows)) safe_numeric_column(rows$play_count, nrow(rows)) else rep(NA_real_, nrow(rows))
  rows$hotttnesss_value <- hot
  rows$play_count_value <- plays
  rows$hotttnesss_status <- ifelse(is.finite(hot), "recorded", "unknown")
  rows$play_count_status <- ifelse(is.finite(plays), "recorded", "unknown")
  year <- if ("year" %in% names(rows)) safe_numeric_column(rows$year, nrow(rows)) else rep(NA_real_, nrow(rows))
  rows$year_status <- ifelse(is.finite(year) & year > 0, "recorded", "unknown")
  ids <- preset_ids(rows)
  list(
    ok = TRUE,
    message = NULL,
    question = "What do the historical listening proxies show, and what do they not mean?",
    guidance = paste(
      "song_hotttnesss and play count are historical proxies from the research extract.",
      "They are not individual preference, and a missing value is unknown rather than zero.",
      sprintf("%d pieces have a recorded hotttnesss. %d do not.", sum(is.finite(hot)), sum(!is.finite(hot))),
      sprintf("%d pieces have a recorded play count. %d do not.", sum(is.finite(plays)), sum(!is.finite(plays))),
      "Imported pieces are not joined to Million Song Dataset listening fields, so those values stay unknown.",
      "The reference extract has 2481 track rows and 2307 distinct MIDI hashes. Year values at or below zero are an unknown-year sentinel, not a year of release.",
      "Listening proxies are not beat or bar scores. An assumed tempo does not change them, and it does not turn them into preference."
    ),
    interpret = TRUE,
    rows = rows,
    plot_ids = ids,
    table_ids = ids,
    download_ids = ids,
    median_hotttnesss = if (any(is.finite(hot))) stats::median(hot[is.finite(hot)]) else NA_real_,
    median_play_count = if (any(is.finite(plays))) stats::median(plays[is.finite(plays)]) else NA_real_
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
  if (nrow(rows) > 40 && "coverage" %in% names(rows)) {
    drawn <- rows[is.finite(rows$coverage), , drop = FALSE]
    return(
      ggplot2::ggplot(drawn, ggplot2::aes(x = coverage)) +
        ggplot2::geom_histogram(bins = 20) +
        ggplot2::labs(
          title = sprintf("Coverage across %d stored histories. Pieces without a history stay in the table.", nrow(drawn)),
          x = "Coverage", y = "Pieces"
        ) +
        ggplot2::theme_minimal(base_size = 12)
    )
  }
  label <- if ("display_name" %in% names(rows)) as.character(rows$display_name) else as.character(rows$item_id)
  rows$piece <- label
  drawn <- rows[is.finite(rows$coverage), , drop = FALSE]
  missing <- sum(rows$history_status != "stored")
  plot <- ggplot2::ggplot(rows, ggplot2::aes(x = piece, y = coverage, color = history_status)) +
    ggplot2::labs(
      title = sprintf("Coverage where a state file recorded it. %d other pieces stay in the table and are not drawn as zero.", missing),
      x = NULL, y = "Coverage", color = "History"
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
      title = sprintf(
        "Scope: active filters. N = %d points. %d pieces are missing a value and stay in the table.",
        nrow(drawn), missing
      ),
      x = "X measurement", y = "Y measurement"
    ) +
    ggplot2::theme_minimal(base_size = 12)
  if (nrow(drawn)) plot <- plot + ggplot2::geom_point(data = drawn, alpha = 0.45)
  plot
}

listening_plot <- function(rows) {
  empty <- preset_plot_base(rows)
  if (!is.null(empty)) return(empty)
  drawn <- rows[is.finite(rows$hotttnesss_value), , drop = FALSE]
  missing <- sum(!is.finite(rows$hotttnesss_value))
  plot <- ggplot2::ggplot(rows, ggplot2::aes(x = hotttnesss_value)) +
    ggplot2::labs(
      title = sprintf("Recorded hotttnesss. %d unknown values stay in the table and are not drawn as zero.", missing),
      x = "song_hotttnesss", y = "Pieces"
    ) +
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
