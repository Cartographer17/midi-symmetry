# Midterm exploratory analysis.
#
# Reads committed tables only. Does not recompute Python symmetry scores,
# change thresholds, or refit a model. Run from anywhere inside the repo:
#
#   Rscript analysis/midterm/midterm_eda.R
#
# Figures: analysis/midterm/figures/
# Tables:  analysis/midterm/tables/

suppressPackageStartupMessages({
  library(dplyr)
  library(ggplot2)
  library(readr)
  library(tibble)
  library(tidyr)
})

needed <- c("dplyr", "ggplot2", "readr", "tibble", "tidyr")
missing <- needed[!vapply(needed, requireNamespace, logical(1), quietly = TRUE)]
if (length(missing)) {
  stop("Missing R packages: ", paste(missing, collapse = ", "))
}

find_repo_root <- function() {
  starts <- character()
  file_arg <- grep("^--file=", commandArgs(trailingOnly = FALSE), value = TRUE)
  if (length(file_arg)) {
    starts <- c(starts, dirname(normalizePath(sub("^--file=", "", file_arg[[1]]), mustWork = TRUE)))
  }
  starts <- c(starts, normalizePath(getwd(), mustWork = TRUE))
  marker <- file.path("analysis", "validation", "symmetry_states.csv")
  for (start in unique(starts)) {
    d <- start
    for (step in seq_len(8)) {
      if (file.exists(file.path(d, marker)) &&
          file.exists(file.path(d, "analysis", "features", "songs.csv"))) {
        return(normalizePath(d, mustWork = TRUE))
      }
      parent <- dirname(d)
      if (identical(parent, d)) break
      d <- parent
    }
  }
  stop("Could not find the repo root (analysis/validation/symmetry_states.csv).")
}

root <- find_repo_root()
fig_dir <- file.path(root, "analysis", "midterm", "figures")
tab_dir <- file.path(root, "analysis", "midterm", "tables")
dir.create(fig_dir, recursive = TRUE, showWarnings = FALSE)
dir.create(tab_dir, recursive = TRUE, showWarnings = FALSE)

read_chars <- function(path) {
  readr::read_csv(path, col_types = readr::cols(.default = readr::col_character()), na = character(), progress = FALSE)
}

write_table <- function(x, name) {
  path <- file.path(tab_dir, name)
  readr::write_csv(x, path, na = "")
  invisible(path)
}

blank_to_na_num <- function(x) suppressWarnings(as.numeric(ifelse(x == "", NA_character_, x)))

has_token <- function(cell, token) {
  cell <- ifelse(is.na(cell) | cell == "", "", as.character(cell))
  token <- as.character(token)
  mapply(
    function(one_cell, one_token) {
      parts <- trimws(strsplit(one_cell, ",", fixed = TRUE)[[1]])
      one_token %in% parts[nzchar(parts)]
    },
    cell,
    token,
    USE.NAMES = FALSE
  )
}

save_png <- function(plot, name, width, height) {
  path <- file.path(fig_dir, name)
  grDevices::png(path, width = width, height = height, units = "in", res = 150, type = "cairo", bg = "white")
  on.exit(grDevices::dev.off(), add = TRUE)
  print(plot)
  invisible(path)
}

save_two_panel <- function(top, bottom, name, width, height, heights = c(1.35, 1)) {
  path <- file.path(fig_dir, name)
  grDevices::png(path, width = width, height = height, units = "in", res = 150, type = "cairo", bg = "white")
  on.exit(grDevices::dev.off(), add = TRUE)
  grid::grid.newpage()
  grid::pushViewport(grid::viewport(
    layout = grid::grid.layout(2, 1, heights = grid::unit(heights, "null"))
  ))
  print(top, vp = grid::viewport(layout.pos.row = 1))
  print(bottom, vp = grid::viewport(layout.pos.row = 2))
  invisible(path)
}

theme_midterm <- function(base_size = 11) {
  ggplot2::theme_bw(base_size = base_size) +
    ggplot2::theme(
      legend.position = "bottom",
      strip.background = ggplot2::element_rect(fill = "grey95"),
      plot.title = ggplot2::element_text(face = "bold"),
      plot.title.position = "plot",
      plot.subtitle = ggplot2::element_text(lineheight = 1.05),
      plot.margin = ggplot2::margin(8, 14, 8, 10),
      panel.grid.minor = ggplot2::element_blank()
    )
}

wrap_plot_text <- function(text, width) {
  paste(strwrap(text, width = width), collapse = "\n")
}

score_levels <- c(
  "S_rotation", "S_reflection", "S_repetition", "S_transposition", "S_inversion"
)
score_labels <- c(
  S_rotation = "Occupy: rotation",
  S_reflection = "Occupy: reflection",
  S_repetition = "Continuation: repetition",
  S_transposition = "Continuation: transposition",
  S_inversion = "Continuation: inversion"
)
score_colors <- c(
  "Occupy: rotation" = "#0072B2",
  "Occupy: reflection" = "#56B4E9",
  "Continuation: repetition" = "#E69F00",
  "Continuation: transposition" = "#009E73",
  "Continuation: inversion" = "#CC79A7"
)

# ---------------------------------------------------------------------------
# Dataset coverage (computed from committed files; not a new sample)
# ---------------------------------------------------------------------------

songs <- read_chars(file.path(root, "analysis", "features", "songs.csv"))
exclusions <- read_chars(file.path(root, "analysis", "features", "exclusions.csv"))
windows_n <- nrow(read_chars(file.path(root, "analysis", "features", "windows.csv"))[, 1, drop = FALSE])
states <- read_chars(file.path(root, "analysis", "validation", "symmetry_states.csv"))
transitions <- read_chars(file.path(root, "analysis", "validation", "symmetry_transitions.csv"))
feature_corr <- read_chars(file.path(root, "analysis", "validation", "feature_correlations.csv"))
popularity <- read_chars(file.path(root, "analysis", "popularity", "correlations.csv"))

