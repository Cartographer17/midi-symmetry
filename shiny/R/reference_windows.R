LEGACY_TRAJECTORY_METRICS <- c(
  rhythm_symmetry = "Rhythm symmetry",
  pitch_symmetry = "Pitch symmetry",
  contextual_breaking = "Contextual breaking (baseline)"
)

reference_window_keys <- function(rows) {
  if (!all(c("song_id", "midi_md5") %in% names(rows))) {
    return(rep(NA_character_, NROW(rows)))
  }
  keys <- rep(NA_character_, nrow(rows))
  known <- !is.na(rows$song_id) & nzchar(rows$song_id) &
    !is.na(rows$midi_md5) & nzchar(rows$midi_md5)
  keys[known] <- paste(rows$song_id[known], rows$midi_md5[known], sep = ":")
  keys
}

reference_window_counts <- function(windows, songs) {
  counts <- table(reference_window_keys(windows))
  as.integer(counts[reference_window_keys(songs)])
}

reference_window_rows <- function(windows, song) {
  key <- reference_window_keys(song)
  if (!NROW(windows) || length(key) != 1L || is.na(key)) return(tibble())
  fields <- c("window_index", "start_time", "end_time", "n_notes", names(LEGACY_TRAJECTORY_METRICS))
  matched <- windows[which(reference_window_keys(windows) == key), intersect(fields, names(windows)), drop = FALSE]
  arrange(matched, window_index)
}
