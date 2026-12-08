# Midterm module helpers. Display only: these functions do not rescore,
# re-threshold, or rewrite Step 10 / Step 11 fields.
#
# Module 1 — Local Symmetry Explorer
#   "What mathematical structure is present here?"
# Module 2 — Symmetry Dynamics Explorer
#   "How does structure evolve through the song?"
# Module 3 — Across-Song Relationship Explorer
#   "What patterns and relationships appear across many songs?"
#
# transposition_k and inversion_axis are RAW-BEST parameters from
# source_transposition / source_inversion. They are the active supported
# parameter only when that raw source equals the Policy B activation source.

MODULE1_FIELD_GROUPS <- list(
  Window = c("window_index", "start_time", "end_time", "n_notes", "n_pitched"),
  Scores = c(
    "S_rotation", "S_reflection", "S_repetition", "S_transposition", "S_inversion"
  ),
  "Active state" = c(
    "occupy_actives", "transform_actives", "active_groups",
    "dominant_g", "n_active", "ambiguous", "competitor_g"
  ),
  "Occupy parameters" = c("rotation_offset", "reflection_axis"),
  "Continuation / raw measurement" = c(
    "source_transposition", "transposition_k", "transposition_confidence",
    "source_inversion", "inversion_axis", "inversion_confidence"
  ),
  "Policy B activation diagnostics" = c(
    "transposition_activation_source", "transposition_activation_fit",
    "inversion_activation_source", "inversion_activation_fit"
  ),
  Support = c(
    "rotation_support_eligible", "rotation_support_reason",
    "reflection_support_eligible", "reflection_support_reason",
    "repetition_support_eligible", "repetition_support_reason",
    "transposition_support_eligible", "transposition_support_reason",
    "inversion_support_eligible", "inversion_support_reason"
  )
)

INTEGER_DETAIL_FIELDS <- c(
  "window_index", "n_notes", "n_pitched", "n_active",
  "transposition_k", "inversion_axis", "rotation_offset", "reflection_axis"
)

EMPTY_GROUP_FIELDS <- c("occupy_actives", "transform_actives", "active_groups")

# Step 11 factorized columns. These are not legacy transition_type.
STEP11_OCCUPY_FIELDS <- c(
  "occupy_observed", "occupy_establishment_change", "occupy_membership_change",
  "occupy_prior_groups", "occupy_current_groups", "occupy_kept_groups",
  "occupy_lost_groups", "occupy_gained_groups",
  "occupy_rotation_score_delta", "occupy_reflection_score_delta"
)

STEP11_CONTINUATION_FIELDS <- c(
  "continuation_observed", "continuation_establishment_change", "continuation_membership_change",
  "continuation_prior_groups", "continuation_current_groups", "continuation_kept_groups",
  "continuation_lost_groups", "continuation_gained_groups",
  "continuation_repetition_score_delta", "continuation_transposition_score_delta",
  "continuation_inversion_score_delta"
)

STEP11_FIELDS <- c(STEP11_OCCUPY_FIELDS, STEP11_CONTINUATION_FIELDS)

# Legacy / compatibility diagnostics. Not redefined here.
LEGACY_TRANSITION_FIELDS <- c(
  "window_index", "transition_type", "from_g", "to_g",
  "prior_actives", "current_actives",
  "transposition_k", "inversion_axis", "periodicity_lag", "previous_window_error",
  "B_repetition", "B_transposition", "B_inversion", "B_max", "B_argmax",
  "recovery_time", "temporary_break", "material_recovered", "regime_change",
  "state_persistence", "break_duration"
)

MEMBERSHIP_CHANGE_LEVELS <- c(
  "none", "expanded", "contracted",
  "partial_reconfiguration", "total_reconfiguration",
  "initial", "unobserved"
)

MEMBERSHIP_CHANGE_COLORS <- c(
  none = "#d5d8dc",
  expanded = "#1e8449",
  contracted = "#c0392b",
  partial_reconfiguration = "#6c3483",
  total_reconfiguration = "#b9770e",
  initial = "#1b4f72",
  unobserved = "#85929e"
)

