REFERENCE_SOURCE_NAMES <- c(
  lmd = "Lakh MIDI Dataset (LMD)",
  msd = "Million Song Dataset (MSD)",
  tagtraum = "Tagtraum CD2",
  taste = "Echo Nest Taste Profile"
)

REFERENCE_FIELD_LABELS <- c(
  msd_track_id = "Track ID (MSD)", msd_song_id = "Song ID (MSD)", year = "Year (MSD)",
  midi_md5 = "MIDI file hash (LMD)", match_score = "MIDI match score (LMD)",
  genre = "Genre (Tagtraum CD2)", genre_extra = "Secondary genre (Tagtraum CD2)",
  song_hotttnesss = "Song popularity (MSD)", artist_hotttnesss = "Artist popularity (MSD)",
  artist_familiarity = "Artist familiarity (MSD)",
  play_count = "Play count (Taste Profile)", n_listeners = "Listener count (Taste Profile)"
)

REFERENCE_FIELD_SOURCE_IDS <- c(
  midi_md5 = "lmd", match_score = "lmd",
  title = "msd", artist = "msd", year = "msd", release = "msd",
  msd_track_id = "msd", msd_song_id = "msd", song_hotttnesss = "msd",
  artist_hotttnesss = "msd", artist_familiarity = "msd",
  genre = "tagtraum", genre_extra = "tagtraum",
  play_count = "taste", n_listeners = "taste"
)

research_measurement_labels <- function(keys) {
  unname(REFERENCE_FIELD_LABELS[keys])
}

research_field_sources <- function(keys) {
  unname(REFERENCE_SOURCE_NAMES[REFERENCE_FIELD_SOURCE_IDS[keys]])
}

research_value_recorded <- function(values, key = NULL) {
  if (identical(key, "year")) {
    years <- suppressWarnings(as.numeric(values))
    return(is.finite(years) & years > 0)
  }
  if (is.numeric(values)) return(is.finite(values))
  !is.na(values) & nzchar(trimws(as.character(values)))
}
