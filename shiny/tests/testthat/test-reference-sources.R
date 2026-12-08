test_that("reference coverage counts field-specific linked observations", {
  expect_identical(backup_reference_counts(analysis), c(
    tracks = "2,481", hashes = "2,307", windows = "29,748",
    genre = "762", listening = "951", popularity = "1,306"
  ))
})

test_that("Combined Data preserves recorded zero and labels missing metadata", {
  songs <- reference_comparison_frame(analysis$songs)
  combined_for <- function(id) {
    song <- songs[songs$item_id == id, , drop = FALSE]
    backup_combined_rows(list(
      song = song, states = tibble::tibble(), legacy = tibble::tibble(),
      reference = TRUE, timing = "supplied"
    ))
  }
  rows <- combined_for("TRQKKEI128F426BB05")
  field <- function(key, column) rows[[column]][match(key, rows$Field)]

  expect_identical(field("song_hotttnesss", "Value"), "0")
  expect_identical(field("song_hotttnesss", "Availability"), "Available")
  expect_identical(field("song_hotttnesss", "Source"), REFERENCE_SOURCE_NAMES[["msd"]])
  expect_identical(field("year", "Value"), NA_character_)
  expect_identical(field("year", "Availability"), "Unavailable")
  expect_identical(field("genre", "Value"), "Rock")
  expect_identical(field("genre", "Source"), REFERENCE_SOURCE_NAMES[["tagtraum"]])
  expect_identical(field("rhythmic_rotational_symmetry", "Source"), REFERENCE_SOURCE_NAMES[["lmd"]])
  expect_identical(field("play_count", "Category"), "Listening")
  expect_identical(field("play_count", "Value"), "52")
  expect_identical(field("n_listeners", "Value"), "18")
  expect_identical(field("n_listeners", "Source"), REFERENCE_SOURCE_NAMES[["taste"]])
  shown <- backup_combined_display_values(rows)
  expect_identical(shown[rows$Field == "song_hotttnesss"], "0")
  expect_identical(shown[rows$Field == "year"], "—")

  absent <- combined_for("TRADTKC12903D0BB81")
  listening <- absent[absent$Category == "Listening", ]
  expect_identical(listening$Value, rep(NA_character_, 2L))
  expect_identical(listening$Availability, rep("Unavailable", 2L))
})

test_that("Structure displays readable MIDI spans while exporting full precision", {
  id <- "TRAJGDN128F1453AC3"
  song <- analysis$songs[analysis$songs$msd_track_id == id, ]
  testServer(server, {
    session$setInputs(data_source = "builtin", backup_catalog = "reference", backup_piece = id)
    session$setInputs(backup_fields = "Structure")
    rows <- readr::read_csv(output$backup_combined_csv, col_types = readr::cols(.default = readr::col_character()))
    index <- match(c("duration_seconds", "duration_beats", "tempo_bpm", "beats_per_bar"), rows$Field)
    expect_identical(backup_combined_display_values(rows)[index], c("158.48", "264.13", "100", "4"))
    expect_identical(rows$Value[index[2]], as.character(song$duration_beats))
    expect_identical(backup_combined_label(rows$Field[index[2]]), "Note span (quarter-note beats)")
  })
})

test_that("reference comparisons count the usable observations for each source", {
  songs <- reference_comparison_frame(analysis$songs)
  key <- "pitch_transpositional_symmetry"
  genres <- comparison_view(songs, key, "Rock", "Pop")
  expect_identical(genres$stats$n_a, 264L)
  expect_identical(genres$stats$n_b, 227L)
  expect_equal(genres$missing_groups, 1719L)

  popularity <- relationship_context(songs, key, "song_hotttnesss")
  expect_equal(popularity$n_both, 1306L)
  expect_equal(sum(popularity$rows$rel_y == 0, na.rm = TRUE), 216L)
  for (measure in c("play_count", "n_listeners")) {
    listening <- relationship_context(songs, key, measure)
    expect_equal(listening$n_both, 951L)
    expect_equal(sum(listening$rows$pair_status == "unavailable"), 1530L)
  }
})

test_that("a filtered reference export retains the selected match identifiers and source", {
  id <- "TRCZYEW128F4261DB2"
  song <- analysis$songs[analysis$songs$msd_track_id == id, ]

  testServer(server, {
    session$setInputs(data_source = "builtin", backup_catalog = "reference", backup_piece = id)
    session$setInputs(backup_fields = "Listening")
    listening <- readr::read_csv(output$backup_combined_csv, show_col_types = FALSE)
    expect_identical(listening$Field, c("play_count", "n_listeners"))
    expect_equal(listening$Value, c(46, 14))
    expect_identical(unique(listening$Source), REFERENCE_SOURCE_NAMES[["taste"]])
    expect_identical(unique(listening$msd_track_id), id)
    expect_identical(unique(listening$msd_song_id), song$msd_song_id)
    expect_identical(unique(listening$midi_md5), song$midi_md5)

    session$setInputs(backup_fields = "legacy")
    windows <- readr::read_csv(output$backup_combined_csv, show_col_types = FALSE)
    expect_equal(nrow(windows), 12L)
    expect_identical(unique(windows$Source), REFERENCE_SOURCE_NAMES[["lmd"]])
    expect_identical(unique(windows$msd_track_id), id)
    expect_identical(unique(windows$msd_song_id), song$msd_song_id)
    expect_identical(unique(windows$midi_md5), song$midi_md5)
  })
})
