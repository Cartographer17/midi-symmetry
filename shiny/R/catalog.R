# Metric catalog and teaching copy for the Shiny UI.
# Part 1 15-score keys stay for compat. Schema 0.8 adds sequential T/I
# and the occupy vs continuation S_t story.

METRIC_CATALOG <- tibble::tibble(
  number = 1:15,
  key = c(
    "rhythmic_rotational_symmetry",
    "rhythmic_reflection_symmetry",
    "pitch_transpositional_symmetry",
    "pitch_inversion_symmetry",
    "temporal_phrase_reflection_symmetry",
    "repetition_self_similarity",
    "overall_rhythmic_symmetry",
    "overall_pitch_symmetry",
    "rhythmic_symmetry_breaking",
    "pitch_symmetry_breaking",
    "combined_rhythm_pitch_breaking",
    "average_breaking_strength",
    "maximum_breaking_strength",
    "variance_breaking_strength",
    "n_major_breaking_events"
  ),
  title = c(
    "Rhythmic rotational symmetry",
    "Rhythmic reflection symmetry",
    "PC transposition (distributional necklace)",
    "PC inversion (distributional necklace)",
    "Temporal / phrase reflection symmetry",
    "Repetition / self-similarity",
    "Overall rhythmic symmetry (R_s, compat)",
    "Overall pitch symmetry (P_s, compat)",
    "Rhythmic symmetry breaking (1 − R_s)",
    "Pitch symmetry breaking (1 − P_s)",
    "Combined rhythm-and-pitch breaking",
    "Average symmetry-breaking strength",
    "Maximum symmetry-breaking strength",
    "Variance of symmetry-breaking strength",
    "Number of major symmetry-breaking events"
  ),
  canonical = c(
    "rhythmic_rotational_symmetry",
    "rhythmic_reflection_symmetry",
    "pitch_class_transposition_distribution_similarity",
    "pitch_class_inversion_distribution_similarity",
    "temporal_phrase_reflection_symmetry",
    "repetition_self_similarity",
    "R_s",
    "P_s",
    "rhythmic_symmetry_breaking",
    "pitch_symmetry_breaking",
    "combined_rhythm_pitch_breaking",
    "average_breaking_strength",
    "maximum_breaking_strength",
    "variance_breaking_strength",
    "n_major_breaking_events"
  ),
  family = c(rep("Occupy / form", 6), "Compat aggregate", "Compat aggregate",
             rep("Compat breaking", 6), "Compat events"),
  role = c(
    "occupy", "occupy", "distributional", "distributional", "form", "form",
    "compat", "compat", "compat", "compat", "compat", "compat", "compat",
    "compat", "compat"
  ),
  verdict = c(
    "CORE occupy (KEEP construct; mixed song-trait ICC)",
    "CORE occupy (KEEP construct; mixed song-trait ICC)",
    "KEEP renamed construct; DROP as sequential T",
    "KEEP renamed construct; DROP as sequential I",
    "USEFUL WITH CONDITIONS (scale / chroma)",
    "USEFUL WITH CONDITIONS (scale / chroma)",
    "DROP / COMPAT ONLY (IOI-dominated)",
    "DROP / COMPAT ONLY (not sequential T/I)",
    "DROP / COMPAT ONLY",
    "DROP / COMPAT ONLY",
    "DROP / COMPAT ONLY",
    "DROP / COMPAT as chorus detector",
    "DROP / COMPAT as chorus detector",
    "DROP / COMPAT ONLY",
    "DROP / COMPAT as “the chorus started”"
  ),
  range = c(rep("[0, 1]", 13), "[0, 0.25]", "integer ≥ 0"),
  direction = c(
    rep("Higher = more symmetric", 8),
    rep("Higher = more breaking", 6),
    "Count of local breaking runs"
  ),
  axis = c(
    "Rhythm", "Rhythm", "Pitch", "Pitch", "Form", "Form", "Rhythm", "Pitch",
    "Rhythm", "Pitch", "Combined", "Local", "Local", "Local", "Local"
  ),
  definition = c(
    "16-bin beat-class histogram of onsets in the bar. Score is 1 minus the smallest non-zero rotation residual. This is necklace *occupation* inside the window — a regular quarter-note grid saturates near 1 even while the next bar transposes.",
    "Same beat-class necklace, 1 minus the smallest reflection residual. Cyclic timeline symmetry around the bar, not whole-piece retrograde. Often co-active with rotation on 4/4 grids.",
    "Duration×velocity pitch-class histogram on the chromatic circle. Canonical name (schema 0.8): pitch_class_transposition_distribution_similarity. This is a necklace of the PC *histogram*, not a sequential transposition of a motive. Whole-tone, diminished, and chromatic aggregates score high; a shuffled melody with the same histogram stays high.",
    "Same pitch-class histogram under inversion (circular reflection). Canonical name: pitch_class_inversion_distribution_similarity. Sequential “I inverted the tune” is a different object (melodic_inversion_symmetry, not in P_s).",
    "Slice the piece into K ∈ {4,6,8,9,12} equal-time windows. Each window is a chroma vector. Score is the mean cosine of window i vs window K−1−i (arch / retrograde of material).",
    "Best of: first half vs second half (AA), first third vs last third (ABA), and the best positive-lag mean cosine (ostinato or sequence). Song-level chroma form, not the time-local S_repetition continuation score.",
    "Mean of rhythmic rotation, rhythmic reflection, and the whole-span inter-onset palindrome (IOIs vs their reverse). Validation: Pearson vs IOI palindrome ≈ 0.907 — R_s is an IOI-dominated alias, not a balanced rhythm summary. Compat / viz only.",
    "Mean of the two *distributional* PC scores and sequential contour (retrograde / RI). Sequential T/I are NOT folded in. Poor song-trait ICC on the L-prefix multi-MIDI slice. Compat / viz only.",
    "1 − overall rhythmic symmetry. Algebraic complement of R_s.",
    "1 − overall pitch symmetry. Algebraic complement of P_s.",
    "Mean of rhythmic and pitch breaking. A collapsed “how through-composed” scalar — not the research object.",
    "Mean of the local breaking series: each time-window is internally asymmetric and/or unmatched to a global partner.",
    "Peak of that local series — the most disruptive window. Not a section-boundary detector.",
    "Population variance of the local series (so the range is [0, 0.25], not [0, 1]).",
    "Count of contiguous runs of windows with local breaking ≥ 0.5. Validation: do not read this as “the chorus started.”"
  ),
  musical_example = c(
    "Four-on-the-floor or a repeating clave that tiles the bar by rotation.",
    "A timeline that reads the same forward and backward around some point in the bar.",
    "Whole-tone runs, diminished-seventh stacks, chromatic clusters — not “this motive sequences by a fifth.”",
    "White-key / diatonic collections; Bartók-style inversion axes of a histogram, not a sequential invert.",
    "Arch form (ABCBA), a palindromic phrase, or a piece that returns to its opening harmony at the end.",
    "Verse/chorus loops, ostinati, ABA song form, sequenced motives (chroma windows).",
    "A groove that is both rotationally even and palindromic at bar and phrase scale — but the number mostly tracks IOI palindrome.",
    "A collection that is both transposable-looking and inversion-symmetric, plus a contour palindrome.",
    "Syncopation that never tiles, or an IOI contour that never turns around.",
    "Narrow, lopsided pitch-class sets and a melody that never retrogrades.",
    "Music that is irregular in both time and pitch.",
    "Typical local disruption across the form windows.",
    "The single most unmatched / internally crooked window.",
    "Whether disruption is a steady haze or a few sharp shocks.",
    "How many separate “events” of high local breaking occur."
  )
)

