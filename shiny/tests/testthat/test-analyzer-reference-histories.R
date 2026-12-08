reference_history_fixture <- function(ready, missing, failed, calls) {
  states <- tibble(window_index = 0:2, n_notes = c(3, 1, 0), n_active = c(1, 1, 0),
    dominant_g = c("repetition", "repetition", "none"),
    B_rotation = c(0, 0.25, 0.8), B_repetition = c(0, 0.15, 0.9))
  transitions <- tibble(occupy_membership_change = c("initial", "none", "contracted"))
  list(index = tibble(midi_md5 = c(ready, missing, failed), status = c("ready", "missing", "failed")),
    lookup = function(hash) {
      calls$hashes <- c(calls$hashes, hash)
      if (identical(hash, ready)) return(list(ok = TRUE, status = "ready", timing_source = "assumed-default",
        timing_note = "No explicit timing", states = states, transitions = transitions))
      if (identical(hash, missing)) return(list(ok = FALSE, status = "missing", note = "Matched MIDI missing."))
      if (identical(hash, failed)) return(list(ok = FALSE, status = "failed", note = "MIDI parse failed."))
      list(ok = FALSE, status = "unavailable")
    })
}

test_that("reference history summaries cache by MIDI hash and retain row-specific older data", {
  calls <- new.env()
  calls$hashes <- character()
  hashes <- c("match", "match", "missing", "failed", NA_character_)
  pieces <- tibble(item_id = letters[1:5], song_id = item_id, display_name = item_id,
    msd_track_id = item_id, msd_song_id = paste0("song-", item_id), midi_md5 = hashes,
    bundle_dir = "/unavailable/session/path")
  old <- tibble(song_id = c("a", "a", "b", "c", "d"), midi_md5 = c("match", "match", "match", "missing", "different"))
  ref <- reference_history_fixture("match", "missing", "failed", calls)
  summarize <- reference_history_summaries(ref)
  expect_length(calls$hashes, 0L)

  result <- history_context(pieces, legacy_windows = old, reference_summary = summarize)
  rows <- result$rows
  expect_true(same_context(result))
  expect_identical(calls$hashes, c("match", "missing", "failed"))
  expect_identical(rows$backfill_status, c("ready", "ready", "missing", "failed", "unavailable"))
  expect_identical(rows$legacy_windows, c(2L, 1L, 1L, NA_integer_, NA_integer_))
  expect_identical(rows$n_windows, c(3L, 3L, NA_integer_, NA_integer_, NA_integer_))
  expect_identical(rows$n_transitions, rows$n_windows)
  expect_equal(rows$coverage[1:2], rep(2/3, 2))
  expect_equal(rows$peak_B_repetition[1:2], rep(0.9, 2))
  expect_true(all(is.na(rows$peak_B_rotation)))
  expect_identical(rows$midi_md5, hashes)
  expect_identical(rows$msd_song_id, pieces$msd_song_id)
  expect_false("bundle_dir" %in% names(rows))
  expect_identical(rows$history_detail[[4]], "MIDI parse failed.")

  filtered <- history_context(pieces[2, ], legacy_windows = old, reference_summary = summarize)
  expect_identical(filtered$rows$legacy_windows, 1L)
  expect_identical(filtered$rows$history_status, "stored")
  expect_length(calls$hashes, 3L)
})

test_that("Analyzer reference history export follows the selected cohort and preserves provenance", {
  calls <- new.env()
  calls$hashes <- character()
  reference <- reference_comparison_frame(analysis$songs)
  rock <- reference[reference$group_label == "Rock" & is.finite(reference$play_count), ]
  expected_ids <- rock$item_id
  ready <- rock$midi_md5[[1]]
  fixture <- analysis
  fixture$reference_history <- reference_history_fixture(ready, rock$midi_md5[[2]], rock$midi_md5[[3]], calls)
  testServer(function(input, output, session) {
    api <- register_collection(input, output, session, fixture)
  }, {
    session$setInputs(cmp_dataset = "reference", cmp_preset = "distribution", cmp_ref_genre = "Rock", cmp_ref_listening = TRUE)
    expect_length(calls$hashes, 0L)
    session$setInputs(cmp_preset = "histories", cmp_view = "table")
    result <- api$preset_state()
    export <- suppressMessages(readr::read_csv(output$cmp_dl_measurements))
    expect_identical(export$item_id, expected_ids)
    expect_identical(export$legacy_windows, rep(12, length(expected_ids)))
    expect_equal(sum(export$history_status == "stored"), sum(rock$midi_md5 == ready))
    expect_true(all(c("msd_track_id", "msd_song_id", "midi_md5", "n_transitions") %in% names(export)))
    expect_false(any(c("midi_path", "bundle_dir") %in% names(export)))
    expect_match(output$preset_histories$html, "Older window trajectories")
    session$setInputs(cmp_query = expected_ids[[1]])
    expect_identical(api$preset_state()$rows$backfill_status, "ready")
    expect_length(calls$hashes, dplyr::n_distinct(rock$midi_md5))
  })
})