MEMBERSHIP_CHANGE_SHORT <- c(
  none = "none",
  expanded = "expanded",
  contracted = "contracted",
  partial_reconfiguration = "partial",
  total_reconfiguration = "total",
  initial = "initial",
  unobserved = "unobs."
)

ESTABLISHMENT_SHORT <- c(
  unestablished = "unest.",
  newly_established = "new",
  remains_established = "remains",
  lost = "lost",
  initial = "initial",
  unobserved = "unobs."
)

# Ids, paths, popularity, and other non-structural metadata. Not offered as
# Module 3 X/Y structural selectors.
STRUCTURAL_EXCLUDE <- c(
  "song_id", "midi_path", "midi_rel", "midi_md5", "msd_track_id", "msd_song_id",
  "subset", "artist", "title", "year", "release", "genre", "genre_source", "genre_extra",
  "song_hotttnesss", "artist_hotttnesss", "artist_familiarity",
  "play_count", "n_listeners", "log_play_count", "match_score"
)

# Known algebraic identities. Complements are 1 minus the paired score.
# Equal pairs are the same aggregate stored under two names. Verified on
# analysis/features/songs.csv; feature_correlations.csv flags the pairs it has.
algebraic_identity_catalog <- function() {
  tibble::tribble(
    ~a, ~b, ~formula,
    "rhythmic_symmetry_breaking", "overall_rhythmic_symmetry",
    "rhythmic_symmetry_breaking = 1 - overall_rhythmic_symmetry",
    "pitch_symmetry_breaking", "overall_pitch_symmetry",
    "pitch_symmetry_breaking = 1 - overall_pitch_symmetry",
    "R_b", "R_s",
    "R_b = 1 - R_s",
    "P_b", "P_s",
    "P_b = 1 - P_s",
    "R_s", "overall_rhythmic_symmetry",
    "R_s = overall_rhythmic_symmetry",
    "P_s", "overall_pitch_symmetry",
    "P_s = overall_pitch_symmetry",
    "R_b", "rhythmic_symmetry_breaking",
    "R_b = rhythmic_symmetry_breaking",
    "P_b", "pitch_symmetry_breaking",
    "P_b = pitch_symmetry_breaking",
    "R_s", "rhythmic_symmetry_breaking",
    "rhythmic_symmetry_breaking = 1 - R_s",
    "P_s", "pitch_symmetry_breaking",
    "pitch_symmetry_breaking = 1 - P_s",
    "R_b", "overall_rhythmic_symmetry",
    "R_b = 1 - overall_rhythmic_symmetry",
    "P_b", "overall_pitch_symmetry",
    "P_b = 1 - overall_pitch_symmetry"
  )
}

RAW_SCORE_GLOSSARY <- paste(
  "Raw score = strongest numerical measurement route.",
  "Support = whether enough evidence exists.",
  "Activation source = strongest supported route."
)

first_window_index <- function(indexes) {
  indexes <- sort(unique(suppressWarnings(as.integer(indexes))))
  indexes <- indexes[!is.na(indexes)]
  if (length(indexes) == 0) return(NA_integer_)
  indexes[[1]]
}

window_choice_values <- function(indexes) {
  indexes <- sort(unique(suppressWarnings(as.integer(indexes))))
  indexes <- indexes[!is.na(indexes)]
  as.character(indexes)
}

normalize_source_label <- function(x) {
  if (length(x) == 0 || is.null(x) || all(is.na(x))) return("none")
  s <- tolower(trimws(as.character(x[[1]])))
  if (!nzchar(s) || s %in% c("na", "nan", "null")) return("none")
  s
}

raw_best_reading <- function(parameter, raw_source, activation_source,
                             raw_present, activation_present) {
  parameter_label <- if (identical(parameter, "transposition_k")) {
    "transposition_k is the RAW-BEST parameter from source_transposition"
  } else {
    "inversion_axis is the RAW-BEST parameter from source_inversion"
  }
  if (!isTRUE(raw_present) || !isTRUE(activation_present)) {
    return(paste0(
      parameter_label,
      ". A source column is missing, so this value is not labeled as the active supported parameter."
    ))
  }
  raw <- normalize_source_label(raw_source)
  act <- normalize_source_label(activation_source)
  if (identical(raw, act) && !identical(raw, "none")) {
    paste0(
      parameter_label,
      ". Raw source equals activation source (", raw,
      "), so this value is the active supported parameter."
    )
  } else if (identical(raw, act)) {
    paste0(
      parameter_label,
      ". Raw source and activation source are both none, so this value is not the active supported parameter."
    )
  } else {
    paste0(
      parameter_label,
      ". Raw source is ", raw, " and activation source is ", act,
      ", so this value is not the active supported parameter."
    )
  }
}

