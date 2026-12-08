"""Fixed seeds, levels, and feature lists for the validation suite."""

from __future__ import annotations

from midi_symmetry.analyze import ALL_METRIC_KEYS

# Distinct from the Part 1 sample seed (20260914). Documented and fixed.
VALIDATION_SEED = 20260915
PERTURBATION_LEVELS = (0.0, 0.05, 0.10, 0.20, 0.40)
WINDOW_SCALES_BARS = (1, 2, 4, 8)
QUANTIZATION_BINS = (8, 12, 16, 24, 32)
ONSET_QUANTIZE = (8.0, 16.0, 32.0, 64.0)
DRUM_MODES = ("pitched_only", "drums_only", "pitched_plus_drums")
POLYPHONY_MODES = ("all_voices", "melody_highest")

# Production 15-metric keys plus named components used in aggregates.
CORE_SYMMETRY = (
    "rhythmic_rotational_symmetry",
    "rhythmic_reflection_symmetry",
    "pitch_transpositional_symmetry",
    "pitch_inversion_symmetry",
    "temporal_phrase_reflection_symmetry",
    "repetition_self_similarity",
    "overall_rhythmic_symmetry",
    "overall_pitch_symmetry",
)
CORE_BREAKING = (
    "rhythmic_symmetry_breaking",
    "pitch_symmetry_breaking",
    "combined_rhythm_pitch_breaking",
    "average_breaking_strength",
    "maximum_breaking_strength",
    "variance_breaking_strength",
    "n_major_breaking_events",
)
COMPONENT_KEYS = (
    "rhythmic_rotational_symmetry",
    "rhythmic_reflection_symmetry",
    "ioi_palindrome_symmetry",
    "pitch_transpositional_symmetry",
    "pitch_inversion_symmetry",
    "sequential_contour_symmetry",
)
MAJOR_FEATURES = (
    *ALL_METRIC_KEYS,
    "ioi_palindrome_symmetry",
    "sequential_contour_symmetry",
    "melodic_transposition_symmetry",
    "melodic_inversion_symmetry",
    "R_s",
    "P_s",
    "contextual_breaking_mean",
    "contextual_breaking_max",
    "mean_established_pattern_confidence",
)

PREDICTOR_NAMES = (
    "mean_of_priors",  # production baseline; not combined with the rest
    "previous_window",
    "repeating_pattern",
    "nearest_motif",
    "periodicity_lag",
    "transformation_aware",
)
