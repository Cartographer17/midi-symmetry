# Display tests for the three midterm modules.
# They check labels and which stored columns are shown. They do not rescore.

test_that("selected window resets to the first window when the timeline changes", {
  expect_equal(first_window_index(c(3, 1, 0, 2)), 0L)
  expect_equal(first_window_index(c(4, 2)), 2L)

  testServer(server, {
    session$setInputs(timeline_id = "preservation_aaaa")
    session$flushReact()
    expect_equal(selected_window_index(), 0L)

    session$setInputs(window_index = "5")
    session$flushReact()
    expect_equal(selected_window_index(), 5L)
    expect_equal(as.character(window_state()$song_id[[1]]), "preservation_aaaa")

    session$setInputs(timeline_id = "rotation_to_reflection")
    session$flushReact()
    expect_equal(selected_window_index(), 0L)
    expect_equal(as.integer(window_state()$window_index[[1]]), 0L)
    expect_equal(as.character(window_state()$song_id[[1]]), "rotation_to_reflection")

    session$setInputs(window_index = "3")
    session$flushReact()
    expect_equal(selected_window_index(), 3L)
    expect_true(!is.null(output$state_s_plot))
    expect_true(!is.null(output$trans_step11_plot))
    expect_true(!is.null(output$trans_type_plot))
    detail <- module1_window_detail(window_state())
    expect_match(
      detail$reading[detail$field == "transposition_k"],
      "not the active supported parameter",
      fixed = TRUE
    )
  })
})

test_that("Module 1 detail includes stored fields and omits missing ones", {
  tiny <- tibble::tibble(window_index = 1L, S_rotation = 0.5)
  small <- module1_window_detail(tiny)
  expect_true(all(c("window_index", "S_rotation") %in% small$field))
  expect_false("rotation_offset" %in% small$field)
  expect_false("transposition_k" %in% small$field)
  expect_false("transposition_activation_source" %in% small$field)

  row <- analysis$validation$states
  row <- row[row$song_id == "rotation_to_reflection" & row$window_index == 3, ]
  expect_equal(nrow(row), 1)
  detail <- module1_window_detail(row)
  expected <- c(
    "window_index", "start_time", "end_time", "n_notes", "n_pitched",
    "S_rotation", "S_reflection", "S_repetition", "S_transposition", "S_inversion",
    "occupy_actives", "transform_actives", "active_groups", "dominant_g",
    "n_active", "ambiguous", "competitor_g",
    "rotation_offset", "reflection_axis",
    "source_transposition", "transposition_k", "transposition_confidence",
    "source_inversion", "inversion_axis", "inversion_confidence",
    "transposition_activation_source", "transposition_activation_fit",
    "inversion_activation_source", "inversion_activation_fit",
    "rotation_support_eligible", "rotation_support_reason",
    "reflection_support_eligible", "reflection_support_reason",
    "repetition_support_eligible", "repetition_support_reason",
    "transposition_support_eligible", "transposition_support_reason",
    "inversion_support_eligible", "inversion_support_reason"
  )
  expect_true(all(expected %in% detail$field))
  state_html <- paste(as.character(state_tab_ui(analysis)), collapse = "\n")
  expect_match(state_html, RAW_SCORE_GLOSSARY, fixed = TRUE)
  expect_match(state_html, "Module 1")
  expect_match(state_html, "What mathematical structure is present here?", fixed = TRUE)
  expect_match(state_html, "BROKEN_MAX=0.45 is recorded and is not read", fixed = TRUE)
  expect_match(state_html, "dotted line marks the selected window", fixed = TRUE)
})