# Presentation copy for S_transposition / S_inversion. Criteria match
# _transform_support() in symmetry_state.py: melody needs alignment
# length >= 3, confidence >= 0.50, and n * confidence >= 2; chroma needs
# pitched chroma energy in both windows and at least 3 occupied pitch classes.
TI_RAW_SCORE_PROSE <- paste(
  "S_transposition and S_inversion compare melodic and chroma transformation candidates.",
  "The raw score keeps the stronger numerical fit;",
  "Policy B activates the strongest candidate with sufficient source-specific support.",
  "Melodic support requires alignment length at least 3, confidence at least 0.50, and at least two exact matches (n * confidence).",
  "Chroma support requires pitched chroma energy in both windows and at least three occupied pitch classes in each."
)

SEQUENTIAL_CATALOG <- tibble::tibble(
  number = 16:17,
  key = c("melodic_transposition_symmetry", "melodic_inversion_symmetry"),
  title = c("Melodic transposition (sequential T_k)", "Melodic inversion (sequential I)"),
  canonical = c("melodic_transposition_symmetry", "melodic_inversion_symmetry"),
  family = c("Continuation", "Continuation"),
  role = c("continuation", "continuation"),
  verdict = c("CORE parameters; PROMISING as sequential T", "CORE parameters; PROMISING as sequential I"),
  range = c("[0, 1]", "[0, 1]"),
  direction = c("Higher = better sequential fit", "Higher = better sequential fit"),
  axis = c("Pitch", "Pitch"),
  definition = c(
    "Ordered top-voice melody pitch classes. Best k in Z_12, k != 0, for y_i ≈ x_i + k. Identity (k = 0) is repetition, not a sequence. Reports score, k, alignment length n, and exact-match confidence. Melodic support requires n at least 3, confidence at least 0.50, and at least two exact matches. Not folded into P_s.",
    "Ordered melody pitch classes. Best axis a for y_i ≈ a − x_i (mod 12). Same extras: axis, n, confidence. Palindromic A phrases often co-activate inversion (musically true of the material). Not folded into P_s."
  ),
  musical_example = c(
    "A motive sequenced by a major second: AAAA vs T_2(A) T_2(A)…  Exact transposition ≈ 1; one-note change lower; shuffled same histogram does not keep the sequential score.",
    "A phrase then its inversion about an axis. Exact invert high vs a broken invert; accidental invert on unrelated phrases is filtered by confidence."
  )
)

