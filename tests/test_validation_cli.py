from pathlib import Path

from midi_symmetry.cli import main


REQUIRED = (
    "synthetic_validation.csv",
    "perturbation_results.csv",
    "multimidi_reliability.csv",
    "window_sensitivity.csv",
    "quantization_sensitivity.csv",
    "drum_polyphony_sensitivity.csv",
    "contextual_predictor_comparison.csv",
    "boundary_detection.csv",
    "feature_correlations.csv",
    "feature_reliability_summary.csv",
    "VALIDATION_FINDINGS.md",
    "pitch_sequence_validation.csv",
    "transformation_breaking.csv",
    "context_predictor_v2.csv",
    "targeted_perturbations.csv",
    "aggregate_comparison.csv",
    "symmetry_transition_examples.csv",
    "symmetry_states.csv",
    "symmetry_transitions.csv",
    "state_transition_synthetics.csv",
    "periodicity_analysis.csv",
    "conditional_multimidi_reliability.csv",
    "state_vs_generic_change.csv",
)


def test_validate_cli_writes_required_outputs(tmp_path: Path):
    out = tmp_path / "validation"
    songs = Path("analysis/features/songs.csv")
    argv = [
        "validate",
        "--out-dir",
        str(out),
        "--songs",
        str(songs),
        "--skip-lmd",
        "--seed",
        "20260915",
    ]
    assert main(argv) == 0
    for name in REQUIRED:
        assert (out / name).is_file(), name
    findings = (out / "VALIDATION_FINDINGS.md").read_text()
    assert "Adviser questions" in findings
    assert "### 1." in findings
    assert "### 12." in findings
    assert "## Construct validation" in findings
    assert "## State / oracle validation" in findings
    assert "## Sensitivity" in findings
    assert "## Reliability" in findings
    assert "STATE_CASES" in findings
    assert "general musical or perceptual validation" in findings
    assert "not a claim about the Lakh MIDI Dataset" in findings
    # The four categories are separate headings, not one mixed validity claim.
    construct_at = findings.index("## Construct validation")
    oracle_at = findings.index("## State / oracle validation")
    sensitivity_at = findings.index("## Sensitivity")
    reliability_at = findings.index("## Reliability")
    assert construct_at < oracle_at < sensitivity_at < reliability_at
    assert "Measurement redesign results" in findings
    assert "Classification table" in findings
    assert "Symmetry-state and transition validation" in findings
    assert "CORE / READY" in findings
    assert (out / "example_timelines").is_dir()
    assert (out / "plots" / "synthetic_scores.png").is_file()


def test_production_cli_demo_still_works(capsys):
    assert main(["--demo"]) == 0
    out = capsys.readouterr().out
    assert "Rhythmic rotational symmetry" in out
    assert "Number of major symmetry-breaking events" in out