nonempty <- function(x) x != ""
year_num <- blank_to_na_num(songs$year)
timeline_ids <- sort(unique(states$song_id))
real_ids <- timeline_ids[startsWith(timeline_ids, "TR")]

coverage <- tibble::tibble(
  item = c(
    "song_rows",
    "unique_msd_track_id",
    "unique_midi_md5",
    "midi_md5_values_shared_by_more_than_one_row",
    "window_rows",
    "sum_of_n_windows_on_song_rows",
    "exclusion_rows",
    "exclusions_unreadable_midi",
    "exclusions_genre_unmatched",
    "exclusions_listening_unmatched",
    "songs_with_song_hotttnesss",
    "songs_with_play_count",
    "songs_with_log_play_count",
    "songs_with_n_listeners",
    "songs_with_artist_hotttnesss",
    "songs_with_artist_familiarity",
    "songs_with_genre_label",
    "songs_with_positive_year",
    "songs_with_nonpositive_year_unknown_code",
    "local_state_rows",
    "local_transition_rows",
    "local_timelines",
    "local_windows_per_timeline_min",
    "local_windows_per_timeline_max",
    "local_real_midi_example_timelines",
    "local_other_example_timelines"
  ),
  value = c(
    nrow(songs),
    length(unique(songs$msd_track_id)),
    length(unique(songs$midi_md5)),
    sum(table(songs$midi_md5) > 1),
    windows_n,
    sum(blank_to_na_num(songs$n_windows)),
    nrow(exclusions),
    sum(exclusions$reason == "unreadable_midi"),
    sum(exclusions$reason == "genre_unmatched"),
    sum(exclusions$reason == "listening_unmatched"),
    sum(nonempty(songs$song_hotttnesss)),
    sum(nonempty(songs$play_count)),
    sum(nonempty(songs$log_play_count)),
    sum(nonempty(songs$n_listeners)),
    sum(nonempty(songs$artist_hotttnesss)),
    sum(nonempty(songs$artist_familiarity)),
    sum(nonempty(songs$genre)),
    sum(!is.na(year_num) & year_num > 0),
    sum(!is.na(year_num) & year_num <= 0),
    nrow(states),
    nrow(transitions),
    length(timeline_ids),
    min(table(states$song_id)),
    max(table(states$song_id)),
    length(real_ids),
    length(timeline_ids) - length(real_ids)
  ),
  note = c(
    "One MSD track row in analysis/features/songs.csv. Not one distinct MIDI hash.",
    "MSD track ids on those rows.",
    "Distinct MIDI hashes. Fewer hashes than track rows means some rows share a file.",
    "Count of MIDI hashes that appear on at least two track rows.",
    "Rows in analysis/features/windows.csv.",
    "Sum of songs.csv n_windows. Should match the window-row count.",
    "Rows in analysis/features/exclusions.csv.",
    "MIDI that could not be read. Those tracks are not in songs.csv.",
    "tagtraum genre join missed. The track row is kept.",
    "Taste Profile join missed. The track row is kept.",
    "Non-missing Echo Nest song_hotttnesss.",
    "Non-missing Taste Profile play_count.",
    "Non-missing log_play_count.",
    "Non-missing Taste Profile n_listeners.",
    "Non-missing artist_hotttnesss.",
    "Non-missing artist_familiarity.",
    "Non-missing tagtraum genre label.",
    "Recorded year > 0. This count is not a year analysis.",
    "year <= 0 is missing/unknown. It is not a historical year and is not analyzed as a numeric year.",
    "Rows in analysis/validation/symmetry_states.csv. Example timelines only.",
    "Rows in analysis/validation/symmetry_transitions.csv. Same windows.",
    "Distinct song_id values on the local state table.",
    "Smallest window count among those timelines.",
    "Largest window count among those timelines.",
    "song_id values that start with TR (the real-MIDI examples).",
    "Remaining example timelines (the synthetic cases)."
  )
)
write_table(coverage, "dataset_coverage.csv")

stopifnot(coverage$value[coverage$item == "song_rows"] == 2481)
stopifnot(coverage$value[coverage$item == "window_rows"] == coverage$value[coverage$item == "sum_of_n_windows_on_song_rows"])

# ---------------------------------------------------------------------------
# H1. Local scores on three example timelines
# ---------------------------------------------------------------------------

h1_ids <- c("preservation_aaaa", "transform_sequence", "rotation_to_reflection")
h1 <- states %>%
  dplyr::filter(.data$song_id %in% h1_ids) %>%
  dplyr::mutate(
    song_id = factor(.data$song_id, levels = h1_ids),
    window_index_num = blank_to_na_num(.data$window_index),
    transposition_parameter_matches_activation_source = .data$source_transposition == .data$transposition_activation_source &
      .data$source_transposition != "none" & .data$source_transposition != "",
    inversion_parameter_matches_activation_source = .data$source_inversion == .data$inversion_activation_source &
      .data$source_inversion != "none" & .data$source_inversion != "",
    transposition_in_active_continuation = has_token(.data$transform_actives, "transposition"),
    inversion_in_active_continuation = has_token(.data$transform_actives, "inversion"),
    repetition_in_active_continuation = has_token(.data$transform_actives, "repetition"),
    rotation_in_active_occupy = has_token(.data$occupy_actives, "rotation"),
    reflection_in_active_occupy = has_token(.data$occupy_actives, "reflection")
  ) %>%
  dplyr::arrange(.data$song_id, .data$window_index_num)

