# Older stored window trajectories from the reference feature table.
# These are not symmetry_states / symmetry_transitions histories.
# Times are quarter-note beats (ticks / ticks_per_beat), not seconds.

trajectory_song_ids <- function(windows) {
  if (is.null(windows) || !nrow(windows) || !"song_id" %in% names(windows)) return(character())
  unique(as.character(windows$song_id))
}

trajectory_for_song <- function(windows, song_id) {
  if (is.null(windows) || !nrow(windows) || length(song_id) != 1 || is.na(song_id) || !nzchar(song_id)) {
    return(windows[0, , drop = FALSE])
  }
  rows <- windows[as.character(windows$song_id) == song_id, , drop = FALSE]
  if (!nrow(rows)) return(rows)
  if ("window_index" %in% names(rows)) {
    rows <- rows[order(suppressWarnings(as.integer(rows$window_index))), , drop = FALSE]
  }
  rows
}

trajectory_flags <- function(rows) {
  if (is.null(rows) || !nrow(rows)) return(rows)
  notes <- if ("n_notes" %in% names(rows)) suppressWarnings(as.numeric(rows$n_notes)) else rep(NA_real_, nrow(rows))
  sym_cols <- intersect(
    c("rhythm_symmetry", "pitch_symmetry", "rhythm_breaking", "pitch_breaking"),
    names(rows)
  )
  has_symmetry <- rep(FALSE, nrow(rows))
  if (length(sym_cols)) {
    for (col in sym_cols) {
      vals <- suppressWarnings(as.numeric(rows[[col]]))
      has_symmetry <- has_symmetry | is.finite(vals)
    }
  }
  missing_onsets <- !is.finite(notes) | notes <= 0
  rows$onset_note <- ifelse(
    missing_onsets & has_symmetry,
    "Symmetry reading without supporting note onsets.",
    ifelse(missing_onsets, "No note onsets in this window.", "Note onsets recorded.")
  )
  rows
}

trajectory_plot <- function(rows) {
  if (is.null(rows) || !nrow(rows)) {
    return(ggplot2::ggplot() + ggplot2::labs(title = "No stored window trajectory.") + ggplot2::theme_void())
  }
  rows <- trajectory_flags(rows)
  start <- if ("start_time" %in% names(rows)) suppressWarnings(as.numeric(rows$start_time)) else seq_len(nrow(rows)) - 1
  end <- if ("end_time" %in% names(rows)) suppressWarnings(as.numeric(rows$end_time)) else start + 1
  notes <- if ("n_notes" %in% names(rows)) suppressWarnings(as.numeric(rows$n_notes)) else rep(NA_real_, nrow(rows))
  plot_rows <- tibble::tibble(
    start = start,
    end = end,
    notes = notes,
    flag = rows$onset_note
  )
  ggplot2::ggplot(plot_rows, ggplot2::aes(xmin = start, xmax = end, ymin = 0, ymax = ifelse(is.finite(notes), notes, 0), fill = flag)) +
    ggplot2::geom_rect(color = NA, alpha = 0.85) +
    ggplot2::labs(
      title = "Older stored window trajectory",
      x = "Quarter-note beats",
      y = "Notes in the window",
      fill = NULL
    ) +
    ggplot2::theme_minimal(base_size = 13)
}
