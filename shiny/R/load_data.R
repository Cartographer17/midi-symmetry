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

as_flag <- function(x) {
  if (is.null(x)) return(logical(0))
  if (is.logical(x)) return(x)
  if (is.numeric(x)) return(x != 0)
  tolower(trimws(as.character(x))) %in% c("true", "t", "1", "yes")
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
    # Loaded on first use by reference_windows(), not at startup.
    windows = NULL,
    # Module 3 prefers the song-level feature table. joined.csv is the fallback.
    # guess_max = Inf: two spacing columns are blank until late rows, and the
    # default guess would type them as logical and drop the numeric values.
    songs = load_optional_csv(c(
      file.path("..", "analysis", "features", "songs.csv"),
      file.path("analysis", "features", "songs.csv"),
      file.path("data", "songs.csv"),
      file.path("shiny", "data", "songs.csv")
    ), guess_max = Inf),
    feature_correlations = load_optional_csv(c(
      file.path("..", "analysis", "validation", "feature_correlations.csv"),
      file.path("analysis", "validation", "feature_correlations.csv"),
      file.path("data", "validation", "feature_correlations.csv"),
      file.path("shiny", "data", "validation", "feature_correlations.csv")
    )),
    studies = load_studies(),
    validation = load_validation()
  )
}


find_existing <- function(candidates) {
  for (path in candidates) {
    if (file.exists(path)) return(normalizePath(path))
  }
  NULL
}


reference_window_candidates <- function() {
  roots <- getwd()
  here <- roots
  for (i in 1:4) {
    here <- dirname(here)
    roots <- c(roots, here)
  }
  unique(as.character(unlist(lapply(unique(roots), function(root) {
    c(
      file.path(root, "data", "windows.csv"),
      file.path(root, "shiny", "data", "windows.csv"),
      file.path(root, "analysis", "features", "windows.csv")
    )
  }))))
}

reference_windows <- local({
  cached <- NULL
  function() {
    if (!is.null(cached)) return(cached)
    cached <<- load_optional_csv(reference_window_candidates(), guess_max = Inf)
    cached
  }
})

load_optional_csv <- function(candidates, guess_max = 1000) {
  path <- find_existing(candidates)
  if (is.null(path)) return(NULL)
  frame <- readr::read_csv(
    path,
    show_col_types = FALSE,
    na = c("", "NA", "NaN"),
    guess_max = guess_max
  )
  attr(frame, "source_path") <- path
  frame
}


load_optional_text <- function(candidates) {
  path <- find_existing(candidates)
  if (is.null(path)) return(NULL)
  paste(readLines(path, warn = FALSE), collapse = "\n")
}


find_validation_dir <- function() {
  find_existing(c(
    file.path("..", "analysis", "validation"),
    file.path("analysis", "validation"),
    file.path("data", "validation"),
    file.path("shiny", "data", "validation")
  ))
}


coerce_validation_flags <- function(df) {
  if (is.null(df) || nrow(df) == 0) return(df)
  flag_names <- intersect(
    names(df),
    c(
      "ambiguous", "passed", "recovered", "material_recovered",
      "regime_change", "temporary_break", "periodicity_lag_is_one",
      "periodicity_beats_previous", "beats_previous", "mostly_repetition"
    )
  )
  for (nm in flag_names) {
    df[[nm]] <- as_flag(df[[nm]])
  }
  df
}


load_validation <- function() {
  root <- find_validation_dir()
  empty <- list(dir = NULL)
  if (is.null(root)) return(empty)
  read_if <- function(name) {
    path <- file.path(root, name)
    if (!file.exists(path)) return(NULL)
    if (grepl("\\.md$", name)) {
      return(paste(readLines(path, warn = FALSE), collapse = "\n"))
    }
    coerce_validation_flags(
      readr::read_csv(path, show_col_types = FALSE, na = c("", "NA", "NaN", "None"))
    )
  }

  excerpt <- load_optional_text(c(
    file.path(root, "FINDINGS_EXCERPT.md"),
    file.path("data", "validation", "FINDINGS_EXCERPT.md"),
    file.path("shiny", "data", "validation", "FINDINGS_EXCERPT.md")
  ))
  findings <- load_optional_text(c(
    file.path(root, "VALIDATION_FINDINGS.md"),
    file.path("data", "validation", "FINDINGS_EXCERPT.md")
  ))

  bundled <- file.path("data", "validation")
  verdicts <- read_if("verdicts.csv")
  if (is.null(verdicts) && file.exists(file.path(bundled, "verdicts.csv"))) {
    verdicts <- coerce_validation_flags(
      readr::read_csv(file.path(bundled, "verdicts.csv"), show_col_types = FALSE)
    )
  }

  timeline_md_dir <- find_existing(c(
    file.path(root, "example_timelines"),
    file.path("data", "validation", "example_timelines"),
    file.path("shiny", "data", "validation", "example_timelines")
  ))

  list(
    dir = root,
    states = read_if("symmetry_states.csv"),
    transitions = read_if("symmetry_transitions.csv"),
    synthetics = read_if("state_transition_synthetics.csv"),
    periodicity = read_if("periodicity_analysis.csv"),
    multimidi = read_if("conditional_multimidi_reliability.csv"),
    vs_generic = read_if("state_vs_generic_change.csv"),
    breaking = read_if("transformation_breaking.csv"),
    pitch_seq = read_if("pitch_sequence_validation.csv"),
    timelines = read_if(file.path("example_timelines", "timelines.csv")),
    verdicts = verdicts,
    excerpt = excerpt,
    findings = findings,
    timeline_md_dir = timeline_md_dir
  )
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

split_groups <- function(x) {
  x <- ifelse(is.na(x), "", as.character(x))
  lapply(strsplit(x, ",", fixed = TRUE), function(parts) {
    parts <- trimws(parts)
    parts[nzchar(parts)]
  })
}

expand_group_col <- function(df, col, value_name = "group") {
  if (is.null(df) || nrow(df) == 0 || !col %in% names(df)) {
    return(tibble::tibble())
  }
  rows <- vector("list", nrow(df))
  groups <- split_groups(df[[col]])
  for (i in seq_len(nrow(df))) {
    g <- groups[[i]]
    if (length(g) == 0) next
    piece <- df[rep(i, length(g)), , drop = FALSE]
    piece[[value_name]] <- g
    rows[[i]] <- piece
  }
  bind <- Filter(Negate(is.null), rows)
  if (length(bind) == 0) return(tibble::tibble())
  dplyr::bind_rows(bind)
}

timeline_png_src <- function(id) {
  file.path("timelines", paste0(id, ".png"))
}

read_timeline_md <- function(analysis, id) {
  root <- analysis$validation$timeline_md_dir
  if (is.null(root)) return(NULL)
  path <- file.path(root, paste0(id, ".md"))
  if (!file.exists(path)) return(NULL)
  paste(readLines(path, warn = FALSE), collapse = "\n")
}
