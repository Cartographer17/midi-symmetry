METRIC_KEYS <- METRIC_CATALOG$key

find_data_dir <- function() {
  candidates <- c(
    file.path("..", "analysis", "popularity"),
    file.path("analysis", "popularity"),
    "data",
    file.path("shiny", "data")
  )
  for (path in candidates) {
    if (file.exists(file.path(path, "correlations.csv")) &&
        file.exists(file.path(path, "joined.csv"))) {
      return(normalizePath(path))
    }
  }
  stop(
    "Could not find analysis tables (correlations.csv + joined.csv). ",
    "Expected analysis/popularity/ or shiny/data/."
  )
}

empty_as_na <- function(x) {
  if (is.character(x)) {
    x <- ifelse(x %in% c("", "NA", "NaN", "nan", "None"), NA_character_, x)
  }
  x
}

load_analysis <- function(data_dir = find_data_dir()) {
  cors <- readr::read_csv(
    file.path(data_dir, "correlations.csv"),
    show_col_types = FALSE,
    na = c("", "NA", "NaN")
  )
  midi_path <- file.path(data_dir, "correlations_midi.csv")
  cors_midi <- if (file.exists(midi_path)) {
    readr::read_csv(midi_path, show_col_types = FALSE, na = c("", "NA", "NaN"))
  } else {
    cors[0, ]
  }
  joined <- readr::read_csv(
    file.path(data_dir, "joined.csv"),
    show_col_types = FALSE,
    na = c("", "NA", "NaN")
  )
  joined <- joined %>% mutate(across(everything(), empty_as_na))
  for (col in c(
    METRIC_KEYS, "song_hotttnesss", "artist_hotttnesss", "artist_familiarity",
    "play_count", "n_listeners", "log_play_count",
    "year", "match_score"
  )) {
    if (col %in% names(joined)) {
      joined[[col]] <- suppressWarnings(as.numeric(joined[[col]]))
    } else if (col %in% c("play_count", "n_listeners", "log_play_count")) {
      joined[[col]] <- NA_real_
    }
  }

  present <- intersect(METRIC_KEYS, names(joined))
  tracks <- joined %>%
    filter(!is.na(msd_track_id), msd_track_id != "") %>%
    group_by(msd_track_id) %>%
    summarise(
      n_midis = n(),
      artist = dplyr::first(na.omit(artist), default = NA_character_),
      title = dplyr::first(na.omit(title), default = NA_character_),
      year = dplyr::first(na.omit(year), default = NA_real_),
      song_hotttnesss = dplyr::first(na.omit(song_hotttnesss), default = NA_real_),
      artist_hotttnesss = dplyr::first(na.omit(artist_hotttnesss), default = NA_real_),
      artist_familiarity = dplyr::first(na.omit(artist_familiarity), default = NA_real_),
      play_count = dplyr::first(na.omit(play_count), default = NA_real_),
      n_listeners = dplyr::first(na.omit(n_listeners), default = NA_real_),
      log_play_count = dplyr::first(na.omit(log_play_count), default = NA_real_),
      match_score = mean(match_score, na.rm = TRUE),
      across(all_of(present), ~ mean(.x, na.rm = TRUE)),
      .groups = "drop"
    )

  summary <- list()
  summary_path <- file.path(data_dir, "summary.json")
  if (file.exists(summary_path)) {
    summary <- jsonlite::fromJSON(summary_path, simplifyVector = TRUE)
  }
  context <- list()
  context_path <- file.path("data", "sample_context.json")
  if (!file.exists(context_path)) {
    context_path <- file.path(data_dir, "sample_context.json")
  }
  if (file.exists(context_path)) {
    context <- jsonlite::fromJSON(context_path, simplifyVector = TRUE)
  }

  list(
    data_dir = data_dir,
    correlations = cors,
    correlations_midi = cors_midi,
    joined = joined,
    tracks = tracks,
    summary = summary,
    context = context,
    n_midi = nrow(joined),
    n_tracks = nrow(tracks),
    windows = load_optional_csv(c(
      file.path("..", "analysis", "features", "windows.csv"),
      file.path("analysis", "features", "windows.csv"),
      file.path("data", "windows_sample.csv")
    )),
    studies = load_studies()
  )
}


find_existing <- function(candidates) {
  for (path in candidates) {
    if (file.exists(path)) return(normalizePath(path))
  }
  NULL
}


load_optional_csv <- function(candidates) {
  path <- find_existing(candidates)
  if (is.null(path)) return(NULL)
  readr::read_csv(path, show_col_types = FALSE, na = c("", "NA", "NaN"))
}


load_studies <- function() {
  root <- find_existing(c(
    file.path("..", "analysis", "studies"),
    file.path("analysis", "studies"),
    file.path("data", "studies")
  ))
  if (is.null(root)) return(list())
  read_if <- function(name) {
    path <- file.path(root, name)
    if (!file.exists(path)) return(NULL)
    if (grepl("\\.json$", name)) jsonlite::fromJSON(path, simplifyVector = TRUE)
    else if (grepl("\\.md$", name)) paste(readLines(path, warn = FALSE), collapse = "\n")
    else readr::read_csv(path, show_col_types = FALSE, na = c("", "NA", "NaN"))
  }
  list(
    dir = root,
    A = read_if("A_descriptive.csv"),
    B = read_if("B_correlations.csv"),
    D = read_if("D_genre.csv"),
    I = read_if("I_uncertainty.csv"),
    F = read_if("F_pca_loadings.csv"),
    G = read_if("G_clusters.csv"),
    findings = read_if("FINDINGS.md"),
    H = read_if("H_events.json"),
    summary = read_if("summary.json")
  )
}

paired_points <- function(rows, metric, popularity) {
  rows %>%
    transmute(
      x = .data[[metric]],
      y = .data[[popularity]],
      artist = artist,
      title = title,
      msd_track_id = msd_track_id,
      n_midis = n_midis,
      year = year
    ) %>%
    filter(is.finite(x), is.finite(y), y >= 0)
}