test_that("raw-best k and axis are not labeled as the active supported parameter when sources differ", {
  differ <- tibble::tibble(
    transposition_k = 3,
    source_transposition = "chroma",
    transposition_activation_source = "melody",
    inversion_axis = 11,
    source_inversion = "chroma",
    inversion_activation_source = "melody"
  )
  detail <- module1_window_detail(differ)
  k_txt <- detail$reading[detail$field == "transposition_k"]
  axis_txt <- detail$reading[detail$field == "inversion_axis"]
  expect_match(k_txt, "RAW-BEST", fixed = TRUE)
  expect_match(k_txt, "this value is not the active supported parameter", fixed = TRUE)
  expect_false(grepl("this value is the active supported parameter", k_txt, fixed = TRUE))
  expect_false(grepl("equals activation source", k_txt, fixed = TRUE))
  expect_match(axis_txt, "this value is not the active supported parameter", fixed = TRUE)
  expect_false(grepl("this value is the active supported parameter", axis_txt, fixed = TRUE))

  same <- tibble::tibble(
    transposition_k = 2,
    source_transposition = "melody",
    transposition_activation_source = "melody",
    inversion_axis = 8,
    source_inversion = "melody",
    inversion_activation_source = "melody"
  )
  matched <- module1_window_detail(same)
  matched_txt <- matched$reading[matched$field == "transposition_k"]
  expect_match(matched_txt, "this value is the active supported parameter", fixed = TRUE)
  expect_match(matched_txt, "equals activation source", fixed = TRUE)
  expect_false(grepl("this value is not the active supported parameter", matched_txt, fixed = TRUE))

  none_row <- tibble::tibble(
    transposition_k = NA_real_,
    source_transposition = "none",
    transposition_activation_source = "none"
  )
  none_txt <- module1_window_detail(none_row)$reading
  none_txt <- none_txt[module1_window_detail(none_row)$field == "transposition_k"]
  expect_match(none_txt, "not the active supported parameter", fixed = TRUE)
  expect_false(grepl("this value is the active supported parameter", none_txt, fixed = TRUE))

  stored <- analysis$validation$states
  stored <- stored[stored$song_id == "rotation_to_reflection" & stored$window_index == 3, ]
  stored_detail <- module1_window_detail(stored)
  stored_k <- stored_detail$reading[stored_detail$field == "transposition_k"]
  expect_equal(stored_detail$value[stored_detail$field == "source_transposition"], "chroma")
  expect_equal(stored_detail$value[stored_detail$field == "transposition_activation_source"], "melody")
  expect_match(stored_k, "this value is not the active supported parameter", fixed = TRUE)
  expect_false(grepl("this value is the active supported parameter", stored_k, fixed = TRUE))
})

test_that("Step 11 columns are on the Transitions tab and legacy transition_type stays compatibility", {
  html <- paste(as.character(transitions_tab_ui(analysis)), collapse = "\n")
  expect_match(html, "Step 11")
  expect_match(html, "trans_step11_table", fixed = TRUE)
  expect_match(html, "Legacy / compatibility", fixed = TRUE)
  expect_match(html, "transition_type", fixed = TRUE)
  expect_match(html, "CURRENT MEMBERSHIP", fixed = TRUE)
  expect_match(html, "MEMBERSHIP CHANGE", fixed = TRUE)
  expect_match(html, "Module 2")
  expect_match(html, "How does structure evolve through the song?", fixed = TRUE)

  tr <- analysis$validation$transitions
  tr <- tr[tr$song_id == "rotation_to_reflection", ]
  step <- step11_table_frame(tr, analysis$validation$states)
  expect_true(all(STEP11_FIELDS %in% names(step)))
  expect_true(all(c("occupy_actives", "transform_actives") %in% names(step)))
  expect_false("transition_type" %in% names(step))

  legacy <- legacy_transition_table(tr)
  expect_true("transition_type" %in% names(legacy))
  expect_true("material_recovered" %in% names(legacy))
  expect_true("temporary_break" %in% names(legacy))
  expect_true("regime_change" %in% names(legacy))
  expect_true("break_duration" %in% names(legacy))
  expect_false("occupy_membership_change" %in% names(legacy))
  expect_false("continuation_membership_change" %in% names(legacy))

  w3 <- tr[tr$window_index == 3, ]
  strip <- step11_strip_data(w3, analysis$validation$states, selected_window = 3L)
  occ <- strip[strip$block == "Occupy", ]
  cont <- strip[strip$block == "Continuation", ]
  expect_equal(occ$membership_change, "contracted")
  expect_equal(cont$membership_change, "partial_reconfiguration")
  expect_equal(occ$current_membership, "(empty)")
  expect_match(cont$current_membership, "transposition", fixed = TRUE)
  expect_true(isTRUE(occ$selected[[1]]))
})

