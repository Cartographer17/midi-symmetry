# Four research sources for the reference extract.
# Demonstration collections are not part of this extract.

is_reference_corpus <- function(df) {
  !is.null(df) && nrow(df) > 0 && "result_origin" %in% names(df) &&
    all(df$result_origin == "reference", na.rm = TRUE)
}

finite_column_count <- function(x) {
  vals <- safe_numeric_column(x, length(x))
  sum(is.finite(vals))
}

source_inventory <- function(df) {
  n <- if (is.null(df)) 0L else nrow(df)
  midi <- if (!is.null(df) && "midi_md5" %in% names(df)) {
    hashes <- as.character(df$midi_md5)
    hashes <- hashes[!is.na(hashes) & nzchar(hashes)]
    length(unique(hashes))
  } else {
    NA_integer_
  }
  genre_n <- if (!is.null(df) && "genre" %in% names(df)) {
    g <- as.character(df$genre)
    sum(!is.na(g) & nzchar(g))
  } else {
    0L
  }
  hot_n <- if (!is.null(df) && "song_hotttnesss" %in% names(df)) finite_column_count(df$song_hotttnesss) else 0L
  year_n <- if (!is.null(df) && "year" %in% names(df)) {
    vals <- safe_numeric_column(df$year, nrow(df))
    sum(is.finite(vals) & vals > 0)
  } else {
    0L
  }
  play_n <- if (!is.null(df) && "play_count" %in% names(df)) finite_column_count(df$play_count) else 0L
  listen_n <- if (!is.null(df) && "n_listeners" %in% names(df)) finite_column_count(df$n_listeners) else 0L
  list(
    n_tracks = as.integer(n),
    n_midi = as.integer(midi),
    n_genre = as.integer(genre_n),
    n_hotttnesss = as.integer(hot_n),
    n_year = as.integer(year_n),
    n_play = as.integer(play_n),
    n_listeners = as.integer(listen_n),
    n_taste = as.integer(max(play_n, listen_n))
  )
}

SOURCE_NOT_AVAILABLE <- "not available for this dataset"

cohort_scope_text <- function(df) {
  n <- if (is.null(df) || !is.data.frame(df)) 0L else nrow(df)
  hashes <- NA_integer_
  if (!is.null(df) && is.data.frame(df) && nrow(df) > 0 && "midi_md5" %in% names(df)) {
    vals <- as.character(df$midi_md5)
    vals <- vals[!is.na(vals) & nzchar(vals)]
    hashes <- length(unique(vals))
  }
  hash_bit <- if (is.na(hashes)) "" else sprintf(" (%d distinct MIDI hashes)", hashes)
  sprintf("Scope: active filters. N = %d track assignments%s.", n, hash_bit)
}

# which() drops NA, so a missing comparison cannot insert an all-NA row.
rows_where <- function(keep) {
  if (is.null(keep) || !length(keep)) return(integer())
  which(keep)
}

apply_source_filters <- function(df, genre = "", has_listening = FALSE, has_hotttnesss = FALSE,
                                 year_min = NULL, year_max = NULL) {
  if (is.null(df) || !nrow(df)) return(df)
  if (is_reference_corpus(df)) {
    genre <- as.character(genre %||% "")
    if (length(genre) == 1 && nzchar(genre) && !identical(genre, "all") && "genre" %in% names(df)) {
      vals <- as.character(df$genre)
      df <- df[rows_where(!is.na(vals) & vals == genre), , drop = FALSE]
    }
    if (nrow(df) && isTRUE(has_listening) && "play_count" %in% names(df)) {
      vals <- safe_numeric_column(df$play_count, nrow(df))
      df <- df[rows_where(is.finite(vals)), , drop = FALSE]
    }
    if (nrow(df) && isTRUE(has_hotttnesss) && "song_hotttnesss" %in% names(df)) {
      vals <- safe_numeric_column(df$song_hotttnesss, nrow(df))
      df <- df[rows_where(is.finite(vals)), , drop = FALSE]
    }
    ymin <- suppressWarnings(as.numeric(year_min %||% NA_real_))
    ymax <- suppressWarnings(as.numeric(year_max %||% NA_real_))
    bounds <- (length(ymin) == 1 && is.finite(ymin)) || (length(ymax) == 1 && is.finite(ymax))
    if ("year" %in% names(df) && nrow(df) && bounds) {
      vals <- safe_numeric_column(df$year, nrow(df))
      keep <- is.finite(vals) & vals > 0
      if (length(ymin) == 1 && is.finite(ymin)) keep <- keep & vals >= ymin
      if (length(ymax) == 1 && is.finite(ymax)) keep <- keep & vals <= ymax
      df <- df[rows_where(keep), , drop = FALSE]
    }
  }
  if (!is.null(df) && nrow(df) && "item_id" %in% names(df)) {
    ids <- as.character(df$item_id)
    df <- df[rows_where(!is.na(ids) & nzchar(ids)), , drop = FALSE]
  }
  df
}