h1_table <- h1 %>%
  dplyr::transmute(
    song_id = as.character(.data$song_id),
    window_index = .data$window_index,
    start_time = .data$start_time,
    end_time = .data$end_time,
    n_notes = .data$n_notes,
    n_pitched = .data$n_pitched,
    n_distinct_onsets = .data$n_distinct_onsets,
    S_rotation = .data$S_rotation,
    S_reflection = .data$S_reflection,
    S_repetition = .data$S_repetition,
    S_transposition = .data$S_transposition,
    S_inversion = .data$S_inversion,
    occupy_actives = .data$occupy_actives,
    transform_actives = .data$transform_actives,
    dominant_g = .data$dominant_g,
    rotation_offset = .data$rotation_offset,
    reflection_axis = .data$reflection_axis,
    transposition_k = .data$transposition_k,
    transposition_confidence = .data$transposition_confidence,
    source_transposition = .data$source_transposition,
    transposition_activation_source = .data$transposition_activation_source,
    transposition_activation_fit = .data$transposition_activation_fit,
    transposition_parameter_matches_activation_source = ifelse(.data$transposition_parameter_matches_activation_source, "true", "false"),
    transposition_in_active_continuation = ifelse(.data$transposition_in_active_continuation, "true", "false"),
    transposition_support_eligible = .data$transposition_support_eligible,
    transposition_support_reason = .data$transposition_support_reason,
    inversion_axis = .data$inversion_axis,
    inversion_confidence = .data$inversion_confidence,
    source_inversion = .data$source_inversion,
    inversion_activation_source = .data$inversion_activation_source,
    inversion_activation_fit = .data$inversion_activation_fit,
    inversion_parameter_matches_activation_source = ifelse(.data$inversion_parameter_matches_activation_source, "true", "false"),
    inversion_in_active_continuation = ifelse(.data$inversion_in_active_continuation, "true", "false"),
    inversion_support_eligible = .data$inversion_support_eligible,
    inversion_support_reason = .data$inversion_support_reason,
    rotation_support_eligible = .data$rotation_support_eligible,
    reflection_support_eligible = .data$reflection_support_eligible,
    repetition_support_eligible = .data$repetition_support_eligible,
    repetition_support_reason = .data$repetition_support_reason,
    scope = "example timelines only; not the 2481 MSD track rows"
  )
write_table(h1_table, "h1_example_windows.csv")

h1_long <- h1 %>%
  tidyr::pivot_longer(dplyr::all_of(score_levels), names_to = "score", values_to = "value_chr") %>%
  dplyr::mutate(
    value = blank_to_na_num(.data$value_chr),
    score_label = factor(unname(score_labels[.data$score]), levels = unname(score_labels))
  )

h1_lines <- ggplot2::ggplot(h1_long, ggplot2::aes(x = .data$window_index_num, y = .data$value, color = .data$score_label)) +
  ggplot2::geom_hline(yintercept = 0.70, linetype = "dashed", linewidth = 0.3, color = "grey40") +
  ggplot2::geom_line(linewidth = 0.7) +
  ggplot2::geom_point(size = 1.6) +
  ggplot2::facet_wrap(~song_id, ncol = 1) +
  ggplot2::scale_color_manual(values = score_colors, name = NULL) +
  ggplot2::scale_x_continuous(breaks = 0:7) +
  ggplot2::scale_y_continuous(limits = c(0, 1), breaks = seq(0, 1, by = 0.25)) +
  ggplot2::labs(
    title = "Local symmetry scores on three example timelines",
    subtitle = wrap_plot_text(
      "Dashed line: documented ACTIVE_MIN = 0.70, not fitted here. These timelines are examples, not the 2481 MSD track rows.",
      88
    ),
    x = "Window index",
    y = "Stored score"
  ) +
  theme_midterm(10)

member_groups <- c("rotation", "reflection", "repetition", "transposition", "inversion")
member_labels <- c(
  rotation = "Occupy: rotation",
  reflection = "Occupy: reflection",
  repetition = "Continuation: repetition",
  transposition = "Continuation: transposition",
  inversion = "Continuation: inversion"
)
h1_member <- tidyr::expand_grid(
  song_id = factor(h1_ids, levels = h1_ids),
  window_index_num = 0:7,
  group = member_groups
) %>%
  dplyr::left_join(
    h1 %>% dplyr::select("song_id", "window_index_num", "occupy_actives", "transform_actives"),
    by = c("song_id", "window_index_num")
  ) %>%
  dplyr::mutate(
    active = dplyr::case_when(
      .data$group %in% c("rotation", "reflection") ~ has_token(.data$occupy_actives, .data$group),
      TRUE ~ has_token(.data$transform_actives, .data$group)
    ),
    group_label = factor(unname(member_labels[.data$group]), levels = rev(unname(member_labels))),
    active_label = ifelse(.data$active, "Active", "Not active")
  )

h1_tiles <- ggplot2::ggplot(h1_member, ggplot2::aes(x = .data$window_index_num, y = .data$group_label, fill = .data$active_label)) +
  ggplot2::geom_tile(color = "white", linewidth = 0.4) +
  ggplot2::facet_wrap(~song_id, ncol = 1) +
  ggplot2::scale_fill_manual(values = c("Active" = "#0072B2", "Not active" = "#F0F0F0"), name = NULL) +
  ggplot2::scale_x_continuous(breaks = 0:7) +
  ggplot2::labs(
    title = "Active membership at ACTIVE_MIN = 0.70, given support",
    subtitle = wrap_plot_text(
      "Top two rows are occupy. Bottom three are continuation. Window 0 has no previous passage, so continuation is empty.",
      92
    ),
    x = "Window index",
    y = NULL
  ) +
  theme_midterm(10)