format_detail_value <- function(name, value) {
  if (length(value) == 0 || is.null(value)) return("—")
  value <- value[[1]]
  if (length(value) == 0 || is.null(value)) return("—")
  if (is.logical(value)) {
    if (is.na(value)) {
      if (name %in% EMPTY_GROUP_FIELDS) return("(empty)")
      return("—")
    }
    return(if (isTRUE(value)) "TRUE" else "FALSE")
  }
  if (is.numeric(value)) {
    if (is.na(value) || !is.finite(value)) return("—")
    if (name %in% INTEGER_DETAIL_FIELDS && abs(value - round(value)) < 1e-8) {
      return(as.character(as.integer(round(value))))
    }
    return(fmt_num(value))
  }
  s <- trimws(as.character(value))
  if (length(s) == 0 || is.na(s) || !nzchar(s) || s %in% c("NA", "NaN")) {
    if (name %in% EMPTY_GROUP_FIELDS) return("(empty)")
    return("—")
  }
  s
}

detail_reading <- function(field, row) {
  nms <- names(row)
  if (identical(field, "transposition_k")) {
    return(raw_best_reading(
      "transposition_k",
      if ("source_transposition" %in% nms) row$source_transposition else NA,
      if ("transposition_activation_source" %in% nms) row$transposition_activation_source else NA,
      "source_transposition" %in% nms,
      "transposition_activation_source" %in% nms
    ))
  }
  if (identical(field, "inversion_axis")) {
    return(raw_best_reading(
      "inversion_axis",
      if ("source_inversion" %in% nms) row$source_inversion else NA,
      if ("inversion_activation_source" %in% nms) row$inversion_activation_source else NA,
      "source_inversion" %in% nms,
      "inversion_activation_source" %in% nms
    ))
  }
  if (field %in% c("source_transposition", "source_inversion")) {
    return("Raw source = strongest numerical measurement route.")
  }
  if (field %in% c("transposition_activation_source", "inversion_activation_source")) {
    return("Activation source = strongest supported route. Stored k and axis stay on the raw-best route.")
  }
  if (grepl("_support_eligible$", field)) {
    return("Support = whether enough evidence exists for this symmetry.")
  }
  if (field %in% c("occupy_actives", "transform_actives")) {
    return("Current membership: the active set in this window.")
  }
  ""
}

module1_window_detail <- function(df) {
  empty <- tibble::tibble(
    group = character(),
    field = character(),
    value = character(),
    reading = character()
  )
  if (is.null(df) || nrow(df) == 0) return(empty)
  pieces <- lapply(seq_len(nrow(df)), function(i) {
    row <- df[i, , drop = FALSE]
    nms <- names(row)
    blocks <- lapply(names(MODULE1_FIELD_GROUPS), function(group) {
      fields <- intersect(MODULE1_FIELD_GROUPS[[group]], nms)
      if (length(fields) == 0) return(NULL)
      tibble::tibble(
        group = rep(group, length(fields)),
        field = unname(fields),
        value = unname(vapply(fields, function(f) format_detail_value(f, row[[f]]), character(1))),
        reading = unname(vapply(fields, function(f) detail_reading(f, row), character(1)))
      )
    })
    dplyr::bind_rows(blocks)
  })
  dplyr::bind_rows(pieces)
}

col_or_na <- function(df, name) {
  if (is.null(df) || !name %in% names(df)) return(rep(NA_character_, nrow(df)))
  as.character(df[[name]])
}

blank_group <- function(x) {
  x <- as.character(x)
  x[is.na(x) | !nzchar(trimws(x))] <- "(empty)"
  x
}