test_that("structural selectors are numeric song-level fields, excluding ids and popularity", {
  songs <- analysis$songs
  expect_true(is.data.frame(songs))
  expect_gte(nrow(songs), 100)
  cols <- structural_numeric_columns(songs)
  expect_true("rhythmic_rotational_symmetry" %in% cols)
  expect_true("pitch_transpositional_symmetry" %in% cols)
  expect_true(all(c("R_s", "R_b", "P_s", "P_b") %in% cols))
  expect_false("song_hotttnesss" %in% cols)
  expect_false("play_count" %in% cols)
  expect_false("artist_familiarity" %in% cols)
  expect_false("msd_track_id" %in% cols)
  expect_false("song_id" %in% cols)
  expect_false("artist" %in% cols)
  expect_false("genre" %in% cols)
  expect_false("year" %in% cols)
  expect_false("contextual_event_threshold" %in% cols)

  toy <- data.frame(
    song_id = c("a", "b"),
    song_hotttnesss = c(0.1, 0.2),
    artist = c("x", "y"),
    rhythmic_rotational_symmetry = c(0.2, 0.4),
    contextual_event_threshold = c(0.5, 0.5),
    stringsAsFactors = FALSE
  )
  expect_equal(structural_numeric_columns(toy), "rhythmic_rotational_symmetry")

  html <- paste(as.character(analyzer_section_ui(analysis)), collapse = "\n")
  list_html <- paste(as.character(structural_tab_ui(analysis)), collapse = "\n")
  select_html <- function(id) {
    hit <- regexpr(sprintf("id=\"%s\"[\\s\\S]*?</select>", id), html, perl = TRUE)
    if (hit < 0) return("")
    regmatches(html, hit)
  }
  expect_match(list_html, "Song list", fixed = TRUE)
  expect_match(html, "struct_x", fixed = TRUE)
  expect_match(html, "struct_y", fixed = TRUE)
  expect_match(html, "struct_scatter", fixed = TRUE)
  struct_html <- paste(select_html("struct_x"), select_html("struct_y"), select_html("cmp_measurement"))
  expect_false(grepl("value=\"song_hotttnesss\"", struct_html, fixed = TRUE))
  expect_false(grepl("value=\"msd_track_id\"", struct_html, fixed = TRUE))
  expect_false(grepl("value=\"play_count\"", struct_html, fixed = TRUE))
  expect_true(grepl("value=\"play_count\"", select_html("adjust_x"), fixed = TRUE))
  expect_true(grepl("value=\"R_b\"", html, fixed = TRUE))
  expect_true(grepl("value=\"rhythmic_rotational_symmetry\"", html, fixed = TRUE))

  pop <- paste(as.character(analysis_tab_ui()), collapse = "\n")
  expect_false(grepl("struct_scatter", pop, fixed = TRUE))
  expect_false(grepl("struct_x", pop, fixed = TRUE))

  note <- corpus_unit_note(songs)
  expect_match(note, "2481", fixed = TRUE)
  expect_match(note, "2307", fixed = TRUE)
  expect_match(note, "1133", fixed = TRUE)
  expect_match(note, "not a supported-state history", fixed = TRUE)
  expect_match(note, "not individual preference", fixed = TRUE)
  expect_match(list_html, "2307 distinct MIDI hashes", fixed = TRUE)
  expect_match(list_html, "not individual preference", fixed = TRUE)
  expect_match(html, "struct_identity_warning", fixed = TRUE)
})

test_that("algebraic-identity warning appears for known identity pairs", {
  note <- algebraic_identity_note("R_b", "R_s", analysis$feature_correlations)
  expect_false(is.null(note))
  expect_match(note$formula, "R_b = 1 - R_s", fixed = TRUE)
  html <- as.character(identity_warning_ui(note))
  expect_match(html, "Algebraic identity, not a discovery.", fixed = TRUE)
  expect_match(html, "algebraic-identity-warning", fixed = TRUE)

  for (pair in list(
    c("rhythmic_symmetry_breaking", "overall_rhythmic_symmetry"),
    c("overall_pitch_symmetry", "pitch_symmetry_breaking"),
    c("P_s", "P_b")
  )) {
    pair_note <- algebraic_identity_note(pair[[1]], pair[[2]], NULL)
    expect_false(is.null(pair_note))
    expect_match(as.character(identity_warning_ui(pair_note)), "Algebraic identity", fixed = TRUE)
  }

  expect_match(
    algebraic_identity_note("rhythmic_symmetry_breaking", "overall_rhythmic_symmetry", NULL)$formula,
    "rhythmic_symmetry_breaking = 1 - overall_rhythmic_symmetry",
    fixed = TRUE
  )
  expect_match(
    algebraic_identity_note("pitch_symmetry_breaking", "overall_pitch_symmetry", NULL)$formula,
    "pitch_symmetry_breaking = 1 - overall_pitch_symmetry",
    fixed = TRUE
  )
  expect_match(
    algebraic_identity_note("P_b", "P_s", NULL)$formula,
    "P_b = 1 - P_s",
    fixed = TRUE
  )

  plain <- algebraic_identity_note(
    "rhythmic_rotational_symmetry",
    "pitch_transpositional_symmetry",
    analysis$feature_correlations
  )
  expect_null(plain)

  flagged <- tibble::tibble(
    a = "foo", b = "bar", algebraic_identity = TRUE
  )
  flagged_note <- algebraic_identity_note("bar", "foo", flagged)
  expect_match(flagged_note$formula, "algebraic identity", fixed = TRUE)
  expect_match(as.character(identity_warning_ui(flagged_note)), "Algebraic identity", fixed = TRUE)

  testServer(server, {
    session$setInputs(struct_x = "R_b", struct_y = "R_s", timeline_id = "preservation_aaaa")
    session$flushReact()
    warned <- paste(as.character(output$struct_identity_warning), collapse = "\n")
    expect_match(warned, "Algebraic identity", fixed = TRUE)
    expect_match(warned, "R_b = 1 - R_s", fixed = TRUE)

    session$setInputs(
      struct_x = "rhythmic_rotational_symmetry",
      struct_y = "pitch_transpositional_symmetry"
    )
    session$flushReact()
    quiet <- paste(as.character(output$struct_identity_warning), collapse = "\n")
    expect_false(grepl("Algebraic identity", quiet, fixed = TRUE))
  })
})