msd_id_present <- function(df) {
  n <- if (is.null(df) || !is.data.frame(df)) 0L else nrow(df)
  if (!n) return(logical())
  track <- if ("msd_track_id" %in% names(df)) as.character(df$msd_track_id) else rep(NA_character_, n)
  song <- if ("msd_song_id" %in% names(df)) as.character(df$msd_song_id) else if ("song_id" %in% names(df)) as.character(df$song_id) else rep(NA_character_, n)
  (!is.na(track) & nzchar(track)) | (!is.na(song) & nzchar(song) & grepl("^TR", song))
}

field_missing_text <- function(df, col) {
  n <- if (is.null(df) || !is.data.frame(df)) 0L else nrow(df)
  if (!n) return(character())
  if (!is_reference_corpus(df)) return(rep("not stored for this piece", n))
  if (col %in% c("genre", "genre_source")) return(rep("No Tagtraum genre match", n))
  if (col %in% c("play_count", "n_listeners", "log_play_count")) return(rep("No Taste Profile listening data", n))
  matched <- msd_id_present(df)
  if (col == "year") return(ifelse(matched, "MSD year unavailable", "not matched in MSD"))
  if (col == "song_hotttnesss") return(ifelse(matched, "MSD hotttnesss unavailable", "not matched in MSD"))
  if (col == "artist_hotttnesss") return(ifelse(matched, "MSD artist hotttnesss unavailable", "not matched in MSD"))
  if (col == "artist_familiarity") return(ifelse(matched, "MSD artist familiarity unavailable", "not matched in MSD"))
  if (col %in% c("msd_song_id", "msd_track_id")) return(rep("not matched in MSD", n))
  rep("not stored for this piece", n)
}

source_missing_label <- function(col, reference = TRUE) {
  if (!isTRUE(reference)) return("not stored for this piece")
  if (col %in% c("genre", "genre_source")) return("No Tagtraum genre match")
  if (col == "song_hotttnesss") return("MSD hotttnesss unavailable")
  if (col == "year") return("MSD year unavailable")
  if (col %in% c("play_count", "n_listeners", "log_play_count")) return("No Taste Profile listening data")
  if (col %in% c("msd_song_id", "msd_track_id", "artist_hotttnesss", "artist_familiarity")) {
    return("not matched in MSD")
  }
  "not stored for this piece"
}

reference_viewer_groups <- function(frame) {
  present <- function(cols) intersect(cols, names(frame))
  label_one <- function(col, suffix) paste0(gsub("_", " ", col), " (", suffix, ")")
  label_vec <- function(cols, suffix) {
    if (!length(cols)) return(character())
    stats::setNames(cols, vapply(cols, function(col) label_one(col, suffix), character(1)))
  }
  structural <- present(unique(c(
    offered_measurement_keys(frame),
    "duration_seconds", "duration_beats", "n_notes", "note_density_per_beat"
  )))
  list(
    "LMD structural" = label_vec(structural, "LMD"),
    "MSD metadata" = label_vec(
      present(c("display_name", "artist", "title", "year", "song_hotttnesss", "msd_track_id", "msd_song_id")),
      "MSD"
    ),
    "Tagtraum genre" = label_vec(present(c("genre", "genre_source")), "Tagtraum"),
    "Taste Profile listening" = label_vec(present(c("play_count", "n_listeners", "log_play_count")), "Taste Profile"),
    "Transform results" = {
      cols <- present(paste0(names(PER_GROUP_B_COLUMNS), "_mean"))
      if (!length(cols)) character() else stats::setNames(cols, unname(PER_GROUP_B_COLUMNS[sub("_mean$", "", cols)]))
    },
    Provenance = label_vec(
      present(c("result_origin", "timing_source", "timing_note", "input_kind", "midi_md5")),
      "Provenance"
    )
  )
}