save_two_panel(h1_lines, h1_tiles, "h1_local_st_scores.png", width = 11, height = 12, heights = c(1.45, 1))

slide_ids <- c("preservation_aaaa", "transform_sequence")
h1_slide_lines <- h1_long %>%
  dplyr::filter(.data$song_id %in% slide_ids) %>%
  dplyr::mutate(song_id = factor(as.character(.data$song_id), levels = slide_ids)) %>%
  ggplot2::ggplot(ggplot2::aes(x = .data$window_index_num, y = .data$value, color = .data$score_label)) +
  ggplot2::geom_hline(yintercept = 0.70, linetype = "dashed", linewidth = 0.3, color = "grey40") +
  ggplot2::geom_line(linewidth = 0.8) +
  ggplot2::geom_point(size = 1.8) +
  ggplot2::facet_wrap(~song_id, ncol = 2) +
  ggplot2::scale_color_manual(values = score_colors, name = NULL) +
  ggplot2::scale_x_continuous(breaks = 0:7) +
  ggplot2::scale_y_continuous(limits = c(0, 1), breaks = seq(0, 1, by = 0.25)) +
  ggplot2::labs(
    title = "Same occupation, different continuation",
    subtitle = wrap_plot_text(
      "Example timelines only. Blue lines are occupy. On both panels they sit at 1 after window 0. Gold, green, and pink are continuation, and those lines differ.",
      105
    ),
    x = "Window index",
    y = "Stored score"
  ) +
  theme_midterm(12)

h1_slide_tiles <- h1_member %>%
  dplyr::filter(.data$song_id %in% slide_ids) %>%
  dplyr::mutate(song_id = factor(as.character(.data$song_id), levels = slide_ids)) %>%
  ggplot2::ggplot(ggplot2::aes(x = .data$window_index_num, y = .data$group_label, fill = .data$active_label)) +
  ggplot2::geom_tile(color = "white", linewidth = 0.4) +
  ggplot2::facet_wrap(~song_id, ncol = 2) +
  ggplot2::scale_fill_manual(values = c("Active" = "#0072B2", "Not active" = "#F0F0F0"), name = NULL) +
  ggplot2::scale_x_continuous(breaks = 0:7) +
  ggplot2::labs(
    title = "Active groups on the same two timelines",
    subtitle = wrap_plot_text(
      "Occupy is rotation and reflection. Both stay active. Continuation is repetition on the left and transposition on the right.",
      105
    ),
    x = "Window index",
    y = NULL
  ) +
  theme_midterm(12)

save_two_panel(
  h1_slide_lines,
  h1_slide_tiles,
  "h1_slide_occupy_vs_continuation.png",
  width = 12.8,
  height = 7.2,
  heights = c(1.25, 1)
)

stopifnot(nrow(h1_table) == 24)
stopifnot(all(h1_ids %in% h1_table$song_id))

# ---------------------------------------------------------------------------
# H2. Step 11 occupy versus continuation, with legacy type as comparison
# ---------------------------------------------------------------------------

h2_ids <- c("rotation_to_reflection", "break_aaab")
h2 <- transitions %>%
  dplyr::filter(.data$song_id %in% h2_ids) %>%
  dplyr::mutate(
    song_id = factor(.data$song_id, levels = h2_ids),
    window_index_num = blank_to_na_num(.data$window_index)
  ) %>%
  dplyr::arrange(.data$song_id, .data$window_index_num) %>%
  dplyr::mutate(
    labels_differ = .data$occupy_establishment_change != .data$continuation_establishment_change |
      .data$occupy_membership_change != .data$continuation_membership_change,
    window_role = dplyr::case_when(
      .data$window_index_num == 0 ~ "first_observation",
      .data$window_index_num == 1 ~ "continuation_first_observation",
      .data$labels_differ ~ "later_divergence",
      TRUE ~ "later_agreement"
    )
  )

h2_table <- h2 %>%
  dplyr::transmute(
    song_id = as.character(.data$song_id),
    window_index = .data$window_index,
    window_role = .data$window_role,
    occupy_observed = .data$occupy_observed,
    occupy_establishment_change = .data$occupy_establishment_change,
    occupy_membership_change = .data$occupy_membership_change,
    occupy_prior_groups = .data$occupy_prior_groups,
    occupy_current_groups = .data$occupy_current_groups,
    occupy_kept_groups = .data$occupy_kept_groups,
    occupy_lost_groups = .data$occupy_lost_groups,
    occupy_gained_groups = .data$occupy_gained_groups,
    occupy_rotation_score_delta = .data$occupy_rotation_score_delta,
    occupy_reflection_score_delta = .data$occupy_reflection_score_delta,
    continuation_observed = .data$continuation_observed,
    continuation_establishment_change = .data$continuation_establishment_change,
    continuation_membership_change = .data$continuation_membership_change,
    continuation_prior_groups = .data$continuation_prior_groups,
    continuation_current_groups = .data$continuation_current_groups,
    continuation_kept_groups = .data$continuation_kept_groups,
    continuation_lost_groups = .data$continuation_lost_groups,
    continuation_gained_groups = .data$continuation_gained_groups,
    continuation_repetition_score_delta = .data$continuation_repetition_score_delta,
    continuation_transposition_score_delta = .data$continuation_transposition_score_delta,
    continuation_inversion_score_delta = .data$continuation_inversion_score_delta,
    legacy_transition_type_compatibility = .data$transition_type,
    legacy_from_g_compatibility = .data$from_g,
    legacy_to_g_compatibility = .data$to_g,
    scope = "example timelines only; not the 2481 MSD track rows; legacy transition_type is a compatibility label"
  )