short_label <- function(x, map) {
  x <- as.character(x)
  out <- unname(map[x])
  missing <- is.na(out) | !nzchar(out)
  raw <- x
  raw[is.na(raw) | !nzchar(raw)] <- "—"
  out[missing] <- raw[missing]
  out
}

step11_strip_data <- function(transitions, states = NULL, selected_window = NA_integer_) {
  if (is.null(transitions) || nrow(transitions) == 0) {
    return(tibble::tibble())
  }
  key <- paste(col_or_na(transitions, "song_id"), col_or_na(transitions, "window_index"), sep = "\r")
  occ_act <- rep(NA_character_, nrow(transitions))
  tr_act <- rep(NA_character_, nrow(transitions))
  if (!is.null(states) && nrow(states) > 0 &&
      all(c("song_id", "window_index") %in% names(states))) {
    sk <- paste(states$song_id, states$window_index, sep = "\r")
    idx <- match(key, sk)
    if ("occupy_actives" %in% names(states)) occ_act <- as.character(states$occupy_actives[idx])
    if ("transform_actives" %in% names(states)) tr_act <- as.character(states$transform_actives[idx])
  }
  # Empty occupy_actives / transform_actives are real current-membership values
  # (readr stores a blank cell as NA). Fall back to the transition group lists
  # only when the state row did not join.
  unmatched <- is.na(match(key, if (!is.null(states) && nrow(states) > 0 &&
    all(c("song_id", "window_index") %in% names(states))) {
    paste(states$song_id, states$window_index, sep = "\r")
  } else {
    character()
  }))
  if ("occupy_current_groups" %in% names(transitions)) {
    occ_act[unmatched] <- as.character(transitions$occupy_current_groups[unmatched])
  }
  if ("continuation_current_groups" %in% names(transitions)) {
    tr_act[unmatched] <- as.character(transitions$continuation_current_groups[unmatched])
  }

  one_block <- function(block, membership_field, current, establishment, change, kept, lost, gained, deltas) {
    establishment <- col_or_na(transitions, establishment)
    change <- col_or_na(transitions, change)
    tibble::tibble(
      window_index = suppressWarnings(as.integer(transitions$window_index)),
      block = block,
      current_membership_field = membership_field,
      current_membership = blank_group(current),
      establishment = ifelse(is.na(establishment) | !nzchar(establishment), "—", establishment),
      membership_change = ifelse(is.na(change) | !nzchar(change), "—", change),
      kept_groups = blank_group(col_or_na(transitions, kept)),
      lost_groups = blank_group(col_or_na(transitions, lost)),
      gained_groups = blank_group(col_or_na(transitions, gained)),
      score_deltas = deltas
    )
  }

  delta_text <- function(cols) {
    present <- intersect(cols, names(transitions))
    if (length(present) == 0) return(rep("", nrow(transitions)))
    apply(transitions[, present, drop = FALSE], 1, function(row) {
      bits <- vapply(present, function(nm) {
        paste0(nm, "=", fmt_num(suppressWarnings(as.numeric(row[[nm]]))))
      }, character(1))
      paste(bits, collapse = "; ")
    })
  }

  occupy <- one_block(
    "Occupy", "occupy_actives", occ_act,
    "occupy_establishment_change", "occupy_membership_change",
    "occupy_kept_groups", "occupy_lost_groups", "occupy_gained_groups",
    delta_text(c("occupy_rotation_score_delta", "occupy_reflection_score_delta"))
  )
  continuation <- one_block(
    "Continuation", "transform_actives", tr_act,
    "continuation_establishment_change", "continuation_membership_change",
    "continuation_kept_groups", "continuation_lost_groups", "continuation_gained_groups",
    delta_text(c(
      "continuation_repetition_score_delta",
      "continuation_transposition_score_delta",
      "continuation_inversion_score_delta"
    ))
  )
  out <- dplyr::bind_rows(occupy, continuation)
  sel <- suppressWarnings(as.integer(selected_window))
  out$selected <- length(sel) == 1 && !is.na(sel) & out$window_index == sel
  out$cell_label <- paste(
    short_label(out$establishment, ESTABLISHMENT_SHORT),
    short_label(out$membership_change, MEMBERSHIP_CHANGE_SHORT),
    sep = "\n"
  )
  out$label_color <- ifelse(
    out$membership_change %in% c("none", "unobserved", "—"),
    "#1b2a4a",
    "white"
  )
  out$hover <- paste0(
    out$block, " · window ", out$window_index,
    "\nCURRENT MEMBERSHIP (", out$current_membership_field, "): ", out$current_membership,
    "\nMEMBERSHIP CHANGE: ", out$membership_change,
    "\nestablishment: ", out$establishment,
    "\nkept: ", out$kept_groups, "  lost: ", out$lost_groups, "  gained: ", out$gained_groups,
    if (any(nzchar(out$score_deltas))) paste0("\n", out$score_deltas) else ""
  )
  out
}

