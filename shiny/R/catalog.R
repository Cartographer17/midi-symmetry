# Metric catalog and popularity-field copy for the teaching UI.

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
    "Pitch transpositional symmetry (distributional alias)",
    "Pitch inversion symmetry (distributional alias)",
    "Temporal / phrase reflection symmetry",
    "Repetition / self-similarity",
    "Overall rhythmic symmetry",
    "Overall pitch symmetry",
    "Rhythmic symmetry breaking",
    "Pitch symmetry breaking",
    "Combined rhythm-and-pitch breaking",
    "Average symmetry-breaking strength",
    "Maximum symmetry-breaking strength",
    "Variance of symmetry-breaking strength",
    "Number of major symmetry-breaking events"
  ),
  family = c(rep("Symmetry", 8), rep("Breaking", 6), "Events"),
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
    "16-bin beat-class histogram of onsets in the bar. Score is 1 minus the smallest non-zero rotation residual. A regular quarter-note grid is invariant under a 90° spin; a single downbeat is not.",
    "Same beat-class necklace, 1 minus the smallest reflection residual. This is cyclic timeline symmetry (a rhythmic palindrome around the bar), not whole-piece retrograde.",
    "Duration×velocity pitch-class histogram on the chromatic circle. Score is 1 minus the best non-identity transposition residual. Canonical name (schema 0.8): pitch_class_transposition_distribution_similarity. This is a necklace of the PC histogram, not a sequential transposition of a motive. Whole-tone, diminished, and chromatic aggregates score high; a single pitch class scores 0.",
    "Same pitch-class histogram under inversion (circular reflection). Canonical name: pitch_class_inversion_distribution_similarity. The diatonic collection is inversion-symmetric around D; a tight {0,1,4} cluster is not. Sequential “I inverted the tune” is a different object (CLI metrics 16–17, not in songs.csv).",
    "Slice the piece into K ∈ {4,6,8,9,12} equal-time windows. Each window is a chroma vector. Score is the mean cosine of window i vs window K−1−i (arch / retrograde of material).",
    "Best of: first half vs second half (AA), first third vs last third (ABA), and the best positive-lag mean cosine (ostinato or sequence).",
    "Mean of rhythmic rotation, rhythmic reflection, and the whole-span inter-onset palindrome (IOIs vs their reverse).",
    "Mean of pitch transposition, pitch inversion, and sequential contour symmetry (best of melodic retrograde and retrograde inversion).",
    "1 − overall rhythmic symmetry. Higher means the groove and IOI contour are less balanced.",
    "1 − overall pitch symmetry. Higher means the pitch-class set and melody contour are less balanced.",
    "Mean of rhythmic and pitch breaking. A single number for “how through-composed vs how patterned.”",
    "Mean of the local breaking series: each time-window is internally asymmetric and/or unmatched to a global partner.",
    "Peak of that local series — the most disruptive window.",
    "Population variance of the local series (so the range is [0, 0.25], not [0, 1]). High variance means breaking is concentrated in spots rather than uniform.",
    "Count of contiguous runs of windows with local breaking ≥ 0.5. A uniformly wild piece is one event, not one event per window."
  ),
  musical_example = c(
    "Four-on-the-floor or a repeating clave that tiles the bar by rotation.",
    "A timeline that reads the same forward and backward around some point in the bar.",
    "Whole-tone runs, diminished-seventh stacks, chromatic clusters — not a single tonic drone.",
    "White-key / diatonic collections; Bartók-style inversion axes.",
    "Arch form (ABCBA), a palindromic phrase, or a piece that returns to its opening harmony at the end.",
    "Verse/chorus loops, ostinati, ABA song form, sequenced motives.",
    "A groove that is both rotationally even and palindromic at bar and phrase scale.",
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

POPULARITY_CATALOG <- tibble::tibble(
  key = c("song_hotttnesss", "play_count", "log_play_count", "artist_hotttnesss", "artist_familiarity"),
  title = c("Song hotttnesss", "Taste Profile plays", "log1p play count", "Artist hotttnesss", "Artist familiarity"),
  level = c("Track", "Track", "Track", "Artist", "Artist"),
  why = c(
    "Closest MSD Echo Nest field to recording-level buzz. Joined from msd_summary_file.h5 (not stored in track_metadata.db). Often missing.",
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