STATE_COMPONENT_CATALOG <- tibble::tibble(
  key = c(
    "S_rotation", "S_reflection", "S_ioi_palindrome",
    "S_pc_transposition_distribution", "S_pc_inversion_distribution",
    "S_repetition", "S_transposition", "S_inversion", "S_rhythm_repeat"
  ),
  split = c(
    "Occupy", "Occupy", "Occupy / contour",
    "Distributional (not sequential)", "Distributional (not sequential)",
    "Continuation", "Continuation", "Continuation", "Beside continuation"
  ),
  title = c(
    "Beat-class rotation (within-window)",
    "Beat-class reflection (within-window)",
    "IOI palindrome (window span)",
    "PC-histogram transposition necklace",
    "PC-histogram inversion necklace",
    "Chroma-material copy of W_(t-1)",
    "Raw-best transposition vs W_(t-1)",
    "Raw-best inversion vs W_(t-1)",
    "Rhythm-copy cosine (not S_repetition)"
  ),
  note = c(
    "Necklace occupation. Saturates on regular 4/4 grids.",
    "Necklace occupation. Often co-on with rotation.",
    "Timing contour palindrome inside the window.",
    "Renamed distributional PC score; shuffle can stay high.",
    "Renamed distributional PC score.",
    "Continuation of *material*, not rhythm. Primary continuation g for AAAA.",
    "Stronger numerical fit of the melodic and chroma candidates. Stored k is the raw-best route, not necessarily the Policy B activation source.",
    "Stronger numerical fit of the melodic and chroma candidates. Stored axis is the raw-best route, not necessarily the Policy B activation source.",
    "Stored beside S_repetition so rhythm-copy of a transposed phrase is not labeled preservation of repetition."
  )
)

TRANSITION_TYPE_CATALOG <- tibble::tibble(
  key = c("preservation", "weakening", "breaking", "transform", "new_established", "unestablished"),
  letter = c("A", "B", "C", "D", "E", "—"),
  title = c(
    "Preserve",
    "Weaken",
    "Break",
    "Transform",
    "New established",
    "Unestablished"
  ),
  meaning = c(
    "Same g continues (AAAA after warmup is preservation of *repetition*; a T_k sequence is preservation of *transposition* — not lumped).",
    "Same g, score drop ≥ 0.12. Rare on all-or-nothing synthetics; the type exists in code.",
    "g → none, no strong replacement. Short unmatched B in AAAB.",
    "g1 → g2. AAA→T then a new repeat is transform then new_established, not a generic change bit.",
    "none → g. First live continuation after warmup, or a new motif under the same g-name.",
    "No established g yet (first window, weak irregular)."
  )
)