write_table(h2_table, "h2_example_transitions.csv")

h2_divergence <- h2_table %>%
  dplyr::filter(.data$window_role == "later_divergence") %>%
  dplyr::select(
    "song_id", "window_index", "window_role",
    "occupy_establishment_change", "occupy_membership_change",
    "occupy_prior_groups", "occupy_current_groups", "occupy_lost_groups", "occupy_gained_groups",
    "continuation_establishment_change", "continuation_membership_change",
    "continuation_prior_groups", "continuation_current_groups",
    "continuation_kept_groups", "continuation_lost_groups", "continuation_gained_groups",
    "legacy_transition_type_compatibility", "legacy_from_g_compatibility", "legacy_to_g_compatibility"
  )
write_table(h2_divergence, "h2_divergence_windows.csv")

h2_counts <- h2_table %>%
  dplyr::count(.data$song_id, .data$window_role, name = "n_windows") %>%
  dplyr::arrange(.data$song_id, .data$window_role)
write_table(h2_counts, "h2_window_role_counts.csv")

membership_colors <- c(
  "none" = "#D9D9D9",
  "expanded" = "#1B9E77",
  "contracted" = "#D95F02",
  "partial_reconfiguration" = "#7570B3",
  "total_reconfiguration" = "#E7298A",
  "initial" = "#FFF2AE",
  "unobserved" = "#F7F7F7"
)
h2_plot_df <- h2 %>%
  tidyr::pivot_longer(
    c("occupy_membership_change", "continuation_membership_change"),
    names_to = "block",
    values_to = "membership"
  ) %>%
  dplyr::mutate(
    block = ifelse(.data$block == "occupy_membership_change", "Occupy", "Continuation"),
    # First discrete level is drawn at the bottom, so Continuation then Occupy puts Occupy on top.
    block = factor(.data$block, levels = c("Continuation", "Occupy")),
    establishment = ifelse(
      .data$block == "Occupy",
      .data$occupy_establishment_change,
      .data$continuation_establishment_change
    ),
    membership = factor(.data$membership, levels = names(membership_colors)),
    cell_label = paste(.data$establishment, .data$membership, sep = "\n")
  )

h2_plot <- ggplot2::ggplot(h2_plot_df, ggplot2::aes(x = .data$window_index_num, y = .data$block, fill = .data$membership)) +
  ggplot2::geom_tile(color = "white", linewidth = 0.6, height = 0.9) +
  ggplot2::geom_text(ggplot2::aes(label = .data$cell_label), size = 2.5, lineheight = 0.95) +
  ggplot2::facet_wrap(~song_id, ncol = 1) +
  ggplot2::scale_fill_manual(values = membership_colors, name = "Membership change", drop = FALSE) +
  ggplot2::scale_x_continuous(breaks = 0:7) +
  ggplot2::labs(
    title = "Step 11: occupy and continuation on two example timelines",
    subtitle = wrap_plot_text(
      "Cell text is establishment, then membership change. Color is membership change. Window 0 is occupy initial and continuation unobserved. Legacy transition_type is not in this figure.",
      100
    ),
    x = "Window index",
    y = NULL
  ) +
  theme_midterm(10) +
  ggplot2::theme(panel.grid = ggplot2::element_blank())

save_png(h2_plot, "h2_occupy_vs_continuation.png", width = 12.5, height = 6.2)

stopifnot(any(h2_divergence$song_id == "rotation_to_reflection" & h2_divergence$window_index == "3"))
stopifnot(any(h2_divergence$song_id == "break_aaab" & h2_divergence$window_index == "6"))
stopifnot(all(h2_table$window_role[h2_table$window_index == "0"] == "first_observation"))

# ---------------------------------------------------------------------------
# H3. Song-level distributions, one non-algebraic pair, popularity comparison
# ---------------------------------------------------------------------------

dist_features <- c(
  "rhythmic_rotational_symmetry",
  "rhythmic_reflection_symmetry",
  "ioi_palindrome_symmetry",
  "pitch_transpositional_symmetry",
  "pitch_inversion_symmetry",
  "sequential_contour_symmetry"
)
dist_labels <- c(
  rhythmic_rotational_symmetry = "Main: beat-class\nrotational symmetry",
  rhythmic_reflection_symmetry = "Context: beat-class\nreflection",
  ioi_palindrome_symmetry = "Context: IOI\npalindrome",
  pitch_transpositional_symmetry = "Main: pitch-class transposition\ndistribution similarity",
  pitch_inversion_symmetry = "Context: pitch-class inversion\ndistribution similarity",
  sequential_contour_symmetry = "Additional contrast:\nsequential contour"
)
dist_family <- c(
  rhythmic_rotational_symmetry = "Rhythm",
  rhythmic_reflection_symmetry = "Rhythm",
  ioi_palindrome_symmetry = "Rhythm",
  pitch_transpositional_symmetry = "Pitch",
  pitch_inversion_symmetry = "Pitch",
  sequential_contour_symmetry = "Pitch"
)

quantile_type7 <- function(x, prob) stats::quantile(x, probs = prob, na.rm = TRUE, names = FALSE, type = 7)