# Static ggplot. ggplotly turns these tiles into scatter polygons that do not
# paint in the browser, so the strip stays a picture and the table carries the fields.
step11_strip_plot <- function(strip) {
  if (is.null(strip) || nrow(strip) == 0 || !"membership_change" %in% names(strip)) {
    return(
      ggplot2::ggplot() +
        ggplot2::theme_void() +
        ggplot2::labs(title = "No Step 11 rows")
    )
  }
  strip$block <- factor(strip$block, levels = c("Continuation", "Occupy"))
  changes <- unique(as.character(strip$membership_change))
  cols <- MEMBERSHIP_CHANGE_COLORS[names(MEMBERSHIP_CHANGE_COLORS) %in% changes]
  extra <- setdiff(changes, names(cols))
  if (length(extra)) {
    cols <- c(cols, stats::setNames(rep("#5d6d7e", length(extra)), extra))
  }
  p <- ggplot2::ggplot(strip, ggplot2::aes(
    x = window_index, y = block, fill = membership_change
  )) +
    ggplot2::geom_tile(color = "white", linewidth = 0.4, width = 0.94, height = 0.82) +
    ggplot2::geom_text(
      ggplot2::aes(label = cell_label, color = label_color),
      size = 2.6, lineheight = 0.95, show.legend = FALSE
    ) +
    ggplot2::scale_color_identity() +
    ggplot2::scale_fill_manual(values = cols, name = "Membership change") +
    ggplot2::scale_x_continuous(breaks = sort(unique(strip$window_index))) +
    ggplot2::labs(x = "window", y = NULL) +
    ggplot2::theme_minimal(base_size = 12) +
    ggplot2::theme(panel.grid = ggplot2::element_blank())
  sel <- strip$window_index[isTRUE(strip$selected) | strip$selected %in% TRUE]
  sel <- sel[!is.na(sel)]
  if (length(sel) >= 1) {
    p <- p + ggplot2::geom_vline(
      xintercept = sel[[1]],
      color = "#922b21",
      linetype = "dotted",
      linewidth = 0.7
    )
  }
  p
}

step11_table_frame <- function(transitions, states = NULL) {
  if (is.null(transitions) || nrow(transitions) == 0) {
    return(tibble::tibble())
  }
  keep <- intersect(c("window_index", STEP11_FIELDS), names(transitions))
  out <- transitions[, keep, drop = FALSE]
  if ("window_index" %in% names(out)) {
    out$window_index <- suppressWarnings(as.integer(out$window_index))
  }
  if (!is.null(states) && nrow(states) > 0 &&
      all(c("song_id", "window_index") %in% names(transitions)) &&
      all(c("song_id", "window_index") %in% names(states))) {
    key <- paste(transitions$song_id, transitions$window_index, sep = "\r")
    sk <- paste(states$song_id, states$window_index, sep = "\r")
    idx <- match(key, sk)
    if ("occupy_actives" %in% names(states)) {
      out$occupy_actives <- states$occupy_actives[idx]
    }
    if ("transform_actives" %in% names(states)) {
      out$transform_actives <- states$transform_actives[idx]
    }
  }
  ordered <- c(
    "window_index",
    "occupy_actives",
    intersect(STEP11_OCCUPY_FIELDS, names(out)),
    "transform_actives",
    intersect(STEP11_CONTINUATION_FIELDS, names(out))
  )
  ordered <- intersect(unique(ordered), names(out))
  out[, ordered, drop = FALSE]
}