catalogue_source_columns <- function(rows) {
  if (is.null(rows) || !nrow(rows)) return(rows)
  mark <- function(ok, value, missing) ifelse(ok, value, missing)
  if (!is_reference_corpus(rows)) {
    rows$genre_tagtraum <- SOURCE_NOT_AVAILABLE
    rows$hotttnesss_msd <- SOURCE_NOT_AVAILABLE
    rows$play_taste <- SOURCE_NOT_AVAILABLE
    rows$listeners_taste <- SOURCE_NOT_AVAILABLE
    return(rows)
  }
  genre <- if ("genre" %in% names(rows)) as.character(rows$genre) else rep(NA_character_, nrow(rows))
  rows$genre_tagtraum <- mark(!is.na(genre) & nzchar(genre), genre, field_missing_text(rows, "genre"))
  hot <- if ("song_hotttnesss" %in% names(rows)) safe_numeric_column(rows$song_hotttnesss, nrow(rows)) else rep(NA_real_, nrow(rows))
  rows$hotttnesss_msd <- ifelse(is.finite(hot), format(hot, digits = 4, trim = TRUE), field_missing_text(rows, "song_hotttnesss"))
  play <- if ("play_count" %in% names(rows)) safe_numeric_column(rows$play_count, nrow(rows)) else rep(NA_real_, nrow(rows))
  rows$play_taste <- ifelse(is.finite(play), format(play, digits = 4, trim = TRUE), field_missing_text(rows, "play_count"))
  listeners <- if ("n_listeners" %in% names(rows)) safe_numeric_column(rows$n_listeners, nrow(rows)) else rep(NA_real_, nrow(rows))
  rows$listeners_taste <- ifelse(is.finite(listeners), format(listeners, digits = 4, trim = TRUE), field_missing_text(rows, "n_listeners"))
  rows
}

pair_association <- function(x, y) {
  ok <- is.finite(x) & is.finite(y)
  n <- sum(ok)
  if (n < 3) return(list(n = n, pearson = NA_real_, spearman = NA_real_))
  list(
    n = n,
    pearson = suppressWarnings(stats::cor(x[ok], y[ok], method = "pearson")),
    spearman = suppressWarnings(stats::cor(x[ok], y[ok], method = "spearman"))
  )
}

tagtraum_context <- function(df, measurement = "pitch_transpositional_symmetry", min_n = 5L) {
  if (!is_reference_corpus(df)) {
    return(list(ok = FALSE, message = SOURCE_NOT_AVAILABLE, rows = tibble::tibble(), n_matched = 0L, n_tracks = 0L))
  }
  measurement <- measurement %||% "pitch_transpositional_symmetry"
  if (!measurement %in% names(df)) {
    return(list(ok = FALSE, message = "That measurement is not on this dataset.", rows = tibble::tibble(), n_matched = 0L, n_tracks = nrow(df)))
  }
  genre <- as.character(df$genre)
  matched <- !is.na(genre) & nzchar(genre)
  n_matched <- sum(matched)
  use <- df[matched, , drop = FALSE]
  use$genre <- genre[matched]
  use$value <- safe_numeric_column(use[[measurement]], nrow(use))
  use <- use[is.finite(use$value), , drop = FALSE]
  counts <- table(use$genre)
  keep_genres <- names(counts)[counts >= min_n]
  small <- names(counts)[counts < min_n]
  use$plotted <- use$genre %in% keep_genres
  list(
    ok = TRUE,
    message = NULL,
    rows = use,
    n_matched = as.integer(n_matched),
    n_tracks = as.integer(nrow(df)),
    n_plotted = as.integer(sum(use$plotted)),
    small_genres = small,
    min_n = as.integer(min_n),
    measurement = measurement
  )
}

msd_hot_context <- function(df, measurement = "pitch_transpositional_symmetry") {
  if (!is_reference_corpus(df)) {
    return(list(ok = FALSE, message = SOURCE_NOT_AVAILABLE, rows = tibble::tibble()))
  }
  measurement <- measurement %||% "pitch_transpositional_symmetry"
  if (!measurement %in% names(df) || !"song_hotttnesss" %in% names(df)) {
    return(list(ok = FALSE, message = "song_hotttnesss is not on this dataset.", rows = tibble::tibble()))
  }
  rows <- df
  rows$score <- safe_numeric_column(rows[[measurement]], nrow(rows))
  rows$hot <- safe_numeric_column(rows$song_hotttnesss, nrow(rows))
  assoc <- pair_association(rows$score, rows$hot)
  ok <- is.finite(rows$score) & is.finite(rows$hot)
  list(
    ok = TRUE,
    message = NULL,
    rows = rows,
    n_tracks = nrow(df),
    n_hot = sum(is.finite(rows$hot)),
    n_both = assoc$n,
    n_hashes = matched_hash_count(rows, ok),
    pearson = assoc$pearson,
    spearman = assoc$spearman,
    measurement = measurement
  )
}