descriptive_one <- function(feature) {
  x <- blank_to_na_num(songs[[feature]])
  x <- x[!is.na(x)]
  tibble::tibble(
    feature = feature,
    label = unname(dist_labels[[feature]]),
    family = unname(dist_family[[feature]]),
    n = length(x),
    mean = mean(x),
    sd = stats::sd(x),
    min = min(x),
    p25 = quantile_type7(x, 0.25),
    median = quantile_type7(x, 0.50),
    p75 = quantile_type7(x, 0.75),
    max = max(x),
    sd_definition = "sample standard deviation with denominator n - 1"
  )
}
h3_desc <- dplyr::bind_rows(lapply(dist_features, descriptive_one))
write_table(h3_desc, "h3_descriptive.csv")

h3_dist_long <- songs %>%
  dplyr::select(dplyr::all_of(dist_features)) %>%
  tidyr::pivot_longer(dplyr::everything(), names_to = "feature", values_to = "value_chr") %>%
  dplyr::mutate(
    value = blank_to_na_num(.data$value_chr),
    label = factor(unname(dist_labels[.data$feature]), levels = unname(dist_labels)),
    family = unname(dist_family[.data$feature])
  )

h3_dist <- ggplot2::ggplot(h3_dist_long, ggplot2::aes(x = .data$value, fill = .data$family)) +
  ggplot2::geom_histogram(bins = 30, color = "white", linewidth = 0.15) +
  ggplot2::facet_wrap(~label, ncol = 3) +
  ggplot2::scale_fill_manual(values = c("Rhythm" = "#0072B2", "Pitch" = "#E69F00"), name = NULL) +
  ggplot2::scale_x_continuous(breaks = seq(0, 1, by = 0.25)) +
  ggplot2::coord_cartesian(xlim = c(0, 1)) +
  ggplot2::labs(
    title = "Beat-class rotation vs pitch-class transposition distribution similarity",
    subtitle = wrap_plot_text(
      "The two Main panels are the H3 pair, on 2481 MSD track rows. Other panels are context. Sequential contour is an additional contrast, not the scatter pitch variable.",
      100
    ),
    x = "Score",
    y = "MSD track rows"
  ) +
  theme_midterm(10) +
  ggplot2::theme(strip.text = ggplot2::element_text(size = 8))
save_png(h3_dist, "h3_structural_distributions.png", width = 11.5, height = 7.2)

# Interpretable pair: a within-song rhythm necklace score against a within-song
# pitch-class histogram score. Not the maximum |r| in feature_correlations.csv.
pair_x <- "rhythmic_rotational_symmetry"
pair_y <- "pitch_transpositional_symmetry"
committed_pair <- feature_corr %>%
  dplyr::filter(
    (.data$a == pair_x & .data$b == pair_y) | (.data$a == pair_y & .data$b == pair_x)
  )
stopifnot(nrow(committed_pair) == 1)
stopifnot(tolower(committed_pair$algebraic_identity) == "false")

sx <- blank_to_na_num(songs[[pair_x]])
sy <- blank_to_na_num(songs[[pair_y]])
ok <- !is.na(sx) & !is.na(sy)
pearson_recomputed <- stats::cor(sx[ok], sy[ok], method = "pearson")
spearman_recomputed <- stats::cor(sx[ok], sy[ok], method = "spearman")
pearson_committed <- as.numeric(committed_pair$pearson)
spearman_committed <- as.numeric(committed_pair$spearman)
if (abs(pearson_recomputed - pearson_committed) > 1e-10 ||
    abs(spearman_recomputed - spearman_committed) > 1e-10 ||
    sum(ok) != as.integer(committed_pair$n)) {
  stop("Recomputed structural correlation does not match feature_correlations.csv.")
}

h3_pair <- tibble::tibble(
  feature_x = pair_x,
  feature_y = pair_y,
  n = committed_pair$n,
  pearson = committed_pair$pearson,
  spearman = committed_pair$spearman,
  class = committed_pair$class,
  algebraic_identity = committed_pair$algebraic_identity,
  pearson_abs_diff_vs_recomputed = format(abs(pearson_recomputed - pearson_committed), digits = 3, scientific = TRUE),
  spearman_abs_diff_vs_recomputed = format(abs(spearman_recomputed - spearman_committed), digits = 3, scientific = TRUE),
  n_recomputed = sum(ok),
  selection = "Song-level beat-class rotational symmetry against song-level pitch-class transposition distribution similarity (CSV key pitch_transpositional_symmetry). Not local S_transposition. Not chosen to maximize |correlation|.",
  source = "analysis/validation/feature_correlations.csv; recomputed from analysis/features/songs.csv as a check"
)
write_table(h3_pair, "h3_structural_pair.csv")

# Sensitivity only. The primary result stays the 2481 MSD track rows.
sens_src <- tibble::tibble(
  midi_md5 = songs$midi_md5,
  song_id = songs$song_id,
  msd_track_id = songs$msd_track_id,
  x_chr = songs[[pair_x]],
  y_chr = songs[[pair_y]]
)
repeated_hashes <- sens_src %>%
  dplyr::group_by(.data$midi_md5) %>%
  dplyr::filter(dplyr::n() > 1) %>%
  dplyr::summarise(
    n_rows = dplyr::n(),
    n_distinct_x = dplyr::n_distinct(.data$x_chr),
    n_distinct_y = dplyr::n_distinct(.data$y_chr),
    .groups = "drop"
  )