TIMELINE_CATALOG <- tibble::tibble(
  id = c(
    "preservation_aaaa",
    "break_aaab",
    "new_irregular_then_aaaa",
    "transform_sequence",
    "transform_then_repeat",
    "invert_sequence",
    "rotation_to_reflection",
    "transient_break",
    "permanent_regime",
    "ambiguous_multi",
    "TRLLZRQ128F93309D3",
    "TRLLLJH12903CC3D7C",
    "TRLLTCK128F9307CEF"
  ),
  kind = c(rep("synthetic", 10), rep("real MIDI", 3)),
  label = c(
    "AAAA — preserve repetition",
    "AAAB — break at A→B",
    "Irregular → AAAA (new established)",
    "T_k sequence — preserve transposition",
    "T then new repetition",
    "Invert sequence — preserve inversion",
    "Occupy rotation → reflection (weak case)",
    "Transient glitch AAAA′AA (material recovers)",
    "AAABBB regime change (same g-name, new motif)",
    "Ambiguous multi-label (none/multiple allowed)",
    "Real MIDI TRLLZRQ128F93309D3",
    "Real MIDI TRLLLJH12903CC3D7C",
    "Real MIDI TRLLTCK128F9307CEF"
  ),
  expected = c(
    "preservation after warmup",
    "breaking at A→B",
    "new_established then preservation",
    "ongoing transposition (not lumped with AAAA)",
    "transform then new repetition",
    "inversion alternation",
    "occupy rotation then reflection — join is messy on 4/4",
    "temporary break; material recovered",
    "new repetition persists; material not recovered",
    "multiple actives allowed; no forced winner",
    "occupy rotation+reflection almost always on; T/I often co-activate",
    "occupy rotation+reflection almost always on; T/I often co-activate",
    "occupy rotation+reflection almost always on; T/I often co-activate"
  )
)

POPULARITY_CATALOG <- tibble::tibble(
  key = c("song_hotttnesss", "play_count", "log_play_count", "artist_hotttnesss", "artist_familiarity"),
  title = c("Song hotttnesss", "Taste Profile plays", "log1p play count", "Artist hotttnesss", "Artist familiarity"),
  level = c("Track", "Track", "Track", "Artist", "Artist"),
  why = c(
    "Closest MSD Echo Nest field to recording-level buzz. Joined from msd_summary_file.h5 (not stored in track_metadata.db). Often missing. Exploratory corpus study only — not a CORE scientific object.",
    "Echo Nest Taste Profile train-set play count (sum of user–song triplets, ~2011). Song-level listening, heavy-tailed.",
    "log1p of Taste Profile play_count. Same listening measure with a compressed tail for correlations.",
    "Artist-level Echo Nest hotttnesss. Secondary proxy: measures the artist, not the recording.",
    "How well-known the artist is (recognition), related to but distinct from current buzz."
  )
)

metric_label <- function(key) {
  hit <- METRIC_CATALOG$title[match(key, METRIC_CATALOG$key)]
  ifelse(is.na(hit), key, hit)
}

popularity_label <- function(key) {
  hit <- POPULARITY_CATALOG$title[match(key, POPULARITY_CATALOG$key)]
  ifelse(is.na(hit), key, hit)
}

timeline_label <- function(id) {
  hit <- TIMELINE_CATALOG$label[match(id, TIMELINE_CATALOG$id)]
  ifelse(is.na(hit), id, hit)
}

timeline_select_choices <- function(states) {
  ids <- TIMELINE_CATALOG$id
  present <- if (is.null(states) || nrow(states) == 0) ids else intersect(ids, unique(states$song_id))
  extra <- if (is.null(states) || nrow(states) == 0) character(0) else setdiff(unique(states$song_id), ids)
  choices <- c(present, extra)
  names(choices) <- vapply(choices, function(id) {
    lab <- timeline_label(id)
    kind <- TIMELINE_CATALOG$kind[match(id, TIMELINE_CATALOG$id)]
    if (length(kind) == 0 || is.na(kind)) id else sprintf("%s · %s", lab, kind)
  }, character(1))
  choices
}

verdict_chip_class <- function(kind) {
  k <- tolower(as.character(kind))
  if (grepl("core", k)) return("ms-chip ms-chip-core")
  if (grepl("useful", k)) return("ms-chip ms-chip-useful")
  if (grepl("explor", k)) return("ms-chip ms-chip-expl")
  "ms-chip ms-chip-drop"
}

OCCUPY_KEYS <- c("S_rotation", "S_reflection")
CONTINUATION_KEYS <- c("S_repetition", "S_transposition", "S_inversion")
B_G_KEYS <- c("B_rotation", "B_reflection", "B_repetition", "B_transposition", "B_inversion")
STATE_GROUPS <- c("rotation", "reflection", "repetition", "transposition", "inversion")
