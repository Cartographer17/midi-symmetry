"""Findings keep four evidence categories, and the state oracle stays scoped."""

from midi_symmetry.validation.report import write_findings


def test_findings_keep_four_evidence_categories(tmp_path):
    bundle = {
        "seed": 20260915,
        "schema_version": "0.8.0",
        "synthetic_rows": [
            {
                "name": "regular_then_break",
                "overall_rhythmic_symmetry": 0.5,
                "overall_pitch_symmetry": 0.5,
                "repetition_self_similarity": 0.5,
                "pitch_transpositional_symmetry": 0.5,
                "pitch_inversion_symmetry": 0.5,
                "sequential_contour_symmetry": 0.5,
                "contextual_breaking_max": 0.4,
            }
        ],
        "ordering_checks": [
            {
                "check": "event_max_gt_irregular_ctx",
                "metric": "contextual_breaking_max",
                "left": "regular_then_break",
                "op": ">",
                "right": "irregular",
                "left_value": 0.4,
                "right_value": 0.6,
                "passed": False,
            }
        ],
        "pitch_seq_checks": [
            {
                "check": "exact_transpose_high",
                "op": ">=",
                "left_value": 0.5,
                "right_value": 0.95,
                "passed": False,
            }
        ],
        "monotonicity": [
            {
                "monotonic": False,
                "misbehaved": True,
                "source": "perfect_aaaa",
                "perturbation": "add_note",
                "metric": "pitch_transpositional_symmetry",
                "start": 0.0,
                "end": 0.05,
                "net_change": 0.05,
            }
        ],
        "state_checks": [
            {
                "source": "break_aaab",
                "check": "has_breaking_or_transform",
                "passed": False,
                "detail": "preservation",
            },
            {
                "source": "break_aaab",
                "check": "no_forced_label_when_weak",
                "passed": True,
                "detail": "forced=0",
            },
        ],
        "state_summaries": [
            {
                "source": "break_aaab",
                "expected": "breaking at A→B",
                "n_preservation": 1,
                "n_weakening": 0,
                "n_breaking": 0,
                "n_transform": 0,
                "n_new_established": 0,
                "n_unestablished": 0,
            }
        ],
        "state_real_ids": ["TRLLZRQ128F93309D3"],
        "state_n_real": 1,
        "state_n_lmd": 2,
        "window_rows": [],
        "quant_rows": [],
        "drum_rows": [],
        "reliability": [],
        "reliability_synth": [],
        "reliability_meta": {"note": "LMD skipped"},
        "match_split": {},
    }
    path = tmp_path / "VALIDATION_FINDINGS.md"
    write_findings(path, bundle)
    text = path.read_text()
    construct = text.index("## Construct validation")
    oracle = text.index("## State / oracle validation")
    sensitivity = text.index("## Sensitivity")
    reliability = text.index("## Reliability")
    assert construct < oracle < sensitivity < reliability
    assert "event_max_gt_irregular_ctx" in text[construct:oracle]
    assert "exact_transpose_high" in text[construct:oracle]
    assert "STATE_CASES" in text[oracle:sensitivity]
    assert "has_breaking_or_transform" in text[oracle:sensitivity]
    assert "breaking` **or** `transform" in text[oracle:sensitivity]
    assert "general musical or perceptual validation" in text[oracle:sensitivity]
    assert "not a claim about the Lakh MIDI Dataset" in text[oracle:sensitivity]
    assert "TRLLZRQ128F93309D3" in text[oracle:sensitivity]
    assert "analysis/validation/example_timelines/TRLLZRQ128F93309D3.md" in text
    # The fraction is the oracle's booleans, not a general-music claim.
    assert "Synthetic state/oracle checks: **1/2 passed**." in text
    assert "Sum of `n_weakening`" in text
    assert "pre-existing synthetic compatibility/behavior oracle" in text[oracle:sensitivity]
    assert "inspect legacy `transition_type` words" in text[oracle:sensitivity]
    assert "does **not** validate the full Step 11" in text[oracle:sensitivity]
    assert "no new perceptual or corpus-level validation claim" in text[oracle:sensitivity]
    assert "Legacy combined transition_type counts" in text[oracle:sensitivity]
    assert "the legacy weakening branch" in text[oracle:sensitivity]
    assert "Legacy combined transition_type counts on every transition row" in text