n_repeated_groups <- nrow(repeated_hashes)
n_disagree <- sum(repeated_hashes$n_distinct_x > 1 | repeated_hashes$n_distinct_y > 1)
values_identical <- n_disagree == 0
if (!values_identical) {
  disagree_ids <- repeated_hashes$midi_md5[repeated_hashes$n_distinct_x > 1 | repeated_hashes$n_distinct_y > 1]
  write_table(
    sens_src %>%
      dplyr::filter(.data$midi_md5 %in% disagree_ids) %>%
      dplyr::arrange(.data$midi_md5, .data$song_id, .data$msd_track_id),
    "h3_unique_midi_sensitivity_disagreements.csv"
  )
  dedup_n <- NA_integer_
  dedup_pearson <- NA_real_
  dedup_spearman <- NA_real_
  sens_note <- "Repeated midi_md5 rows disagree on at least one selected column. No representative row was chosen, and the deduplicated correlation was not computed."
} else {
  dedup_rows <- sens_src %>%
    dplyr::arrange(.data$midi_md5, .data$song_id, .data$msd_track_id) %>%
    dplyr::group_by(.data$midi_md5) %>%
    dplyr::slice(1) %>%
    dplyr::ungroup()
  dedup_x <- blank_to_na_num(dedup_rows$x_chr)
  dedup_y <- blank_to_na_num(dedup_rows$y_chr)
  dedup_ok <- !is.na(dedup_x) & !is.na(dedup_y)
  dedup_n <- sum(dedup_ok)
  dedup_pearson <- stats::cor(dedup_x[dedup_ok], dedup_y[dedup_ok], method = "pearson")
  dedup_spearman <- stats::cor(dedup_x[dedup_ok], dedup_y[dedup_ok], method = "spearman")
  sens_note <- "Primary unit is the MSD track row. Deduplicated rows keep, within each midi_md5, the lexicographically smallest song_id then msd_track_id. Both selected columns were identical on every repeated hash, so the representative does not choose among different scores."
}
h3_sensitivity <- tibble::tibble(
  feature_x = pair_x,
  feature_y = pair_y,
  primary_unit = "msd_track_row",
  primary_n = committed_pair$n,
  primary_pearson = committed_pair$pearson,
  primary_spearman = committed_pair$spearman,
  deduplicated_unit = "midi_md5",
  deduplicated_n = ifelse(is.na(dedup_n), "", as.character(dedup_n)),
  deduplicated_pearson = ifelse(is.na(dedup_pearson), "", format(dedup_pearson, digits = 16, scientific = FALSE)),
  deduplicated_spearman = ifelse(is.na(dedup_spearman), "", format(dedup_spearman, digits = 16, scientific = FALSE)),
  abs_diff_n = ifelse(is.na(dedup_n), "", as.character(abs(dedup_n - as.integer(committed_pair$n)))),
  abs_diff_pearson = ifelse(is.na(dedup_pearson), "", format(abs(dedup_pearson - pearson_committed), digits = 6, scientific = TRUE)),
  abs_diff_spearman = ifelse(is.na(dedup_spearman), "", format(abs(dedup_spearman - spearman_committed), digits = 6, scientific = TRUE)),
  n_midi_md5_with_repeated_rows = n_repeated_groups,
  n_repeated_groups_with_disagreeing_values = n_disagree,
  values_identical_within_midi_md5 = ifelse(values_identical, "true", "false"),
  representative_rule = "smallest song_id, then smallest msd_track_id, within midi_md5",
  note = sens_note
)
write_table(h3_sensitivity, "h3_unique_midi_sensitivity.csv")
stopifnot(n_repeated_groups == 147)

h3_scatter <- ggplot2::ggplot(
  tibble::tibble(x = sx[ok], y = sy[ok]),
  ggplot2::aes(x = .data$x, y = .data$y)
) +
  ggplot2::geom_point(alpha = 0.28, size = 1.1, color = "#333333") +
  ggplot2::annotate(
    "label",
    x = 0.30,
    y = 0.22,
    hjust = 0,
    label = paste0(
      "Pearson r = ", committed_pair$pearson, "\n",
      "Spearman rho = ", committed_pair$spearman, "\n",
      "N = ", committed_pair$n, "\n",
      "algebraic_identity = false"
    ),
    size = 3.1,
    fill = "white"
  ) +
  ggplot2::labs(
    title = "Beat-class rotation vs pitch-class transposition distribution similarity",
    subtitle = wrap_plot_text(
      "Song-level pair on 2481 MSD track rows. Y is pitch-class transposition distribution similarity, not local S_transposition. Chosen for interpretation, not for a large |r|.",
      78
    ),
    x = "Beat-class rotational symmetry",
    y = "Pitch-class transposition distribution similarity"
  ) +
  theme_midterm(11) +
  ggplot2::theme(axis.title.y = ggplot2::element_text(margin = ggplot2::margin(r = 10)))
save_png(h3_scatter, "h3_structural_scatter.png", width = 9.2, height = 6.6)

# Teaching example only: R_b = 1 - R_s by construction.
rb <- blank_to_na_num(songs$R_b)
rs <- blank_to_na_num(songs$R_s)
id_ok <- !is.na(rb) & !is.na(rs)
identity_gap <- max(abs(rb[id_ok] - (1 - rs[id_ok])))
identity_r <- stats::cor(rs[id_ok], rb[id_ok], method = "pearson")
identity_rho <- stats::cor(rs[id_ok], rb[id_ok], method = "spearman")
h3_identity <- tibble::tibble(
  feature_x = "R_s",
  feature_y = "R_b",
  n = sum(id_ok),
  max_abs_Rb_minus_one_minus_Rs = format(identity_gap, digits = 16, scientific = FALSE),
  pearson = format(identity_r, digits = 16, scientific = FALSE),
  spearman = format(identity_rho, digits = 16, scientific = FALSE),
  label = "Algebraic identity, not a discovery.",
  relation = "R_b = 1 - R_s on the 2481 MSD track rows"
)
write_table(h3_identity, "h3_algebraic_identity.csv")
stopifnot(identity_gap == 0)