legacy_transition_table <- function(transitions) {
  if (is.null(transitions) || nrow(transitions) == 0) return(tibble::tibble())
  keep <- intersect(LEGACY_TRANSITION_FIELDS, names(transitions))
  out <- transitions[, keep, drop = FALSE]
  if ("window_index" %in% names(out)) {
    out$window_index <- suppressWarnings(as.integer(out$window_index))
  }
  out
}

# Numeric columns become text so DT's column filter stays a text box.
# The installed DT build calls noUiSlider for integer filters, and that
# plugin does not attach, which aborts later output updates on the page.
as_text_columns <- function(df) {
  if (is.null(df) || !is.data.frame(df) || ncol(df) == 0) return(df)
  df[] <- lapply(df, function(col) {
    if (is.numeric(col)) {
      ifelse(
        is.na(col),
        "",
        ifelse(
          abs(col - round(col)) < 1e-8,
          as.character(round(col)),
          formatC(col, format = "f", digits = 3)
        )
      )
    } else {
      ifelse(is.na(col), "", as.character(col))
    }
  })
  df
}

highlight_window_dt <- function(dt, window) {
  w <- suppressWarnings(as.integer(window))
  if (length(w) != 1 || is.na(w)) return(dt)
  dt %>%
    DT::formatStyle(
      "window_index",
      target = "row",
      backgroundColor = DT::styleEqual(as.character(w), "#fdebd0")
    )
}

mark_selected_window <- function(gp, window) {
  w <- suppressWarnings(as.numeric(window))
  if (length(w) != 1 || is.na(w)) return(gp)
  # plotly::layout() does not write shapes onto the built figure. It queues
  # them for modifyList during plotly_build. ggplotly already stored an
  # unnamed full-paper rectangle in layout$shapes, and modifyList updates
  # only named elements, so an unnamed line is discarded. Annotations are
  # concatenated on their own and do survive that build. Append the dotted
  # line after the build, as another unnamed shape. A later plotly_build
  # keeps that shape and does not duplicate traces that are already evaluated.
  gp <- gp %>% plotly::layout(
    annotations = list(list(
      x = w,
      y = 1,
      xref = "x",
      yref = "paper",
      yanchor = "bottom",
      text = paste0("window ", as.integer(w)),
      showarrow = FALSE,
      xanchor = "center",
      font = list(size = 11, color = "#922b21")
    ))
  )
  gp <- plotly::plotly_build(gp)
  shape <- list(
    type = "line",
    xref = "x",
    yref = "paper",
    x0 = w,
    x1 = w,
    y0 = 0,
    y1 = 1,
    line = list(color = "#922b21", width = 2, dash = "dot")
  )
  existing <- gp$x$layout$shapes
  if (is.null(existing)) existing <- list()
  gp$x$layout$shapes <- c(existing, list(shape))
  gp
}

# Long form of the five plotted S_t series. Rows are ordered by window so a
# line group connects consecutive windows rather than data-frame order.
state_score_long <- function(st) {
  keep <- intersect(c(OCCUPY_KEYS, CONTINUATION_KEYS), names(st))
  if (is.null(st) || length(keep) == 0) {
    return(tibble::tibble(
      window_index = integer(),
      component = character(),
      score = numeric(),
      split = character()
    ))
  }
  st %>%
    dplyr::arrange(suppressWarnings(as.integer(.data$window_index))) %>%
    dplyr::select("window_index", dplyr::all_of(keep)) %>%
    tidyr::pivot_longer(dplyr::all_of(keep), names_to = "component", values_to = "score") %>%
    dplyr::mutate(
      split = ifelse(
        .data$component %in% OCCUPY_KEYS,
        "Occupy (within-window)",
        "Continuation vs W_(t-1)"
      ),
      score = as.numeric(.data$score)
    ) %>%
    dplyr::mutate(
      score = ifelse(
        .data$component %in% CONTINUATION_KEYS &
          suppressWarnings(as.integer(.data$window_index)) == 0L,
        NA_real_,
        .data$score
      )
    )
}