taste_context <- function(df, measurement = "pitch_transpositional_symmetry") {
  if (!is_reference_corpus(df)) {
    return(list(ok = FALSE, message = SOURCE_NOT_AVAILABLE, rows = tibble::tibble()))
  }
  measurement <- measurement %||% "pitch_transpositional_symmetry"
  if (!measurement %in% names(df) || !"play_count" %in% names(df)) {
    return(list(ok = FALSE, message = "Taste Profile play_count is not on this dataset.", rows = tibble::tibble()))
  }
  rows <- df
  rows$score <- safe_numeric_column(rows[[measurement]], nrow(rows))
  rows$play <- safe_numeric_column(rows$play_count, nrow(rows))
  rows$listeners <- if ("n_listeners" %in% names(rows)) safe_numeric_column(rows$n_listeners, nrow(rows)) else rep(NA_real_, nrow(rows))
  rows$log_play <- ifelse(is.finite(rows$play) & rows$play > 0, log10(rows$play), NA_real_)
  assoc <- pair_association(rows$score, rows$log_play)
  ok <- is.finite(rows$score) & is.finite(rows$log_play)
  list(
    ok = TRUE,
    message = NULL,
    rows = rows,
    n_tracks = nrow(df),
    n_play = sum(is.finite(rows$play)),
    n_both = assoc$n,
    n_hashes = matched_hash_count(rows, ok),
    pearson = assoc$pearson,
    spearman = assoc$spearman,
    measurement = measurement
  )
}

matched_hash_count <- function(rows, ok) {
  if (!"midi_md5" %in% names(rows)) return(NA_integer_)
  hashes <- as.character(rows$midi_md5[ok])
  hashes <- hashes[!is.na(hashes) & nzchar(hashes)]
  length(unique(hashes))
}

genre_median_table <- function(rows) {
  if (is.null(rows) || !nrow(rows) || !"genre" %in% names(rows) || !"value" %in% names(rows)) return(NULL)
  genre <- as.character(rows$genre)
  value <- suppressWarnings(as.numeric(rows$value))
  ok <- !is.na(genre) & nzchar(genre) & is.finite(value)
  if (!any(ok)) return(NULL)
  counts <- tapply(value[ok], genre[ok], length)
  medians <- tapply(value[ok], genre[ok], stats::median)
  order_n <- order(as.integer(counts), decreasing = TRUE)
  tags$table(
    id = "tagtraum-summary",
    class = "table table-sm",
    tags$thead(tags$tr(tags$th("Genre"), tags$th("n"), tags$th("Median"))),
    tags$tbody(lapply(names(counts)[order_n], function(name) {
      tags$tr(
        tags$td(name),
        tags$td(as.integer(counts[[name]])),
        tags$td(fmt_num(medians[[name]]))
      )
    }))
  )
}

tagtraum_plot <- function(result) {
  rows <- result$rows
  rows <- rows[rows$plotted %in% TRUE, , drop = FALSE]
  if (!nrow(rows)) {
    return(ggplot2::ggplot() + ggplot2::labs(title = "No Tagtraum genre group has enough songs.") + ggplot2::theme_void())
  }
  counts <- table(as.character(rows$genre))
  rows$genre_label <- paste0(as.character(rows$genre), " (n=", as.integer(counts[as.character(rows$genre)]), ")")
  ggplot2::ggplot(rows, ggplot2::aes(x = genre_label, y = value)) +
    ggplot2::geom_boxplot() +
    ggplot2::labs(
      title = sprintf(
        "LMD score by Tagtraum genre. %d of %d track assignments in the active filters have a genre match.",
        result$n_matched, result$n_tracks
      ),
      x = "Genre (Tagtraum)",
      y = result$measurement
    ) +
    ggplot2::theme_minimal(base_size = 12)
}

msd_hot_plot <- function(result) {
  drawn <- result$rows[is.finite(result$rows$score) & is.finite(result$rows$hot), , drop = FALSE]
  plot <- ggplot2::ggplot(result$rows, ggplot2::aes(x = score, y = hot)) +
    ggplot2::labs(
      title = sprintf("MSD song_hotttnesss and an LMD score. %d of %d tracks have hotttnesss.", result$n_hot, result$n_tracks),
      x = result$measurement,
      y = "song_hotttnesss (MSD)"
    ) +
    ggplot2::theme_minimal(base_size = 12)
  if (nrow(drawn)) plot <- plot + ggplot2::geom_point(data = drawn, alpha = 0.35)
  plot
}

taste_plot <- function(result) {
  drawn <- result$rows[is.finite(result$rows$score) & is.finite(result$rows$log_play), , drop = FALSE]
  plot <- ggplot2::ggplot(result$rows, ggplot2::aes(x = score, y = log_play)) +
    ggplot2::labs(
      title = sprintf("Taste Profile play count and an LMD score. %d of %d tracks have a play count.", result$n_play, result$n_tracks),
      x = result$measurement,
      y = "log10 play count (Taste Profile)"
    ) +
    ggplot2::theme_minimal(base_size = 12)
  if (nrow(drawn)) plot <- plot + ggplot2::geom_point(data = drawn, alpha = 0.35)
  plot
}