test_that("S_t lines follow window order and the selected window is a dotted line", {
  st <- analysis$validation$states
  st <- st[st$song_id == "break_aaab", ]
  expect_gte(nrow(st), 3)

  # The pre-fix grouping joins equal formatted scores. break_aaab repetition
  # is 1, then 0.680, then 1 again, so that grouping is not window order.
  raw <- st[order(st$window_index), c("window_index", "S_repetition")]
  expect_equal(round(raw$S_repetition[raw$window_index == 5], 3), 1)
  expect_equal(round(raw$S_repetition[raw$window_index == 6], 3), 0.680)
  expect_equal(round(raw$S_repetition[raw$window_index == 7], 3), 1)

  gp <- plotly::plotly_build(state_score_plotly(st, selected_window = 6L))
  line <- NULL
  for (tr in gp$x$data) {
    if (is.null(tr$name) || is.null(tr$mode)) next
    if (grepl("S_repetition", tr$name, fixed = TRUE) && grepl("lines", tr$mode, fixed = TRUE)) {
      line <- tr
    }
  }
  expect_false(is.null(line))
  xs <- as.numeric(unlist(line$x))
  ys <- as.numeric(unlist(line$y))
  finite <- !is.na(xs) & !is.na(ys)
  xs <- xs[finite]
  ys <- ys[finite]
  kept <- raw[suppressWarnings(as.integer(raw$window_index)) != 0L, ]
  expect_false(0 %in% xs)
  expect_equal(xs, as.numeric(kept$window_index))
  expect_equal(ys, as.numeric(kept$S_repetition), tolerance = 1e-8)

  dotted <- Filter(function(s) {
    identical(s$type, "line") && identical(s$line$dash, "dot")
  }, gp$x$layout$shapes)
  expect_length(dotted, 1)
  expect_equal(dotted[[1]]$x0, 6)
  expect_equal(dotted[[1]]$x1, 6)

  # Shiny renders the widget with another plotly_build. The line must remain,
  # and already-evaluated traces must not be duplicated.
  again <- plotly::plotly_build(gp)
  dotted2 <- Filter(function(s) {
    identical(s$type, "line") && identical(s$line$dash, "dot")
  }, again$x$layout$shapes)
  expect_length(dotted2, 1)
  expect_equal(length(again$x$data), length(gp$x$data))
  labels <- vapply(again$x$layout$annotations, function(a) {
    if (is.null(a$text)) "" else as.character(a$text)
  }, character(1))
  expect_true(any(grepl("window 6", labels, fixed = TRUE)))
})

test_that("S_transposition and S_inversion copy is Policy B, not a confidence-only gate", {
  rows <- STATE_COMPONENT_CATALOG[STATE_COMPONENT_CATALOG$key %in% c("S_transposition", "S_inversion"), ]
  blob <- paste(rows$title, rows$note, collapse = " ")
  expect_false(grepl("Sequential transposition", blob, fixed = TRUE))
  expect_false(grepl("Gated", blob, fixed = TRUE))
  expect_match(blob, "raw-best", ignore.case = TRUE)

  pages <- list(
    paste(as.character(overview_tab_ui(analysis)), collapse = "\n"),
    paste(as.character(state_tab_ui(analysis)), collapse = "\n"),
    paste(as.character(algorithms_tab_ui()), collapse = "\n"),
    paste(as.character(scores_tab_ui()), collapse = "\n")
  )
  stale <- c(
    "= sequential T/I",
    "are sequential T/I",
    "T/I activation is gated",
    "Sequential T/I need confidence",
    "Confidence gating is required before calling T/I active"
  )
  for (html in pages) {
    for (phrase in stale) {
      expect_false(grepl(phrase, html, fixed = TRUE))
    }
  }
  expect_match(pages[[1]], TI_RAW_SCORE_PROSE, fixed = TRUE)
  expect_match(pages[[3]], TI_RAW_SCORE_PROSE, fixed = TRUE)
  expect_match(pages[[2]], "source-specific support", fixed = TRUE)
  expect_match(pages[[4]], "exact-match confidence at least 0.50", fixed = TRUE)
})

test_that("the app object still builds", {
  expect_s3_class(shiny_app, "shiny.appobj")
})