# Module 1 S_t chart. `group = component` is required: the tooltip string is a
# discrete aesthetic, and ggplot2 otherwise groups a line by every discrete
# aesthetic. Windows that share a formatted score are then joined to each
# other, including across a window whose score is different.
state_score_plotly <- function(st, selected_window = NA_integer_) {
  long <- state_score_long(st)
  if (nrow(long) == 0) return(NULL)
  p <- ggplot2::ggplot(
    long,
    ggplot2::aes(
      x = .data$window_index,
      y = .data$score,
      color = .data$component,
      linetype = .data$split,
      group = .data$component,
      text = paste0(.data$component, ": ", fmt_num(.data$score))
    )
  ) +
    ggplot2::geom_line(linewidth = 0.9) +
    ggplot2::geom_point(size = 2) +
    ggplot2::scale_color_manual(values = c(
      S_rotation = "#1b4f72", S_reflection = "#5dade2",
      S_repetition = "#0e7c66", S_transposition = "#c0392b", S_inversion = "#6c3483"
    )) +
    ggplot2::scale_linetype_manual(values = c(
      "Occupy (within-window)" = "solid",
      "Continuation vs W_(t-1)" = "dashed"
    )) +
    ggplot2::scale_y_continuous(limits = c(0, 1.05), breaks = seq(0, 1, 0.25)) +
    ggplot2::labs(
      x = "window", y = "S_t", color = "component", linetype = "split",
      caption = "Window 0 has no continuation score. Continuation is unobserved there and is not plotted as zero."
    ) +
    ggplot2::theme_minimal(base_size = 13) +
    ggplot2::theme(panel.grid.minor = ggplot2::element_blank())
  w <- suppressWarnings(as.integer(selected_window))
  if (length(w) == 1 && !is.na(w)) {
    ring <- long[as.integer(long$window_index) == w, , drop = FALSE]
    if (nrow(ring) > 0) {
      p <- p + ggplot2::geom_point(
        data = ring,
        ggplot2::aes(x = .data$window_index, y = .data$score),
        inherit.aes = FALSE,
        shape = 21,
        size = 4.2,
        stroke = 1.05,
        fill = NA,
        color = "#922b21"
      )
    }
  }
  mark_selected_window(
    plotly::ggplotly(p, tooltip = "text") %>% plotly::layout(margin = list(t = 36)),
    if (length(w) == 1) w else NA_integer_
  )
}

corpus_unit_note <- function(df) {
  if (is.null(df) || !is.data.frame(df) || nrow(df) == 0) return("")
  n <- nrow(df)
  parts <- c(sprintf(
    "Each point is one matched-track row (%s rows loaded), not one local window and not a supported-state history.",
    n
  ))
  if ("midi_md5" %in% names(df)) {
    hashes <- trimws(as.character(df$midi_md5))
    hashes <- hashes[!is.na(hashes) & nzchar(hashes)]
    n_hash <- length(unique(hashes))
    if (n_hash > 0) {
      parts <- c(parts, sprintf(
        "Those rows contain %s distinct MIDI hashes, so repeated files are separate points.",
        n_hash
      ))
    }
  }
  if ("year" %in% names(df)) {
    year <- suppressWarnings(as.numeric(df$year))
    n_nonpos <- sum(is.finite(year) & year <= 0)
    if (n_nonpos > 0) {
      parts <- c(parts, sprintf(
        "%s rows have year <= 0. That stored 0 marks an unknown release year, not calendar year 0.",
        n_nonpos
      ))
    }
  }
  parts <- c(
    parts,
    "Listening counts and popularity proxies are not plotted here, and they are not individual preference."
  )
  paste(parts, collapse = " ")
}

structural_song_frame <- function(analysis) {
  songs <- analysis$songs
  if (!is.null(songs) && nrow(songs) > 0) return(songs)
  analysis$joined
}

structural_source_label <- function(analysis) {
  songs <- analysis$songs
  if (!is.null(songs) && nrow(songs) > 0) {
    path <- attr(songs, "source_path")
    if (!is.null(path) && nzchar(path)) return(path)
    return("analysis/features/songs.csv")
  }
  "analysis/popularity/joined.csv"
}

