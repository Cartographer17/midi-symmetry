"""Schema versions and pitch-metric rename (aliases, not silent replacement).

Extract tables written by Part 1 (``songs.csv`` / ``windows.csv``) stay
column-compatible with schema **0.6**. Analysis JSON from 0.8 adds
canonical distributional names and sequence-aware pitch scores.
``R_s`` / ``P_s`` formulas are unchanged.
"""

from __future__ import annotations

SCHEMA_VERSION = "0.8.0"
EXTRACT_SCHEMA_VERSION = "0.6.0"

# Old Part 1 keys remain the JSON/CSV columns. These are the accurate names.
PITCH_CANONICAL = {
    "pitch_transpositional_symmetry": "pitch_class_transposition_distribution_similarity",
    "pitch_inversion_symmetry": "pitch_class_inversion_distribution_similarity",
}
PITCH_ALIASES = {canonical: old for old, canonical in PITCH_CANONICAL.items()}

SEQUENTIAL_PITCH_KEYS = (
    "melodic_transposition_symmetry",
    "melodic_inversion_symmetry",
)

COMPONENT_VECTOR_KEYS = (
    "rhythmic_rotational_symmetry",
    "rhythmic_reflection_symmetry",
    "ioi_palindrome_symmetry",
    "pitch_class_transposition_distribution_similarity",
    "pitch_class_inversion_distribution_similarity",
    "melodic_transposition_symmetry",
    "melodic_inversion_symmetry",
    "sequential_contour_symmetry",
    "temporal_phrase_reflection_symmetry",
    "repetition_self_similarity",
)

TRANSFORM_GROUPS = (
    "rotation",
    "reflection",
    "repetition",
    "transposition",
    "inversion",
)


def alias_payload(scores: dict) -> dict:
    """Old key → new key, plus values under both names."""
    out = {
        "schema_version": SCHEMA_VERSION,
        "extract_schema_version": EXTRACT_SCHEMA_VERSION,
        "pitch_rename": dict(PITCH_CANONICAL),
        "note": (
            "pitch_transpositional_symmetry and pitch_inversion_symmetry are "
            "aliases of distributional pitch-class necklace scores. They are "
            "not sequential transposition/inversion."
        ),
    }
    for old, new in PITCH_CANONICAL.items():
        if old in scores:
            out[new] = scores[old]
    return out