h3_identity_plot <- ggplot2::ggplot(
  tibble::tibble(x = rs[id_ok], y = rb[id_ok]),
  ggplot2::aes(x = .data$x, y = .data$y)
) +
  ggplot2::geom_point(alpha = 0.28, size = 1.1, color = "#333333") +
  ggplot2::geom_abline(intercept = 1, slope = -1, linewidth = 0.4, color = "#B00020") +
  ggplot2::labs(
    title = "Algebraic identity, not a discovery",
    subtitle = wrap_plot_text(
      paste0(
        "R_b = 1 - R_s on all ", sum(id_ok),
        " MSD track rows (maximum absolute gap 0). The line is that definition, not a fitted trend."
      ),
      72
    ),
    x = "R_s",
    y = "R_b"
  ) +
  theme_midterm(11)
save_png(h3_identity_plot, "h3_algebraic_identity_Rb_Rs.png", width = 7.2, height = 5.6)

# Popularity comparison uses the committed 15-metric file only.
pop_num <- popularity %>%
  dplyr::mutate(abs_r = abs(blank_to_na_num(.data$pearson_r)))
strongest <- pop_num %>%
  dplyr::group_by(.data$popularity_field) %>%
  dplyr::slice_max(.data$abs_r, n = 1, with_ties = TRUE, na_rm = TRUE) %>%
  dplyr::ungroup() %>%
  dplyr::mutate(comparison_role = "strongest_abs_pearson_in_popularity_correlations")

structural_vs_hot <- pop_num %>%
  dplyr::filter(
    .data$popularity_field == "song_hotttnesss",
    .data$metric %in% c(pair_x, pair_y)
  ) %>%
  dplyr::mutate(comparison_role = "structural_feature_vs_song_hotttnesss")

# The song-hotttnesss maximum is tied by an algebraic complement. Keep both
# strongest rows, and mark the complement so it is not read as a second finding.
h3_pop <- dplyr::bind_rows(strongest, structural_vs_hot) %>%
  dplyr::mutate(
    algebraic_note = dplyr::case_when(
      .data$metric %in% c("pitch_symmetry_breaking", "overall_pitch_symmetry") ~
        "pitch_symmetry_breaking = 1 - overall_pitch_symmetry",
      .data$metric %in% c("rhythmic_symmetry_breaking", "overall_rhythmic_symmetry") ~
        "rhythmic_symmetry_breaking = 1 - overall_rhythmic_symmetry",
      TRUE ~ ""
    )
  ) %>%
  dplyr::select(
    "comparison_role", "popularity_field", "metric", "n",
    "pearson_r", "spearman_rho", "pearson_p_fdr", "ols_r2", "algebraic_note"
  ) %>%
  dplyr::arrange(.data$comparison_role, .data$popularity_field, .data$metric)
write_table(h3_pop, "h3_popularity_comparison.csv")

pop_plot_df <- strongest %>%
  dplyr::group_by(.data$popularity_field) %>%
  dplyr::slice(1) %>%
  dplyr::ungroup() %>%
  dplyr::transmute(
    label = ifelse(
      .data$popularity_field == "song_hotttnesss",
      "song_hotttnesss: pitch symmetry breaking (same |r| as overall pitch symmetry)",
      paste0(.data$popularity_field, ": ", .data$metric)
    ),
    abs_r = .data$abs_r,
    n = .data$n,
    kind = "Popularity field"
  ) %>%
  dplyr::bind_rows(tibble::tibble(
    label = "Structure: beat-class rotation vs pitch-class transposition distribution similarity",
    abs_r = abs(pearson_committed),
    n = committed_pair$n,
    kind = "Structural pair"
  )) %>%
  dplyr::mutate(label = stats::reorder(.data$label, .data$abs_r))

h3_pop_plot <- ggplot2::ggplot(pop_plot_df, ggplot2::aes(x = .data$abs_r, y = .data$label, color = .data$kind)) +
  ggplot2::geom_segment(ggplot2::aes(x = 0, xend = .data$abs_r, yend = .data$label), linewidth = 0.6) +
  ggplot2::geom_point(size = 2.4) +
  ggplot2::geom_text(ggplot2::aes(label = paste0("  N=", .data$n)), hjust = 0, size = 3, color = "grey20") +
  ggplot2::scale_x_continuous(limits = c(0, 0.16), breaks = seq(0, 0.10, by = 0.02), expand = ggplot2::expansion(mult = c(0, 0.02))) +
  ggplot2::scale_color_manual(values = c("Structural pair" = "#0072B2", "Popularity field" = "#B00020"), name = NULL) +
  ggplot2::scale_y_discrete(labels = function(x) vapply(x, function(s) paste(strwrap(s, width = 42), collapse = "\n"), character(1))) +
  ggplot2::labs(
    title = "Largest |r| among 15 precomputed metrics",
    subtitle = wrap_plot_text(
      "For each popularity field, this shows the largest observed |r| among the 15 precomputed metrics. It is a descriptive ceiling, not a selected predictive model or a confirmatory effect.",
      95
    ),
    x = "Absolute Pearson r",
    y = NULL
  ) +
  theme_midterm(10)
save_png(h3_pop_plot, "h3_popularity_comparison.png", width = 12.2, height = 6.6)

message("Wrote figures to ", fig_dir)
message("Wrote tables to ", tab_dir)
message("Structural pair r=", committed_pair$pearson, " rho=", committed_pair$spearman, " N=", committed_pair$n)
message("Later divergence windows: ", paste(paste(h2_divergence$song_id, h2_divergence$window_index, sep = ":"), collapse = ", "))