structural_numeric_columns <- function(df) {
  if (is.null(df) || ncol(df) == 0) return(character())
  keep <- character()
  for (col in names(df)) {
    if (col %in% STRUCTURAL_EXCLUDE) next
    v <- df[[col]]
    if (is.character(v) || is.factor(v)) {
      nonempty <- !(is.na(v) | !nzchar(trimws(as.character(v))))
      if (!any(nonempty)) next
      num <- suppressWarnings(as.numeric(as.character(v)))
      if (any(nonempty & !is.finite(num))) next
      vals <- num[is.finite(num)]
    } else if (is.numeric(v) || is.integer(v)) {
      vals <- v[is.finite(v)]
    } else {
      next
    }
    if (length(unique(vals)) >= 2) keep <- c(keep, col)
  }
  keep
}

structural_choice_labels <- function(keys) {
  stats::setNames(keys, keys)
}

structural_points <- function(df, x, y) {
  empty <- tibble::tibble(x = numeric(), y = numeric())
  if (is.null(df) || !all(c(x, y) %in% names(df))) return(empty)
  out <- tibble::tibble(
    x = suppressWarnings(as.numeric(df[[x]])),
    y = suppressWarnings(as.numeric(df[[y]]))
  )
  for (nm in c("song_id", "msd_track_id", "artist", "title")) {
    if (nm %in% names(df)) out[[nm]] <- as.character(df[[nm]])
  }
  dplyr::filter(out, is.finite(.data$x), is.finite(.data$y))
}

structural_association <- function(df, x, y) {
  pts <- structural_points(df, x, y)
  n <- nrow(pts)
  if (n < 3) {
    return(list(n = n, pearson = NA_real_, spearman = NA_real_))
  }
  list(
    n = n,
    pearson = suppressWarnings(stats::cor(pts$x, pts$y, method = "pearson")),
    spearman = suppressWarnings(stats::cor(pts$x, pts$y, method = "spearman"))
  )
}

explicit_identity_formula <- function(x, y) {
  cat <- algebraic_identity_catalog()
  hit <- (cat$a == x & cat$b == y) | (cat$a == y & cat$b == x)
  if (!any(hit)) return(NULL)
  cat$formula[which(hit)[1]]
}

pair_flagged_identity <- function(x, y, feature_correlations) {
  cors <- feature_correlations
  if (is.null(cors) || nrow(cors) == 0) return(FALSE)
  if (!all(c("a", "b", "algebraic_identity") %in% names(cors))) return(FALSE)
  flag <- as_flag(cors$algebraic_identity)
  a <- as.character(cors$a)
  b <- as.character(cors$b)
  hit <- (a == x & b == y) | (a == y & b == x)
  any(hit & flag, na.rm = TRUE)
}

algebraic_identity_note <- function(x, y, feature_correlations = NULL) {
  if (length(x) != 1 || length(y) != 1 || is.null(x) || is.null(y)) return(NULL)
  if (is.na(x) || is.na(y) || !nzchar(x) || !nzchar(y)) return(NULL)
  flagged <- pair_flagged_identity(x, y, feature_correlations)
  formula <- explicit_identity_formula(x, y)
  same <- identical(x, y)
  if (same) formula <- sprintf("%s is the same variable on both axes.", x)
  if (is.null(formula) && !flagged) return(NULL)
  if (is.null(formula)) {
    formula <- "feature_correlations.csv marks this pair as an algebraic identity."
  }
  via <- character()
  if (same || !is.null(explicit_identity_formula(x, y))) {
    via <- c(via, "Explicit identity list.")
  }
  if (flagged) via <- c(via, "algebraic_identity is true in feature_correlations.csv.")
  list(formula = formula, via = paste(via, collapse = " "))
}

identity_warning_ui <- function(note) {
  if (is.null(note)) return(NULL)
  div(
    id = "algebraic-identity-warning",
    class = "identity-warning",
    role = "alert",
    p(
      strong("Algebraic identity, not a discovery."),
      " ",
      note$formula,
      " This pair restates one measurement. It is not a relationship found across songs."
    ),
    if (!is.null(note$via) && nzchar(note$via)) {
      p(class = "mb-0 text-muted", note$via)
    }
  )
}
